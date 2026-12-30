# BigBike 开发交接

## V0.5-02 林间桥木闸与双路线

基线 `aa0ab51`（[PR #2](https://github.com/p1ggy929/BigBike/pull/2)）。本轮构建 `0.5.0-02`，协议 6，Godot 4.5.1 Standard。旧松岭样本已修复，前版 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52716846228) 通过。当前提交另按 SHA 检查 Windows CI。开始工作前按 [AGENTS.md](AGENTS.md) 检查分支和 PR。见[清单](BigBike-开发清单.md)、[版本历史](CHANGELOG.md)和[本步验收](docs/qa/V0.5-02.md)。

- **玩法**　从松岭首页切到林间桥。过木闸后左转走缓坡，直行走断桥。练习准备页可切换 AI 的推荐路线。实际入弯决定 CP05，复位保留分支，CP06 合流。两条路线共用本版林间桥练习纪录。
- **代码**　[路线](native/levels/forest_bridge/forest_route.gd)和[装饰](native/levels/forest_bridge/forest_scenery.gd)一起调整。房主在 [CourseRun](native/ride/course_run.gd) 更新[木闸](native/levels/forest_bridge/timber_gate.gd)，[Session](native/session.gd) 发送相位。不要用客机本地计时驱动闸门。断桥沿负 Z 方向，改朝向时需同步修改落地点的前轮判定。
- **复测**　Mac 自动回归、两条路线的 ENet 双进程和导出证据保存在 `builds/forest502.XfJoJmaM/`。双端需要相同修订和构建。Windows 和 Mac 的四组[实体互联](docs/qa/V0.4.1-05.md)、真人首通及实体手柄尚待测试。[历史曲柄相位超限](docs/qa/V0.4.1-01.md)根因仍未确认。
- **下一步**　按[手册](BigBike-双平台开发Prompt手册.md#v05)做 V0.5-03。将轮踩、松脚、制动、卸载分阶段引入，保留关闭提示的选择。两端共同结算应使用房主的累计骑行时间、最长连续交替及共同重试次数。现有 `split_ticks` 仅在房主端记录，离线练习会显示分段。

## 从仓库根目录复测

将 `GODOT` 设为 Godot 4.5.1 Standard 可执行文件的绝对路径。源码回归先导入资源。以下命令在新终端执行，将临时目录放在仓库内，导出时需使用匹配模板。

```sh
mkdir -p "$PWD/builds"
export TMPDIR="$(mktemp -d "$PWD/builds/qa.XXXXXXXX")"
python3 tools/test_physics.py
python3 tools/test_lan.py --app "$GODOT" --project native --finish
python3 tools/test_lan.py --app "$GODOT" --project native --route forest
python3 tools/test_lan.py --app "$GODOT" --project native --route forest-jump
```

macOS 如需复测基线导出包，在同一终端继续执行。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.5.0-02 Release both
python3 tools/test_lan.py --app "$BB_OUT/0.5.0-02/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
```

Windows 对应的 PowerShell 命令如下。仅做源码验证可停在两项 Python 回归之后。

```powershell
$work = New-Item -ItemType Directory -Force -Path (Join-Path $PWD ("builds/qa-" + [guid]::NewGuid()))
$env:TMPDIR = $work.FullName
$env:BB_OUT = Join-Path $work.FullName "out"
python tools/test_physics.py
python tools/test_lan.py --app "$env:GODOT" --project native --finish
python tools/test_lan.py --app "$env:GODOT" --project native --route forest
python tools/test_lan.py --app "$env:GODOT" --project native --route forest-jump
./tools/build.ps1 0.5.0-02 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.5.0-02/Release/windows/BigBike.exe" --finish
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
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
