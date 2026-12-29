# BigBike 开发交接

2026-12-30 · Godot 4.5.1 Standard · Windows / macOS · 协议 4

## 当前进度 · 0.4.0-10 双圈领骑提示

Windows 与 macOS 原生工程继续使用协议 4。两端需使用相同的构建号。操作见[原生说明](native/README.md#双圈领骑提示)。本次开发前核对远端与全部开放 PR，未发现新 PR。

- [TurnGuide](native/turn_guide.gd) 读取已确认快照和赛道半径，用前方路线与当前转把差值提示哪侧该轻点或回正。白点表示车把，色条表示目标。首弯、左右圈交接和出弯都有预告。双圈滑行提示在当前一脚完成后出现。联机、单人全程和单圈压弯共用，H 或手柄 X 隐藏。只读显示，不改输入、物理和 RPC。
- [小地图](native/course_map.gd) 按双圈最大半径调整缩放，标出绕圈方向。切换赛道后需要同时检查门序、图标边缘和提示，特别是左右半径相差很大的配置。
- 早期模拟中，两人一直踩满且只按方向提示操作，会在第二圈漏门。加上约 15 km/h 的滑行建议后，[双人输入回放](native/tests/turn_guide.gd) 分别按 100 和 200 毫秒采样，互换左右腿四组都首次通过 24 道门。此项使用同一物理进程直接回放，未模拟真人反应或网络延迟。另有独立的 ENet 双进程回归。
- 下一步建议用 Windows 和 Mac 实体双机互换房主、左右腿，记录压弯提示在延迟下是否频繁变化，并核实实体手柄和公网。若继续开发，优先检查断线恢复与选择不同赛道配置时的联机一致性。暂不进入 V0.5。

### 复测

在仓库根目录设置 GODOT 后执行以下命令，Windows 使用 `python`、`tools/build.ps1` 和导出的 BigBike.exe。

```sh
python3 tools/test_physics.py
tools/build.sh 0.4.0-10 Release both
python3 tools/test_lan.py --app builds/0.4.0-10/Release/macos/BigBike.app/Contents/MacOS/BigBike --finish
```

macOS 已通过 17 项回归、30/60/144 FPS 回放和 Release 的四组联机测试。互换房主两次全程，均经过湿地刹停和跳台，每次只结算一次。已目视检查起步、左圈与交接提示。日志与截图在本机 `builds/guide-01/`。双端 Release 压缩包通过完整性检查，Windows 原生结果按提交核对 [CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

## 0.4.0-09 键盘与手柄

提交 `2d26dd9` 的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52593637025) 已通过。

- 方向键或 Tab 在菜单切换焦点，Enter 或手柄 A 确认。详见[输入对照表](native/README.md#键盘与手柄)。联机骑行中，键盘 Esc 或手柄 Start 需在三秒内按两次才退出，不会暂停队友。练习仍可直接暂停。
- [LocalInput](native/ride/local_input.gd) 按动作合并键盘及各设备的按住状态，使用最大力度避免同一脚重复计力。左摇杆只影响自己的腿，松开和按下采用不同阈值。断开设备仅释放该设备的键。房主仍通过同一组输入计算骑行。
- [菜单导航](native/menu_navigation.gd) 负责按位置选择可用控件，地址框保留光标键和回车提交功能。[输入回放](native/tests/desktop_input.gd) 从主场景注入 Godot 键盘和手柄事件，涵盖菜单、换腿、扳机力度、键盘与手柄混用、设备断开、复位与暂停。设备断开用信号处理函数模拟，未连接实体手柄。
- 当前限制包括联机 IP 仍需键盘或粘贴、真实跨平台双机及公网未测。下一项建议强化正式骑行的过弯引导，让两名玩家都能在弯前认清自己何时压弯或让队友接手，保留 H 关闭提示，不改变车辆物理。暂不进入 V0.5。

在仓库根目录设置 GODOT 后执行以下命令，Windows 命令见[构建说明](native/README.md#桌面构建)。

```sh
python3 tools/test_physics.py
tools/build.sh 0.4.0-09 Release both
python3 tools/test_lan.py --app builds/0.4.0-09/Release/macos/BigBike.app/Contents/MacOS/BigBike --finish
```

本轮 macOS 16 项回归、多帧率回放、Release 四组联机、双向完赛和二次确认退出通过。双端压缩包已核对源码摘要及完整性。日志在本机 `builds/controls-01/`。Windows 原生结果按提交核对 [CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

## 0.4.0-08 练习计时与个人纪录

提交 `1ac7574` 的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52592221810) 已通过，含中文输出修复与练习纪录测试。

- 在 [PracticeRecords](native/ride/practice_records.gd) 中按赛道配置、项目、腿位和辅助档保存首次、上次、最佳成绩与通过次数。四条进度线表示四个专项的完成情况。使用物理步数比较，界面显示到百分之一秒。全程复位保留累计时间，单项复位重新计时。
- 本地成绩写入 `user://practice-v1.json`，先写临时文件再替换。文件损坏或遇到未知版本会保留原文件并提示。只有成功完成练习才会写入，失败、取消和正式联机不写练习纪录。并行启动多个游戏实例时，保存前会重读文件，但没有同时写入锁。
- [读写回归](native/tests/practice_records.gd) 使用测试工具提供的临时目录。运行 `python3 tools/test_physics.py` 验证读写、文件损坏、比较与隔离。使用 `tools/build.sh 0.4.0-08 Release both` 构建，运行 `python3 tools/test_lan.py --app builds/0.4.0-08/Release/macos/BigBike.app/Contents/MacOS/BigBike --finish`。Windows 的命令差异见[原生说明](native/README.md)。
- 实机手柄、实体跨平台双机及公网仍需验证。保留两名玩家分别控制左右腿的核心机制，暂不进入 V0.5。

### 验证记录

macOS 通过 15 项回归、30/60/144 FPS 回放、Release 菜单及练习存档检查、四种联机组合和互换房主两次全程。已检查单人结算及菜单纪录显示。双端生成相同源码摘要的压缩包。日志在本机 `builds/practice-03/`，Windows 原生结果按提交核对 [CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

[上一版 Windows 流水线](https://github.com/p1ggy929/BigBike/actions/runs/52590969747) 通过了 Debug 与 Release 验收，在打印已通过的专项中文结果时因 cp1252 编码中断。本次让测试工具以 UTF-8 输出，保留原有测试和错误判据。可用 `PYTHONIOENCODING=cp1252 python3 tools/test_physics.py` 复测。

## 0.4.0-07 专项练习

基础单人模式已在 `ccc2aae` 交付，[Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52589536231) 通过。本次继续使用松岭训练场和原有物理。进入「单人练习」后在项目两侧点箭头，默认全程，也可以直接选择轮踩接力、单圈压弯、湿地刹停、跳台落地。项目开始前可换腿和切换辅助档。按 R 从专项起点重新计时。详见[操作说明](native/README.md#四项专项练习)。

- [PracticeDrill](native/ride/practice_drill.gd) 负责专项起点、计时、提示与通过标准。门序、腾空和落地由 CourseRun 认定。专项结束通过 `drill.passed` 区分成败，不能只看 `sample.done`。计时按 60 Hz 物理步计算，暂停和恢复倒计时不计入。
- 单圈入门档仅在玩家按住自己一侧的转向键时调节转角，标准档及关闭档仍由玩家自行点按。湿地项目由玩家决定制动时机，跳台要求玩家本人下压与释放。专项不会进入双人会话，不改变联机消息或存档。
- [专项回归](native/tests/practice.gd) 覆盖左右腿、选项循环、复位、暂停锁定、辅助与标准压弯、放弃刹车及未下压时判负。联机脚本额外用真实菜单和空格完成接力，再次练习后返回首页建房。
- 实机手柄、两台实体电脑跨平台互联和公网尚待验证。

复测时设置 GODOT，运行 `python3 tools/test_physics.py`、`tools/build.sh 0.4.0-07 Release both` 和 `python3 tools/test_lan.py --app builds/0.4.0-07/Release/macos/BigBike.app/Contents/MacOS/BigBike --finish`。Windows 使用对应的 PowerShell 脚本和 exe。

macOS 14 项回归、帧率回放和 Release 四组联机组合通过，两次互换房主均仅结算一次。专项 14 组正反例通过，另用每 200 毫秒采样一次的模拟键盘输入验证两个腿位的 8 组专项均可完成，未做真人难度评估。日志在本机 `builds/practice-02/`。双平台压缩包已验证，Windows 原生运行结果见[本提交对应的 CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

## 0.4.0-06 单人练习

[PR #1](https://github.com/p1ggy929/BigBike/pull/1) 已合并到 `27e074e`，[基线 Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52580279038) 通过。后续开发先按 [AGENTS.md](AGENTS.md) 核查 PR 和远端。玩法、构建命令和操作见[原生客户端说明](native/README.md)。

- 首页可直接和 AI 练习，选择左右腿、低速辅助档，倒计时后进入松岭。支持共同制动、复位、失焦或 Esc 暂停、恢复和完赛换腿。练习保留单一物理实例，不开端口，不写联机存档。
- [Session](native/session.gd) 在离线模式下保持 `guest == 0`。[PracticePartner](native/ride/practice_partner.gd) 从快照和玩家制动、复位意图生成第二路普通输入，经 Inputs 与 RideControls 进入车体。原 tests/pilot.gd 的路线算法迁至 [RidingLine](native/ride/riding_line.gd)，供 AI 和回放共用。改路线时同时检查 [ParkLayout](native/levels/park_layout.gd) 和门序判定。
- 当前的理想输入回放无法证明新手能独立过弯。跨平台实体双机、手柄实机和公网尚未验证。暂不进入 V0.5。

### 复测

先将 GODOT 指向 Godot 4.5.1 Standard 的可执行文件。从仓库根目录运行下列命令。Windows 用 `python` 和 `tools/build.ps1`，将测试目标改为导出的 BigBike.exe。

```sh
python3 tools/test_physics.py
tools/build.sh 0.4.0-06 Release both
python3 tools/test_lan.py --app builds/0.4.0-06/Release/macos/BigBike.app/Contents/MacOS/BigBike --finish
```

[单人回归](native/tests/practice.gd) 在两种选腿下各跑一圈完整赛程，检查输入归属、保持按键不会重复计力、暂停时清空按键、恢复动量及单次结算。联机脚本先通过菜单跑一轮离线练习，再从同一客户端建房，以验证状态隔离。

本轮 macOS 通过 14 项回归和 30、60、144 FPS 回放。两种选腿均在首次尝试通过 24 道门，湿地刹停成功、跳台落地一次、仅结算一次。已目视检查首页、选腿、骑行和暂停界面。Release 同机 ENet 四组均通过，双方各当房主完赛一次，重连、复位和丢弃旧输入通过。日志在本机 `builds/practice-01/`。双平台 Release 已导出，Windows 原生结果请对应本提交查看 [CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

## 历史记录 · PR #1

以下保留贡献者提交时的环境和测试记录。对应的 PR 已合并。

## 改动与验证入口

模块职责、配置替换方式与复测步骤见 [native/README.md](native/README.md) 的“调整赛道与扩展模块”。实际改动见 `git show f2d85cd`。进度摘要仍不支持跨房间续玩。现有配置可以调整八字训练场，分岔和自由曲线赛道尚需扩展规则与导航。

| 证据 | 交接时已核对的结果 |
| --- | --- |
| `.tools/final-physics.log` 与 `.tools/baseline-tests.log` | 13 项测试通过。抽取的 33 条物理、镜头和网络记录与重构前一致。 |
| `.tools/verified-lan.log` | Windows 同机 ENet 双进程，四组房主与腿位组合通过，互换房主各完赛一次。断线恢复、联合复位、旧输入丢弃和单次结算通过。 |
| [native/tests/course_modules.gd](native/tests/course_modules.gd) | 临时变体使用 16 道门、61 米复活点与 125 米终点。默认地图保持原值。 |

早期联机测试曾因预热后滑行越过漏门线而误复位。最终测试先核对双方刹停，再开始计时。比较历史数据时留意起始车速，避免直接比较两种起步方式的绝对有效脚数。最终结果以 `verified-lan.log` 为准。上述日志仅在本机可用。macOS、跨平台实体双机及公网未测。

## 上游复核补记 · PR #1

[PR #1](https://github.com/p1ggy929/BigBike/pull/1) 以 V0.4 提交 `a20f43d` 为基线。上文的提交、PR 状态和待测项是贡献者交接时的记录。接手时请先核对 PR 合并结果和对应提交的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

- 全新检出时，`course_modules` 会通过主场景加载 HUD 的 `wordmark.svg`。打包脚本只在临时副本中导入资源。现由 `tools/test_physics.py` 在测试前自动导入源码工程，设置好 `GODOT` 后可直接运行。
- 在 macOS 上从无导入缓存的源码运行，13 项测试及 30、60、144 FPS 回放通过。同机 ENet 双进程通过四组房主与腿位组合，两位房主分别完成一次全程，每次仅结算一次。
- 下一次实机验证请使用同一提交和构建号的 Windows 与 macOS 客户端，互换房主，核对断线恢复、湿地刹停和完赛结算。跨平台双机及公网仍待实测。
