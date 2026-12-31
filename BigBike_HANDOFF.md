# BigBike 开发交接

## 当前交付 · 0.5.1-review1

基线 `2805062`，开工无开放 PR。Godot 4.5.1，协议 10，林间桥 v4，两端同时更新。保留 1.5 秒换脚和 0.7 秒补救。

- [首关节奏](docs/qa/V0.5-04.md)与[完整冒险](docs/qa/V0.5-05.md)完成自动回放，两条路线均验证六处复位与两次回座。真人首通、跨机、实体手柄与外网待测。
- [信号](docs/qa/V0.5.1-01.md)与[可选木闸接力](docs/qa/V0.5.1-02.md)已接入。1 / 2 / 3 发信号，Q 回应，F4 隐藏。CP04 合刹后松刹连续轮踩四脚，可提前开闸。
- **下次从 [V0.5.1-03](docs/qa/V0.5.1-03.md) 继续**。已做分段复盘和建议。接着扩展 Session 的 quick_replay、_rematch 和 HUD 结算选择，让双方确认重试当前挑战或整关。保留失败后重新选路，隔离分段练习与全程存档，测试拒绝、倒计时掉线及连续重试。之后再做 V0.5.1-04。
- 本机 `builds/adventure.mf78wnmj/` 的 `rebuilt-physics.log` 通过 32 组回归和 24 组帧率对照。首次导出包断桥专项只踩三脚，调整激活期领骑速度后重建，`final-gate.log` 验证开闸回座与唯一结算。最终两平台 ZIP 在 `final/0.5.1-review1/Release/`。Mac 本地签名未公证，Windows 交叉导出。按提交 SHA 查 Windows CI。

## 限时接力

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。

历史交付、首次失败与修复见[更新日志](CHANGELOG.md)和[上一版交接](https://github.com/p1ggy929/BigBike/blob/2805062/BigBike_HANDOFF.md)。以下复测命令对应当前构建。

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
tools/build.sh 0.5.1-review1 Release both
python3 tools/test_lan.py --app "$BB_OUT/0.5.1-review1/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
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
./tools/build.ps1 0.5.1-review1 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.5.1-review1/Release/windows/BigBike.exe" --finish
```

## 修改入口与边界

- **联网**　房主权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
