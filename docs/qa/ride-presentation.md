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
