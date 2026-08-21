#!/usr/bin/env python3
"""Deterministic capability router for the PEFY Agent Collaboration Fabric.

The router deliberately does not execute LLMs. It selects the smallest governed
runtime set for a capability and produces a dispatch plan that downstream
adapters can execute via MCP, HTTP or the event bus.
"""

from __future__ import annotations

import argparse
import json
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class DispatchStep:
    order: int
    runtime: str
    capability: str
    execution_mode: str
    requires_approval: bool


@dataclass(frozen=True)
class DispatchPlan:
    capability: str
    primary: str
    collaborators: tuple[str, ...]
    steps: tuple[DispatchStep, ...]
    policy: str


def load_registry(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        registry = json.load(handle)
    component_ids = {component["id"] for component in registry["components"]}
    if len(component_ids) != len(registry["components"]):
        raise ValueError("registry contains duplicate component ids")
    return registry


def build_plan(registry: dict[str, Any], capability: str, privileged: bool = False) -> DispatchPlan:
    routes = registry.get("routing", {})
    runtimes = routes.get(capability)
    if not runtimes:
        runtimes = routes.get("default_fallback", [])
    if not runtimes:
        raise ValueError(f"no route for capability: {capability}")

    components = {component["id"]: component for component in registry["components"]}
    missing = [runtime for runtime in runtimes if runtime not in components]
    if missing:
        raise ValueError(f"route references unknown runtimes: {', '.join(missing)}")

    approval_required = bool(privileged and registry["governance"].get("human_approval_for_privileged_actions", True))
    steps: list[DispatchStep] = []
    for index, runtime in enumerate(runtimes, start=1):
        component = components[runtime]
        steps.append(
            DispatchStep(
                order=index,
                runtime=runtime,
                capability=capability,
                execution_mode=component["mode"],
                requires_approval=approval_required,
            )
        )

    return DispatchPlan(
        capability=capability,
        primary=runtimes[0],
        collaborators=tuple(runtimes[1:]),
        steps=tuple(steps),
        policy=registry["fabric"]["execution_rule"],
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a governed PEFY agent dispatch plan")
    parser.add_argument("capability")
    parser.add_argument("--registry", default=str(Path(__file__).with_name("registry.json")))
    parser.add_argument("--privileged", action="store_true")
    args = parser.parse_args()

    registry = load_registry(Path(args.registry))
    plan = build_plan(registry, args.capability, privileged=args.privileged)
    print(json.dumps(asdict(plan), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
