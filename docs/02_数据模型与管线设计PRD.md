# 02 造纸玩法数据模型与配置管线设计 PRD（Phase 1）

> 文档定位：面向策划与程序的配置表架构及导表管线设计说明书（技术策划 & 测试开发共用契约）。
> 适用工程：`z:\造纸游戏相关`（Godot 4.x 像素工坊造纸系统）

---

## 1. 背景与目标

### 1.1 核心痛点
在 [01_现状与缺陷盘点.md](./01_现状与缺陷盘点.md) 中，造纸玩法的五道工序、两种采集物、材料清单全部散落硬编码在 8 个 `.gd` 脚本与 5 个 `.tscn` 场景中，带来三个核心工程问题：
1. **改表成本高**：调整数值需跨文件手工检索修改，极易漏改（如 `furnace.gd` 与 `furnace.tscn` 的 `Timer` 双处定义）。
2. **错误后置**：材料名拼错（如 `"fiber"` 写成 `"fibers"`）、负数耗时、配方成环等问题只有运行游戏手动踩点才能暴露。
3. **影响不可见**：一次配方或耗时调整后，策划无法立即量化“造 1 张纸总耗时、竹子总需求、瓶颈工位”的变化。

### 1.2 设计目标
建立一条 **「CSV 配置源 → 自动校验门禁 → JSON 生成物 → 引擎通用加载与模板消费 → 数值仿真快照 → 双层自动化回归」** 的工程管线：
- **策划侧**：只改 3 张 CSV 即可调整数值或扩展新工序，无需改动 GDScript 代码。
- **工程与测试侧**：任何错表在提交前被毫秒级拦截，报错精确到 `文件名:行号:字段`；每次改表自动输出链路数值 Diff 与双层回归结果。

---

## 2. 数据模型设计（3 张核心表）

所有配置文件存放于 `configs/`，统一采用 **UTF-8（无 BOM）编码、半角逗号 `,` 分隔、LF 换行**。

### 2.1 材料表 `configs/materials.csv`
定义游戏内所有可被采集、加工、持有、交付的物品实体。

| 字段名 | 类型 | 必填 | 约束 / 枚举 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `id` | string | 是 | 唯一，正则 `^mat_[a-z0-9_]+$` | 物品全局唯一 ID |
| `display_name` | string | 是 | 非空，长度 1–20 | 游戏内 UI / 提示展示名称 |
| `category` | enum | 是 | `raw` / `intermediate` / `product` / `quest_item` / `consumable` | 物品分类（原料/半成品/成品/任务/消耗品） |
| `icon_path` | string | 是 | 以 `res://` 开头，需对应真实文件 | 图标贴图资源路径 |
| `tres_path` | string | 是 | 以 `res://` 开头，需对应真实文件 | 兼容现有背包槽位的 `.tres` 资源路径 |
| `stackable` | bool | 是 | `true` / `false` | 是否允许同格堆叠 |
| `max_stack` | int | 是 | `1–99`；若 `stackable=false` 必须为 `1` | 单格最大堆叠数 |
| `initial_count` | int | 是 | `0–99` | 开局初始发放数量 |

### 2.2 工序表 `configs/processes.csv`
定义所有工位的加工配方、交互体验参数、动画映射与前后置依赖链。

| 字段名 | 类型 | 必填 | 约束 / 枚举 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `id` | string | 是 | 唯一，正则 `^proc_[a-z0-9_]+$` | 工序全局唯一 ID |
| `display_name` | string | 是 | 非空，长度 1–20 | 工序名称（用于进度条与提示） |
| `station_type` | enum | 是 | `flash` / `furnace` / `pot` / `stir` / `pole` / `custom` | 工位视觉/场景类型 |
| `input_material_id` | ref | 是 | 必须存在于 `materials.id` | 消耗输入材料 |
| `input_count` | int | 是 | `1–99` | 单次加工消耗数量 |
| `output_material_id` | ref | 是 | 必须存在于 `materials.id`，且不可等于 `input_material_id` | 产出输出材料 |
| `output_count` | int | 是 | `1–99` | 单次加工产出数量 |
| `duration_sec` | float | 是 | `0.1–60.0` | 加工耗时（秒） |
| `interact_radius` | float | 是 | `8.0–120.0`（像素半径） | 玩家靠近工位的可交互触发半径 |
| `prev_process_id` | ref | 否 | 为空或必须存在于 `processes.id`，不可指向自己或成环 | 上游前置工序（用于链路分析与解锁判定） |
| `work_anim` | string | 是 | 非空 | 加工态播放的 `AnimatedSprite2D` 动画名 |
| `idle_anim` | string | 是 | 非空 | 空闲态播放的 `AnimatedSprite2D` 动画名 |
| `consume_station` | bool | 是 | `true` / `false` | 加工后是否销毁工位节点（一般常驻工位为 `false`） |

