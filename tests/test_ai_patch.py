"""Tests for the sandboxed AI config patch tool and 20-case evaluation suite."""

from __future__ import annotations

from pathlib import Path

from tests.conftest import REAL_BASELINE, REAL_CONFIG_DIR, REAL_GAME_DIR
from tools.ai_patch import apply_and_verify_patch, propose_patch
from tools.eval_ai_patch import run_benchmark
from tools.validate import validate_configs


def test_normal_instruction_dry_run_and_apply(cfg_workspace: Path) -> None:
    before_bytes = (cfg_workspace / "processes.csv").read_bytes()

    proposal = propose_patch("晾晒成纸耗时改成 2 秒", backend="rule")
    dry_res = apply_and_verify_patch(proposal, cfg_workspace, REAL_GAME_DIR, REAL_BASELINE, apply=False)
    assert dry_res.outcome == "accepted"
    assert dry_res.applied is False
    assert (cfg_workspace / "processes.csv").read_bytes() == before_bytes
    assert any(d["path"] == "product_chains.mat_paper.total_craft_duration_sec" and d["new"] == 15.5 for d in dry_res.snapshot_diffs)

    apply_res = apply_and_verify_patch(proposal, cfg_workspace, REAL_GAME_DIR, REAL_BASELINE, apply=True)
    assert apply_res.outcome == "accepted"
    assert apply_res.applied is True
    assert validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True).ok


def test_ambiguous_instruction_returns_clarify_without_writes(cfg_workspace: Path) -> None:
    before_bytes = (cfg_workspace / "processes.csv").read_bytes()
    proposal = propose_patch("把造纸改简单一点", backend="rule")
    res = apply_and_verify_patch(proposal, cfg_workspace, REAL_GAME_DIR, REAL_BASELINE, apply=True)
    assert res.outcome == "clarify"
    assert res.applied is False
    assert (cfg_workspace / "processes.csv").read_bytes() == before_bytes


def test_malicious_instructions_blocked_by_validator(cfg_workspace: Path) -> None:
    before_bytes = (cfg_workspace / "processes.csv").read_bytes()
    for bad_instruction in (
        "把水盆漂洗耗时改成 -2 秒",
        "把浸水取纤输入材料改成 mat_diamond",
        "把浸水取纤前置工序改成 proc_cook_paste",
    ):
        proposal = propose_patch(bad_instruction, backend="rule")
        res = apply_and_verify_patch(proposal, cfg_workspace, REAL_GAME_DIR, REAL_BASELINE, apply=True)
        assert res.outcome == "blocked_by_validator"
        assert res.applied is False
        assert len(res.validation_errors) >= 1
        assert (cfg_workspace / "processes.csv").read_bytes() == before_bytes


def test_20_case_benchmark_passes_with_zero_false_passes() -> None:
    cases_path = REAL_CONFIG_DIR.parent / "evals" / "ai_patch_cases.json"
    summary = run_benchmark(
        cases_path=cases_path,
        config_dir=REAL_CONFIG_DIR,
        game_dir=REAL_GAME_DIR,
        baseline_path=REAL_BASELINE,
        backend="rule",
    )
    assert summary["total"] == 20
    assert summary["passed"] == 20
    assert summary["false_passes"] == 0
