import json
import unittest
from pathlib import Path

from router import build_plan, load_registry


HERE = Path(__file__).resolve().parent


class RouterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.registry = load_registry(HERE / "registry.json")

    def test_team_collaboration_prefers_crewai(self):
        plan = build_plan(self.registry, "team_collaboration")
        self.assertEqual(plan.primary, "crewai")
        self.assertEqual(plan.collaborators, ("agency-agents",))
        self.assertFalse(plan.steps[0].requires_approval)

    def test_deep_research_combines_deerflow_and_crewai(self):
        plan = build_plan(self.registry, "deep_research")
        self.assertEqual(plan.primary, "deer-flow")
        self.assertIn("crewai", plan.collaborators)

    def test_privileged_action_requires_human_approval(self):
        plan = build_plan(self.registry, "deterministic_automation", privileged=True)
        self.assertTrue(all(step.requires_approval for step in plan.steps))

    def test_unknown_capability_uses_governed_fallback(self):
        plan = build_plan(self.registry, "future_capability")
        self.assertEqual(plan.primary, "crewai")
        self.assertEqual(plan.collaborators, ("deer-flow",))

    def test_registry_json_is_serializable(self):
        json.dumps(self.registry)


if __name__ == "__main__":
    unittest.main()