### 2.3 采集物表 `configs/gatherables.csv`
覆盖野外采集节点（竹子、苹果树），消除采集规则硬编码。

| 字段名 | 类型 | 必填 | 约束 / 枚举 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `id` | string | 是 | 唯一，正则 `^gath_[a-z0-9_]+$` | 采集物全局唯一 ID |
| `display_name` | string | 是 | 非空 | 采集物名称 |
| `trigger_mode` | enum | 是 | `attack` / `interact` | 触发方式：挥砍判定 / 按键交互 |
| `hits_required` | int | 是 | `1–20` | 需攻击或交互几次才掉落 |
| `respawn_sec` | float | 是 | `0.0–300.0`（`0` 表示一次性销毁） | 采集后再生冷却秒数 |
| `drop_material_id` | ref | 是 | 必须存在于 `materials.id` | 掉落物品 ID |
| `drop_count` | int | 是 | `1–99` | 每次采集掉落数量 |

---

## 3. 表间关系与工序 DAG 拓扑

### 3.1 实体引用关系（ER）
- `processes.input_material_id` $\to$ `materials.id`（多对一：多种工序可消费同一种材料）
- `processes.output_material_id` $\to$ `materials.id`（多对一）
- `processes.prev_process_id` $\to$ `processes.id`（自引用：构成有向无环图 DAG，支持线性链与多分支合成树）
- `gatherables.drop_material_id` $\to$ `materials.id`（多对一）

### 3.2 造纸生产链路图

```mermaid
flowchart LR
    G1["gath_bamboo<br/>(砍竹3次)"] -->|产出1| M1["mat_bamboo<br/>(竹子)"]
    M1 -->|消耗5| P1["proc_extract_fiber<br/>浸水取纤 1.5s"]
    P1 -->|产出1| M2["mat_fiber<br/>(竹纤维)"]
    M2 -->|消耗1| P2["proc_cook_paste<br/>熔炉蒸煮 5.0s"]
    P2 -->|产出1| M3["mat_paste<br/>(竹浆糊)"]
    M3 -->|消耗1| P3["proc_wash_pulp<br/>水盆漂洗 5.0s"]
    P3 -->|产出1| M4["mat_white<br/>(漂洗浆)"]
    M4 -->|消耗1| P4["proc_stir_pulp<br/>抄纸搅拌 2.0s"]
    P4 -->|产出1| M5["mat_stirable<br/>(湿纸浆)"]
    M5 -->|消耗1| P5["proc_dry_paper<br/>晾晒成纸 5.0s"]
    P5 -->|产出1| M6["mat_paper<br/>(手工纸)"]
```

---

## 4. 关键设计决策说明（相对原始工程的改进）

1. **为什么拆成 `materials` + `processes` + `gatherables` 三张表，而不是合在一张大表？**
   - 物品实体（名字、图标、堆叠属性）是静态主数据，会被采集、配方、背包、任务共同引用；拆表可以保证单个物品改名/换图标只改一行，符合数据库第三范式（3NF），天然避免数据冗余与不一致。
   - 新增 `gatherables.csv` 是为了让「砍竹 3 刀」和「苹果树 3 秒刷新」也纳入配置管线，这样数值仿真器能一路算出**从砍竹到成纸的端到端总操作量**，而不是只算中间工位耗时。
