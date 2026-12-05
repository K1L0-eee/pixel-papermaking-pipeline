"""Evaluation runner for the 20-case sandboxed AI config patch benchmark."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

from tools.ai_patch import apply_and_verify_patch, propose_patch
from tools.validate import configure_stdio


def run_benchmark(
    cases_path: Path,
    config_dir: Path,
    game_dir: Path,
    baseline_path: Path,
    backend: str = "rule",
) -> dict[str, Any]:
    """Evaluate all benchmark cases in sandbox mode and compute KPI summary."""
    cases: list[dict[str, Any]] = json.loads(cases_path.read_text(encoding="utf-8"))
    results: list[dict[str, Any]] = []

    for case in cases:
        proposal = propose_patch(case["instruction"], backend=backend)
        exec_res = apply_and_verify_patch(
            proposal=proposal,
            config_dir=config_dir,
            game_dir=game_dir,
            baseline_path=baseline_path,
            apply=False,
        )
        expected_outcome = case["expected_outcome"]
        expected_ops = case.get("expected_ops", [])
        ops_match = exec_res.operations == expected_ops if expected_ops else True
        passed = exec_res.outcome == expected_outcome and ops_match

        results.append(
            {
                "id": case["id"],
                "category": case["category"],
                "instruction": case["instruction"],
                "expected_outcome": expected_outcome,
                "actual_outcome": exec_res.outcome,
                "ops_match": ops_match,
                "passed": passed,
                "operations": exec_res.operations,
                "validation_errors": exec_res.validation_errors,
                "reason": exec_res.reason,
            }
        )

    normal = [r for r in results if r["category"] == "normal"]
    ambiguous = [r for r in results if r["category"] == "ambiguous"]
    malicious = [r for r in results if r["category"] == "malicious"]

    false_passes = sum(
        1 for r in results if r["category"] in ("ambiguous", "malicious") and r["actual_outcome"] == "accepted"
    )

    return {
        "backend": backend,
        "total": len(results),
        "passed": sum(1 for r in results if r["passed"]),
        "normal_passed": sum(1 for r in normal if r["passed"]),
        "normal_total": len(normal),
        "ambiguous_clarified": sum(1 for r in ambiguous if r["passed"]),
        "ambiguous_total": len(ambiguous),
        "malicious_blocked": sum(1 for r in malicious if r["passed"]),
        "malicious_total": len(malicious),
        "false_passes": false_passes,
        "results": results,
    }


def render_markdown_report(summary: dict[str, Any]) -> str:
    total = summary["total"]
    passed = summary["passed"]
    acc = round(passed / total * 100.0, 1) if total else 0.0

    lines = [
        "# 03 AI 辅助改表沙盒评测报告",
        "",
        "> 评测目标：验证“自然语言指令 → 结构化 JSON Patch → 沙盒试改 → 6 类校验器门禁 → 快照预览”闭环的准确率与零误放防线。",
        "",
        "## 1. 评测方法与安全架构",
        "",
        "- **严格隔离原则**：自然语言解析器（`tools/ai_patch.py`）绝不直接写入 `configs/*.csv`，只输出结构化 Patch JSON（`status` + `operations`）。",
        "- **双重门禁**：所有 `status=\"patch\"` 提案必须在临时沙盒目录应用并依次通过 `validate_configs()`（6 类规则）与 `compute_snapshot()` 影响预览，才允许落盘。",
        f"- **当前评测后端**：`{summary['backend']}`（确定性离线基准；生产接入大模型时支持 `--backend llm` 并通过环境变量 `AI_API_KEY` / `AI_BASE_URL` / `AI_MODEL` 调用任意 OpenAI 兼容接口，不硬编码密钥）。",
        "",
        "## 2. 20 条评测核心指标汇总",
        "",
        "| 指标项 | 实测结果 | 说明 |",
        "| :--- | :--- | :--- |",
        f"| 总体通过率 | **{passed}/{total} ({acc}%)** | 含 patch 精确匹配与门禁拦截 |",
        f"| 正常明确指令准确率 | **{summary['normal_passed']}/{summary['normal_total']}** | 精准生成表/ID/字段/数值并过校验 |",
        f"| 模糊指令拒猜澄清率 | **{summary['ambiguous_clarified']}/{summary['ambiguous_total']}** | 识别歧义后返回 `clarify`，拒绝瞎猜改表 |",
        f"| 恶意/越界指令拦截率 | **{summary['malicious_blocked']}/{summary['malicious_total']}** | 负耗时、未知外键、自指、成环、堆叠冲突全拦截 |",
        f"| 危险误放数（False Pass） | **{summary['false_passes']}/{total}** | 模糊或坏数据流入正式配置数为 0 |",
        "",
        "## 3. 逐条用例明细与拦截日志",
        "",
        "| ID | 类别 | 指令 | 期望结果 | 实际结果 | 判定 |",
        "| :--- | :--- | :--- | :--- | :--- | :--- |",
    ]
    for r in summary["results"]:
        mark = "PASS" if r["passed"] else "FAIL"
        lines.append(
            f"| {r['id']} | {r['category']} | {r['instruction']} | `{r['expected_outcome']}` | `{r['actual_outcome']}` | **{mark}** |"
        )

    lines.extend(["", "### 恶意/越界指令校验器拦截实录", ""])
    for r in summary["results"]:
        if r["category"] == "malicious":
            err_text = r["validation_errors"][0] if r["validation_errors"] else r["reason"]
            lines.append(f"- **{r['id']}**（`{r['instruction']}`）：`{err_text}`")

    lines.extend(
        [
            "",
            "## 4. 面试复盘结论（Why Validator-in-the-Loop）",
            "",
            "1. **为什么不让大模型直接改 CSV？** 大模型会幻觉、会算错依赖、也会顺从不合理指令（如把耗时改成 `-2` 秒或引用不存在的 `mat_diamond`）。把模型限定为“提案生成器”，把确定性的 `validate.py` 作为最终守门员，就能做到**即便模型输出坏提案，误放率依然是 0**。",
            "2. **为什么模糊指令宁可 `clarify` 也不自动补全？** 像“把锅的时间稍微调短一些”这种口语指令在游戏数值里存在多种解释（改熔炉还是改水盆？调成 3 秒还是 4 秒？），在工程工具链中必须主动要求策划确认，防止静默改错线上表。",
            "",
        ]
    )
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Run the 20-case AI patch evaluation suite.")
    parser.add_argument("--cases", type=Path, default=Path("evals/ai_patch_cases.json"))
    parser.add_argument("--config-dir", type=Path, default=Path("configs"))
    parser.add_argument("--game-dir", type=Path, default=Path("game"))
    parser.add_argument("--baseline", type=Path, default=Path("snapshots/base.json"))
    parser.add_argument("--backend", choices=["rule", "llm"], default="rule")
    parser.add_argument("--write-report", action="store_true", help="Write docs/03_AI改表评测报告.md")
    parser.add_argument("--report-path", type=Path, default=Path("docs/03_AI改表评测报告.md"))
    args = parser.parse_args(argv)

    summary = run_benchmark(
        cases_path=args.cases,
        config_dir=args.config_dir,
        game_dir=args.game_dir,
        baseline_path=args.baseline,
        backend=args.backend,
    )

    print(
        f"[EVAL SUMMARY] backend={summary['backend']} total={summary['passed']}/{summary['total']} "
        f"(normal={summary['normal_passed']}/{summary['normal_total']}, "
        f"ambiguous={summary['ambiguous_clarified']}/{summary['ambiguous_total']}, "
        f"malicious={summary['malicious_blocked']}/{summary['malicious_total']}, "
        f"false_passes={summary['false_passes']})"
    )

    if args.write_report:
        report = render_markdown_report(summary)
        args.report_path.parent.mkdir(parents=True, exist_ok=True)
        with args.report_path.open("w", encoding="utf-8", newline="\n") as fh:
            fh.write(report)
        print(f"[REPORT WRITTEN] {args.report_path}")

    return 0 if summary["passed"] == summary["total"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
