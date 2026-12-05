#!/usr/bin/env bash
#
# AEGIS — one-shot local development setup.
#
# Gets a fresh clone from "nothing installed" to "backend answering on :8000 and
# the UI on :3000", reusing anything already set up. Safe to re-run: it is
# idempotent, never deletes a database, and never overwrites an existing .env.
#
#   ./scripts/dev-setup.sh              # set up everything
#   ./scripts/dev-setup.sh --check      # verify, change nothing
#
# Prerequisites it will tell you about (it does not install these for you):
#   python3.11+, node 18+, docker (for Postgres)
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND="$ROOT/backend"
FRONTEND="$ROOT/frontend"
CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

PASS=0; FAIL=0; WARN=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; PASS=$((PASS+1)); }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; FAIL=$((FAIL+1)); }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; WARN=$((WARN+1)); }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }

# --------------------------------------------------------------------------- #
step "1/6  Prerequisites"

need() { # name, command, hint
  if command -v "$2" >/dev/null 2>&1; then ok "$1 ($($2 --version 2>&1 | head -1))"
  else bad "$1 not found — $3"; fi
}

PY=""
for cand in python3.11 python3.12 python3 python; do
  if command -v "$cand" >/dev/null 2>&1 && \
     "$cand" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3,11) else 1)' 2>/dev/null; then
    PY="$cand"; break
  fi
done
if [[ -n "$PY" ]]; then ok "python ($($PY --version 2>&1))"
else bad "python 3.11+ not found — install Python 3.11 or newer"; fi

if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
  if [[ "$NODE_MAJOR" -ge 18 ]]; then ok "node ($(node --version))"; else bad "node $(node --version) is too old — need 18+"; fi
else bad "node not found — install Node.js 18 or newer"; fi

HAVE_DOCKER=0
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  HAVE_DOCKER=1; ok "docker daemon reachable"
elif command -v docker >/dev/null 2>&1; then
  warn "docker installed but the daemon is not running — start Docker Desktop"
else
  warn "docker not found — you need a Postgres 16 some other way (see README)"
fi

if [[ "$FAIL" -gt 0 ]]; then
  printf '\n\033[31mCannot continue until the ✗ items above are fixed.\033[0m\n'
  exit 1
fi
[[ "$CHECK_ONLY" -eq 1 ]] && { printf '\n\033[32mPrerequisites OK.\033[0m\n'; exit 0; }

# --------------------------------------------------------------------------- #
step "2/6  Python environment (backend/.venv)"
cd "$BACKEND" || exit 1
if [[ ! -x .venv/bin/python ]]; then
  echo "  creating .venv with $PY …"
  "$PY" -m venv .venv || { bad "could not create venv"; exit 1; }
fi
# Markers rather than a blind reinstall every run.
if .venv/bin/python -c 'import fastapi, sqlalchemy, alembic, bcrypt' 2>/dev/null; then
  ok "dependencies already installed"
else
  echo "  installing backend dependencies (this takes a minute) …"
  .venv/bin/pip -q install --upgrade pip >/dev/null 2>&1
  if .venv/bin/pip -q install -r requirements.txt; then ok "backend dependencies installed"; else bad "pip install failed"; exit 1; fi
fi

# --------------------------------------------------------------------------- #
step "3/6  Environment files"
# backend/.env is what the server and alembic actually read (both load_dotenv
# from db/session.py before anything else imports DATABASE_URL).
if [[ -f .env ]]; then
  ok "backend/.env exists (left untouched)"
else
  cp .env.example .env
  # Local-only defaults that remove the two most common first-run failures:
  #   1. both loopback spellings are allowed, so the UI works at either URL;
  #   2. cookie is not marked Secure, which browsers reject over plain http.
  python3 - "$BACKEND/.env" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
text = p.read_text()
replacements = {
    "FRONTEND_ORIGINS": 'FRONTEND_ORIGINS=http://localhost:3000,http://127.0.0.1:3000',
    "AEGIS_COOKIE_SECURE": "AEGIS_COOKIE_SECURE=0",
}
if "FRONTEND_ORIGINS" in text:
    text = "\n".join(
        replacements["FRONTEND_ORIGINS"] if line.startswith("FRONTEND_ORIGINS") else line
        for line in text.splitlines()
    ) + "\n"
else:
    text += replacements["FRONTEND_ORIGINS"] + "\n"
if "AEGIS_COOKIE_SECURE" not in text:
    text += "\n# Local http only. Set to 1 in production (https).\n" + replacements["AEGIS_COOKIE_SECURE"] + "\n"
p.write_text(text)
PY
  ok "backend/.env created from .env.example (local defaults applied)"
fi

# Shell env vars win over .env, so a stray exported DATABASE_URL would quietly
# point the app at the wrong database. Say so instead of being mysterious later.
if [[ -n "${DATABASE_URL:-}" ]]; then
  warn "DATABASE_URL is exported in your shell and overrides backend/.env ($DATABASE_URL)"
fi
if ! grep -q '^GROQ_API_KEY=.\+' .env 2>/dev/null && ! grep -q '^LLM_PROVIDER=ollama' .env 2>/dev/null; then
  warn "no GROQ_API_KEY set — add one, switch LLM_PROVIDER=ollama, or run with AEGIS_LLM_STUB=1"
fi

if [[ -f "$FRONTEND/.env.local" ]]; then
  ok "frontend/.env.local exists (left untouched)"