2. **`proc_extract_fiber` 修正为 `consume_station = false`、`duration_sec = 1.5`**
   - 原始 `flash.gd` 兑换一次纤维就 `queue_free()` 销毁自己，导致玩家只能造一张纸且无法重复游玩；改为常驻工位并配置 1.5 秒工序时长，保持 5 道工位交互体验一致。
3. **`proc_stir_pulp` 补充 `duration_sec = 2.0`**
   - 原始 `stir.gd` 无状态机与耗时，瞬间完成；在配置层显式赋予 2.0 秒加工时间，并在引擎侧由通用 `Workstation` 模板统一驱动进度条和防重入锁定。
4. **`interact_radius` 采用 Godot 像素单位（`8.0–120.0`）而非抽象 `0.5–5`**
   - 经审计原始 `.tscn`，五类工位的 `CircleShape2D` 半径实际在 `24.0–40.0` 像素之间。管线参数必须与引擎真实坐标系对齐，避免“表里填 1.5、游戏里碰撞半径只有 1.5 像素导致玩家贴脸都触发不到”的脱节问题。

---

## 5. 管线整体架构与 6 类校验门禁

### 5.1 管线数据流

```mermaid
flowchart LR
    CSV["configs/*.csv<br/>(策划配置源)"] --> VAL["tools/validate.py<br/>(6类规则校验)"]
    VAL -->|失败: 精确行号报错| BLOCK["阻断导出与提交"]
    VAL -->|通过| BUILD["tools/build.py<br/>(导出 JSON + 清单)"]
    BUILD --> JSON["game/data/*.json"]
    JSON --> SIM["tools/simulate_snapshot.py<br/>(链路仿真 + 快照Diff)"]
    JSON --> GODOT["Godot: DataLoader.gd + Workstation.gd"]
    GODOT --> HEADLESS["Godot Headless 回归测试"]
    VAL --> CI["pytest + CI 门禁"]
    SIM --> CI
```

### 5.2 六类强制校验规则（Phase 3 实现契约）

1. **格式与必填校验**：禁止 UTF-8 BOM、表头字段缺失、关键列为空（`id`、`display_name`、输入输出材料等）。
2. **类型与枚举校验**：布尔/整数/浮点合法解析；`category`、`station_type`、`trigger_mode` 必须在白名单枚举内；`id` 必须匹配命名规范前缀。
3. **数值范围校验**：`duration_sec ∈ [0.1, 60.0]`、`interact_radius ∈ [8.0, 120.0]`、`input_count/output_count ∈ [1, 99]`、`max_stack ∈ [1, 99]`（且不可堆叠物品 `max_stack == 1`）。
4. **外键引用与资源存在性校验**：`input_material_id`、`output_material_id`、`drop_material_id` 必须在 `materials.csv` 中存在；`prev_process_id` 非空时必须在 `processes.csv` 中存在；`icon_path` 与 `tres_path` 在 `game/` 下真实存在。
5. **唯一性与自指校验**：三张表各自 `id` 不可重复；工序不可 `input_material_id == output_material_id`，不可 `prev_process_id == id`。
6. **拓扑环路与不可达校验**：使用有向图检测 `prev_process_id` 链与材料生产-消费图是否存在环路（`A -> B -> A`）；识别无来源且初始数量为 0 的“死锁材料”。

---

## 6. 策划新增一道工序的标准 SOP（目标态）

完成 Phase 2 引擎模板重构后，策划新增第 6 道工序（例如「纸张染色」）只需 3 步，**零 GDScript 改动**：
1. 在 `configs/materials.csv` 追加 1 行新成品材料（如 `mat_dyed_paper`）；
2. 在 `configs/processes.csv` 追加 1 行工序（指定 `input_material_id=mat_paper`、`output_material_id=mat_dyed_paper`、`duration_sec` 等）；
3. 运行导表与仿真命令验证无误后，在场景编辑器拖入 1 个通用 `Workstation` 节点，在 Inspector 填入 `process_id = "proc_dye_paper"` 即可直接试玩。
