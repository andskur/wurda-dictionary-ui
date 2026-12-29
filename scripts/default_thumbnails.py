#!/usr/bin/env python3
"""Rule table loader for default inscription thumbnail drawings.

Maps an inscription's `material_type_en` and `object_type_en` to one of:
"stone", "wood", "metal", or "other". Missing or unclear values use "other".
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

RULES_PATH = Path(__file__).with_name("default-thumbnail-rules.json")
VALID_KINDS = ("stone", "wood", "metal", "other")


def load_rules(path: Path = RULES_PATH) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


DEFAULT_RULES = load_rules()


def _clean(value: str | None) -> str:
    if not isinstance(value, str):
        return ""
    return value.strip().lower()


def audit_default_thumbnail(
    material_type_en: str | None,
    object_type_en: str | None,
    rules: dict[str, Any] = DEFAULT_RULES,
) -> tuple[str, str | None, str | None]:
    """Return `(kind, unknown_material, unknown_stone_object)`."""
    mat = _clean(material_type_en)
    obj = _clean(object_type_en)

    if not mat:
        return "other", None, None

    materials: dict[str, str] = rules["materials"]
    if mat in materials:
        return materials[mat], None, None

    if mat != "stone":
        return "other", mat, None

    if not obj:
        return "other", None, None

    stone_rules: dict[str, list[str]] = rules["stone_objects"]
    if any(token in obj for token in stone_rules["other_overrides"]):
        return "other", None, None
    if obj in stone_rules["stone_exact"]:
        return "stone", None, None
    if any(token in obj for token in stone_rules["stone_substrings"]):
        return "stone", None, None
    if any(token in obj for token in stone_rules["other_substrings"]):
        return "other", None, None

    return "other", None, obj


def classify_default_thumbnail(
    material_type_en: str | None,
    object_type_en: str | None,
    rules: dict[str, Any] = DEFAULT_RULES,
) -> str:
    """Return the default drawing kind: stone, wood, metal, or other."""
    kind, _, _ = audit_default_thumbnail(material_type_en, object_type_en, rules)
    return kind
