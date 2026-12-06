<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&color=0:0B1120,50:0EA5E9,100:F59E0B&height=220&section=header&text=AEGIS&fontSize=70&fontColor=ffffff&animation=fadeIn&fontAlignY=35&desc=Autonomous%20Disaster-Response%20Decision%20Support%20%E2%80%94%20With%20a%20Human%20Always%20in%20the%20Loop&descAlignY=55&descSize=16" width="100%"/>

<a href="#">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=22&duration=3000&pause=800&color=0EA5E9&center=true&vCenter=true&width=650&lines=Predict.+Allocate.+Negotiate.+Brief.;Proposal-and-Approval+%E2%80%A2+Zero+Autonomous+Actions;Built+on+LangGraph+%2B+FastAPI+%2B+Next.js" alt="Typing SVG" />
</a>

<br/>

[![Status](https://img.shields.io/badge/Status-Active%20Development-0EA5E9?style=for-the-badge)]()
[![License](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)](#license)
[![Python](https://img.shields.io/badge/Python-3.11%2B-0EA5E9?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org/)
[![Node](https://img.shields.io/badge/Node-20.9%2B-F59E0B?style=for-the-badge&logo=nodedotjs&logoColor=white)](https://nodejs.org/)
[![Human in the Loop](https://img.shields.io/badge/Human%20Approval-Required-22C55E?style=for-the-badge)](#design-principles)

<img src="https://img.shields.io/github/stars/phadtareshivansh/AEGIS?style=social" />
<img src="https://img.shields.io/github/forks/phadtareshivansh/AEGIS?style=social" />
<img src="https://img.shields.io/github/last-commit/phadtareshivansh/AEGIS?color=0EA5E9&label=last%20commit" />

</div>

<br/>

<div align="center">
<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" width="100%" height="4px"/>
</div>

<br/>

> **AEGIS** is a multi-agent decision-support system for disaster response. It predicts hazard spread, proposes resource allocations, surfaces conflicts through transparent AI-to-AI negotiation, checks conflict proposals against deterministic policy, and requires an **authorized human decision on every scenario** before briefing. Nothing in AEGIS acts on the world — it provides decision support.

<br/>

## 📖 Table of Contents

<table>
<tr>
<td width="50%" valign="top">

- [🎯 Why AEGIS Exists](#-why-aegis-exists)
- [🧠 What It Actually Does](#-what-it-actually-does)
- [🏗️ Architecture](#️-architecture)
- [🛡️ Design Principles](#️-design-principles)
- [🛠️ Tech Stack](#️-tech-stack)

</td>
<td width="50%" valign="top">

- [🚀 Getting Started](#-getting-started)
- [📡 API Surface](#-api-surface)
- [🧪 Testing](#-testing)
- [🌐 Data Sources](#-data-sources)
- [🗺️ Roadmap & Limitations](#️-roadmap--limitations)

</td>
</tr>
</table>

<br/>

## 🎯 Why AEGIS Exists

Disaster response today is siloed. Flood and cyclone forecasts, resource inventories, and evacuation planning are typically handled by separate tools, forcing human coordinators to manually reconcile conflicting priorities under extreme time pressure — usually with incomplete information and no record of why a given tradeoff was made.

AEGIS doesn't try to remove the human from that decision. It tries to make the decision **faster to reach**, the tradeoffs **easier to see**, and the outcome **auditable after the fact** — three things manual coordination structurally struggles to do under pressure.

### Identity and accountability

Every approval and override is attributed to a **real account**, not a typed
name. AEGIS ships a role ladder (`viewer` → `operator` → `approver` → `admin`)
enforced on the server for each mutating endpoint, so a read-only account that
calls the approval API directly receives a `403` rather than being stopped only
by a hidden button. Sessions are opaque tokens in an **httpOnly cookie**; the
database stores only a SHA-256 of each token, so a database dump yields no
usable sessions.

Scenario runs and replay are public. Only approving or overriding a proposed
resolution requires an authenticated `approver` or `admin` account.

The first account created on a fresh deployment becomes the `admin`
(there is no admin to authorise it otherwise); every later registration
requires an authenticated admin. Each resolution records *both* the display
name at decision time (immutable historical record) and a foreign key to the
acting user (live reference), so a later rename cannot rewrite who approved
what.

> **What AEGIS is not:** a certified emergency-management system, a replacement for official meteorological or disaster-authority alerts, or a system designed to make unilateral decisions in a live emergency. See [Roadmap & Limitations](#️-roadmap--limitations).

<br/>

## 🧠 What It Actually Does

AEGIS runs analysis and planning first, then reporting. Every scenario waits for an authorized scenario-level decision. Conflicts must be individually reviewed before a plan can be approved or overridden.

<table>
<tr>
<td width="20%" align="center" valign="top">

### 01 — Sense
Current rainfall and river-discharge conditions for a real location, or a replayed historical scenario.

</td>
<td width="20%" align="center" valign="top">

### 02 — Predict
Relative flood risk across modeled zones via an explainable, weighted scoring function — no black box.

</td>
<td width="20%" align="center" valign="top">

### 03 — Allocate
Shelters, ambulances, tankers, and routes are matched to risk; conflicts are detected deterministically.

</td>
<td width="20%" align="center" valign="top">

### 04 — Negotiate
A structured LLM debate (evacuation vs. logistics) proposes a resolution, checked against an independent policy.

</td>
<td width="20%" align="center" valign="top">

### 05 — Wait
An authorized human reviews every conflict, then approves or overrides the plan before briefing. Rejection stops the scenario.

</td>
</tr>
</table>

Every step streams live to a command-center interface and is permanently recorded — any scenario can be replayed exactly as it happened, including who approved or overrode what, and when.

<br/>

## 🏗️ Architecture

```mermaid
flowchart TD
    Operator[Emergency operator] --> UI[Next.js / React dashboard]
    UI <--> API[FastAPI backend with authentication and RBAC]
    API --> Graph[LangGraph orchestrator]
    Weather[Open-Meteo weather] --> Sense
    River[GloFAS river discharge] --> Sense
    Demo[Demo / historical scenario data] --> Sense
    subgraph Phase1[Phase 1: emergency analysis and planning]
      Sense[Sensing] --> Predict[Prediction: deterministic flood scoring]
      Predict --> Logistics[Logistics: resource plan]
      Logistics --> Simulation[Simulation / risk visualization]
      Simulation --> Negotiation[Negotiation: conflict proposals]
      Negotiation --> Policy[Deterministic policy check per conflict]
    end
    Graph --> Sense
    Policy --> Gate{Conflicts?}
    Gate -->|Yes| Approval[Human approval or override of each conflict]
    Gate -->|No| ScenarioApproval{Scenario decision}
    Approval -->|All resolved| ScenarioApproval
    ScenarioApproval -->|Approved or overridden| Briefing
    ScenarioApproval -->|Rejected| Rejected[Scenario rejected]
    subgraph Phase2[Phase 2: reporting]
      Briefing[Briefing agent] --> Complete[Scenario complete]
    end
    LLM[Groq or local Ollama] -.-> Negotiation
    LLM -.-> Briefing
    API <--> DB[(PostgreSQL: scenarios, events and decisions)]
    Complete --> UI
```

The policy check is performed inside the negotiator for each conflict, not by a separate graph node. The simulation follows logistics and completes before negotiation. The briefing runs in a separate graph only after a persisted scenario approval or override; pending conflicts block approval. A policy-disagreeing conflict proposal requires an explicit human override and reason. CWC/NWDP is a proposed integration, not a currently connected data source. Prediction is rule-based, not a trained deep-learning model. Groq is optional; Ollama can run locally, with deterministic fallback when an LLM is unavailable.


<div align="center">

| Stage | Agent | Type | Notes |
|:---:|:---:|:---:|---|
| Sense | `sensing_node` | Live API (keyless) | Open-Meteo + GloFAS; soft-fails to demo data on any error |
| Predict | `prediction_node` | Deterministic scoring | Backtested against real historical flood outcomes |
| Allocate | `logistics_node` | Deterministic allocation | Detects conflicts by construction, not LLM judgment |
| Negotiate | `negotiator_node` | LLM (Groq / Ollama) | Structured 4-turn debate → arbiter decision |
| Check | `evaluate_conflict` (within negotiator) | Deterministic rules | Independent priority formula; flags disagreement |
| Approve | Human, via API/UI | — | Conflict review plus a final decision on every scenario |
| Brief | `briefing_node` | LLM (Groq / Ollama) | Plain-language summary for a first responder |

</div>

State moves through the pipeline as a typed `ScenarioState` object (LangGraph), and every meaningful transition — results, conflicts, negotiation turns, resolutions, approvals, overrides — is written to Postgres as it happens, not batched after the fact.

<br/>

## 🛡️ Design Principles

<table>
<tr>
<td width="50%" valign="top">

### 🚦 Proposal, Not Autonomy
The Negotiator's arbiter produces a *proposed* resolution, never a final one. `conflicts.status` only reaches `approved` or `overridden` through an explicit human action, recorded with who acted and when.

</td>
<td width="50%" valign="top">

### ⚖️ Debate ≠ Decision Authority
Every arbiter decision is checked against an independent, hand-written priority policy (`policy.py`) computed without any LLM call. Disagreement is surfaced to the approver, never silently resolved.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🎯 Honesty Over Confidence
Where hydrology data is thin, AEGIS reports `not_applicable` / `insufficient_hydrology_data` rather than fabricating a plausible-looking number. A wrong-but-confident answer is worse than a labeled gap.

</td>
<td width="50%" valign="top">

### 🗄️ An Audit Trail That Survives a Restart
Every agent result, negotiation turn, and human decision is persisted to Postgres as it occurs, so any scenario can be replayed in full after a process restart.

</td>
</tr>
</table>

<br/>

## 🛠️ Tech Stack

<div align="center">

<img src="https://skillicons.dev/icons?i=python,fastapi,postgres,nextjs,ts,tailwind,docker,git&theme=dark" />

</div>

<br/>

<div align="center">

| Orchestration & Backend | AI / LLM Layer | Prediction & Policy | Frontend |
|:---:|:---:|:---:|:---:|
| LangGraph | Groq API — Qwen3 (Llama 3.3 70B was replaced for time-to-first-token) | Rule-based weighted scoring | Next.js (App Router, TS) |
| FastAPI (async) | Ollama (local, offline fallback) | Backtested against real flood data | Tailwind CSS |
| Native WebSockets | Swappable client — one-file provider switch | Independent, auditable policy | Framer Motion |
| SQLAlchemy 2.0 + asyncpg + Alembic | — | Runs without any LLM call | bcrypt + server-side sessions |

</div>

<div align="center">

**💰 Cost to run end to end: $0.** No paid APIs required at any point in the pipeline.

</div>

<br/>

## 🚀 Getting Started

### Fastest path (recommended)

```bash
git clone <your-fork> AEGIS && cd AEGIS

./scripts/dev-setup.sh     # checks prerequisites, creates both .env files,
                           # installs deps, starts Postgres, migrates the DB
./scripts/dev.sh           # API on :8000 + UI on :3000, together
```

Then open **http://localhost:3000** and click **"Need an account? Register"**.
There are no seeded accounts: the **first** account you create becomes the
`admin` (that is the bootstrap path, not a backdoor). Every later account is
created by an admin.

No Groq key yet? `./scripts/dev.sh --stub` runs the whole pipeline against a
deterministic stub — the debate, approval gate and briefing all work, nothing
is spent and no network is used.

`./scripts/dev-setup.sh --check` verifies your environment without changing it.

### Manual path

<details>
<summary><b>Click to expand</b></summary>

**Prerequisites:** Python 3.11+, Node 20.9+, Docker (for Postgres), and either a
[Groq API key](https://console.groq.com/) (free tier) or local
[Ollama](https://ollama.com/).

```bash
# Backend
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # then set DATABASE_URL / LLM_PROVIDER / API key

docker compose up -d db       # Postgres 16 on :5432
alembic upgrade head          # required: identity + inventory live in Postgres
uvicorn main:app --reload     # :8000
```

```bash
# Frontend (another terminal)
cd frontend
npm install
echo 'NEXT_PUBLIC_BACKEND_URL=http://localhost:8000' > .env.local
npm run dev                   # :3000
```

</details>

```bash
# Verify the LLM client independently before running the full pipeline
cd backend && python test_llm.py
```

### Windows (PowerShell)

Prerequisites: Docker Desktop running, Python 3.11+, and Node.js 20.9+.
From the repository checkout (adjust the path if necessary):

```powershell
cd .\AEGIS-arena-a38cb23b-aegis
docker compose up -d db
cd backend
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements-dev.txt
Copy-Item .env.example .env
python -m alembic upgrade head
python -m uvicorn main:app --host 127.0.0.1 --port 8000
```

In a second PowerShell window, from the same project directory:

```powershell
cd .\frontend
npm ci
npm run dev
```

Open `http://localhost:3000`; register the first account (admin). Configure
`backend/.env` for Groq or a local Ollama model if desired; otherwise the LLM
calls use the existing deterministic fallback after provider failure. For the
approval tests, with Postgres running, open a third terminal:

```powershell
cd .\AEGIS-arena-a38cb23b-aegis\backend
.\.venv\Scripts\Activate.ps1
python -m pytest test_scenario_approval.py -q
```

PowerShell may require `Set-ExecutionPolicy -Scope Process RemoteSigned` before
activating the virtual environment. The test fixture creates and drops a separate
`aegis_pytest_*` database using the compose database's `aegis` superuser.

### Three things that will otherwise cost you an hour

1. **Use `localhost:3000`, not `127.0.0.1:3000`** — they are different origins
   for CORS. The setup script allows both; if you configure it by hand, put
   both spellings in `FRONTEND_ORIGINS`.
2. **`alembic upgrade head` is mandatory.** Without it the app starts but
   cannot log anyone in or run a scenario.
3. **A server started before you pulled new code keeps serving old code.** The
   strongest tell is a login screen that says `Not Found` — that is a real
   `404`, meaning the process predates `/auth/login`. `./scripts/dev.sh`
   refuses to start when :8000 or :3000 is already occupied for this reason.

<br/>

## 📡 API Surface

<div align="center">

| Method | Endpoint | Purpose |
|:---:|---|---|
| `GET` | `/health` | Liveness check |
| `POST` | `/run-scenario` | Start a new scenario (demo or live data mode) |
| `WS` | `/ws/feed/{scenario_id}` | Live event stream; falls back to stored-event replay |
| `GET` | `/scenarios` | List past scenarios |
| `GET` | `/scenarios/{id}` | Full replay: events, conflicts, negotiation turns, resolutions |
| `POST` | `/scenarios/{id}/conflicts/{conflict_id}/approve` | Approve a proposed resolution — the approver is the authenticated session (empty body) |
| `POST` | `/scenarios/{id}/conflicts/{conflict_id}/override` | Override with a human decision + reason — attributed to the authenticated session |
| `POST` | `/scenarios/{id}/decision` | Approver/admin final decision: `approved`, `rejected`, or `overridden` |
| `POST` | `/scenarios/{id}/resume` | Approver/admin resumes an approved but unclaimed briefing |

</div>

### Scenario decision contract

Send `POST /scenarios/{id}/decision` as a signed-in approver/admin, for example
`{"decision":"approved","reason":"Reviewed"}`. Rejection requires a nonblank
`reason`: `{"decision":"rejected","reason":"Unsafe route"}`. An override
requires a reason and a list of vehicle counts for existing zones:
`{"decision":"overridden","reason":"Rebalance","allocations":[{"zone_id":"rv-01","ambulances":1,"water_tankers":2}]}`.
Unlisted zones retain their current counts. The server rejects unknown or duplicate
zones, negative quantities, and totals over inventory. It preserves the original
and revised plans in approval history; shelter and route assignments cannot be
changed by this endpoint. Conflicts must first be reviewed (a rejection may be
made at any time while awaiting approval). Duplicate final decisions return 409.
`GET /scenarios/{id}` includes `approval_history` and the policy results in events.

The rule-based conflict policy is a priority recommendation, not a complete
safety certification. A conflict proposal that disagrees with a decisive rule
cannot be approved as-is; an authorized human may explicitly override it with a
reason. Vehicle-count validation does not validate shelter capacity, route
feasibility, clinical requirements, or the accuracy of input data. An LLM is
not an approval authority.

Migration `e7a3b9c2d5f1` adds `scenario_approvals`; existing completed scenarios
are not retroactively approved. A decision and its audit event are committed in
one transaction. `briefing_pending` can be resumed after restart with the resume
endpoint. A process crash after a worker claims `briefing_running` is not yet
automatically recovered; do not manually reset it while a worker may still run.
`build_graph()` is retained as a compatibility alias for the analysis graph and does not run briefing.

<br/>

## 🧪 Testing

```bash
cd backend
python -m pip install -r requirements-dev.txt
python -m pytest test_scenario_approval.py -q
```

The suite spins up an isolated test database and a dedicated backend process per run — safe to run repeatedly, including in CI.

<details>
<summary><b>Click to expand — Coverage</b></summary>

- Deterministic agent logic (prediction, logistics, policy) — token-free, no LLM calls
- Negotiator debate structure and failure handling, with the LLM stubbed
- Full pipeline persistence, including a process-restart replay test
- Concurrency (simultaneous scenarios, simultaneous conflicts)
- Edge and malformed input (boundary risk values, zero-capacity resources, self-referential conflicts)
- Failure injection (unreachable LLM provider, dropped database connection, invalid approval requests)

See [`backend/validation/RESULTS.md`](./backend/validation/RESULTS.md) for the prediction model's backtest against real historical flood data.

</details>

<br/>

## 🌐 Data Sources

<div align="center">

| Source | Used For | Key Required |
|:---:|:---:|:---:|
| Open-Meteo Weather API | Live rainfall | ❌ No |
| Open-Meteo Geocoding API | Free-text location search | ❌ No |
| GloFAS | River discharge / level | ❌ No |

</div>

All live data calls soft-fail to a static demo scenario on any network or API error — the pipeline never hard-fails due to an external outage.

<br/>

## 🗺️ Roadmap & Limitations

AEGIS is a decision-**support** tool, not a decision-making authority, and it has real, specific limitations. The full statement — including what the prediction model has and hasn't been validated against, known gaps in hydrology data coverage, and explicit non-goals — lives in [`LIMITATIONS.md`](./LIMITATIONS.md). Please read it before evaluating or deploying AEGIS for any real use.

**Not yet implemented — listed here rather than claimed as done:**

- [ ] Replace the synthetic 18-zone model with real sub-district-level geography (see `LIMITATIONS.md` for scope notes)
- [ ] Persist and query the Simulation Agent's visual output as first-class data, not only event payload
- [ ] Configurable alerting on unanswered approval timeouts (currently emits an event only)
- [ ] Expand hazard coverage beyond riverine flooding (wildfire, heatwave) on the same agent architecture

<br/>

## 🤝 Contributing

Issues and pull requests are welcome. Before submitting a change that affects the prediction model or the policy layer, please include the reasoning behind it — these components are deliberately explainable, and undocumented changes undermine that.

<br/>

## 📄 License

[MIT](LICENSE)

<br/>

<div align="center">

### 🛡️ A proposal-and-approval system — not an autonomous actor.

*Predict. Allocate. Negotiate. Brief. A human decides.*

<img src="https://capsule-render.vercel.app/api?type=waving&color=0:F59E0B,50:0EA5E9,100:0B1120&height=120&section=footer" width="100%"/>

</div>