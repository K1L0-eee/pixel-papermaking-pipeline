"""Unit tests for the 6-rule CSV config validator (tools.validate)."""

from __future__ import annotations

from pathlib import Path

import pytest

from tests.conftest import REAL_CONFIG_DIR, REAL_GAME_DIR, append_csv_row, mutate_csv
from tools.validate import validate_configs


def test_real_configs_pass_all_rules() -> None:
    result = validate_configs(REAL_CONFIG_DIR, REAL_GAME_DIR, check_assets=True)
    assert result.ok is True, [i.format() for i in result.issues]
    assert result.configs is not None
    assert len(result.configs.materials) == 8
    assert len(result.configs.processes) == 5
    assert len(result.configs.gatherables) == 2


# --- Rule 1: Format & Required ---


def test_rule1_rejects_utf8_bom(cfg_workspace: Path) -> None:
    p = cfg_workspace / "materials.csv"
    p.write_bytes(b"\xef\xbb\xbf" + p.read_bytes())
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "materials.csv" and i.line == 1 and i.field == "<encoding>" for i in res.issues)


def test_rule1_rejects_missing_header_column(cfg_workspace: Path) -> None:
    p = cfg_workspace / "gatherables.csv"
    lines = p.read_text(encoding="utf-8").splitlines()
    lines[0] = "id,display_name,trigger_mode"
    p.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "gatherables.csv" and i.line == 1 and i.field == "<header>" for i in res.issues)


def test_rule1_rejects_malformed_column_count(cfg_workspace: Path) -> None:
    p = cfg_workspace / "gatherables.csv"
    text = p.read_text(encoding="utf-8") + "gath_bad,坏行,attack\n"
    p.write_text(text, encoding="utf-8", newline="\n")
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "gatherables.csv" and i.line == 4 and i.field == "<row>" for i in res.issues)


@pytest.mark.parametrize(
    ("filename", "row_id", "field", "expected_line"),
    [
        ("materials.csv", "mat_bamboo", "display_name", 2),
        ("processes.csv", "proc_wash_pulp", "display_name", 4),
        ("processes.csv", "proc_cook_paste", "duration_sec", 3),
        ("gatherables.csv", "gath_bamboo", "drop_material_id", 2),
    ],
)
def test_rule1_rejects_empty_required_fields(
    cfg_workspace: Path, filename: str, row_id: str, field: str, expected_line: int
) -> None:
    mutate_csv(cfg_workspace, filename, row_id, {field: ""})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == filename and i.line == expected_line and i.field == field for i in res.issues)


# --- Rule 2: Type & Enum ---


@pytest.mark.parametrize(
    ("filename", "row_id", "field", "bad_val"),
    [
        ("materials.csv", "mat_bamboo", "stackable", "yes"),
        ("materials.csv", "mat_bamboo", "max_stack", "abc"),
        ("materials.csv", "mat_bamboo", "id", "bamboo_no_prefix"),
        ("materials.csv", "mat_bamboo", "category", "magic_orb"),
        ("materials.csv", "mat_bamboo", "display_name", "名称超过二十个字符的测试用超长物品名称一二三"),
        ("processes.csv", "proc_cook_paste", "duration_sec", "nan"),
        ("processes.csv", "proc_cook_paste", "duration_sec", "fast"),
        ("processes.csv", "proc_cook_paste", "station_type", "laser_cutter"),
        ("processes.csv", "proc_cook_paste", "consume_station", "1"),
        ("gatherables.csv", "gath_bamboo", "trigger_mode", "teleport"),
    ],
)
def test_rule2_rejects_invalid_types_and_enums(
    cfg_workspace: Path, filename: str, row_id: str, field: str, bad_val: str
) -> None:
    mutate_csv(cfg_workspace, filename, row_id, {field: bad_val})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == filename and i.field == field for i in res.issues)


# --- Rule 3: Range & Cross-field ---


@pytest.mark.parametrize("bad_dur", ["-3", "0.0", "0.09", "60.1"])
def test_rule3_rejects_out_of_range_duration(cfg_workspace: Path, bad_dur: str) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_wash_pulp", {"duration_sec": bad_dur})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "processes.csv" and i.line == 4 and i.field == "duration_sec" for i in res.issues)


@pytest.mark.parametrize("ok_dur", ["0.1", "60.0"])
def test_rule3_accepts_duration_boundaries(cfg_workspace: Path, ok_dur: str) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_wash_pulp", {"duration_sec": ok_dur})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert res.ok, [i.format() for i in res.issues]


