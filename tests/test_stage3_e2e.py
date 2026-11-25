import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
import tempfile
import shutil
from pathlib import Path
import sqlite3
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.events import create_event, append_event, rebuild_database
from core.database import init_db
from core.tree import update_node_state, can_set_in_progress, parse_quick_capture
from core.queries import get_current_app_state


class TestStage3E2E(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = Path(self.test_dir) / "events"
        self.events_dir.mkdir(parents=True, exist_ok=True)
        self.db_path = Path(self.test_dir) / "test_stage3.db"

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_complete_stage3_flow(self):
        # 1. Create Champion
        c_ev = create_event("champion_created", {
            "id": "c_dl",
            "name": "Deep Learning",
            "role": "School",
            "weekly_goal": 4
        }, device="mac")
        append_event(c_ev, events_dir=str(self.events_dir))

        # 2. Add Skill Tree Nodes
        n1_ev = create_event("tree_node_created", {
            "id": "node_theory_1",
            "champion_id": "c_dl",
            "branch_name": "Theory",
            "parent_id": None,
            "title": "Optimization Foundations",
            "state": "ready"
        }, device="mac")
        append_event(n1_ev, events_dir=str(self.events_dir))

        n2_ev = create_event("tree_node_created", {
            "id": "node_theory_2",
            "champion_id": "c_dl",
            "branch_name": "Theory",
            "parent_id": "node_theory_1",
            "title": "Convolutional Architectures",
            "state": "locked"
        }, device="mac")
        append_event(n2_ev, events_dir=str(self.events_dir))

        # 3. Quick Capture
        sample_champs = [{"id": "c_dl", "name": "Deep Learning"}]
        parsed = parse_quick_capture("read ch 4 #DL tomorrow", sample_champs)
        t_ev = create_event("task_created", {
            "id": "task_1",
            "champion_id": parsed["champion_id"],
            "title": parsed["title"],
            "is_main_quest": True,
            "physical_action": "Open paper and read abstract"
        }, device="mac")
        append_event(t_ev, events_dir=str(self.events_dir))

        # 4. Daily Shutdown Note
        s_ev = create_event("shutdown_note_saved", {
            "note": "Open Jupyter and run notebook cell 1"
        }, device="mac")
        append_event(s_ev, events_dir=str(self.events_dir))

        rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))

        # 5. Check State
        state = get_current_app_state(db_path=str(self.db_path))
        self.assertEqual(state["last_shutdown_note"], "Open Jupyter and run notebook cell 1")
        self.assertEqual(len(state["today_quests"]), 1)
        self.assertEqual(state["today_quests"][0]["title"], "read ch 4")

        # 6. Complete node 1 -> +40 LP and unlocks node 2
        res = update_node_state("node_theory_1", "done", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertTrue(res["success"])
        self.assertEqual(res["lp_awarded"], 90)   # a Medium node (rank revamp)
        self.assertIn("node_theory_2", res["unlocked_node_ids"])

        # Re-check updated state
        updated_state = get_current_app_state(db_path=str(self.db_path))
        dl_champ = next(c for c in updated_state["champions"] if c["id"] == "c_dl")
        self.assertEqual(dl_champ["season_lp"], 90)
        self.assertEqual(dl_champ["branches"]["Theory"][0]["state"], "done")
        self.assertEqual(dl_champ["branches"]["Theory"][1]["state"], "ready")


if __name__ == "__main__":
    unittest.main()
