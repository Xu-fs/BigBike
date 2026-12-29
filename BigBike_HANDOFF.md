# BigBike 开发交接

2026-12-30 · Godot 4.5.1 Standard · Windows / macOS · 协议 4

## 当前进度 · 0.4.0-06 单人练习

[PR #1](https://github.com/p1ggy929/BigBike/pull/1) 已合并到 `27e074e`，[基线 Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52580279038) 通过。后续开发先按 [AGENTS.md](AGENTS.md) 核查 PR 和远端。玩法、构建命令和操作见[原生客户端说明](native/README.md)。

- 首页可直接和 AI 练习，选择左右腿、低速辅助档，倒计时后进入松岭。支持共同制动、复位、失焦或 Esc 暂停、恢复和完赛换腿。练习保留单一物理实例，不开端口，不写联机存档。
- [Session](native/session.gd) 在离线模式下保持 `guest == 0`。[PracticePartner](native/ride/practice_partner.gd) 从快照和玩家制动、复位意图生成第二路普通输入，经 Inputs 与 RideControls 进入车体。原 tests/pilot.gd 的路线算法迁至 [RidingLine](native/ride/riding_line.gd)，供 AI 和回放共用。改路线时同时检查 [ParkLayout](native/levels/park_layout.gd) 和门序判定。
- 下一步建议针对真实玩家练习压弯的难点，加入按赛段重复练习与按键时机引导。当前的理想输入回放无法证明新手能独立过弯。跨平台实体双机、手柄实机和公网尚未验证。暂不进入 V0.5。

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
