"""One-click quality gate runner: validate -> build -> snapshot diff -> pytest -> Godot headless."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

from tools.validate import configure_stdio

DEFAULT_GODOT_BIN = Path(
    r"D:\桌面\AII_GODOT\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe"
)


def _resolve_godot_bin(cli_path: Path | None) -> Path | None:
    if cli_path is not None:
        return cli_path
    env_bin = os.environ.get("GODOT_BIN")
    if env_bin:
        return Path(env_bin)
    for name in ("godot4", "godot"):
        found = shutil.which(name)
        if found:
            return Path(found)
    if DEFAULT_GODOT_BIN.exists():
        return DEFAULT_GODOT_BIN
    return None


def _run_stage(title: str, cmd: list[str], cwd: Path) -> int:
    print(f"\n=== [{title}] ===")
    print("$ " + " ".join(cmd))
    proc = subprocess.run(cmd, cwd=str(cwd))
    if proc.returncode != 0:
        print(f"[FAILED] Stage '{title}' exited with code {proc.returncode}")
    return proc.returncode


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description="Run full config, pytest, and Godot headless checks.")
    parser.add_argument("--godot-exe", type=Path, default=None, help="Path to Godot console executable")
    parser.add_argument("--skip-godot", action="store_true", help="Skip Godot headless regression stage")
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parent.parent

    stages: list[tuple[str, list[str]]] = [
        ("1/5 Validate CSV Configs", [sys.executable, "-m", "tools.validate"]),
        ("2/5 Build Deterministic JSON", [sys.executable, "-m", "tools.build"]),
        ("3/5 Snapshot Regression Diff", [sys.executable, "-m", "tools.simulate_snapshot", "--fail-on-diff"]),
        (
            "4/5 Pytest + Coverage",
            [sys.executable, "-m", "pytest", "-v", "--cov=tools", "--cov-report=term-missing"],
        ),
    ]

    if not args.skip_godot:
        godot_exe = _resolve_godot_bin(args.godot_exe)
        if godot_exe is None or not godot_exe.exists():
            print("[ERROR] Godot executable not found. Pass --godot-exe or --skip-godot.")
            return 1
        stages.append(
            (
                "5/5 Godot Headless Regression",
                [
                    str(godot_exe),
                    "--headless",
                    "--path",
                    str(repo_root / "game"),
                    "--script",
                    "res://tests/run_headless_tests.gd",
                ],
            )
        )

    for title, cmd in stages:
        rc = _run_stage(title, cmd, repo_root)
        if rc != 0:
            return rc

    print("\n[ALL CHECKS PASSED]")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
