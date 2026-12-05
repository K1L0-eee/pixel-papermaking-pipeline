"""Production chain numerical simulator and baseline snapshot diff tool."""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Any

from tools.validate import configure_stdio


def _load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _simulate_product_chain(
    product_id: str,
    materials: dict[str, Any],
    processes_by_output: dict[str, dict[str, Any]],
    gatherables_by_drop: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    stages: list[dict[str, Any]] = []
    raw_materials: dict[str, int] = {}

    def resolve(mat_id: str, needed_qty: int, visiting: set[str]) -> None:
        if mat_id in visiting:
            raise ValueError(f"Cycle detected while simulating {mat_id}")
        proc = processes_by_output.get(mat_id)
        if proc is None:
            raw_materials[mat_id] = raw_materials.get(mat_id, 0) + needed_qty
            return

        runs = math.ceil(needed_qty / int(proc["output_count"]))
        in_mat = proc["input_material_id"]
        in_qty = runs * int(proc["input_count"])
        out_qty = runs * int(proc["output_count"])

        visiting.add(mat_id)
        resolve(in_mat, in_qty, visiting)
        visiting.remove(mat_id)

        stages.append(
            {
                "process_id": proc["id"],
                "display_name": proc["display_name"],
                "runs": runs,
                "duration_sec": round(runs * float(proc["duration_sec"]), 3),
                "input_material_id": in_mat,
                "input_qty": in_qty,
                "output_material_id": mat_id,
                "output_qty": out_qty,
            }
        )

    resolve(product_id, 1, set())

    total_craft_duration = round(sum(s["duration_sec"] for s in stages), 3)
    total_gather_actions = 0
    total_gather_hits = 0
    for mat_id, qty in raw_materials.items():
        gath = gatherables_by_drop.get(mat_id)
        if gath is not None:
            actions = math.ceil(qty / int(gath["drop_count"]))
            total_gather_actions += actions
            total_gather_hits += actions * int(gath["hits_required"])

    if stages:
        max_stage_dur = max(s["duration_sec"] for s in stages)
        bottleneck_processes = [s["process_id"] for s in stages if s["duration_sec"] == max_stage_dur]
        bottleneck_share_pct = (
            round(max_stage_dur / total_craft_duration * 100.0, 2)
            if total_craft_duration > 0
            else 0.0
        )
    else:
        bottleneck_processes = []
        bottleneck_share_pct = 0.0

    return {
        "display_name": materials[product_id]["display_name"],
        "target_qty": 1,
        "total_process_steps": len(stages),
        "total_craft_duration_sec": total_craft_duration,
        "raw_materials": raw_materials,
        "total_gather_actions": total_gather_actions,
        "total_gather_hits": total_gather_hits,
        "bottleneck_processes": bottleneck_processes,
        "bottleneck_share_pct": bottleneck_share_pct,
        "stages": stages,
    }


def compute_snapshot(data_dir: Path) -> dict[str, Any]:
    """Compute numerical metrics and full crafting chains from exported JSON files."""
    materials_doc = _load_json(data_dir / "materials.json")
    processes_doc = _load_json(data_dir / "processes.json")
    gatherables_doc = _load_json(data_dir / "gatherables.json")

    materials: dict[str, Any] = materials_doc["items"]
    processes: dict[str, Any] = processes_doc["items"]
    gatherables: dict[str, Any] = gatherables_doc["items"]

    processes_by_output: dict[str, dict[str, Any]] = {}
    for pid in processes_doc["order"]:
        proc = processes[pid]
        processes_by_output.setdefault(proc["output_material_id"], proc)

    gatherables_by_drop: dict[str, dict[str, Any]] = {}
    for gid in gatherables_doc["order"]:
        gath = gatherables[gid]
        gatherables_by_drop.setdefault(gath["drop_material_id"], gath)

    product_ids = [mid for mid in materials_doc["order"] if materials[mid]["category"] == "product"]

    return {
        "schema_version": 1,
        "summary_counts": {
            "materials": len(materials),
            "processes": len(processes),
            "gatherables": len(gatherables),
            "products": len(product_ids),
        },
        "processes": {
            pid: {
                "duration_sec": float(processes[pid]["duration_sec"]),
                "input_material_id": processes[pid]["input_material_id"],
                "input_count": int(processes[pid]["input_count"]),
                "output_material_id": processes[pid]["output_material_id"],
                "output_count": int(processes[pid]["output_count"]),
                "interact_radius": float(processes[pid]["interact_radius"]),
            }
            for pid in processes_doc["order"]
        },
        "gatherables": {
            gid: {
                "hits_required": int(gatherables[gid]["hits_required"]),
                "respawn_sec": float(gatherables[gid]["respawn_sec"]),
                "drop_material_id": gatherables[gid]["drop_material_id"],
                "drop_count": int(gatherables[gid]["drop_count"]),
            }
            for gid in gatherables_doc["order"]
        },
        "product_chains": {
            pid: _simulate_product_chain(pid, materials, processes_by_output, gatherables_by_drop)
            for pid in product_ids
        },
    }


def _flatten_leaves(obj: Any, prefix: str = "") -> dict[str, Any]:
    leaves: dict[str, Any] = {}
    if isinstance(obj, dict):
        for key, val in obj.items():
            child_key = f"{prefix}.{key}" if prefix else str(key)
            leaves.update(_flatten_leaves(val, child_key))
    elif isinstance(obj, list) and any(isinstance(item, (dict, list)) for item in obj):
        for idx, item in enumerate(obj):
            child_key = f"{prefix}[{idx}]"
            leaves.update(_flatten_leaves(item, child_key))
    else:
        leaves[prefix] = obj
    return leaves


def _is_number(val: Any) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool)


