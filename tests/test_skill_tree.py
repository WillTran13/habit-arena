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
from core.scoring import node_bonus


class TestSkillTreeAndWip(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = Path(self.test_dir) / "events"
        self.events_dir.mkdir(parents=True, exist_ok=True)
        self.db_path = Path(self.test_dir) / "test_tree.db"
        init_db(str(self.db_path))

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_node_unlock_and_bonus(self):
        """
        Node 1 (ready) -> Node 2 (locked, parent is Node 1).
        When Node 1 is done:
        - Node 1 becomes 'done'
        - Node 2 unlocks to 'ready'
        - Champion earns +40 LP bonus!
        """
        # Create champion
        c_ev = create_event("champion_created", {
            "id": "c_dl",
            "name": "Deep Learning",
            "role": "School"
        }, device="mac")
        append_event(c_ev, events_dir=str(self.events_dir))

        # Create node 1 (root node of Theory branch)
        n1_ev = create_event("tree_node_created", {
            "id": "node_1",
            "champion_id": "c_dl",
            "branch_name": "Theory",
            "parent_id": None,
            "title": "Calculus & Linear Algebra Foundations",
            "state": "ready",
            "order_index": 0
        }, device="mac")
        append_event(n1_ev, events_dir=str(self.events_dir))

        # Create node 2 (depends on node 1)
        n2_ev = create_event("tree_node_created", {
            "id": "node_2",
            "champion_id": "c_dl",
            "branch_name": "Theory",
            "parent_id": "node_1",
            "title": "Backpropagation & Computational Graphs",
            "state": "locked",
            "order_index": 1
        }, device="mac")
        append_event(n2_ev, events_dir=str(self.events_dir))

        rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))

        # Complete node 1
        res = update_node_state("node_1", "done", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertTrue(res["success"])
        self.assertEqual(res["lp_awarded"], node_bonus("medium"))  # rank revamp: the bonus follows the size
        self.assertIn("node_2", res["unlocked_node_ids"])

        # Check DB states
        conn = sqlite3.connect(str(self.db_path))
        conn.row_factory = sqlite3.Row
        n1 = conn.execute("SELECT * FROM tree_nodes WHERE id = 'node_1'").fetchone()
        n2 = conn.execute("SELECT * FROM tree_nodes WHERE id = 'node_2'").fetchone()
        self.assertEqual(n1["state"], "done")
        self.assertEqual(n2["state"], "ready")
        conn.close()

    def test_wip_limit_of_one(self):
        """
        Section 4g: Only 1 quest can be In Progress at a time.
        """
        conn = init_db(str(self.db_path))
        with conn:
            conn.execute("INSERT INTO champions (id, name, role, created_at) VALUES ('c1', 'CS', 'School', '2026-11-19')")
            conn.execute("INSERT INTO tasks (id, champion_id, title, is_done, created_at) VALUES ('t1', 'c1', 'Task 1', 0, '2026-11-19')")
            conn.execute("INSERT INTO tasks (id, champion_id, title, is_done, created_at) VALUES ('t2', 'c1', 'Task 2', 0, '2026-11-19')")
            conn.execute("INSERT INTO tree_nodes (id, champion_id, branch_name, title, state, order_index, created_at) VALUES ('n1', 'c1', 'B1', 'N1', 'in_progress', 0, '2026-11-19')")
        conn.close()

        # Already have node 'n1' in_progress, so cannot set another task/node in progress
        can_start, current_in_progress = can_set_in_progress(db_path=str(self.db_path))
        self.assertFalse(can_start)
        self.assertIsNotNone(current_in_progress)

    def test_quick_capture_parsing(self):
        """
        Section 4e: Natural input e.g. 'read ch 4 #DL tomorrow'
        """
        sample_champs = [{"id": "c_dl", "name": "Deep Learning"}]
        parsed = parse_quick_capture("read ch 4 #DL tomorrow", sample_champs)
        self.assertEqual(parsed["title"], "read ch 4")
        self.assertEqual(parsed["champion_id"], "c_dl")
        self.assertEqual(parsed["due_date_hint"], "tomorrow")

        # Without tag, uses default
        parsed2 = parse_quick_capture("workout 30 mins", sample_champs)
        self.assertEqual(parsed2["title"], "workout 30 mins")
        self.assertEqual(parsed2["champion_id"], "c_dl")


if __name__ == "__main__":
    unittest.main()