else
  printf 'NEXT_PUBLIC_BACKEND_URL=http://localhost:8000\n' > "$FRONTEND/.env.local"
  ok "frontend/.env.local created -> http://localhost:8000"
fi

# --------------------------------------------------------------------------- #
step "4/6  PostgreSQL"
PG_READY=0

# Probe for a listener on 5432 without assuming any client tooling is present.
# pg_isready only exists if the Postgres client package is installed, which is
# not the case on a machine that only runs the database in Docker — that made
# this script report "no Postgres" while one was answering perfectly well.
port_open() { # host, port
  if command -v nc >/dev/null 2>&1; then nc -z -w2 "$1" "$2" >/dev/null 2>&1
  elif command -v ss >/dev/null 2>&1; then ss -ltn 2>/dev/null | grep -q ":$2 "
  elif command -v lsof >/dev/null 2>&1; then lsof -iTCP:"$2" -sTCP:LISTEN >/dev/null 2>&1
  else return 1; fi
}

pg_answers() {
  if command -v pg_isready >/dev/null 2>&1; then
    pg_isready -h localhost -p 5432 >/dev/null 2>&1
  else
    port_open 127.0.0.1 5432
  fi
}

if pg_answers; then
  PG_READY=1; ok "a Postgres already answers on localhost:5432"
elif [[ "$HAVE_DOCKER" -eq 1 ]]; then
  echo "  starting the compose database …"
  if (cd "$ROOT" && docker compose up -d db >/dev/null 2>&1); then
    for _ in $(seq 1 30); do
      docker compose -f "$ROOT/docker-compose.yml" exec -T db pg_isready -U aegis -d aegis >/dev/null 2>&1 \
        && { PG_READY=1; break; }
      sleep 1
    done
  fi
  if [[ "$PG_READY" -eq 1 ]]; then ok "Postgres up (docker compose service 'db', port 5432)"
  else bad "docker compose could not start the db — run 'docker compose up -d db' and look at it"; fi
else
  bad "no Postgres on :5432 and no working docker — install Postgres 16 or start Docker"
fi

# --------------------------------------------------------------------------- #
step "5/6  Database schema"
if [[ "$PG_READY" -eq 1 ]]; then
  if .venv/bin/python -m alembic upgrade head >/tmp/aegis_alembic.log 2>&1; then
    CURRENT=$(.venv/bin/python -m alembic current 2>/dev/null | tail -1)
    ok "migrations applied (${CURRENT:-(base)})"
  else
    bad "alembic upgrade head failed — see /tmp/aegis_alembic.log"
    tail -5 /tmp/aegis_alembic.log | sed 's/^/      /'
  fi
  # alembic must be at head: scenarios read identity + inventory from Postgres.
  if .venv/bin/python - <<'PY' >/dev/null 2>&1
import asyncio, sys
sys.path.insert(0, '.')
from sqlalchemy import select, func
from db.models import User
from db.session import async_session
async def m():
    async with async_session() as s:
        return (await s.execute(select(func.count()).select_from(User))).scalar_one()
asyncio.run(m())
PY
  then
    USERS=$(.venv/bin/python - <<'PY' 2>/dev/null
import asyncio, sys
sys.path.insert(0, '.')
from sqlalchemy import select, func
from db.models import User
from db.session import async_session
async def m():
    async with async_session() as s:
        return (await s.execute(select(func.count()).select_from(User))).scalar_one()
print(asyncio.run(m()))
PY
)
    if [[ "${USERS:-0}" == "0" ]]; then
      warn "users table is empty (this is normal) — the first account you register becomes admin"
    else
      ok "identity store reachable ($USERS account(s))"
    fi
  else
    bad "cannot read the users table — is DATABASE_URL correct in backend/.env?"
  fi
fi

# --------------------------------------------------------------------------- #
step "6/6  Frontend dependencies"
cd "$FRONTEND" || exit 1
if [[ -d node_modules/next ]]; then
  ok "node_modules present"
else
  echo "  installing frontend dependencies …"
  if npm install --no-audit --no-fund >/tmp/aegis_npm.log 2>&1; then ok "frontend dependencies installed"
  else bad "npm install failed — see /tmp/aegis_npm.log"; fi
fi

# --------------------------------------------------------------------------- #
printf '\n\033[1mSummary\033[0m  \033[32m%d ok\033[0m, \033[33m%d warning(s)\033[0m, \033[31m%d failed\033[0m\n' "$PASS" "$WARN" "$FAIL"
if [[ "$FAIL" -gt 0 ]]; then
  printf '\nFix the ✗ items, then re-run: ./scripts/dev-setup.sh\n'
  exit 1
fi

cat <<'EOF'

Next — two terminals:

  # terminal 1: API on :8000
  cd backend && .venv/bin/python -m uvicorn main:app --reload --port 8000

  # terminal 2: UI on :3000
  cd frontend && npm run dev

Then open http://localhost:3000 and click "Need an account? Register".
The FIRST account created becomes the admin (that is the bootstrap path —
there are no seeded accounts by design).

Use localhost:3000, not 127.0.0.1:3000, unless you also added that origin to
FRONTEND_ORIGINS in backend/.env (this script does it for you on a fresh env).

No Groq key? Run the backend with AEGIS_LLM_STUB=1 for deterministic,
token-free output — the full pipeline, approval gate and briefing still run.
EOF
