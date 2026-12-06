"""Deterministic validation for a human's vehicle-allocation override.

Only vehicle counts may change. This does not certify routes, shelter safety,
or the underlying forecast; existing conflict reviews remain mandatory.
"""
from copy import deepcopy
from agents.logistics import load_inventory


def validate_vehicle_override(plan: dict, changes: list[dict], inventory: dict | None = None) -> dict:
    inventory = inventory if inventory is not None else load_inventory()
    result = deepcopy(plan)
    allocations = result.get("allocations", [])
    by_zone = {a["zone_id"]: a for a in allocations}
    if len(by_zone) != len(allocations):
        raise ValueError("plan contains duplicate zones")
    seen = set()
    for change in changes:
        zone = change.get("zone_id")
        if zone not in by_zone or zone in seen:
            raise ValueError("override contains an unknown or duplicate zone")
        seen.add(zone)
        for resource in ("ambulances", "water_tankers"):
            value = change.get(resource)
            if type(value) is not int or value < 0:
                raise ValueError(f"{resource} must be a non-negative integer")
            by_zone[zone][resource] = value
    if not changes:
        raise ValueError("override must change at least one zone")
    for resource in ("ambulances", "water_tankers"):
        if sum(a[resource] for a in allocations) > inventory[resource]["total"]:
            raise ValueError(f"{resource} exceed available inventory")
    return result
