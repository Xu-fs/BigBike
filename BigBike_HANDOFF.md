# BigBike 开发交接

## 当前交付 · 0.5.0-03

本轮从 main 的 `c65eae5` 开始，开工时无开放 PR。Godot 4.5.1 Standard，**两端使用协议 9**。上一版 [30e8f58 的 Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52905157667) 已通过 Debug、Release 与物理回放。本轮推送后按新提交 SHA 查 [Windows CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

- **操作**　保留 [1.5 秒换脚和 0.7 秒补救](#限时接力)。[踏板标记](native/pedal_marker.gd)和[教学](native/ride/ride_coach.gd)提示踩踏、松脚、合刹和卸载，熟练后淡出，连续失误再显示。离线选右脚时，超时回到检查点后需按下再松开空格或 RT 才让 AI 重新起步，避免反复自动摔车。
- **运行与结算**　[房间](native/session.gd)压缩高频山路快照，修复同帧完赛、迟到包和重复结算。[关卡](native/ride/course_run.gd)保留复位前的有效踩踏和最长交替。实际复位计共同重试，暂停与重连不计。[HUD](native/hud.gd)复用弯道预测。详见 [V0.5-03 验收与首次失败记录](docs/qa/V0.5-03.md)。
- **本机证据**　`builds/ride-flow.bop41sWw/` 下的 `final-physics.log` 有 32 组回归和 24 组帧率对照。Mac 同机双进程松岭与林间桥两条路线均通过，见 `finish.log`、`forest2.log`、`jump.log`。Mac 导出包通过接力、终点和重赛专项。窗口截图见[本机踏板](docs/qa/v05/pedal.png)和[结算样本](docs/qa/v05/team.png)。
- **试玩包**　`builds/ride-flow.bop41sWw/out/0.5.0-03/Release/` 内有 macOS、Windows 两个 ZIP 和 SHA256SUMS。Mac 本地签名未公证，Windows 为交叉导出，解压后保持 EXE 和 PCK 同目录。构建产物不入 Git，其他电脑按[复测命令](#从仓库根目录复测)导出。
- **下一步**　按[手册 V0.5-04](BigBike-双平台开发Prompt手册.md#v05)采集分段停滞、失误原因和各检查点重试，保留本轮双路线数据作对照。实体 Windows 和 Mac 交换房主与腿位，复测补踩、超时、重连和结算。客机输入按房主收到并应用的物理帧判定，延迟会缩短实际补救时间。实体双机、真实外网、实体手柄、真人教学体验和低配机性能待验。

## 限时接力

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。

历史交付、首次失败与修复见[更新日志](CHANGELOG.md)和[上一版交接](https://github.com/p1ggy929/BigBike/blob/c65eae5/BigBike_HANDOFF.md)。以下复测命令对应当前构建。

## 从仓库根目录复测

将 `GODOT` 设为 Godot 4.5.1 Standard 可执行文件的绝对路径。源码回归先导入资源。以下命令在新终端执行，将临时目录放在仓库内，导出时需使用匹配模板。

```sh
mkdir -p "$PWD/builds"
export TMPDIR="$(mktemp -d "$PWD/builds/qa.XXXXXXXX")"
export BB_QA_DIR="$TMPDIR"
python3 tools/test_physics.py
# 可选，打开原生窗口，截图保存到 BB_QA_DIR
"$GODOT" --path native --fixed-fps 60 --resolution 1280x720 --log-file "$TMPDIR/relay.log" --script res://tests/relay.gd
"$GODOT" --path native --fixed-fps 60 --resolution 1280x720 --log-file "$TMPDIR/experience.log" --script res://tests/ride_experience.gd
python3 tools/test_lan.py --app "$GODOT" --project native --finish
python3 tools/test_lan.py --app "$GODOT" --project native --route forest
python3 tools/test_lan.py --app "$GODOT" --project native --route forest-jump
```

macOS 如需复测基线导出包，在同一终端继续执行。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.5.0-03 Release both
python3 tools/test_lan.py --app "$BB_OUT/0.5.0-03/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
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
./tools/build.ps1 0.5.0-03 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.5.0-03/Release/windows/BigBike.exe" --finish
```

## 修改入口与边界

- **联网**　房主权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
