# 音效与动态环境（V0.7-03 子项）

2026-12-31，Windows / Godot 4.5.1 Standard，源码协议 7。基线为 PR #4 合并后的 `6672a6d` 文件树。本次为独立表现层预研，尚未提交或发布，不声称完成 V0.7 全阶段。

## 实现与操作

| 功能 | 行为 |
| --- | --- |
| 骑行音频 | 根据现有权威快照的速度、路面、踏频和制动平滑混合硬土、碎石、湿木、链条、棘轮、风声和刹车；腾空停止接地滚动声。 |
| 一次性声响 | 落地、湿木落地水声、摔车/撞闸、检查点和终点。根据单调 attempt/tick 和事件计数去重。暂停、重赛、断流时收敛骑行音量。 |
| 环境音频 | 林间风声鸟鸣、河流沿溪谷播放、瀑布定位声源、小雨循环；各音效总线独立于房间。 |
| 动态环境 | 批次植被顶点风动、缓慢云移、落叶、鸟蝶、瀑布水雾。接地、速度与路面控制扬尘和水花。全部为表现节点，无碰撞体。 |
| 天气 | 晴空、阴天、小雨、黄昏、夜幕；自动档每累计骑行 75 秒切换。天气只影响本机画面和声音，不改变摩擦系数或赛道规则。 |
| 设置 | F6 或右下角按钮打开音画设置，M 静音，独立骑行/环境音量、动态效果开关。`user://presentation.cfg` 本地保存。C 原镜头开关保留。 |

主要模块在 `native/presentation/`。主场景只增加初始化和一次渲染快照调用，headless 时不创建音画节点或读取音频资产。`forest_vegetation.gd` 保留原 MultiMesh 空间分块和实例，风动着色器只用于草和树冠；天空通过 0.5 秒更新一次云坐标及增量辐照图避免每帧重算。粒子数量固定，上限不随骑行距离增长。关闭新动态效果不改变原有流动水面动画。

## 资产来源

- 16 个 WAV 共约 4.50 MB（未压缩源码）。其中 15 个为 `tools/generate_ride_sfx.py` 并用固定随机种子生成的原创程序化拟音；运行游戏不依赖 Python 或 NumPy。
- `forest.wav` 由 Sound 生成原创山林声景（无配乐、无对白），从 20 秒立体声原始记录转为 24 kHz 立体声，1 秒交叉淡化为 19 秒循环。未使用外部音乐、录音或模型。原始生成资料保存在本地忽略的 QA 目录，不提交到仓库。

## Windows 验证

证据目录 `builds/qa-dynamic-20261231/`。首次导入出现 Godot 4.5.1 的字典布尔值类型推断错误，显式类型修复后通过。最初 Forward+ 运行发现 realtime sky 的 64 像素辐照图会被强制为 256，改用增量模式与低频云偏移，最终 Forward+ 复测无此警告。

- `presentation-final-gl.log`：Compatibility 真实窗口绘制五种天气；`final-forward.log`：最终 Forward+ 绘制与音效专项全部通过。截图 `weather-0.png` 至 `weather-4.png`、`settings.png` 是实际渲染的合成 QA 场景，不代表真人完赛。
- `final-headless.log`、`final-verbose.log`：专项通过。验证路面链条/棘轮/刹车切换、失联样本停声、湿木水花/干土扬尘、腾空停粒子、五种一次性音效同一状态只触发一次、音量静音、自动天气、路线签名不变、关闭动态效果与松岭加载。普通 headless 退出偶见 ObjectDB 清理警告，保留日志；详细日志复测未出现 ObjectDB 泄漏警告。未定位引擎退出时序原因。
- `buses.log`：Master、Ride SFX、Environment，未知总线引用 0。真实窗口录制主总线 `mix.wav`（重叠滚动/刹车/滑行/雨和事件声），48 kHz 双声道 2.60 s，峰值 0.441、RMS 0.0915、削波样本 0。未做耳机真人听感评审及所有组合的响度校准。
- 3D 通用检查脚本会报告初始摄像机后方的两块 Landscape 网格（`scene-check.log`），该网格属于旧版山地分块。实际摄像机、单一环境和太阳存在，真实窗口复测与原地形净空专项通过。
- `physics.log`：原 28 组回归通过后，测试期间另一项骑手建模改动替换了 `rider.gd`，旧 `main.gd` 访问 `wheels` 引发错误。保留并行改动。`physics-isolated.log`：独立副本使用原第四阶段骑手和本次音画模块及原物理，29 组回归与 24 组 30/60/144 FPS 对照全部通过，保留原 Jolt 作业上限警告。随后只修改了音效事件及天空表现，专项复测通过。当前并行的新骑手版本也运行了音画专项（`live-presentation.log`、`live-forward.log`）。

本次不修改网络、物理与状态机。没有 macOS、实体双机、真实外网、低配机 60 秒帧时间及真人听感/体验结论。仍需按手册 V0.7-03/V0.7-04 正式验收。

## 从仓库根目录复测

