"""Sandboxed natural-language config patcher with mandatory validator + snapshot gate."""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import shutil
import tempfile
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from tools.build import build_configs
from tools.simulate_snapshot import compute_snapshot, diff_snapshots, format_diff
from tools.validate import configure_stdio, validate_configs


@dataclass
class PatchExecutionResult:
    outcome: str  # accepted | clarify | reject | blocked_by_schema | blocked_by_validator | error
    status: str
    reason: str
    operations: list[dict[str, str]] = field(default_factory=list)
    validation_errors: list[str] = field(default_factory=list)
    snapshot_diffs: list[dict[str, Any]] = field(default_factory=list)
    applied: bool = False


ENTITY_ALIASES: dict[str, dict[str, str]] = {
    "浸水取纤": {"processes.csv": "proc_extract_fiber"},
    "取纤": {"processes.csv": "proc_extract_fiber"},
    "proc_extract_fiber": {"processes.csv": "proc_extract_fiber"},
    "熔炉蒸煮": {"processes.csv": "proc_cook_paste"},
    "蒸煮": {"processes.csv": "proc_cook_paste"},
    "熔炉": {"processes.csv": "proc_cook_paste"},
    "proc_cook_paste": {"processes.csv": "proc_cook_paste"},
    "水盆漂洗": {"processes.csv": "proc_wash_pulp"},
    "漂洗": {"processes.csv": "proc_wash_pulp"},
    "proc_wash_pulp": {"processes.csv": "proc_wash_pulp"},
    "抄纸搅拌": {"processes.csv": "proc_stir_pulp"},
    "搅拌": {"processes.csv": "proc_stir_pulp"},
    "proc_stir_pulp": {"processes.csv": "proc_stir_pulp"},
    "晾晒成纸": {"processes.csv": "proc_dry_paper"},
    "晾晒": {"processes.csv": "proc_dry_paper"},
    "proc_dry_paper": {"processes.csv": "proc_dry_paper"},
    "竹子": {"materials.csv": "mat_bamboo", "gatherables.csv": "gath_bamboo"},
    "mat_bamboo": {"materials.csv": "mat_bamboo"},
    "gath_bamboo": {"gatherables.csv": "gath_bamboo"},
    "竹纤维": {"materials.csv": "mat_fiber"},
    "mat_fiber": {"materials.csv": "mat_fiber"},
    "竹浆糊": {"materials.csv": "mat_paste"},
    "mat_paste": {"materials.csv": "mat_paste"},
    "漂洗浆": {"materials.csv": "mat_white"},
    "mat_white": {"materials.csv": "mat_white"},
    "湿纸浆": {"materials.csv": "mat_stirable"},
    "mat_stirable": {"materials.csv": "mat_stirable"},
    "手工纸": {"materials.csv": "mat_paper"},
    "mat_paper": {"materials.csv": "mat_paper"},
    "木棍": {"materials.csv": "mat_stick"},
    "mat_stick": {"materials.csv": "mat_stick"},
    "苹果树": {"gatherables.csv": "gath_apple_tree"},
    "gath_apple_tree": {"gatherables.csv": "gath_apple_tree"},
    "苹果": {"materials.csv": "mat_apple"},
    "mat_apple": {"materials.csv": "mat_apple"},
}

FIELD_SPECS: list[tuple[tuple[str, ...], str, str, str]] = [
    # (aliases, table, field, kind: number | id | bool)
    (("前置工序", "prev_process_id"), "processes.csv", "prev_process_id", "id"),
    (("输入材料", "input_material_id"), "processes.csv", "input_material_id", "id"),
    (("输出材料", "output_material_id"), "processes.csv", "output_material_id", "id"),
    (("交互半径", "interact_radius"), "processes.csv", "interact_radius", "number"),
    (("耗时", "时间", "duration_sec"), "processes.csv", "duration_sec", "number"),
    (("消耗数量", "消耗", "input_count"), "processes.csv", "input_count", "number"),
    (("产出数量", "产出", "output_count"), "processes.csv", "output_count", "number"),
    (("砍伐次数", "攻击次数", "hits_required"), "gatherables.csv", "hits_required", "number"),
    (("再生冷却", "冷却时间", "respawn_sec"), "gatherables.csv", "respawn_sec", "number"),
    (("掉落数量", "drop_count"), "gatherables.csv", "drop_count", "number"),
    (("最大堆叠", "max_stack"), "materials.csv", "max_stack", "number"),
    (("初始数量", "initial_count"), "materials.csv", "initial_count", "number"),
    (("可堆叠", "stackable"), "materials.csv", "stackable", "bool"),
]


def _extract_entity_candidates(clause: str) -> dict[str, str] | None:
    best_alias = ""
    for alias in ENTITY_ALIASES:
        if alias in clause and len(alias) > len(best_alias):
            best_alias = alias
    return ENTITY_ALIASES.get(best_alias) if best_alias else None


