# BigBike 开发交接

## 当前交付 · 0.7.0-field1

从 `c8240f94280fd84b2b23707b2714afcdbc420764` 继续，Godot 4.5.1 Standard，协议 12，林间桥 v4、雾岭栈道 v1。上版 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52988622454) 已通过。本轮各编号开始前和提交前均未查到开放 PR，main 基线未漂移。所有步骤合并为一次交付，最终 SHA 与本轮 CI 请按 GitHub 上的 main 核对。

### 下一步从 V0.8-02 开始

先按 [AGENTS.md](AGENTS.md) 检查分支、远端、PR 和前一轮 CI。阅读[清单](BigBike-开发清单.md)与[手册 V0.8](BigBike-双平台开发Prompt手册.md#v08)。选图页已有松岭、林间桥和雾岭栈道。两端目前手动选择同图后建房，整关完成会提示下一关，练习可直接进第二关。尚无双人同步换关和跨会话解锁。

1. 在 [Session](native/session.gd) 和 [HUD](native/hud.gd) 接入[关卡目录](native/levels/catalog.gd)。由权威端发起选关并校验关卡版本与配置摘要，双方确认、加载就绪后才倒数。现有入口直接切换场景会释放 Session，先解决切图时的连接生命周期。旧关卡消息不能写入新局。测试冲突选择、慢加载、超时、取消和重复结算。调整 RPC 或快照时同步更新协议、握手和回归用例。
2. [第二关](docs/qa/V0.8-01.md)允许训练和局域网自由选图，私房仍仅支持林间桥。先在同机 ENet 跑连续两关，再处理独立服务进程切关。后续 V0.8-03 单独设计合作存档，不从 progress.json 推断通关。
3. [V0.6-05](docs/qa/V0.6-05.md) 的真实双外网仍待授权测试网关、受信证书和分处不同外网的 Windows 与 Mac。使用 [field_client.py](tools/field_client.py) 轮流建房、换腿、短断与超时、恢复 LAN，交换过滤后的 pair.log。服务仍只监听本机，不直接对外开放。Windows 实机、实体手柄、真人首通、听感和低配机帧时间待补。Linux 仅交叉导出，未启动 Linux 二进制。

### 改动与证据

本机证据目录为 `builds/field.4LK3EjTP/`，日志与压缩包留在本机。首次失败、处理和复测分别见各编号 QA。

- **房间**　[私房](native/net/private_rooms.gd)支持受信域名与 CA，HTTPS 和 WSS 同域，重连沿用地址。目录可指定有限的回环房间端口。Mac 的 `field-b.log` 和 `field-result.json` 显示双房隔离、超时旧凭据拒绝、CP01 共同复位后全程 14896 帧，2159 个共同采样帧曲柄来源角差为零。`tls-final.log` 验证邀请过期、在场保留及空房回收。未跨公网。
- **表现**　[Blender 与 GLB](docs/qa/V0.7-01.md)位于 assets/mtb，运行时继续使用程序化几何。[动作](docs/qa/V0.7-02.md)6,819 个姿态样本，手脚锚点最大偏差 0 m。[混音](docs/qa/V0.7-03.md)和[帧时间](docs/qa/V0.7-04.md)均已实测。Mac M5、1080p 均衡档约 120 fps，60 秒帧 P95 为 8.514 ms，Metal GPU 计时不可用。
- **操作**　[桌面验收](docs/qa/V0.7-05.md)覆盖 F6 音量、镜头、画质、窗口、全屏和改键。改键在大厅或暂停时操作。键盘和音画分别写 keyboard.cfg、presentation.cfg。自动测试与现场采集通过 [profile_path.gd](native/ride/profile_path.gd) 隔离。`mixed-a.log` 同机流畅与精细双窗口静音跑完断桥 13566 帧，结算一次。
- **回归**　`physics-final.log` 通过 36 组及 24 组帧率对照。`lan-final.log` 双房主完赛、危险补踩、共同摔车和恢复通过。雾岭栈道 `ridge-a.log` 源码 2298 帧，`app-mist.log` Mac 导出包 2297 帧，均经过共同复位、回座、唯一结算和再挑战。
- **包**　`out/0.7.0-field1/Release/` 含 Windows 和 Mac ZIP、Linux 服务端 tar.gz 与 SHA256SUMS。三端 manifest 的 source_sha256 同为 `a272251d642446da868fac6e850dce97582e803cfb135110c0a9bfac3c8b82e1`，三包校验通过。Mac 本地签名未公证。Mac 引擎加载 Linux 导出 PCK，`deploy-final.log` 的 dev → 0.7.0-field1 → dev 回退通过。

## 限时接力

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主或专用服 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。

历史交付、首次失败与修复见[更新日志](CHANGELOG.md)和[上一版交接](https://github.com/p1ggy929/BigBike/blob/c8240f9/BigBike_HANDOFF.md)。以下复测命令对应当前构建。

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
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --rooms --secure --finish --pair-dir "$TMPDIR/secure-pair"
python3 tools/compare_pair.py "$TMPDIR/secure-pair/one.log" "$TMPDIR/secure-pair/two.log" --dedicated --first-leg left
python3 tools/test_lan.py --app "$GODOT" --project native --route forest-jump --mixed-quality --capture-dir "$TMPDIR/mixed"
python3 tools/test_lan.py --app "$GODOT" --project native --route mist
```

macOS 如需复测基线导出包，在同一终端继续执行。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.7.0-field1 Release both
tools/build.sh 0.7.0-field1 Release linux
python3 tools/test_lan.py --app "$BB_OUT/0.7.0-field1/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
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
python tools/test_lan.py --app "$env:GODOT" --project native --route mist
./tools/build.ps1 0.7.0-field1 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.7.0-field1/Release/windows/BigBike.exe" --finish
```

## 修改入口与边界

- **联网**　房主或专用服权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁，测试用隔离目录，避免多个实例同时写同一存档。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