def diff_snapshots(base: dict[str, Any], current: dict[str, Any]) -> list[dict[str, Any]]:
    """Compare two snapshot dicts and return per-leaf differences with numeric deltas."""
    base_leaves = _flatten_leaves(base)
    curr_leaves = _flatten_leaves(current)
    all_keys = sorted(set(base_leaves) | set(curr_leaves))
    diffs: list[dict[str, Any]] = []

    for key in all_keys:
        in_base = key in base_leaves
        in_curr = key in curr_leaves
        if in_base and not in_curr:
            diffs.append({"path": key, "kind": "removed", "old": base_leaves[key], "new": None, "delta": None, "pct_change": None})
        elif in_curr and not in_base:
            diffs.append({"path": key, "kind": "added", "old": None, "new": curr_leaves[key], "delta": None, "pct_change": None})
        else:
            old_v = base_leaves[key]
            new_v = curr_leaves[key]
            if old_v != new_v:
                delta = None
                pct_change = None
                if _is_number(old_v) and _is_number(new_v):
                    delta = round(float(new_v) - float(old_v), 4)
                    if old_v != 0:
                        pct_change = round((float(new_v) - float(old_v)) / float(old_v) * 100.0, 2)
                diffs.append(
                    {
                        "path": key,
                        "kind": "changed",
                        "old": old_v,
                        "new": new_v,
                        "delta": delta,
                        "pct_change": pct_change,
                    }
                )
    return diffs


def format_summary(snapshot: dict[str, Any]) -> str:
    counts = snapshot["summary_counts"]
    lines = [
        f"=== Production Chain Snapshot Summary ===",
        (
            f"Counts: materials={counts['materials']}, processes={counts['processes']}, "
            f"gatherables={counts['gatherables']}, products={counts['products']}"
        ),
    ]
    for pid, chain in snapshot["product_chains"].items():
        lines.append(
            f"- {pid} ({chain['display_name']}): "
            f"{chain['total_process_steps']} steps, "
            f"craft_time={chain['total_craft_duration_sec']}s, "
            f"raw={chain['raw_materials']}, "
            f"gather_actions={chain['total_gather_actions']}, "
            f"gather_hits={chain['total_gather_hits']}, "
            f"bottleneck={chain['bottleneck_processes']} ({chain['bottleneck_share_pct']}%)"
        )
    return "\n".join(lines)


def format_diff(diffs: list[dict[str, Any]]) -> str:
    if not diffs:
        return "No numerical drift detected (0 differences)."
    lines = [f"Detected {len(diffs)} snapshot difference(s):"]
    for d in diffs:
        if d["kind"] == "changed":
            suffix = ""
            if d["delta"] is not None:
                sign = "+" if d["delta"] > 0 else ""
                pct = f", {sign}{d['pct_change']}%" if d["pct_change"] is not None else ""
                suffix = f" ({sign}{d['delta']}{pct})"
            lines.append(f"  ~ {d['path']}: {d['old']} -> {d['new']}{suffix}")
        elif d["kind"] == "added":
            lines.append(f"  + {d['path']}: {d['new']}")
        else:
            lines.append(f"  - {d['path']}: {d['old']}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Simulate production chains and diff numerical snapshots.")
    parser.add_argument("--data-dir", type=Path, default=Path("game/data"), help="Directory containing exported JSONs")
    parser.add_argument("--baseline", type=Path, default=Path("snapshots/base.json"), help="Baseline snapshot JSON path")
    parser.add_argument("--update-baseline", action="store_true", help="Write current snapshot to baseline file")
    parser.add_argument("--fail-on-diff", action="store_true", help="Exit non-zero if any diff is found")
    args = parser.parse_args(argv)

    current = compute_snapshot(args.data_dir)
    print(format_summary(current))

    if args.update_baseline:
        args.baseline.parent.mkdir(parents=True, exist_ok=True)
        with args.baseline.open("w", encoding="utf-8", newline="\n") as fh:
            fh.write(json.dumps(current, ensure_ascii=False, indent=2) + "\n")
        print(f"[BASELINE UPDATED] {args.baseline}")
        return 0

    if not args.baseline.exists():
        print(f"[ERROR] Baseline file not found: {args.baseline}. Run with --update-baseline first.")
        return 1

    base = _load_json(args.baseline)
    diffs = diff_snapshots(base, current)
    print(format_diff(diffs))
    if args.fail_on_diff and diffs:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
