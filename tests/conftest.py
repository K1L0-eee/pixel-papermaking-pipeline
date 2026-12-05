"""Shared pytest fixtures and CSV mutation helpers."""

from __future__ import annotations

import csv
import shutil
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
REAL_CONFIG_DIR = REPO_ROOT / "configs"
REAL_GAME_DIR = REPO_ROOT / "game"
REAL_DATA_DIR = REAL_GAME_DIR / "data"
REAL_BASELINE = REPO_ROOT / "snapshots" / "base.json"


@pytest.fixture
def cfg_workspace(tmp_path: Path) -> Path:
    """Provide an isolated copy of configs/*.csv inside tmp_path."""
    cfg_dir = tmp_path / "configs"
    cfg_dir.mkdir(parents=True, exist_ok=True)
    for name in ("materials.csv", "processes.csv", "gatherables.csv"):
        shutil.copy2(REAL_CONFIG_DIR / name, cfg_dir / name)
    return cfg_dir


def mutate_csv(cfg_dir: Path, filename: str, row_id: str, updates: dict[str, str]) -> None:
    """Update fields on the row matching row_id inside a temp CSV file."""
    path = cfg_dir / filename
    lines = path.read_text(encoding="utf-8").splitlines()
    rows = list(csv.DictReader(lines))
    fieldnames = list(rows[0].keys())
    matched = False
    for row in rows:
        if row["id"] == row_id:
            row.update(updates)
            matched = True
    assert matched, f"Row {row_id} not found in {filename}"
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def append_csv_row(cfg_dir: Path, filename: str, row_dict: dict[str, str]) -> None:
    """Append a row dictionary to a temp CSV file."""
    path = cfg_dir / filename
    lines = path.read_text(encoding="utf-8").splitlines()
    rows = list(csv.DictReader(lines))
    fieldnames = list(rows[0].keys())
    rows.append(row_dict)
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