def _extract_field_spec(clause: str) -> tuple[str, str, str, str] | None:
    for aliases, table, field_name, kind in FIELD_SPECS:
        for alias in aliases:
            if alias in clause:
                return alias, table, field_name, kind
    return None


def _extract_value(clause: str, field_alias: str, kind: str) -> str | None:
    if kind == "bool":
        if "不可堆叠" in clause or "false" in clause.lower():
            return "false"
        if "可堆叠" in clause or "true" in clause.lower():
            return "true"
        return None

    tail = clause.split(field_alias, 1)[-1]
    if kind == "number":
        match = re.search(r"-?\d+(?:\.\d+)?", tail)
        return match.group(0) if match else None

    if kind == "id":
        match = re.search(r"(?:mat|proc|gath)_[a-z0-9_]+", tail)
        if match:
            return match.group(0)
        for alias, table_map in ENTITY_ALIASES.items():
            if alias in tail:
                for row_id in table_map.values():
                    return row_id
    return None


def _propose_rule_patch(instruction: str) -> dict[str, Any]:
    text = instruction.strip()
    if not text:
        return {"status": "clarify", "reason": "指令为空，请提供具体修改对象、字段与目标值。", "operations": []}

    clauses = [c.strip() for c in re.split(r"(?:且|并且|并|同时|[，,;；])", text) if c.strip()]
    operations: list[dict[str, str]] = []
    last_entity: dict[str, str] | None = None

    for clause in clauses:
        field_spec = _extract_field_spec(clause)
        if field_spec is None:
            return {
                "status": "clarify",
                "reason": f"指令 '{clause}' 缺少明确的目标字段，请指明工序/材料/采集物及具体数值。",
                "operations": [],
            }

        alias, table, field_name, kind = field_spec
        head = clause.split(alias, 1)[0]
        entity_map = _extract_entity_candidates(head)
        if entity_map is not None:
            last_entity = entity_map
        else:
            entity_map = last_entity

        if entity_map is None:
            return {
                "status": "clarify",
                "reason": f"指令 '{clause}' 缺少明确的配置对象，请指明工序/材料/采集物名称。",
                "operations": [],
            }
        if table not in entity_map:
            return {
                "status": "clarify",
                "reason": f"未能将字段 '{field_name}' 匹配到对应实体所在表（{table}）。",
                "operations": [],
            }

        value = _extract_value(clause, alias, kind)
        if value is None:
            return {
                "status": "clarify",
                "reason": f"指令 '{clause}' 缺少明确的目标值，无法安全生成 patch。",
                "operations": [],
            }

        operations.append(
            {
                "table": table,
                "id": entity_map[table],
                "field": field_name,
                "value": value,
            }
        )

    if not operations:
        return {"status": "clarify", "reason": "未解析出可执行修改项，请明确参数与数值。", "operations": []}

    return {
        "status": "patch",
        "reason": f"解析出 {len(operations)} 项配置修改提案，等待沙盒校验。",
        "operations": operations,
    }


