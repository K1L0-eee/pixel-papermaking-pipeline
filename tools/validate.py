"""Six-rule CSV configuration validator for the Pixel Papermaking Workshop pipeline."""

from __future__ import annotations

import argparse
import csv
import math
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any


def configure_stdio() -> None:
    """Ensure UTF-8 output on Windows consoles without crashing on unencodable chars."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")


@dataclass(frozen=True)
class ValidationIssue:
    file: str
    line: int
    level: str
    field: str
    value: str
    expect: str
    message: str

    def format(self) -> str:
        return (
            f"{self.file}:{self.line} [{self.level}] "
            f"field={self.field} value={self.value} expect={self.expect} | {self.message}"
        )


@dataclass
class ParsedConfigs:
    materials: list[dict[str, Any]]
    processes: list[dict[str, Any]]
    gatherables: list[dict[str, Any]]


@dataclass
class ValidationResult:
    ok: bool
    issues: list[ValidationIssue]
    configs: ParsedConfigs | None


EXPECTED_HEADERS: dict[str, list[str]] = {
    "materials.csv": [
        "id",
        "display_name",
        "category",
        "icon_path",
        "tres_path",
        "stackable",
        "max_stack",
        "initial_count",
    ],
    "processes.csv": [
        "id",
        "display_name",
        "station_type",
        "input_material_id",
        "input_count",
        "output_material_id",
        "output_count",
        "duration_sec",
        "interact_radius",
        "prev_process_id",
        "work_anim",
        "idle_anim",
        "consume_station",
    ],
    "gatherables.csv": [
        "id",
        "display_name",
        "trigger_mode",
        "hits_required",
        "respawn_sec",
        "drop_material_id",
        "drop_count",
    ],
}

OPTIONAL_FIELDS: dict[str, set[str]] = {
    "materials.csv": set(),
    "processes.csv": {"prev_process_id"},
    "gatherables.csv": set(),
}

ID_PATTERNS: dict[str, re.Pattern[str]] = {
    "materials.csv": re.compile(r"^mat_[a-z0-9_]+$"),
    "processes.csv": re.compile(r"^proc_[a-z0-9_]+$"),
    "gatherables.csv": re.compile(r"^gath_[a-z0-9_]+$"),
}

MATERIAL_CATEGORIES = {"raw", "intermediate", "product", "quest_item", "consumable"}
STATION_TYPES = {"flash", "furnace", "pot", "stir", "pole", "custom"}
TRIGGER_MODES = {"attack", "interact"}


def _add_issue(
    issues: list[ValidationIssue],
    file: str,
    line: int,
    field: str,
    value: Any,
    expect: str,
    message: str,
    level: str = "ERROR",
) -> None:
    issues.append(
        ValidationIssue(
            file=file,
            line=line,
            level=level,
            field=field,
            value=str(value),
            expect=expect,
            message=message,
        )
    )


def _load_csv_rows(
    file_path: Path, filename: str, issues: list[ValidationIssue]
) -> list[dict[str, Any]] | None:
    """Rule 1 (part 1): Read UTF-8 CSV without BOM, validate header and row column counts."""
    if not file_path.exists():
        _add_issue(issues, filename, 1, "<file>", "<missing>", "existing CSV file", f"缺少配置文件 {filename}")
        return None

    raw = file_path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        _add_issue(
            issues,
            filename,
            1,
            "<encoding>",
            "UTF-8-BOM",
            "UTF-8 without BOM",
            f"{filename} 禁止包含 UTF-8 BOM 头",
        )
        return None

    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        _add_issue(
            issues,
            filename,
            1,
            "<encoding>",
            f"byte@{exc.start}",
            "valid UTF-8",
            f"{filename} 不是合法的 UTF-8 编码",
        )
        return None

    lines = text.splitlines()
    if not lines:
        _add_issue(issues, filename, 1, "<header>", "<empty>", ",".join(EXPECTED_HEADERS[filename]), "CSV 文件为空")
        return None

    reader = csv.DictReader(lines)
    expected = EXPECTED_HEADERS[filename]
    actual = reader.fieldnames or []
    if actual != expected:
        _add_issue(
            issues,
            filename,
            1,
            "<header>",
            ",".join(actual),
            ",".join(expected),
            f"{filename} 表头与规范不一致",
        )
        return None

    optional = OPTIONAL_FIELDS[filename]
    rows: list[dict[str, Any]] = []
    for line_no, row in enumerate(reader, start=2):
        if None in row or any(v is None for v in row.values()):
            _add_issue(
                issues,
                filename,
                line_no,
                "<row>",
                repr(row),
                f"{len(expected)} columns",
                "行字段数量与表头不匹配（可能缺少或多出逗号）",
            )
            continue

        cleaned: dict[str, Any] = {"_line": line_no}
        row_ok = True
        for col in expected:
            val = row[col].strip()
            if val == "" and col not in optional:
                _add_issue(issues, filename, line_no, col, "<empty>", "non-empty", f"必填字段 {col} 不能为空")
                row_ok = False
            cleaned[col] = val
        if row_ok:
            rows.append(cleaned)
    return rows


def _parse_bool(
    val: str, filename: str, line: int, field: str, issues: list[ValidationIssue]
) -> bool | None:
    if val == "true":
        return True
    if val == "false":
        return False
    _add_issue(issues, filename, line, field, val, "true|false", f"{field} 必须为布尔值 true 或 false")
    return None


def _parse_int_range(
    val: str,
    min_v: int,
    max_v: int,
    filename: str,
    line: int,
    field: str,
    issues: list[ValidationIssue],
) -> int | None:
    if not re.fullmatch(r"-?\d+", val):
        _add_issue(issues, filename, line, field, val, f"int in [{min_v}, {max_v}]", f"{field} 必须为整数")
        return None
    parsed = int(val)
    if parsed < min_v or parsed > max_v:
        _add_issue(
            issues,
            filename,
            line,
            field,
            val,
            f"{min_v}~{max_v}",
            f"{field} 超出合法范围 [{min_v}, {max_v}]",
        )
        return None
    return parsed


def _parse_float_range(
    val: str,
    min_v: float,
    max_v: float,
    filename: str,
    line: int,
    field: str,
    issues: list[ValidationIssue],
) -> float | None:
    try:
        parsed = float(val)
    except ValueError:
        _add_issue(issues, filename, line, field, val, f"float in [{min_v}, {max_v}]", f"{field} 必须为数值")
        return None
    if not math.isfinite(parsed):
        _add_issue(issues, filename, line, field, val, f"finite float in [{min_v}, {max_v}]", f"{field} 不能为 NaN 或 Inf")
        return None
    if parsed < min_v or parsed > max_v:
        _add_issue(
            issues,
            filename,
            line,
            field,
            val,
            f"{min_v}~{max_v}",
            f"{field} 超出合法范围 [{min_v}, {max_v}]",
        )
        return None
    return parsed


def _check_id_and_display_name(
    row: dict[str, Any], filename: str, issues: list[ValidationIssue], seen_ids: dict[str, int]
) -> str | None:
    line = row["_line"]
    row_id = row["id"]
    pattern = ID_PATTERNS[filename]
    if not pattern.fullmatch(row_id):
        _add_issue(issues, filename, line, "id", row_id, pattern.pattern, f"id 格式不合法，需匹配 {pattern.pattern}")
    elif row_id in seen_ids:
        _add_issue(
            issues,
            filename,
            line,
            "id",
            row_id,
            "unique id",
            f"id 重复（首次出现于第 {seen_ids[row_id]} 行）",
        )
    else:
        seen_ids[row_id] = line

    display_name = row["display_name"]
    if not (1 <= len(display_name) <= 20):
        _add_issue(
            issues,
            filename,
            line,
            "display_name",
            display_name,
            "length 1~20",
            "display_name 长度必须在 1~20 个字符之间",
        )
    return row_id


def _parse_materials(
    raw_rows: list[dict[str, Any]],
    issues: list[ValidationIssue],
    game_dir: Path | None,
    check_assets: bool,
) -> list[dict[str, Any]]:
    filename = "materials.csv"
    seen_ids: dict[str, int] = {}
    parsed: list[dict[str, Any]] = []

    for row in raw_rows:
        line = row["_line"]
        _check_id_and_display_name(row, filename, issues, seen_ids)

        category = row["category"]
        if category not in MATERIAL_CATEGORIES:
            _add_issue(
                issues,
                filename,
                line,
                "category",
                category,
                "|".join(sorted(MATERIAL_CATEGORIES)),
                f"未知材料类别 {category}",
            )

        for path_col in ("icon_path", "tres_path"):
            res_path = row[path_col]
            if not res_path.startswith("res://"):
                _add_issue(
                    issues,
                    filename,
                    line,
                    path_col,
                    res_path,
                    "res://...",
                    f"{path_col} 必须以 res:// 开头",
                )
            elif check_assets and game_dir is not None:
                target = game_dir / res_path.removeprefix("res://")
                if not target.exists():
                    _add_issue(
                        issues,
                        filename,
                        line,
                        path_col,
                        res_path,
                        "existing file under game/",
                        f"资源文件不存在: {res_path}",
                    )

        stackable = _parse_bool(row["stackable"], filename, line, "stackable", issues)
        max_stack = _parse_int_range(row["max_stack"], 1, 99, filename, line, "max_stack", issues)
        initial_count = _parse_int_range(row["initial_count"], 0, 99, filename, line, "initial_count", issues)

        if stackable is False and max_stack is not None and max_stack != 1:
            _add_issue(
                issues,
                filename,
                line,
                "max_stack",
                max_stack,
                "1 (when stackable=false)",
                "不可堆叠物品的 max_stack 必须为 1",
            )

        parsed.append(
            {
                "_line": line,
                "id": row["id"],
                "display_name": row["display_name"],
                "category": category,
                "icon_path": row["icon_path"],
                "tres_path": row["tres_path"],
                "stackable": bool(stackable) if stackable is not None else False,
                "max_stack": max_stack if max_stack is not None else 1,
                "initial_count": initial_count if initial_count is not None else 0,
            }
        )
    return parsed


def _parse_processes(raw_rows: list[dict[str, Any]], issues: list[ValidationIssue]) -> list[dict[str, Any]]:
    filename = "processes.csv"
    seen_ids: dict[str, int] = {}
    parsed: list[dict[str, Any]] = []

    for row in raw_rows:
        line = row["_line"]
        _check_id_and_display_name(row, filename, issues, seen_ids)

        station_type = row["station_type"]
        if station_type not in STATION_TYPES:
            _add_issue(
                issues,
                filename,
                line,
                "station_type",
                station_type,
                "|".join(sorted(STATION_TYPES)),
                f"未知工位类型 {station_type}",
            )

        input_count = _parse_int_range(row["input_count"], 1, 99, filename, line, "input_count", issues)
        output_count = _parse_int_range(row["output_count"], 1, 99, filename, line, "output_count", issues)
        duration_sec = _parse_float_range(row["duration_sec"], 0.1, 60.0, filename, line, "duration_sec", issues)
        interact_radius = _parse_float_range(row["interact_radius"], 8.0, 120.0, filename, line, "interact_radius", issues)
        consume_station = _parse_bool(row["consume_station"], filename, line, "consume_station", issues)

        if row["input_material_id"] == row["output_material_id"]:
            _add_issue(
                issues,
                filename,
                line,
                "output_material_id",
                row["output_material_id"],
                f"!= {row['input_material_id']}",
                "同一道工序的输入与输出材料不能相同",
            )

        if row["prev_process_id"] and row["prev_process_id"] == row["id"]:
            _add_issue(
                issues,
                filename,
                line,
                "prev_process_id",
                row["prev_process_id"],
                f"!= {row['id']}",
                "前置工序不能引用自身",
            )

        parsed.append(
            {
                "_line": line,
                "id": row["id"],
                "display_name": row["display_name"],
                "station_type": station_type,
                "input_material_id": row["input_material_id"],
                "input_count": input_count if input_count is not None else 1,
                "output_material_id": row["output_material_id"],
                "output_count": output_count if output_count is not None else 1,
                "duration_sec": duration_sec if duration_sec is not None else 0.1,
                "interact_radius": interact_radius if interact_radius is not None else 8.0,
                "prev_process_id": row["prev_process_id"],
                "work_anim": row["work_anim"],
                "idle_anim": row["idle_anim"],
                "consume_station": bool(consume_station) if consume_station is not None else False,
            }
        )
    return parsed


def _parse_gatherables(raw_rows: list[dict[str, Any]], issues: list[ValidationIssue]) -> list[dict[str, Any]]:
    filename = "gatherables.csv"
    seen_ids: dict[str, int] = {}
    parsed: list[dict[str, Any]] = []

    for row in raw_rows:
        line = row["_line"]
        _check_id_and_display_name(row, filename, issues, seen_ids)

        trigger_mode = row["trigger_mode"]
        if trigger_mode not in TRIGGER_MODES:
            _add_issue(
                issues,
                filename,
                line,
                "trigger_mode",
                trigger_mode,
                "|".join(sorted(TRIGGER_MODES)),
                f"未知触发模式 {trigger_mode}",
            )

        hits_required = _parse_int_range(row["hits_required"], 1, 20, filename, line, "hits_required", issues)
        respawn_sec = _parse_float_range(row["respawn_sec"], 0.0, 300.0, filename, line, "respawn_sec", issues)
        drop_count = _parse_int_range(row["drop_count"], 1, 99, filename, line, "drop_count", issues)

        parsed.append(
            {
                "_line": line,
                "id": row["id"],
                "display_name": row["display_name"],
                "trigger_mode": trigger_mode,
                "hits_required": hits_required if hits_required is not None else 1,
                "respawn_sec": respawn_sec if respawn_sec is not None else 0.0,
                "drop_material_id": row["drop_material_id"],
                "drop_count": drop_count if drop_count is not None else 1,
            }
        )
    return parsed


def _detect_cycles(
    adj: dict[str, list[str]],
    node_lines: dict[str, int],
    filename: str,
    field: str,
    message_prefix: str,
    issues: list[ValidationIssue],
) -> None:
    """Rule 6: Three-color DFS cycle detection (0=unvisited, 1=visiting, 2=visited)."""
    state: dict[str, int] = {}
    stack: list[str] = []
    reported_cycles: set[tuple[str, ...]] = set()

    def dfs(node: str) -> None:
        state[node] = 1
        stack.append(node)
        for nxt in adj.get(node, []):
            nxt_state = state.get(nxt, 0)
            if nxt_state == 0:
                dfs(nxt)
            elif nxt_state == 1:
                idx = stack.index(nxt)
                cycle = stack[idx:] + [nxt]
                canonical = tuple(sorted(cycle[:-1]))
                if canonical not in reported_cycles:
                    reported_cycles.add(canonical)
                    _add_issue(
                        issues,
                        filename,
                        node_lines.get(node, 1),
                        field,
                        nxt,
                        "acyclic DAG",
                        f"{message_prefix}: {' -> '.join(cycle)}",
                    )
        stack.pop()
        state[node] = 2

    for node in adj:
        if state.get(node, 0) == 0:
            dfs(node)


def _check_cross_table_integrity(
    materials: list[dict[str, Any]],
    processes: list[dict[str, Any]],
    gatherables: list[dict[str, Any]],
    issues: list[ValidationIssue],
) -> None:
    mat_ids = {m["id"] for m in materials}
    proc_by_id: dict[str, dict[str, Any]] = {}
    for p in processes:
        proc_by_id.setdefault(p["id"], p)

    # Rule 4: Foreign keys
    for p in processes:
        line = p["_line"]
        for col in ("input_material_id", "output_material_id"):
            ref = p[col]
            if ref not in mat_ids:
                _add_issue(
                    issues,
                    "processes.csv",
                    line,
                    col,
                    ref,
                    "existing id in materials.csv",
                    f"工序 {p['id']} 引用了不存在的材料 {ref}",
                )
        prev_id = p["prev_process_id"]
        if prev_id and prev_id not in proc_by_id:
            _add_issue(
                issues,
                "processes.csv",
                line,
                "prev_process_id",
                prev_id,
                "existing id in processes.csv",
                f"工序 {p['id']} 引用了不存在的前置工序 {prev_id}",
            )

    for g in gatherables:
        ref = g["drop_material_id"]
        if ref not in mat_ids:
            _add_issue(
                issues,
                "gatherables.csv",
                g["_line"],
                "drop_material_id",
                ref,
                "existing id in materials.csv",
                f"采集物 {g['id']} 引用了不存在的掉落材料 {ref}",
            )

    # Rule 6a: Cycle detection on prev_process_id graph (id -> prev_process_id)
    prev_adj: dict[str, list[str]] = {}
    proc_lines: dict[str, int] = {}
    for p in processes:
        pid = p["id"]
        proc_lines.setdefault(pid, p["_line"])
        prev_id = p["prev_process_id"]
        if prev_id and prev_id in proc_by_id and prev_id != pid:
            prev_adj.setdefault(pid, []).append(prev_id)
        else:
            prev_adj.setdefault(pid, [])
    _detect_cycles(
        prev_adj,
        proc_lines,
        "processes.csv",
        "prev_process_id",
        "检测到前置工序循环依赖",
        issues,
    )

    # Rule 6b: Cycle detection on material conversion graph (output_material_id -> input_material_id)
    mat_adj: dict[str, list[str]] = {}
    mat_proc_lines: dict[str, int] = {}
    for p in processes:
        out_m = p["output_material_id"]
        in_m = p["input_material_id"]
        if out_m in mat_ids and in_m in mat_ids and out_m != in_m:
            mat_adj.setdefault(out_m, []).append(in_m)
            mat_proc_lines.setdefault(out_m, p["_line"])
    _detect_cycles(
        mat_adj,
        mat_proc_lines,
        "processes.csv",
        "input_material_id",
        "检测到材料配方转化环路",
        issues,
    )

    # Rule 6c: Unreachable input material detection
    obtainable = (
        {m["id"] for m in materials if m["initial_count"] > 0}
        | {g["drop_material_id"] for g in gatherables if g["drop_material_id"] in mat_ids}
        | {p["output_material_id"] for p in processes if p["output_material_id"] in mat_ids}
    )
    for p in processes:
        in_m = p["input_material_id"]
        if in_m in mat_ids and in_m not in obtainable:
            _add_issue(
                issues,
                "processes.csv",
                p["_line"],
                "input_material_id",
                in_m,
                "obtainable via initial_count / gatherables / processes",
                f"工序 {p['id']} 的输入材料 {in_m} 不可达（无采集来源、无上游产出且初始数量为 0）",
            )


def _strip_internal_fields(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [{k: v for k, v in row.items() if not k.startswith("_")} for row in rows]


def validate_configs(
    config_dir: Path, game_dir: Path | None = None, check_assets: bool = True
) -> ValidationResult:
    """Validate materials.csv, processes.csv, and gatherables.csv against all 6 rule sets."""
    issues: list[ValidationIssue] = []

    raw_materials = _load_csv_rows(config_dir / "materials.csv", "materials.csv", issues)
    raw_processes = _load_csv_rows(config_dir / "processes.csv", "processes.csv", issues)
    raw_gatherables = _load_csv_rows(config_dir / "gatherables.csv", "gatherables.csv", issues)

    if raw_materials is None or raw_processes is None or raw_gatherables is None:
        return ValidationResult(ok=False, issues=issues, configs=None)

    materials = _parse_materials(raw_materials, issues, game_dir, check_assets)
    processes = _parse_processes(raw_processes, issues)
    gatherables = _parse_gatherables(raw_gatherables, issues)

    _check_cross_table_integrity(materials, processes, gatherables, issues)

    ok = len(issues) == 0
    configs = (
        ParsedConfigs(
            materials=_strip_internal_fields(materials),
            processes=_strip_internal_fields(processes),
            gatherables=_strip_internal_fields(gatherables),
        )
        if ok
        else None
    )
    return ValidationResult(ok=ok, issues=issues, configs=configs)


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Validate Pixel Papermaking Workshop CSV configs.")
    parser.add_argument("--config-dir", type=Path, default=Path("configs"), help="Path to CSV config directory")
    parser.add_argument("--game-dir", type=Path, default=Path("game"), help="Path to Godot project directory")
    parser.add_argument("--no-check-assets", action="store_true", help="Skip checking res:// paths on disk")
    args = parser.parse_args(argv)

    result = validate_configs(
        config_dir=args.config_dir,
        game_dir=args.game_dir,
        check_assets=not args.no_check_assets,
    )
    if result.ok and result.configs is not None:
        print(
            f"[OK] All configs valid: "
            f"{len(result.configs.materials)} materials, "
            f"{len(result.configs.processes)} processes, "
            f"{len(result.configs.gatherables)} gatherables."
        )
        return 0

    for issue in result.issues:
        print(issue.format())
    print(f"[FAILED] Found {len(result.issues)} validation error(s).")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
