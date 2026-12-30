# BigBike 开发交接

## V0.5-01 林间桥主线原型

开发基线为 `d65980d`，沿用协议 5 和现有构建号，本次交付为源码原型。主页切换到林间桥后再选模式，或直接启动[关卡场景](native/levels/forest_bridge/forest_bridge.tscn)。离线选择任意腿位，另一侧由 AI 控制。双人需要相同源码和地图。

- [主线配置](native/levels/forest_bridge/forest_route.gd)定义七段道路，复用 TrailRoad、TrailProgress 和房主权威物理。[场景装饰](native/levels/forest_bridge/forest_scenery.gd)只负责显示。记录、里程与复测命令见[本轮验证](docs/qa/V0.5-01.md)。
- Windows 已通过左右腿离线回放、六处复位、林间桥同机双进程断线回座与完赛、原训练场双进程回归。旧松岭配置固定样本仍失败，未修改校验标准。Windows 与 Mac 实体互联、实体手柄、真人首通仍待测。
- 下一步先试玩弯道、坡度和重试距离，记录难点。V0.5-02 再接入房主同步木闸与断桥捷径。

## 上一阶段 V0.4.2

**本轮交付**　[联机稳定性](docs/qa/V0.4.1-05.md)与[双路线测试山路](docs/qa/V0.4.2-05.md)。Mac 已跑 24 组自动回归、双路线 AI 与 ENet。两端使用同一构建和路线参数。`--bb-route=ridge` 走主线引导，`--bb-route=cut` 走捷径引导。无参数仍为松岭。日志在 `builds/network-041-20261230-105920/`。

**下一步**　先按本次提交核对 Windows CI，补 Windows 与 Mac 四组实体互联和手柄实测。Windows 旧相位超限未确定根因，见[相位诊断](docs/qa/V0.4.1-01.md)。补测山路在不同帧率和窗口下的引导与接缝，继续跟进跨平台实测。

**入口**　[路网](native/levels/trail_route.gd)、[测试路线](native/levels/fork_trial.gd)、[进度](native/ride/trail_progress.gd)、[配对日志工具](tools/compare_pair.py)。阶段记录按编号存于 docs/qa。下方历史数据属于上一版。

**开发基线**　`8f82530` → 工作区 `0.4.2-05` · 协议 5 · Godot 4.5.1 Standard。构建号来自 [desktop-version.txt](tools/desktop-version.txt)。源码直跑使用开发标识，跨机核对修订与实际导出包。开始工作前按 [AGENTS.md](AGENTS.md) 重新检查 PR 和分支。版本历史见 [CHANGELOG](CHANGELOG.md)，任务状态见[清单](BigBike-开发清单.md)。

## 联机配置修复

基线 `d65980d` 的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52671187430) 两轮双进程通过，随后松岭固定样本失败。已将[房间配置](native/net/ride_config.gd)和[路网](native/levels/trail_route.gd)统一到[公共编码](native/net/config_encoding.gd)。两台电脑需同时更新，即使构建号相同也不能混用旧版。见[三组固定样本](docs/qa/V0.4.1-02.md)和[山路多帧率回放](docs/qa/V0.4.2-05.md)。Mac 24 组回归与 30/60/144 FPS 对照通过。松岭双进程互换房主全程通过，四组相位检查最大原始差 0.003008 rad。山路 `--route ridge` 与 `--route cut` 均通过双进程复位、断线回座、合流和单次结算。日志在 `builds/compat-pr2.7Tubb0jm/`，提交后按 SHA 核对 Windows CI。

## 从仓库根目录复测

将 `GODOT` 设为 Godot 4.5.1 Standard 可执行文件的绝对路径。源码回归先导入资源。以下命令在新终端执行，将临时目录放在仓库内，导出时需使用匹配模板。

```sh
mkdir -p "$PWD/builds"
export TMPDIR="$(mktemp -d "$PWD/builds/qa.XXXXXXXX")"
python3 tools/test_physics.py
python3 tools/test_lan.py --app "$GODOT" --project native --finish
```

macOS 如需复测基线导出包，在同一终端继续执行。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.4.2-05 Release both
python3 tools/test_lan.py --app "$BB_OUT/0.4.2-05/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
```

Windows 对应的 PowerShell 命令如下。仅做源码验证可停在两项 Python 回归之后。

```powershell
$work = New-Item -ItemType Directory -Force -Path (Join-Path $PWD ("builds/qa-" + [guid]::NewGuid()))
$env:TMPDIR = $work.FullName
$env:BB_OUT = Join-Path $work.FullName "out"
python tools/test_physics.py
python tools/test_lan.py --app "$env:GODOT" --project native --finish
./tools/build.ps1 0.4.2-05 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.4.2-05/Release/windows/BigBike.exe" --finish
```

## 历史证据与缺口 · 0.4.0-10

| 范围 | 基线记录 |
| --- | --- |
| macOS | 17 组回归、30/60/144 FPS 回放通过。同机 ENet 四种角色组合通过，互换房主各完赛一次，均只结算一次。 |
| Windows | 上述 CI 重跑通过。保留首次失败，仍需重复采样。 |
| 领骑提示 | [回放](native/tests/turn_guide.gd)用 100 / 200 ms 操作采样、互换腿位，四组均通过 24 道门。单进程，未模拟真人反应与网络延迟。 |
| 实体设备 | Windows 与 Mac 两机四种组合、实体手柄、真人新手试玩、两个不同外网均待验证。提交验收时分别记录。 |

本机已有 `builds/0.4.0-10/Release/` 下的 `验收与交接.md`、`physics.log`、`lan.log`、两端 manifest、压缩包及 SHA256SUMS。截图在 `builds/guide-01/`。这些目录未随 Git 分发。macOS 包本地签名，未公证。

## 修改入口与边界

- **联网**　房主权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。联机全程测试当前使用默认训练场。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