def _propose_llm_patch(instruction: str) -> dict[str, Any]:
    api_key = os.environ.get("AI_API_KEY", "").strip()
    base_url = os.environ.get("AI_BASE_URL", "https://api.openai.com/v1").rstrip("/")
    model = os.environ.get("AI_MODEL", "gpt-4o-mini").strip()
    if not api_key:
        raise RuntimeError("Missing AI_API_KEY environment variable for llm backend.")

    system_prompt = (
        "You convert natural-language game config tuning requests into a strict JSON patch. "
        "Never invent vague changes: if target entity, field, or numeric/ID value is ambiguous, "
        'return {"status":"clarify","reason":"...","operations":[]}. '
        "Otherwise return {\"status\":\"patch\",\"reason\":\"...\",\"operations\":[{\"table\":\"materials.csv|processes.csv|gatherables.csv\",\"id\":\"...\",\"field\":\"...\",\"value\":\"...\"}]}. "
        "Output JSON only."
    )
    body = json.dumps(
        {
            "model": model,
            "temperature": 0,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": instruction},
            ],
        }
    ).encode("utf-8")

    req = urllib.request.Request(
        f"{base_url}/chat/completions",
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        content = payload["choices"][0]["message"]["content"]
        return json.loads(content)
    except (urllib.error.URLError, KeyError, json.JSONDecodeError) as exc:
        return {"status": "reject", "reason": f"LLM response error: {exc}", "operations": []}


def propose_patch(instruction: str, backend: str = "rule") -> dict[str, Any]:
    """Generate a structured JSON patch proposal without modifying any file on disk."""
    if backend == "rule":
        return _propose_rule_patch(instruction)
    if backend == "llm":
        return _propose_llm_patch(instruction)
    raise ValueError(f"Unsupported backend: {backend}")


def _apply_operations_to_dir(cfg_dir: Path, operations: list[dict[str, str]]) -> str | None:
    grouped: dict[str, list[dict[str, str]]] = {}
    for op in operations:
        table = str(op.get("table", ""))
        if table not in ("materials.csv", "processes.csv", "gatherables.csv"):
            return f"未知配置表: {table}"
        grouped.setdefault(table, []).append(op)

    for table, ops in grouped.items():
        path = cfg_dir / table
        if not path.exists():
            return f"缺少配置表: {table}"
        rows = list(csv.DictReader(path.read_text(encoding="utf-8").splitlines()))
        if not rows:
            return f"配置表为空: {table}"
        fieldnames = list(rows[0].keys())
        by_id = {r["id"]: r for r in rows}

        for op in ops:
            row_id = str(op.get("id", ""))
            field_name = str(op.get("field", ""))
            value = str(op.get("value", ""))
            if row_id not in by_id:
                return f"{table} 中找不到 id={row_id}"
            if field_name not in fieldnames:
                return f"{table} 中不存在字段 {field_name}"
            by_id[row_id][field_name] = value

        with path.open("w", encoding="utf-8", newline="\n") as fh:
            writer = csv.DictWriter(fh, fieldnames=fieldnames, lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
    return None


def apply_and_verify_patch(
    proposal: dict[str, Any],
    config_dir: Path,
    game_dir: Path,
    baseline_path: Path,
    apply: bool = False,
) -> PatchExecutionResult:
    """Apply patch inside a sandbox, run 6-rule validation + snapshot diff, optionally commit to config_dir."""
    status = str(proposal.get("status", "reject"))
    reason = str(proposal.get("reason", ""))
    operations = list(proposal.get("operations", []))

    if status != "patch":
        outcome = "clarify" if status == "clarify" else "reject"
        return PatchExecutionResult(outcome=outcome, status=status, reason=reason, operations=operations)

    if not operations:
        return PatchExecutionResult(
            outcome="clarify",
            status="clarify",
            reason="patch 操作列表为空。",
            operations=[],
        )

    with tempfile.TemporaryDirectory() as tmp:
        tmp_root = Path(tmp)
        sandbox_cfg = tmp_root / "configs"
        sandbox_data = tmp_root / "data"
        sandbox_cfg.mkdir(parents=True, exist_ok=True)
        for csv_name in ("materials.csv", "processes.csv", "gatherables.csv"):
            shutil.copy2(config_dir / csv_name, sandbox_cfg / csv_name)

        schema_err = _apply_operations_to_dir(sandbox_cfg, operations)
        if schema_err is not None:
            return PatchExecutionResult(
                outcome="blocked_by_schema",
                status=status,
                reason=schema_err,
                operations=operations,
            )

        val_res = validate_configs(sandbox_cfg, game_dir, check_assets=True)
        if not val_res.ok:
            return PatchExecutionResult(
                outcome="blocked_by_validator",
                status=status,
                reason="校验器拦截了不合法的数据变更",
                operations=operations,
                validation_errors=[i.format() for i in val_res.issues],
            )

        build_ok = build_configs(sandbox_cfg, game_dir, sandbox_data, check_assets=True)
        if not build_ok:
            return PatchExecutionResult(
                outcome="error",
                status=status,
                reason="导表阶段失败",
                operations=operations,
            )

        diffs: list[dict[str, Any]] = []
        if baseline_path.exists():
            base = json.loads(baseline_path.read_text(encoding="utf-8"))
            curr = compute_snapshot(sandbox_data)
            diffs = diff_snapshots(base, curr)

        if apply:
            for csv_name in ("materials.csv", "processes.csv", "gatherables.csv"):
                shutil.copy2(sandbox_cfg / csv_name, config_dir / csv_name)

        return PatchExecutionResult(
            outcome="accepted",
            status=status,
            reason=reason,
            operations=operations,
            snapshot_diffs=diffs,
            applied=apply,
        )


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Propose and sandbox-verify a natural-language config patch.")
    parser.add_argument("instruction", help="Natural-language tuning instruction")
    parser.add_argument("--backend", choices=["rule", "llm"], default="rule")
    parser.add_argument("--config-dir", type=Path, default=Path("configs"))
    parser.add_argument("--game-dir", type=Path, default=Path("game"))
    parser.add_argument("--baseline", type=Path, default=Path("snapshots/base.json"))
    parser.add_argument("--apply", action="store_true", help="Write verified CSV changes back to config-dir")
    args = parser.parse_args(argv)

    proposal = propose_patch(args.instruction, backend=args.backend)
    res = apply_and_verify_patch(
        proposal=proposal,
        config_dir=args.config_dir,
        game_dir=args.game_dir,
        baseline_path=args.baseline,
        apply=args.apply,
    )
    print(f"[OUTCOME] {res.outcome} (applied={res.applied})")
    print(f"[REASON] {res.reason}")
    if res.operations:
        print("[OPERATIONS] " + json.dumps(res.operations, ensure_ascii=False))
    for err in res.validation_errors:
        print("  " + err)
    if res.outcome == "accepted":
        print(format_diff(res.snapshot_diffs))
    return 0 if res.outcome in ("accepted", "clarify") else 1


if __name__ == "__main__":
    raise SystemExit(main())