@pytest.mark.parametrize(
    ("filename", "row_id", "field", "bad_val"),
    [
        ("processes.csv", "proc_cook_paste", "interact_radius", "7.9"),
        ("processes.csv", "proc_cook_paste", "interact_radius", "120.1"),
        ("processes.csv", "proc_cook_paste", "input_count", "0"),
        ("processes.csv", "proc_cook_paste", "output_count", "100"),
        ("gatherables.csv", "gath_bamboo", "hits_required", "0"),
        ("gatherables.csv", "gath_bamboo", "hits_required", "21"),
    ],
)
def test_rule3_rejects_range_violations(
    cfg_workspace: Path, filename: str, row_id: str, field: str, bad_val: str
) -> None:
    mutate_csv(cfg_workspace, filename, row_id, {field: bad_val})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == filename and i.field == field for i in res.issues)


def test_rule3_rejects_non_stackable_with_max_stack_gt_1(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "materials.csv", "mat_bamboo", {"stackable": "false", "max_stack": "5"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "materials.csv" and i.field == "max_stack" for i in res.issues)


# --- Rule 4: Foreign Keys & Asset Paths ---


@pytest.mark.parametrize(
    ("filename", "row_id", "field", "bad_ref"),
    [
        ("processes.csv", "proc_wash_pulp", "input_material_id", "mat_unknown"),
        ("processes.csv", "proc_wash_pulp", "output_material_id", "mat_missing"),
        ("processes.csv", "proc_wash_pulp", "prev_process_id", "proc_ghost"),
        ("gatherables.csv", "gath_bamboo", "drop_material_id", "mat_nope"),
    ],
)
def test_rule4_rejects_broken_foreign_keys(
    cfg_workspace: Path, filename: str, row_id: str, field: str, bad_ref: str
) -> None:
    mutate_csv(cfg_workspace, filename, row_id, {field: bad_ref})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == filename and i.field == field for i in res.issues)


def test_rule4_rejects_bad_asset_paths(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "materials.csv", "mat_bamboo", {"icon_path": "art/no_res_prefix.png"})
    mutate_csv(cfg_workspace, "materials.csv", "mat_fiber", {"tres_path": "res://inventory/items/missing.tres"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.field == "icon_path" and i.line == 2 for i in res.issues)
    assert any(i.field == "tres_path" and i.line == 3 for i in res.issues)


# --- Rule 5: Uniqueness & Self-Reference ---


def test_rule5_rejects_duplicate_ids(cfg_workspace: Path) -> None:
    append_csv_row(
        cfg_workspace,
        "materials.csv",
        {
            "id": "mat_bamboo",
            "display_name": "重复竹子",
            "category": "raw",
            "icon_path": "res://art/environment/bamboo_pick.png",
            "tres_path": "res://inventory/items/bamboo.tres",
            "stackable": "true",
            "max_stack": "99",
            "initial_count": "0",
        },
    )
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "materials.csv" and i.line == 10 and i.field == "id" for i in res.issues)


def test_rule5_rejects_same_input_and_output(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_cook_paste", {"output_material_id": "mat_fiber"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "processes.csv" and i.field == "output_material_id" for i in res.issues)


def test_rule5_rejects_self_prev_process(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_wash_pulp", {"prev_process_id": "proc_wash_pulp"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "processes.csv" and i.line == 4 and i.field == "prev_process_id" for i in res.issues)


# --- Rule 6: DAG Cycles & Unreachable Input ---


def test_rule6_rejects_two_node_prev_process_cycle(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_extract_fiber", {"prev_process_id": "proc_cook_paste"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any("循环依赖" in i.message and i.field == "prev_process_id" for i in res.issues)


def test_rule6_rejects_three_node_prev_process_cycle(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_extract_fiber", {"prev_process_id": "proc_wash_pulp"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any("循环依赖" in i.message and i.field == "prev_process_id" for i in res.issues)


def test_rule6_rejects_material_conversion_cycle(cfg_workspace: Path) -> None:
    # Make proc_dry_paper output mat_bamboo while consuming mat_stirable -> cycle through bamboo->fiber->paste->white->stirable->bamboo
    mutate_csv(cfg_workspace, "processes.csv", "proc_dry_paper", {"output_material_id": "mat_bamboo"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any("材料配方转化环路" in i.message and i.field == "input_material_id" for i in res.issues)


def test_rule6_rejects_unreachable_input_material(cfg_workspace: Path) -> None:
    mutate_csv(cfg_workspace, "processes.csv", "proc_extract_fiber", {"input_material_id": "mat_stick"})
    res = validate_configs(cfg_workspace, REAL_GAME_DIR, check_assets=True)
    assert not res.ok
    assert any(i.file == "processes.csv" and i.line == 2 and "不可达" in i.message for i in res.issues)
