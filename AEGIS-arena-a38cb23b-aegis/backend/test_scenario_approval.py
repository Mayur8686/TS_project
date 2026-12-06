"""Scenario approval contract exercised against real HTTP and PostgreSQL."""
import time
import pytest
from testutils import get, post, start_scenario, unique_sid
from agents.plan_policy import validate_vehicle_override

FLOOD = {"rainfall_mm_24h": 250, "river_level_m": 6.5, "river_level_danger_threshold_m": 4.0}
NO_CONFLICT = {**FLOOD, "hydrology_status": "not_applicable", "hydrology_reason": "no river data"}


def wait_for(base, sid, statuses, timeout=40):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        r = get(base, f"/scenarios/{sid}")
        assert r.status_code == 200, r.text
        detail = r.json()
        if detail["scenario"]["status"] in statuses:
            return detail
        time.sleep(.1)
    raise AssertionError(f"scenario {sid} did not reach {statuses}: {detail['scenario']['status']}")


def start(base, raw):
    sid = unique_sid("approval")
    start_scenario(base, sid, raw)
    detail = wait_for(base, sid, {"awaiting_approval", "error"})
    assert detail["scenario"]["status"] == "awaiting_approval", detail["events"]
    return sid, detail


def decide(base, sid, action, **kwargs):
    return post(base, f"/scenarios/{sid}/decision", {"decision": action, **kwargs})


def test_no_conflict_requires_authorized_approval_and_resumes(server_stub, auth_accounts):
    base = server_stub.base_url
    sid, detail = start(base, NO_CONFLICT)
    assert detail["scenario"]["status"] == "awaiting_approval"
    assert not detail["conflicts"] and detail["scenario"]["briefing"] is None
    assert post(base, f"/scenarios/{sid}/resume", {}).status_code == 409
    assert post(base, f"/scenarios/{sid}/decision", {"decision": "approved"}, email="viewer@aegis.test").status_code == 403
    assert post(base, f"/scenarios/{sid}/decision", {"decision": "approved"}, email=None, headers={}).status_code == 401
    r = decide(base, sid, "approved", reason="Reviewed")
    assert r.status_code == 200, r.text
    assert r.json()["approver_id"] == auth_accounts["admin"]["id"]
    assert decide(base, sid, "approved").status_code == 409
    complete = wait_for(base, sid, {"complete", "error"})
    assert complete["scenario"]["status"] == "complete"
    assert complete["scenario"]["briefing"] is not None
    assert complete["approval_history"][0]["decision"] == "approved"


def test_rejection_is_terminal_and_audited(server_stub):
    base = server_stub.base_url
    sid, _ = start(base, NO_CONFLICT)
    assert decide(base, sid, "rejected", reason="  ").status_code == 409
    assert decide(base, sid, "rejected", reason="Unsafe plan").status_code == 200
    detail = wait_for(base, sid, {"rejected"})
    assert detail["scenario"]["briefing"] is None
    assert detail["approval_history"][0]["reason"] == "Unsafe plan"
    assert decide(base, sid, "approved").status_code == 409
    assert post(base, f"/scenarios/{sid}/resume", {}).status_code == 409


def test_conflicts_require_review_before_scenario_decision(server_stub):
    base = server_stub.base_url
    sid, detail = start(base, FLOOD)
    assert detail["scenario"]["status"] == "awaiting_approval"
    assert detail["conflicts"] and detail["scenario"]["briefing"] is None
    assert decide(base, sid, "approved").status_code == 409
    for conflict in detail["conflicts"]:
        # Explicit human override is allowed even if the LLM disagrees with policy.
        r = post(base, f"/scenarios/{sid}/conflicts/{conflict['key']}/override", {"override_reason": "Reviewed policy", "override_decision": "Escalate to coordinator"})
        assert r.status_code == 200, r.text
        assert post(base, f"/scenarios/{sid}/conflicts/{conflict['key']}/override", {"override_reason": "duplicate", "override_decision": "again"}).json()["already_reviewed"] is True
    detail = get(base, f"/scenarios/{sid}").json()
    assert detail["scenario"]["status"] == "awaiting_approval"
    assert detail["scenario"]["briefing"] is None
    assert decide(base, sid, "approved").status_code == 200
    assert wait_for(base, sid, {"complete", "error"})["scenario"]["status"] == "complete"


