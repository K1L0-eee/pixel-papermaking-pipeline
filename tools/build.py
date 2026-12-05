"""Deterministic CSV-to-JSON exporter for the Pixel Papermaking Workshop pipeline."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any

from tools.validate import configure_stdio, validate_configs


def _write_json(path: Path, payload: dict[str, Any]) -> None:
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build_configs(
    config_dir: Path, game_dir: Path, out_dir: Path, check_assets: bool = True
) -> bool:
    """Validate CSV configs and export deterministic JSON files to out_dir."""
    result = validate_configs(config_dir=config_dir, game_dir=game_dir, check_assets=check_assets)
    if not result.ok or result.configs is None:
        for issue in result.issues:
            print(issue.format())
        print(f"[BUILD BLOCKED] Found {len(result.issues)} validation error(s); no JSON exported.")
        return False

    out_dir.mkdir(parents=True, exist_ok=True)
    cfg = result.configs

    materials_payload = {
        "schema_version": 1,
        "order": [row["id"] for row in cfg.materials],
        "items": {
            row["id"]: {**row, "legacy_key": row["id"].removeprefix("mat_")}
            for row in cfg.materials
        },
    }
    processes_payload = {
        "schema_version": 1,
        "order": [row["id"] for row in cfg.processes],
        "items": {row["id"]: row for row in cfg.processes},
    }
    gatherables_payload = {
        "schema_version": 1,
        "order": [row["id"] for row in cfg.gatherables],
        "items": {row["id"]: row for row in cfg.gatherables},
    }
    manifest_payload = {
        "schema_version": 1,
        "counts": {
            "materials": len(cfg.materials),
            "processes": len(cfg.processes),
            "gatherables": len(cfg.gatherables),
        },
        "source_sha256": {
            name: _sha256_file(config_dir / name)
            for name in ("materials.csv", "processes.csv", "gatherables.csv")
        },
    }

    _write_json(out_dir / "materials.json", materials_payload)
    _write_json(out_dir / "processes.json", processes_payload)
    _write_json(out_dir / "gatherables.json", gatherables_payload)
    _write_json(out_dir / "manifest.json", manifest_payload)

    print(
        f"[BUILD OK] Exported materials.json ({len(cfg.materials)}), "
        f"processes.json ({len(cfg.processes)}), "
        f"gatherables.json ({len(cfg.gatherables)}), manifest.json -> {out_dir}"
    )
    return True


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Validate and export CSV configs to JSON.")
    parser.add_argument("--config-dir", type=Path, default=Path("configs"), help="Path to CSV configs")
    parser.add_argument("--game-dir", type=Path, default=Path("game"), help="Path to Godot project")
    parser.add_argument("--out-dir", type=Path, default=Path("game/data"), help="Output directory for JSONs")
    parser.add_argument("--no-check-assets", action="store_true", help="Skip checking res:// paths on disk")
    args = parser.parse_args(argv)

    ok = build_configs(
        config_dir=args.config_dir,
        game_dir=args.game_dir,
        out_dir=args.out_dir,
        check_assets=not args.no_check_assets,
    )
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
