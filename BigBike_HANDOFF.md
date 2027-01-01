# BigBike 开发交接

## 当前交付 · 0.8.0-coop1

Godot 4.5.1 Standard，协议 14，林间桥 v4、雾岭栈道 v1。起点 a8f18fe 的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/53091097784) 通过。[PR #6](https://github.com/p1ggy929/BigBike/pull/6) 的 856a292 与主线有 15 处冲突，已解决并保留双亲合并 9803575，见[档案验收](docs/qa/ride-foundation.md)。本轮合并与 V0.8 开发一次推送。接手先按 [AGENTS.md](AGENTS.md) 核对远端 HEAD、开放 PR 和本次提交的 Windows CI。

### 下一步从 V0.9-01 开始

对照[开发清单](BigBike-开发清单.md)和[手册 V0.9](BigBike-双平台开发Prompt手册.md#v09)建立桌面性能基线。Windows 和 macOS 分别采集编辑器与 Release，固定输入、分辨率和画质，覆盖松岭、林间桥、雾岭、换关、重连。记录 CPU、GPU、帧时间、物理、内存、加载耗时与中位数、P95、P99。下面的无窗口加载测量只覆盖部分路径。

### 本轮改动与证据

- [同步换关](docs/qa/V0.8-02.md)　完成后双方按 N 或手柄 X 选另一关，再按撤回。由[换关节点](native/net/level_transfer.gd)等待双方就绪，超时 15 秒回退，Esc 或 B 可取消。专服保持原房间，林间桥私房切到雾岭后，新加入者需先选雾岭。
- [合作存档](docs/qa/V0.8-03.md)　大厅默认从起点出发。两人均选续关并核对地图、分支与检查点后再准备。续骑不计整关最佳。
- [加载测量](docs/qa/V0.8-04.md)　缓存静态几何后，同机无窗口单进程林间桥首次加载 826 → 763 ms，回切 606 → 158 ms。
- [跨会话验收](docs/qa/V0.8-05.md)　源码与 Mac 导出应用通过换房主、拒绝续关、损坏恢复和断线回座。同机 ENet 两条路线与独立服务连续过关，HTTPS/WSS 双私房隔离通过。停踩显示修复后四组在原 850 ms 检查点通过。日志位于本机 builds/coop.vMKOutlT/。
- **构建**　该目录的 out/0.8.0-coop1/Release/ 含 Windows、macOS ZIP 和 Linux 服务端 tar.gz。SHA256SUMS 校验通过，三份 manifest 的 source_sha256 同为 c7050b4b2837aaca3a2dacc79ebe95e2720dc389d6efe283649d9fee8e0a40ec。Mac 本地签名校验通过，未公证。用 macOS 引擎运行 Linux 服务端 PCK，deploy.log 验证 dev → 0.8.0-coop1 → dev。构建未入库。
- **待补验收**　Windows 原生、Linux 服务端二进制、实体 Windows 与 Mac 双机、手柄和真人重玩未测。使用同版应用互换房主与左右腿，按 V0.8-05 重走两关及恢复流程。真实外网需授权服务器、可信证书和两个独立网络。

## 限时接力

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主或专用服 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。

历史交付、首次失败与修复见[更新日志](CHANGELOG.md)和[上一版交接](https://github.com/p1ggy929/BigBike/blob/a8f18fe/BigBike_HANDOFF.md)。以下复测命令对应当前构建。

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
python3 tools/test_lan.py --app "$GODOT" --project native --foundation-only --pair-dir "$TMPDIR/archives"
python3 tools/test_lan.py --app "$GODOT" --project native --transfer-only
python3 tools/test_lan.py --app "$GODOT" --project native --resume-only
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --clean-ride --campaign
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --dedicated --finish --campaign --pair-dir "$TMPDIR/campaign"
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
tools/build.sh 0.8.0-coop1 Release both
tools/build.sh 0.8.0-coop1 Release linux
python3 tools/test_lan.py --app "$BB_OUT/0.8.0-coop1/Release/macos/BigBike.app/Contents/MacOS/BigBike" --finish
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
./tools/build.ps1 0.8.0-coop1 Release windows
python tools/test_lan.py --app "$env:BB_OUT/0.8.0-coop1/Release/windows/BigBike.exe" --finish
```

## 修改入口与边界

- **联网**　房主或专用服权威，物理 60 Hz，快照 30 Hz，播放缓冲 50 ms。[握手](native/session.gd)校验协议、构建、赛道和物理参数。短断卸力，持续失联暂停，同一客户端 30 秒内可尝试回座，双方重新准备。
- **玩法**　[控制映射](native/ride/ride_controls.gd)把输入交给[车辆](native/physics/bike.gd)和[曲柄](native/physics/crank.gd)。[松岭配置](native/levels/pine_ridge.tres)默认每圈 12 门，CP03 和终点的纵向坐标为 57、100 米，绕圈路程另算。[关卡状态](native/ride/course_run.gd)负责复位、过门与结算。
- **引导与练习**　[转向提示](native/turn_guide.gd)和[地图](native/course_map.gd)只读。改路线时联查 [AI](native/ride/practice_partner.gd)、[行车线](native/ride/riding_line.gd)、专项和测试驾驶器。`--finish` 走训练场，两条林间桥路线分别用 `--route` 复测。
- **存档**　旧 progress.json 原样保留，last-ride.json 存最新摘要，ride-history 保存骑行记录。[合作进度](native/ride/coop_progress.gd)使用 user://coop-v1.json 与 .bak。practice-v1.json、改键和音画为个人数据。每个测试进程使用独立档案目录，避免并发写同一文件。见[模块说明](native/README.md#调整赛道与扩展模块)。