def test_override_allocation_persisted_and_bounded(server_stub):
    base = server_stub.base_url
    sid, detail = start(base, FLOOD)
    for c in detail["conflicts"]:
        r = post(base, f"/scenarios/{sid}/conflicts/{c['key']}/override", {"override_reason": "Reviewed", "override_decision": "Escalate"})
        assert r.status_code == 200, r.text
    alloc = detail["scenario"]["logistics_plan"]["allocations"]
    changes = [{"zone_id": a["zone_id"], "ambulances": 0, "water_tankers": 0} for a in alloc]
    invalid = [dict(changes[0], ambulances=999)]
    assert decide(base, sid, "overridden", reason="redistribute", allocations=invalid).status_code == 409
    assert decide(base, sid, "overridden", reason="redistribute", allocations=changes).status_code == 200
    result = wait_for(base, sid, {"complete", "error"})
    assert result["scenario"]["status"] == "complete"
    assert all(a["ambulances"] == 0 for a in result["scenario"]["logistics_plan"]["allocations"])
    assert result["approval_history"][0]["override_details"]["changes"] == changes


def test_override_validation_rejects_unknown_duplicate_and_negative():
    plan = {"allocations": [{"zone_id": "z", "ambulances": 1, "water_tankers": 1}]}
    inv = {"ambulances": {"total": 2}, "water_tankers": {"total": 2}}
    for changes in ([{"zone_id": "x", "ambulances": 0, "water_tankers": 0}], [{"zone_id": "z", "ambulances": -1, "water_tankers": 0}], [{"zone_id": "z", "ambulances": 1, "water_tankers": 1}] * 2):
        with pytest.raises(ValueError): validate_vehicle_override(plan, changes, inv)


def test_concurrent_final_decisions_are_single_and_audited(server_stub):
    from concurrent.futures import ThreadPoolExecutor
    base = server_stub.base_url
    sid, _ = start(base, NO_CONFLICT)
    with ThreadPoolExecutor(max_workers=2) as pool:
        responses = list(pool.map(lambda _: decide(base, sid, "approved"), range(2)))
    assert sorted(r.status_code for r in responses) == [200, 409]
    detail = wait_for(base, sid, {"complete", "error"})
    assert detail["scenario"]["status"] == "complete"
    assert len(detail["approval_history"]) == 1
    assert sum(e["type"] == "scenario_approved" for e in detail["events"]) == 1


def test_resume_committed_but_unclaimed_approval(server_stub, loop, auth_accounts):
    """Simulate a crash between committing the decision and scheduling its task."""
    import uuid
    from db.repo import decide_scenario, get_scenario, get_user_by_email
    base = server_stub.base_url
    sid, _ = start(base, NO_CONFLICT)
    async def commit_only():
        scenario = await get_scenario(sid)
        user = await get_user_by_email(auth_accounts["admin"]["email"])
        await decide_scenario(scenario.id, user, "approved", "reviewed", None)
    loop.run_until_complete(commit_only())
    assert get(base, f"/scenarios/{sid}").json()["scenario"]["status"] == "briefing_pending"
    r = post(base, f"/scenarios/{sid}/resume", {})
    assert r.status_code == 200, r.text
    assert wait_for(base, sid, {"complete", "error"})["scenario"]["status"] == "complete"


def test_policy_disagreement_cannot_be_silently_approved(server_stub, loop):
    from sqlalchemy import select
    from db.models import Conflict, Resolution
    from db.repo import get_scenario
    from db.session import async_session
    from agents.policy import evaluate_conflict
    base = server_stub.base_url
    sid, detail = start(base, FLOOD)
    async def make_disagreement():
        scenario = await get_scenario(sid)
        async with async_session() as session:
            conflicts = (await session.execute(select(Conflict).where(Conflict.scenario_id == scenario.id))).scalars().all()
            for c in conflicts:
                policy = evaluate_conflict({"resource": c.resource, "claim_a": c.claim_a, "claim_b": c.claim_b}, scenario.logistics_plan)
                if policy["winning_side"]:
                    resolution = (await session.execute(select(Resolution).where(Resolution.conflict_id == c.id))).scalar_one()
                    resolution.winning_side = "logistics" if policy["winning_side"] != "logistics" else "evacuation"
                    await session.commit()
                    return c.key
        raise AssertionError("expected a decisive policy recommendation")
    key = loop.run_until_complete(make_disagreement())
    r = post(base, f"/scenarios/{sid}/conflicts/{key}/approve", {})
    assert r.status_code == 409 and "policy" in r.json()["detail"]
    assert post(base, f"/scenarios/{sid}/conflicts/{key}/override", {"override_reason": "Human reviewed", "override_decision": "Escalate"}).status_code == 200
    assert get(base, f"/scenarios/{sid}").json()["scenario"]["briefing"] is None
