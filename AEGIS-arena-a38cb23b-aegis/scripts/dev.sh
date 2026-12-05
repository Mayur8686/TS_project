#!/usr/bin/env bash
#
# AEGIS — run the backend and frontend together for local development.
#
#   ./scripts/dev.sh              # API on :8000 + UI on :3000
#   ./scripts/dev.sh --stub       # same, with the deterministic LLM stub
#                                 # (no Groq key, no network, no tokens spent)
#   ./scripts/dev.sh --api-only   # just the API
#
# Ctrl-C stops both, including reloader/compiler grandchildren.
#
set -uo pipefail

# 'wait -n' (exit when either server dies) needs bash 4+; macOS ships 3.2.
if (( BASH_VERSINFO[0] < 4 )); then
  echo "this script needs bash 4+ (macOS: brew install bash). Found $BASH_VERSION" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND="$ROOT/backend"
FRONTEND="$ROOT/frontend"

STUB="${AEGIS_LLM_STUB:-0}"
UI=1
for arg in "$@"; do
  case "$arg" in
    --stub)     STUB=1 ;;
    --api-only) UI=0 ;;
    -h|--help)  sed -n '2,12p' "$0" | sed -n '/^#/s/^# \{0,1\}//p'; exit 0 ;;
    *) echo "unknown option: $arg (try --help)"; exit 2 ;;
  esac
done

# --- preflight -------------------------------------------------------------
if [[ ! -x "$BACKEND/.venv/bin/python" ]]; then
  echo "backend/.venv is missing — run ./scripts/dev-setup.sh first" >&2
  exit 1
fi
if [[ "$UI" -eq 1 && ! -d "$FRONTEND/node_modules/next" ]]; then
  echo "frontend/node_modules is missing — run ./scripts/dev-setup.sh first" >&2
  exit 1
fi
if ! grep -q '^DATABASE_URL=.\+' "$BACKEND/.env" 2>/dev/null && [[ -z "${DATABASE_URL:-}" ]]; then
  echo "no DATABASE_URL — run ./scripts/dev-setup.sh first" >&2
  exit 1
fi

# --- shutdown --------------------------------------------------------------
# Ctrl-C reaches this process, and shells without job control (the usual case
# for a script) do NOT pass SIGINT on to background children. So we do it
# ourselves — and kill the whole *tree*, because `uvicorn --reload` and
# `next dev` both fork: killing only the direct child leaves an orphaned
# reloader or turbopack worker still holding port 8000/3000.
kill_tree() {
  local pid="$1" sig="$2" child
  for child in $(ps -o pid= --ppid "$pid" 2>/dev/null); do
    kill_tree "$child" "$sig"
  done
  kill -"$sig" "$pid" 2>/dev/null
}

CHILD_PIDS=()

stop_all() {
  trap - INT TERM EXIT
  echo
  echo "stopping …"
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do
    [[ -n "$pid" ]] && kill_tree "$pid" TERM
  done
  for _ in $(seq 1 24); do
    local alive=0
    for pid in "${CHILD_PIDS[@]:-}"; do
      [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && alive=1
    done
    [[ "$alive" -eq 0 ]] && break
    sleep 0.125
  done
  for pid in "${CHILD_PIDS[@]:-}"; do
    [[ -n "$pid" ]] && kill_tree "$pid" KILL
  done
  echo "stopped."
  exit 0
}
trap stop_all INT TERM EXIT

# --- servers ---------------------------------------------------------------
start() { # name, dir, command...
  local dir="$1"; shift
  ( cd "$dir" || exit 1; AEGIS_LLM_STUB="$STUB" exec "$@" ) &
  CHILD_PIDS+=("$!")
}

# A stale listener is the most common cause of "port already in use", and it
# leaves you looking at old code with no obvious symptom (this is exactly how a
# build without /auth/login keeps appearing after you have pulled the update).
port_busy() { # port
  if command -v ss >/dev/null 2>&1; then ss -ltn 2>/dev/null | grep -q ":$1 "
  elif command -v lsof >/dev/null 2>&1; then lsof -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
  else return 1; fi
}
for p in 8000 3000; do
  if port_busy "$p"; then
    echo "✗ port $p is already in use — something is still running there." >&2
    echo "  That is usually an old server: you would be talking to stale code." >&2
    echo "  Stop it, then re-run.  (find it: lsof -iTCP:$p -sTCP:LISTEN)" >&2
    exit 1
  fi
done

echo "▸ API      http://localhost:8000  (docs: /docs)$([[ "$STUB" == "1" ]] && echo '  [LLM stub: deterministic, no key]')"
start "$BACKEND" "$BACKEND/.venv/bin/python" -m uvicorn main:app \
  --reload --host 0.0.0.0 --port 8000 --log-level info

# Let uvicorn print its startup errors before Next floods the terminal.
sleep 3

if [[ "$UI" -eq 1 ]]; then
  echo "▸ UI       http://localhost:3000"
  start "$FRONTEND" npm run dev
fi

echo
echo "Press Ctrl-C to stop.  First run? Open http://localhost:3000 and click"
echo "\"Need an account? Register\" — the first account becomes the admin."
echo "If Ctrl-C ever leaves a server behind: kill -9 \$(lsof -tiTCP:8000,3000 -sTCP:LISTEN)"
echo

# Exit as soon as either server dies, so a crashed backend does not leave a
# half-working UI running with no explanation.
wait -n

if [[ "$UI" -eq 1 ]] && ! curl -sf -m 2 -o /dev/null http://127.0.0.1:8000/health; then
  echo "✗ the API exited — see the error above." >&2
elif [[ "$UI" -eq 1 ]] && ! curl -sf -m 2 -o /dev/null http://127.0.0.1:3000/; then
  echo "✗ the UI exited — see the error above." >&2
fi
stop_all
