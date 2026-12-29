#!/usr/bin/env python3
"""Unit tests for scripts/prepare-photos.py using synthetic tar fixtures."""

from __future__ import annotations

import hashlib
import importlib.util
import io
import json
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path

from PIL import Image

SCRIPT_PATH = Path(__file__).with_name("prepare-photos.py")
SPEC = importlib.util.spec_from_file_location("prepare_photos", SCRIPT_PATH)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


def make_webp_bytes(size: tuple[int, int] = (1200, 900), color: tuple[int, int, int] = (110, 95, 80)) -> bytes:
    img = Image.new("RGB", size, color)
    buf = io.BytesIO()
    img.save(buf, format="WEBP", quality=80)
    return buf.getvalue()


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def build_fixture_tar(
    dest: Path,
    inscriptions: dict,
    files: dict[str, bytes],
    format_version: int = 1,
) -> tuple[int, str]:
    index = {
        "format_version": format_version,
        "version": "2026.12.25-test",
        "counts": {"photos": len(files)},
        "inscriptions": inscriptions,
    }
    index_bytes = json.dumps(index).encode("utf-8")
    with tarfile.open(dest, "w") as tar:
        info = tarfile.TarInfo("./photos.json")
        info.size = len(index_bytes)
        tar.addfile(info, io.BytesIO(index_bytes))
        for name, data in files.items():
            finfo = tarfile.TarInfo(f"./{name}")
            finfo.size = len(data)
            tar.addfile(finfo, io.BytesIO(data))
    raw = dest.read_bytes()
    return len(raw), sha256(raw)


def sample_photo(file_name: str | None, data: bytes | None, **overrides) -> dict:
    base = {
        "file": file_name,
        "remote_url": None if file_name else "https://upload.wikimedia.org/wikipedia/commons/1/13/U933.jpg",
        "width": 1200,
        "height": 900,
        "bytes": len(data) if data is not None else 0,
        "sha256": sha256(data) if data is not None else None,
        "kind": "photo",
        "caption": "Sample caption",
        "creator": "Test Photographer",
        "institution": "Test Museum",
        "licence": "CC BY-SA 4.0",
        "licence_url": "https://creativecommons.org/licenses/by-sa/4.0/",
        "source_name": "Wikimedia Commons",
        "source_url": "https://commons.wikimedia.org/wiki/File:Sample.jpg",
        "changes": "resized",
        "also_shows": ["U 2"],
    }
    base.update(overrides)
    return base


class PreparePhotosTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_copy_mode_filters_and_preserves_bytes(self) -> None:
        img1 = make_webp_bytes((1000, 750), (140, 120, 100))
        img_skip = make_webp_bytes((800, 600), (20, 20, 20))
        inscriptions = {
            "dr-12": {
                "signum": "DR 12",
                "photos": [sample_photo("dr-12-1.webp", img1, kind="copy", changes="resized")],
                "link": None,
            },
            "og-136": {
                "signum": "Ög 136",
                "photos": [],
                "link": {"label": "Test Heritage Board", "url": "https://example.org/og-136"},
            },
            "excluded-1": {
                "signum": "EX 1",
                "photos": [sample_photo("ex-1.webp", img_skip)],
                "link": None,
            },
        }
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(tar_path, inscriptions, {"dr-12-1.webp": img1, "ex-1.webp": img_skip})
        out_dir = self.root / "Photos"

        summary = MODULE.prepare_photos(
            archive_path=tar_path,
            inscription_ids={"dr-12", "og-136"},
            out_dir=out_dir,
            mode="copy",
            expected_photos=1,
            expected_inscriptions_with_photos=1,
            expected_links_only=1,
            max_bytes=500_000,
            max_dim=800,
            quality=50,
            workers=1,
            expected_archive_bytes=size,
            expected_archive_sha256=digest,
        )

        self.assertEqual(summary["photos"], 1)
        self.assertEqual(summary["thumbs"], 1)
        self.assertTrue((out_dir / "dr-12-1.webp").is_file())
        self.assertFalse((out_dir / "ex-1.webp").exists())
        self.assertEqual((out_dir / "dr-12-1.webp").read_bytes(), img1)

        thumb_path = out_dir / "thumbs" / "dr-12.webp"
        self.assertTrue(thumb_path.is_file())
        with Image.open(thumb_path) as decoded:
            decoded.load()
            self.assertEqual(decoded.size, (200, 200))
        self.assertFalse((out_dir / "thumbs" / "og-136.webp").exists())

        out_index = json.loads((out_dir / "photos.json").read_text(encoding="utf-8"))
        self.assertEqual(out_index["format_version"], 1)
        self.assertEqual(out_index["counts"]["thumbs"], 1)
        self.assertEqual(set(out_index["inscriptions"].keys()), {"dr-12", "og-136"})
        photo_meta = out_index["inscriptions"]["dr-12"]["photos"][0]
        self.assertEqual(photo_meta["kind"], "copy")
        self.assertEqual(photo_meta["also_shows"], ["U 2"])
        self.assertEqual(photo_meta["sha256"], sha256(img1))
        thumb_meta = out_index["inscriptions"]["dr-12"]["thumb"]
        self.assertEqual(thumb_meta["file"], "thumbs/dr-12.webp")
        self.assertEqual(thumb_meta["bytes"], thumb_path.stat().st_size)
        self.assertEqual(thumb_meta["sha256"], sha256(thumb_path.read_bytes()))
        self.assertIsNone(out_index["inscriptions"]["og-136"]["thumb"])

    def test_writes_default_thumbs_from_inscription_metadata(self) -> None:
        img1 = make_webp_bytes((400, 400))
        inscriptions = {
            "dr-42": {
                "signum": "DR 42",
                "photos": [sample_photo("dr-42-1.webp", img1)],
                "link": None,
            },
            "dr-1": {
                "signum": "DR 1",
                "photos": [],
                "link": {"label": "National Museum of Denmark", "url": "https://example.org/dr-1"},
            },
        }
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(tar_path, inscriptions, {"dr-42-1.webp": img1})
        out_dir = self.root / "Photos"
        metadata = {
            "dr-42": {"material_type_en": "stone", "object_type_en": "runestone"},
            "dr-1": {"material_type_en": "stone", "object_type_en": "runestone"},
            "n-611": {"material_type_en": "wood", "object_type_en": "stick"},
            "g-388": {"material_type_en": "metal", "object_type_en": "brooch"},
            "n-469": {"material_type_en": "plaster", "object_type_en": "wall inscription"},
            "missing-1": {},
        }

        summary = MODULE.prepare_photos(
            archive_path=tar_path,
            inscription_ids=set(metadata.keys()),
            out_dir=out_dir,
            mode="copy",
            expected_photos=1,
            expected_inscriptions_with_photos=1,
            expected_links_only=1,
            max_bytes=500_000,
            max_dim=800,
            quality=50,
            workers=1,
            inscription_metadata=metadata,
            expected_archive_bytes=size,
            expected_archive_sha256=digest,
        )

        self.assertEqual(
            summary["default_thumb_counts"],
            {"stone": 2, "wood": 1, "metal": 1, "other": 2},
        )
        self.assertEqual(
            summary["default_thumb_no_photo_counts"],
            {"stone": 1, "wood": 1, "metal": 1, "other": 2},
        )
        out_index = json.loads((out_dir / "photos.json").read_text(encoding="utf-8"))
        self.assertEqual(
            out_index["default_thumbs"],
            {
                "dr-1": "stone",
                "dr-42": "stone",
                "g-388": "metal",
                "missing-1": "other",
                "n-469": "other",
                "n-611": "wood",
            },
        )

    def test_avif_mode_resizes_reencodes_and_keeps_remote_only(self) -> None:
        img1 = make_webp_bytes((1200, 900), (180, 160, 140))
        inscriptions = {
            "dr-42": {
                "signum": "DR 42",
                "photos": [sample_photo("dr-42-1.webp", img1, changes="unchanged")],
                "link": None,
            },
            "u-933": {
                "signum": "U 933",
                "photos": [sample_photo(None, None, changes="unchanged")],
                "link": None,
            },
        }
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(tar_path, inscriptions, {"dr-42-1.webp": img1})
        out_dir = self.root / "Photos"

        summary = MODULE.prepare_photos(
            archive_path=tar_path,
            inscription_ids={"dr-42", "u-933"},
            out_dir=out_dir,
            mode="avif",
            expected_photos=1,
            expected_inscriptions_with_photos=1,
            expected_links_only=0,
            max_bytes=500_000,
            max_dim=800,
            quality=50,
            workers=1,
            expected_archive_bytes=size,
            expected_archive_sha256=digest,
        )

        self.assertEqual(summary["remote_only"], 1)
        self.assertEqual(summary["thumbs"], 1)
        avif_path = out_dir / "dr-42-1.avif"
        self.assertTrue(avif_path.is_file())
        with Image.open(avif_path) as decoded:
            decoded.load()
            self.assertEqual(decoded.size, (800, 600))

        thumb_path = out_dir / "thumbs" / "dr-42.avif"
        self.assertTrue(thumb_path.is_file())
        with Image.open(thumb_path) as decoded:
            decoded.load()
            self.assertEqual(decoded.size, (200, 200))
        self.assertFalse((out_dir / "thumbs" / "u-933.avif").exists())

        out_index = json.loads((out_dir / "photos.json").read_text(encoding="utf-8"))
        self.assertEqual(out_index["counts"]["thumbs"], 1)
        meta = out_index["inscriptions"]["dr-42"]["photos"][0]
        self.assertEqual(meta["file"], "dr-42-1.avif")
        self.assertEqual(meta["width"], 800)
        self.assertEqual(meta["height"], 600)
        self.assertEqual(meta["bytes"], avif_path.stat().st_size)
        self.assertEqual(meta["sha256"], sha256(avif_path.read_bytes()))
        self.assertEqual(meta["changes"], "resized")
        self.assertEqual(meta["also_shows"], ["U 2"])

        thumb_meta = out_index["inscriptions"]["dr-42"]["thumb"]
        self.assertEqual(thumb_meta["file"], "thumbs/dr-42.avif")
        self.assertEqual(thumb_meta["bytes"], thumb_path.stat().st_size)
        self.assertEqual(thumb_meta["sha256"], sha256(thumb_path.read_bytes()))

        remote = out_index["inscriptions"]["u-933"]["photos"][0]
        self.assertIsNone(remote["file"])
        self.assertEqual(remote["source_name"], "Wikimedia Commons")
        self.assertIsNone(out_index["inscriptions"]["u-933"]["thumb"])

    def test_rejects_bad_archive_checksum(self) -> None:
        img1 = make_webp_bytes((100, 100))
        tar_path = self.root / "fixture.tar"
        size, _digest = build_fixture_tar(
            tar_path,
            {"dr-42": {"signum": "DR 42", "photos": [sample_photo("dr-42-1.webp", img1)], "link": None}},
            {"dr-42-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "SHA-256 mismatch"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=None,
                expected_inscriptions_with_photos=None,
                expected_links_only=None,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256="0" * 64,
            )

    def test_rejects_disallowed_licence(self) -> None:
        img1 = make_webp_bytes((100, 100))
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {
                "dr-42": {
                    "signum": "DR 42",
                    "photos": [sample_photo("dr-42-1.webp", img1, licence="CC BY-NC 4.0")],
                    "link": None,
                }
            },
            {"dr-42-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "disallowed licence"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=None,
                expected_inscriptions_with_photos=None,
                expected_links_only=None,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )

    def test_rejects_corrupt_image(self) -> None:
        bad = b"not-an-image"
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {"dr-42": {"signum": "DR 42", "photos": [sample_photo("dr-42-1.webp", bad)], "link": None}},
            {"dr-42-1.webp": bad},
        )
        with self.assertRaises(Exception):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=None,
                expected_inscriptions_with_photos=None,
                expected_links_only=None,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )

    def test_rejects_count_mismatch(self) -> None:
        img1 = make_webp_bytes((100, 100))
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {"dr-42": {"signum": "DR 42", "photos": [sample_photo("dr-42-1.webp", img1)], "link": None}},
            {"dr-42-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "Photo count mismatch"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=2,
                expected_inscriptions_with_photos=1,
                expected_links_only=0,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )

    def test_rejects_size_limit(self) -> None:
        img1 = make_webp_bytes((100, 100))
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {"dr-42": {"signum": "DR 42", "photos": [sample_photo("dr-42-1.webp", img1)], "link": None}},
            {"dr-42-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "exceeding limit"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=1,
                expected_inscriptions_with_photos=1,
                expected_links_only=0,
                max_bytes=10,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )

    def test_rejects_thumb_size_limit(self) -> None:
        img1 = make_webp_bytes((400, 300))
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {"dr-42": {"signum": "DR 42", "photos": [sample_photo("dr-42-1.webp", img1)], "link": None}},
            {"dr-42-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "Prepared thumbnails are"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"dr-42"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=1,
                expected_inscriptions_with_photos=1,
                expected_links_only=0,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                max_thumb_bytes=10,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )

    def test_rejects_unsafe_inscription_id_for_thumb(self) -> None:
        img1 = make_webp_bytes((200, 200))
        tar_path = self.root / "fixture.tar"
        size, digest = build_fixture_tar(
            tar_path,
            {"../escape": {"signum": "BAD 1", "photos": [sample_photo("bad-1.webp", img1)], "link": None}},
            {"bad-1.webp": img1},
        )
        with self.assertRaisesRegex(MODULE.PrepareError, "Unsafe inscription id"):
            MODULE.prepare_photos(
                archive_path=tar_path,
                inscription_ids={"../escape"},
                out_dir=self.root / "Photos",
                mode="copy",
                expected_photos=1,
                expected_inscriptions_with_photos=1,
                expected_links_only=0,
                max_bytes=None,
                max_dim=800,
                quality=50,
                workers=1,
                expected_archive_bytes=size,
                expected_archive_sha256=digest,
            )


if __name__ == "__main__":
    unittest.main()
