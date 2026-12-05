"""Tests for deterministic JSON export (tools.build) and numerical simulation (tools.simulate_snapshot)."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

from tests.conftest import REAL_BASELINE, REAL_CONFIG_DIR, REAL_DATA_DIR, REAL_GAME_DIR, mutate_csv
from tools.build import build_configs
from tools.simulate_snapshot import compute_snapshot, diff_snapshots, format_diff


def test_build_blocks_invalid_configs_without_writing(cfg_workspace: Path, tmp_path: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_cook_paste", {"duration_sec": "-5"})
    out_dir = tmp_path / "out_data"
    ok = build_configs(cfg_workspace, REAL_GAME_DIR, out_dir, check_assets=True)
    assert ok is False
    assert not out_dir.exists()


def test_build_is_deterministic_and_manifest_matches_csv_hashes(tmp_path: Path) -> None:
    out1 = tmp_path / "out1"
    out2 = tmp_path / "out2"
    assert build_configs(REAL_CONFIG_DIR, REAL_GAME_DIR, out1, check_assets=True) is True
    assert build_configs(REAL_CONFIG_DIR, REAL_GAME_DIR, out2, check_assets=True) is True

    for name in ("materials.json", "processes.json", "gatherables.json", "manifest.json"):
        assert (out1 / name).read_bytes() == (out2 / name).read_bytes()

    manifest = json.loads((out1 / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["counts"] == {"materials": 8, "processes": 5, "gatherables": 2}
    for csv_name, recorded_hash in manifest["source_sha256"].items():
        actual_hash = hashlib.sha256((REAL_CONFIG_DIR / csv_name).read_bytes()).hexdigest()
        assert recorded_hash == actual_hash


def test_baseline_snapshot_matches_current_data_with_zero_diff() -> None:
    base = json.loads(REAL_BASELINE.read_text(encoding="utf-8"))
    current = compute_snapshot(REAL_DATA_DIR)
    diffs = diff_snapshots(base, current)
    assert diffs == [], format_diff(diffs)

    paper = current["product_chains"]["mat_paper"]
    assert paper["total_process_steps"] == 5
    assert paper["total_craft_duration_sec"] == 18.5
    assert paper["raw_materials"] == {"mat_bamboo": 5}
    assert paper["total_gather_actions"] == 5
    assert paper["total_gather_hits"] == 15
    assert paper["bottleneck_processes"] == ["proc_cook_paste", "proc_wash_pulp", "proc_dry_paper"]
    assert paper["bottleneck_share_pct"] == 27.03


def test_snapshot_diff_detects_upstream_cost_reduction(cfg_workspace: Path, tmp_path: Path) -> None:
    base = json.loads(REAL_BASELINE.read_text(encoding="utf-8"))
    mutate_csv(cfg_workspace, "processes.csv", "proc_extract_fiber", {"input_count": "3"})
    out_dir = tmp_path / "data"
    assert build_configs(cfg_workspace, REAL_GAME_DIR, out_dir, check_assets=True) is True

    current = compute_snapshot(out_dir)
    diffs = {d["path"]: d for d in diff_snapshots(base, current)}

    assert diffs["product_chains.mat_paper.raw_materials.mat_bamboo"]["pct_change"] == -40.0
    assert diffs["product_chains.mat_paper.total_gather_actions"]["pct_change"] == -40.0
    assert diffs["product_chains.mat_paper.total_gather_hits"]["new"] == 9
    assert diffs["product_chains.mat_paper.total_gather_hits"]["pct_change"] == -40.0


def test_snapshot_diff_detects_bottleneck_shift(cfg_workspace: Path, tmp_path: Path) -> None:
    base = json.loads(REAL_BASELINE.read_text(encoding="utf-8"))
    mutate_csv(cfg_workspace, "processes.csv", "proc_cook_paste", {"duration_sec": "10.0"})
    out_dir = tmp_path / "data"
    assert build_configs(cfg_workspace, REAL_GAME_DIR, out_dir, check_assets=True) is True

    current = compute_snapshot(out_dir)
    paper = current["product_chains"]["mat_paper"]
    assert paper["total_craft_duration_sec"] == 23.5
    assert paper["bottleneck_processes"] == ["proc_cook_paste"]

    diffs = {d["path"]: d for d in diff_snapshots(base, current)}
    assert diffs["product_chains.mat_paper.total_craft_duration_sec"]["delta"] == 5.0
    assert diffs["product_chains.mat_paper.bottleneck_processes"]["new"] == ["proc_cook_paste"]
