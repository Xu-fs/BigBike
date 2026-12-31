# BigBike 开发交接

## 当前交付 · 0.6.0-server1

基线 `1245d6f`，本轮各步及提交前核对均无开放 PR。Godot 4.5.1，协议 12，林间桥 v4。双方桌面端与服务端使用同一构建。上一版 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52942201608) 通过。本轮提交和 Windows CI 用最终 main SHA 核对。

- [分段再挑战](docs/qa/V0.5.1-03.md)已完成。林间桥结算时 T / Y 从 CP04 练到 CP06，Enter / A 整关。联机选择一致才开始，再按撤销。分段失败后可以重新选路，不写全程成绩与进度。[低速预告](docs/qa/V0.5.1-04.md)仅改断桥提示。[换腿和关闭提示](docs/qa/V0.5.1-05.md)同机通过，真人自愿重玩待测。
- [专用服](native/server/forest_server.gd)和局域网共用 Session。服务端每席单独校时、接收输入和回座，只有一辆权威车。[房间目录](tools/room_service.py)一房一进程，按[使用说明](native/README.md#本机私房)启用。回环默认 ENet，另有[加密演练](docs/qa/V0.6-03.md)。默认 30 Hz，[开销对照](docs/qa/V0.6-04.md)保留 20 Hz 实验档。
- **下一步从 [V0.6-05](docs/qa/V0.6-05.md) 的外网前置条件继续**。当前邀请和专用服固定监听本机，不能跨电脑使用。需要已授权的测试服、受信任的地址和证书、明确的端口和两台不同外网的 Windows/Mac。先在隔离环境接入真实地址、验证凭据过期和服务重启，再安排双方互换建房、换腿及断线续骑。实体双机、真实手柄、真人首通和 Linux 二进制启动未验证。
- 本机证据位于 `builds/retry.uYo0TQif/`。最终 `physics-final.log` 33 组回归、24 组帧率对照通过。`final-pine.log` 松岭通过。`pair12-final.log` 一服双客户端林间桥 14925 帧，两次回座和一次共同复位后唯一结算，`compare.json` 的 2185 个共同采样帧来源相位一致。`rooms-b.log` 和 `tls-b.log` 两房隔离与回收通过。首次故障及修复见各步 QA。
- `out/0.6.0-server1/Release/` 有 Windows 与 Mac ZIP、Linux 服务端 tar.gz 和 SHA256SUMS，三份源码摘要均为 `3343fad69c9572d9e9a8508692138208f502d306aef67a3485931612f5461d7b`。Mac 本地签名未公证，导出包 `app-retry.log` 通过。Windows、Linux 交叉导出。Mac 引擎加载导出 PCK，`deploy-final.log` 已验证 dev → 导出版本 → dev 回退。产物与运行日志不提交。

## 限时接力

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主或专用服 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。

历史交付、首次失败与修复见[更新日志](CHANGELOG.md)和[上一版交接](https://github.com/p1ggy929/BigBike/blob/1245d6f/BigBike_HANDOFF.md)。以下复测命令对应当前构建。

## 从仓库根目录复测

将 `GODOT` 设为 Godot 4.5.1 Standard 可执行文件的绝对路径。源码回归先导入资源。以下命令在新终端执行，将临时目录放在仓库内，导出时需使用匹配模板。

```sh
mkdir -p "$PWD/builds"
export TMPDIR="$(mktemp -d "$PWD/builds/qa.XXXXXXXX")"
export BB_QA_DIR="$TMPDIR" HOME="$TMPDIR/home"
mkdir -p "$HOME"
python3 tools/test_physics.py
# 可选，打开原生窗口，截图保存到 BB_QA_DIR
"$GODOT" --path native --fixed-fps 60 --resolution 1280x720 --log-file "$TMPDIR/relay.log" --script res://tests/relay.gd
"$GODOT" --path native --fixed-fps 60 --resolution 1280x720 --log-file "$TMPDIR/experience.log" --script res://tests/ride_experience.gd
python3 tools/test_lan.py --app "$GODOT" --project native --finish
python3 tools/test_lan.py --app "$GODOT" --project native --route forest
python3 tools/test_lan.py --app "$GODOT" --project native --route forest-jump
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --retry-only
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --dedicated --finish --pair-dir "$TMPDIR/pair"
python3 tools/compare_pair.py "$TMPDIR/pair/one.log" "$TMPDIR/pair/two.log" --dedicated --first-leg right
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --rooms --secure
```

macOS 如需复测基线导出包，在同一终端继续执行。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.6.0-server1 Release both
tools/build.sh 0.6.0-server1 Release linux
python3 tools/test_lan.py --app "$BB_OUT/0.6.0-server1/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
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
./tools/build.ps1 0.6.0-server1 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.6.0-server1/Release/windows/BigBike.exe" --finish
```

## 修改入口与边界

- **联网**　房主或专用服权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
