import importlib.util
import contextlib
import io
import random
import tempfile
import unittest
from pathlib import Path

R = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("catalog", R / "tools/validator/catalog.py")
C = importlib.util.module_from_spec(spec)
spec.loader.exec_module(C)


class CatalogTest(unittest.TestCase):
    def setUp(self):
        self.data = C.from_disk(R / "data")
        self.r = {r["id"]: r for g in C.GROUPS for r in self.data[g]}

    def reject(self, pattern):
        with self.assertRaisesRegex(C.Invalid, pattern):
            C.validate(self.data)

    def test_published_resource(self):
        self.assertEqual(C.canonical(self.data), C.BUNDLE.read_bytes())

    def test_normalization(self):
        expected = C.canonical(self.data)
        for group in C.GROUPS:
            random.Random(30).shuffle(self.data[group])
            for row in self.data[group]:
                row["tags"].reverse()
        self.assertEqual(C.canonical(self.data), expected)

    def test_effect_order_is_gameplay(self):
        self.r["shove"]["effect_ids"] = ["force_back", "blade_contact"]
        before = C.canonical(self.data)
        self.r["shove"]["effect_ids"].reverse()
        self.assertNotEqual(before, C.canonical(self.data))

    def test_reject_duplicate_across_types(self):
        self.r["sentinel"]["id"] = "light"
        self.reject("duplicate ID")

    def test_unknown_reference(self):
        self.r["laid_mine"]["effect_ids"] = ["missing"]
        self.reject("unknown reference")

    def test_cross_type_reference(self):
        self.r["shove"]["effect_ids"] = ["sentinel"]
        self.reject("unknown reference")

    def test_gate_requires_window(self):
        self.r["riposte"]["consume_status_ids"] = ["blade_contact"]
        self.reject("follow-up gate")

    def test_wrong_enemy_shape(self):
        self.r["sentinel"]["shape"] = "strip"
        self.reject("telegraph skill")

    def test_tags(self):
        for tags in ([], ["invisibility"], ["trap","trap"]):
            with self.subTest(tags=tags):
                self.r["mine"]["tags"] = tags
                self.reject("tags")

    def test_absent_required_tag(self):
        self.r["guard"]["tags"] = ["kinetic"]
        self.reject("missing activation tag")

    def test_source_limits(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)/"effects"
            path.mkdir()
            (path/"big.json").write_bytes(b" " * (C.MAX_BYTES + 1))
            with self.assertRaisesRegex(C.Invalid, "byte budget"):
                C.from_disk(Path(temp))

    def test_invalid_integer(self):
        for n in (False, 1.0, -1, 0, 3601):
            with self.subTest(n=n):
                self.r["guard"]["cooldown_ticks"] = n
                self.reject("integer")

    def test_versions_missing_and_extra(self):
        for key in ("tags", "schema"):
            with self.subTest(key=key):
                row = self.r["mine"]
                original = row.pop(key)
                self.reject("missing fields")
                row[key] = original
        self.r["guard"]["schema"] = 2
        self.reject("unsupported schema version")
        self.r["guard"]["schema"] = 1
        self.r["guard"]["code"] = "unused"
        self.reject("unexpected/missing")

    def test_lifetimes(self):
        self.r["laid_mine"]["arm_ticks"] = self.r["laid_mine"]["duration_ticks"]
        self.reject("inconsistent operation")

    def test_cycle(self):
        self.r["parry_stance"]["effect_ids"] = ["laid_mine"]
        self.r["laid_mine"]["effect_ids"] = ["parry_stance"]
        self.reject("cycle")

    def branch(self, ident, children):
        row = dict(self.r["laid_mine"], id=ident, effect_ids=children)
        self.data["effects"].append(row)
        return ident

    def test_depth_even_with_cached_descendants(self):
        name = "blade_contact"
        for i in range(C.MAX_DEPTH):
            name = self.branch(f"layer_{i}", [name])
        self.reject("depth")

    def test_shared_dag_budget_not_vertex_count(self):
        pair = ["blade_contact", "counter_cut"]
        for i in range(5):
            pair = [self.branch(f"side_{side}_{i}", pair) for side in "ab"]
        self.reject("work")

    def test_budget_across_root_effects(self):
        pair = ["blade_contact", "counter_cut"]
        for i in range(3):
            pair = [self.branch(f"leaf_{side}_{i}", pair) for side in "ab"]
        self.r["mine"]["effect_ids"] = [*pair, "parry_stance", "mine_burst"]
        self.reject("skill work")

    def test_strict_source_tokens(self):
        for raw in (b'{"id":1,"id":2}', b'1.0', b'NaN', b'Infinity', b'1e3', b'\xff'):
            with self.subTest(raw=raw):
                with self.assertRaises(C.Invalid):
                    C.parse_bytes(raw, "fixture")

    def test_checked_mode_never_overwrites_stale(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)/"old.json"
            path.write_bytes(b"old")
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertNotEqual(C.main(["--output", str(path)]), 0)
            self.assertEqual(path.read_bytes(), b"old")
            self.assertEqual(C.main(["--output", str(path), "--write"]), 0)
            self.assertEqual(C.main(["--output", str(path)]), 0)


if __name__ == "__main__":
    unittest.main()