```powershell
$env:GODOT = (Resolve-Path '.tools/godot/Godot_v4.5.1-stable_win64_console.exe').Path
$qa = New-Item -ItemType Directory -Path (Join-Path $PWD ('builds/qa-presentation-' + [guid]::NewGuid()))
$env:BB_QA_DIR = $qa.FullName
$env:TMPDIR = $qa.FullName
$env:APPDATA = Join-Path $qa.FullName 'appdata'
& $env:GODOT --headless --path native --import
& $env:GODOT --headless --path native --script res://tests/ride_presentation.gd
& $env:GODOT --path native --rendering-method gl_compatibility --resolution 1280x720 --script res://tests/ride_presentation.gd
python tools/test_physics.py
```

直接试玩：`godot --path native res://levels/forest_bridge/forest_bridge.tscn`，进入单人练习后切换天气，按 M 检查静音，再走两种分支。macOS 用相同场景和测试脚本，分别确认音频输出、混音和画面。

<a id="pr-5-macos"></a>
## PR #5 的 macOS 复核

2026-12-31，Apple M5，Godot 4.5.1 Standard，Metal Forward+，协议 7。日志存于仓库内忽略目录 `builds/review-pr5.dwB5D3KO/`。原提交 `8489104` 的 Mac 源码全程联机通过（`lan.log`），Windows 原失败见[交接](../../BigBike_HANDOFF.md)。

### 倒计时与换房间

- 在隔离副本的 `lap` 内，仅在客机发送「准备」之后暂停 Python 读取 1.25 秒，房主为 two、腿位 2。原脚本首次读取两端均已到 2，仍等待 3 直至超时，最终为运行中、秒数 0。两端从准备到开骑分别用了 3005 和 3002 ms（`delay-before.log`）。这证明外部轮询可能漏读，Windows 当次没有逐帧证据。
- [测试驱动](../../native/test_driver.gd)在两端各自按帧记录倒计时变化，回大厅或完赛清空，倒计时期间检查仅有一名骑手。[联机脚本](../../tools/test_lan.py)要求双方开骑、秒数清零、序列严格等于 `[3, 2, 1]`。同样延迟下两端通过（`delay-final.log`）。另一份临时副本让倒计时从 3 直接减到 1，测试正确拒绝 `[3, 1]`（`skip.log`）。
- 导出包 `--phase-only` 首次在第二次加入时提示原座位失效（`export-phase.log`）。房主在骑行中退出，客机按规则保留重连凭据。专项现先确认双方均回首页，再显式结束客机旧会话。原包复测四种组合通过，最大显示相位差 0.005005 rad，四次 0.07 rad 偏差对照均被拒绝（`export-phase-fix.log`、`phase-export-fix.jsonl`）。
- 源码 `--finish` 与其他验证并行时，四组倒计时均正确，换房主第二腿位在 CP1 前发生一次 `cause=miss`，随后 CP3 摔车使尝试号变为 4，原断言要求 3，测试失败（`lan-fix.log`）。该次房主记录从复位至第 483 帧经过 10.142 秒，60 Hz 理想耗时 8.05 秒。未确定漏门根因，保留原断言和物理。
- 最终源码单独运行完整联机并加 `--pair-dir` 采样（`lan-final.log`、`phase-final.jsonl`、`pairs-final/`）。四组双端倒计时、复位、掉线回座、两种房主完赛和唯一结算通过。用 `tools/compare_pair.py` 分别按左右腿核对，286 和 275 个共同物理帧的权威曲柄角最大差均为 0，两局均无漏门复位。此结果仅覆盖本次运行，并行时的漏门仍待排查。

### 画面、声音与导出

- [车辆快照](../../native/physics/bike.gd)按前、后轮排列。[环境粒子](../../native/presentation/forest_fx.gd)原先用前轮位置和轮载，新增位置及两种单轮接地测试均失败（`fx-before.log`）。改用后轮后，无头与窗口专项均通过（`fx-after.log`、`fx-render-after.log`）。[全量回归](../../tools/test_physics.py)已纳入骑手和音画专项，31 组及 24 组帧率对照通过（`physics-final.log`）。5,415 个姿态的手脚接触点最大偏差均为 0 m。
- `qa/` 含车模截图与静态 GLB，`qa-fix/` 含五种天气、设置、导出包大厅与主总线录音。窗口测试使用 Dummy 音频驱动，内部录音为 44.1 kHz 双声道，未测扬声器或耳机听感。保留 Jolt 作业上限和 ObjectDB 退出警告。
- `tools/build.sh 0.5.0-02-pr5 Release both` 在 Mac 导出两端，源码摘要一致。Mac 签名检查、真实窗口启动、林间桥 `--experience-only --route forest` 同机 ENet 终点夹具与双人重赛通过。Windows 包未在 Windows 启动，未测实体双机或外网。

按[交接](../../BigBike_HANDOFF.md#从仓库根目录复测)设置 Godot、临时目录与输出目录。Windows 按上方 PowerShell 步骤执行全量回归，再运行以下命令。核对八条 COUNTDOWN、两次唯一结算以及是否出现额外漏门。为避免资源争用，完整联机期间单独运行此项测试。

```powershell
python tools/test_lan.py --app "$env:GODOT" --project native --finish --phase-trace "$env:TMPDIR/phase.jsonl" --pair-dir "$env:TMPDIR/pairs"
python tools/phase_probe.py "$env:TMPDIR/phase.jsonl"
```
