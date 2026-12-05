# 像素工坊 · 造纸玩法数据驱动与配置自动化管线

> **项目定位**：面向游戏「技术策划」「测试开发」的工程化配置管线与双层自动化回归实战作品集，基于 **Godot 4.x + Python 3.11 + pytest + Godot Headless + GitHub Actions** 构建。

---

## 1. 解决的核心痛点（Before vs. After）

| 维度 | 重构前（原型态） | 重构后（工程管线态） |
| :--- | :--- | :--- |
| **数值存储** | 散落在 8 个 `.gd` 脚本与 5 个 `.tscn` 场景中硬编码 | 收敛至 3 张 UTF-8 CSV（`materials` / `processes` / `gatherables`） |
| **工位实现** | 5 个复制粘贴且写法分裂的脚本（含缺状态机、漏发信号） | 1 个通用 `Workstation.gd` 模板 + 头顶进度条与缺料提示 |
| **新增工序** | 需改 `player.gd` 信号/`match` + 复制脚本与场景 | 仅改 CSV + 挂 `Workstation` 填 `process_id`，**零 GDScript 改动** |
| **错误发现** | 运行游戏人肉试玩才发现拼写/负值/扣光库存等 Bug | 6 类规则校验精确到 `文件:行号:字段`，Pre-commit/CI 提交即拦 |
| **影响评估** | 改数值后凭感觉估耗时与资源消耗 | `simulate_snapshot.py` 静态仿真，自动输出耗时、刀数与瓶颈变化百分比 |
| **回归验证** | 纯手工点点点 + 录屏 | **52 条 `pytest` 单测（覆盖率 71%，校验器 91%）+ 7 条 Godot Headless 全链路回归** |
| **AI 辅助** | 无 | `ai_patch.py` 沙盒提案 + 校验门禁（20 条评测 **20/20 通过，危险误放 0**） |

---

## 2. 管线架构

```mermaid
flowchart LR
    NL["自然语言调表指令"] --> AI["tools/ai_patch.py<br/>(沙盒 Patch 提案)"]
    AI --> CSV["configs/*.csv<br/>(materials / processes / gatherables)"]
    CSV --> VAL["tools/validate.py<br/>(6类门禁: 格式/类型/范围/外键/唯一/DAG环)"]
    VAL -->|失败: 精确行号报错| BLOCK["阻断导出与 Git 提交"]
    VAL -->|通过| BUILD["tools/build.py<br/>(确定性 JSON + manifest SHA-256)"]
    BUILD --> JSON["game/data/*.json"]
    JSON --> SIM["tools/simulate_snapshot.py<br/>(链路仿真 + snapshots/base.json Diff)"]
    JSON --> GODOT["Godot: DataLoader.gd + Workstation.gd"]
    GODOT --> HEADLESS["game/tests/run_headless_tests.gd<br/>(7项无头全链路与缺陷回归)"]
    VAL --> CI[".githooks/pre-commit & .github/workflows/ci.yml"]
    SIM --> CI
```

---

## 3. 快速运行命令

```powershell
# 1. 安装开发/测试依赖
python -m pip install -r requirements-dev.txt

# 2. 校验 3 张配置表（6 类规则）
python -m tools.validate

# 3. 导出确定性 JSON 到 game/data/
python -m tools.build

# 4. 运行生产链路仿真并与基线 snapshots/base.json 对比
python -m tools.simulate_snapshot --fail-on-diff

# 5. 运行 Python 单元测试与覆盖率（52 passed）
python -m pytest -v --cov=tools --cov-report=term-missing

# 6. 运行一键全栈质检（含 Godot Headless 7 项回归测试）
python -m tools.run_all_checks --godot-exe "D:\桌面\AII_GODOT\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe"

# 7. 试运行 AI 辅助改表（沙盒预览，加 --apply 才写回；20 条评测集见下）
python -m tools.ai_patch "晾晒成纸耗时改成 2 秒"
python -m tools.eval_ai_patch --write-report
```

---

## 4. 目录索引与文档

- **配置源与基线**：[configs/](file:///z:/造纸游戏相关/configs)、[snapshots/base.json](file:///z:/造纸游戏相关/snapshots/base.json)
- **管线工具链**：[validate.py](file:///z:/造纸游戏相关/tools/validate.py)、[build.py](file:///z:/造纸游戏相关/tools/build.py)、[simulate_snapshot.py](file:///z:/造纸游戏相关/tools/simulate_snapshot.py)、[ai_patch.py](file:///z:/造纸游戏相关/tools/ai_patch.py)、[eval_ai_patch.py](file:///z:/造纸游戏相关/tools/eval_ai_patch.py)、[run_all_checks.py](file:///z:/造纸游戏相关/tools/run_all_checks.py)
- **Godot 引擎改造**：[data_loader.gd](file:///z:/造纸游戏相关/game/scripts/data_loader.gd)、[workstation.gd](file:///z:/造纸游戏相关/game/scripts/workstation.gd)、[inventory.gd](file:///z:/造纸游戏相关/game/inventory/inventory.gd)、[player.gd](file:///z:/造纸游戏相关/game/script/player.gd)
- **自动化测试与门禁**：[tests/](file:///z:/造纸游戏相关/tests)、[run_headless_tests.gd](file:///z:/造纸游戏相关/game/tests/run_headless_tests.gd)、[ci.yml](file:///z:/造纸游戏相关/.github/workflows/ci.yml)、[pre-commit](file:///z:/造纸游戏相关/.githooks/pre-commit)
- **工程文档**：
  - [01_现状与缺陷盘点.md](file:///z:/造纸游戏相关/docs/01_现状与缺陷盘点.md)
  - [02_数据模型与管线设计PRD.md](file:///z:/造纸游戏相关/docs/02_数据模型与管线设计PRD.md)
  - [03_AI改表评测报告.md](file:///z:/造纸游戏相关/docs/03_AI改表评测报告.md)
  - [04_简历定稿与面试实战手册.md](file:///z:/造纸游戏相关/docs/04_简历定稿与面试实战手册.md)
