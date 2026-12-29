#!/usr/bin/env python3
"""Unit tests for scripts/default_thumbnails.py and its committed rule table."""

from __future__ import annotations

import unittest

from default_thumbnails import (
    DEFAULT_RULES,
    VALID_KINDS,
    audit_default_thumbnail,
    classify_default_thumbnail,
)


class DefaultThumbnailRuleTests(unittest.TestCase):
    def test_valid_material_mappings(self) -> None:
        self.assertEqual(classify_default_thumbnail("wood", "stick"), "wood")
        self.assertEqual(classify_default_thumbnail("bone/horn", "comb"), "wood")
        self.assertEqual(classify_default_thumbnail("metal", "brooch"), "metal")
        self.assertEqual(classify_default_thumbnail("plaster", "wall inscription"), "other")
        self.assertEqual(classify_default_thumbnail("other", "brick"), "other")
        self.assertEqual(classify_default_thumbnail("unknown", "unknown"), "other")

    def test_stone_upright_monuments_and_crosses(self) -> None:
        for obj in (
            "runestone",
            "fragment of runestone",
            "2 fragments of runestone",
            "picture stone with runes",
            "runestone in picture-stone form",
            "bedrock",
            "rock face",
            "vertical rock face",
            "runic rock surface",
            "grounded boulder",
            "earth-fast boulder",
            "erratic boulder",
            "stone cross",
            "fragment of stone cross",
            "memorial cross",
            "ring cross",
            "broken cross",
            "cross",
            "memorial stone",
            "monolith",
        ):
            kind, unk_mat, unk_obj = audit_default_thumbnail("stone", obj)
            self.assertEqual((kind, unk_mat, unk_obj), ("stone", None, None), msg=obj)

    def test_stone_other_objects_and_ambiguous_overrides(self) -> None:
        for obj in (
            "grave slab",
            "fragment of grave slab",
            "wall stone",
            "ashlar",
            "baptismal font",
            "spindle whorl",
            "whetstone",
            "loom weight",
            "stone axe",
            "runestone, possibly a grave slab",
            "fragment of runestone or grave slab",
            "fragment of runestone, net sinker?",
            "cross meant to lie flat",
            "five-sided prism",
            "burial mound",
            "piece of slate",
        ):
            kind, unk_mat, unk_obj = audit_default_thumbnail("stone", obj)
            self.assertEqual((kind, unk_mat, unk_obj), ("other", None, None), msg=obj)

    def test_missing_or_unknown_values_fallback_to_other_and_report_unknowns(self) -> None:
        self.assertEqual(audit_default_thumbnail(None, None), ("other", None, None))
        self.assertEqual(audit_default_thumbnail("", "runestone"), ("other", None, None))
        self.assertEqual(audit_default_thumbnail("stone", None), ("other", None, None))
        self.assertEqual(audit_default_thumbnail("glass", "bottle"), ("other", "glass", None))
        self.assertEqual(audit_default_thumbnail("stone", "mystery relic"), ("other", None, "mystery relic"))

    def test_rule_table_values_are_valid(self) -> None:
        for mat, kind in DEFAULT_RULES["materials"].items():
            self.assertIn(kind, VALID_KINDS, msg=f"Invalid kind for material {mat!r}")
        for key in ("other_overrides", "stone_exact", "stone_substrings", "other_substrings"):
            items = DEFAULT_RULES["stone_objects"][key]
            self.assertIsInstance(items, list)
            self.assertGreater(len(items), 0)
            for item in items:
                self.assertEqual(item, item.strip().lower(), msg=f"Non-normalized entry {item!r}")


if __name__ == "__main__":
    unittest.main()
