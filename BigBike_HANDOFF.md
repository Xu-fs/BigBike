# BigBike 开发交接

## 2027-01-01 15:04 · B10 Windows 本地验收通过

**B01～B09 和 B10 本地验收已完成。** 最终 Windows 包的松岭测试以退出码 0 完成，交换房主后各通过 24 道门，双方每局各归档一次。两局独立运行 `compare_pair.py --foundation` 均返回 `matching_finish=true`。下一步进入 C 的教学设计，macOS 原生与实体跨端复核继续开放。见[设计](docs/superpowers/specs/2026-12-31-ride-foundation-design.md)、[实施计划](docs/superpowers/plans/2026-12-31-ride-foundation.md)及[实测记录](docs/qa/ride-foundation.md#最终-windows-包串行复测)。

### 工作区与可用构建

- B 交付基线为 `c65eae5`，单独提交在本地 `feature/forest-environment`。用户自行推送并创建 PR。B 独立使用协议 1009，验收时的 origin/main 为 `a8f18fe`，当时无开放 PR。已有 `.agents/` 和本地测试证据保留在工作区。
- 最终包只取 `builds/b-stage/release-b/` 下的 `BigBike-0.5.0-b1-Windows.zip` 和 `0.5.0-b1/Release/macos/BigBike.zip`。同名标签的 `exports/`、`verified/` 是中间版本。最终两端 manifest 和本地源码摘要均为 `e5c78546f05fc64fe2abb65fd7d5f887d7878dfbda4d73248f7b9697ec6de036`。ZIP 完整性已核对，Mac 仅交叉导出。
- 双方必须用同一构建。最终包与协议 8 旧包互换房主，两个方向均在开骑前提示版本不匹配。此前中间包与协议 10 的对照出现 Session RPC 校验失败、超时或中断。

### 验收证据及遗留

- 源码完成 41 个脚本、24 组帧率对照、松岭双向完赛、成绩、断线回座、邮箱、断桥及缓坡。缓坡前两次分别出现保护暂停和湿木桥额外复位，完全串行时通过，5680 条连续事件、1244 个样本。额外复位原因未证实。保留原判据，长测逐项串行。以上矩阵在最后一次测试驱动和观察器修正前完成。
- 旧 Windows 包在第四组预热时超时。发现测试状态文件有空读，已改为临时文件写完后替换。预热探针从 487 次读取中 399 次空串降到 407 次中 0 次。另修复重赛再回座时观察计数和晚到重复结算的识别。细节见 `builds/b-stage/10-report.md`。
- **最终 Windows 包**的全程通过证据在 `builds/qa-b-71271673-f76c-4d21-9eb1-e0a4c428e59f/`。归档专项见 `builds/qa-b-6fec74d3-4220-4545-856d-fd11ca547475/foundation-only.log`，同目录的全程日志是此前人工中断。恢复后的首轮在第四组相位断言失败，观测有约 300 毫秒停顿，原因未确定。随后按原判据串行复测，四组相位均为 6.96/6.96。两轮记录均保留。
- 仍缺 Mac 原生运行、实体双机四种组合、真实外网及低配设备证据。V0.5-03 仍开放，C 尚未启动。

### 从仓库根目录复测最终 Windows 包

另建隔离目录保存全程日志与相位轨迹。

```powershell
. ./builds/b-stage/qa.ps1
New-RideQaDirectory
$exe = (Resolve-Path 'builds/b-stage/release-b/0.5.0-b1/Release/windows/BigBike.exe').Path
python -u tools/test_lan.py --app $exe --finish --phase-trace "$env:BB_QA_DIR/phase.jsonl" --pair-dir "$env:BB_QA_DIR/finish" *> "$env:BB_QA_DIR/finish.log"
$LASTEXITCODE
Get-Content "$env:BB_QA_DIR/finish.log" -Tail 12
```

确认退出码 0、两位房主各一次归档和两端逐局日志一致。若 native 有新修改，需用新的 BB_OUT 重新构建并核对摘要。

## 本地验收 · 0.5.0-b1

基线 `c65eae5`，当前分支 `feature/forest-environment`。源码构建号为 `dev`，导出使用本地 QA 标签 `0.5.0-b1`。双方须同构建、同配置、独立协议 1009。保留接力规则版本 2。旧包不能与本版混联，RPC 表不一致时可能先超时，不能承诺一定出现版本提示。

- [RideEvents](native/ride/ride_events.gd) 按局编号、连续记账，[RideSync](native/net/ride_sync.gd) 分开发送可靠统计与 5 Hz 轨迹。[RideRecorder](native/ride/ride_recorder.gd) 只累计经确认的进度。重生和回座沿用同一局，重赛换号。
- Windows 同机双进程已验证客机补踩一次，双方各只记录一次完赛，个人救车增量分别为房主 0、客机 1。重赛再回座时客机房间计数清零，已修复观察器扣除旧基数导致的日志误报。这两局使用终点夹具。松岭全程、林间桥、导出及失败重测另见[实测记录](docs/qa/ride-foundation.md)。
- 继续补 macOS 原生运行和 [Windows 与 Mac 实体双机](docs/qa/V0.4.1-05.md)。尚未验证真实外网。V0.5-03 仍开放，教学与完整合作结算待基础阶段验收后推进。

## 历史交付 · 0.5.0-relay1

玩法提交 [64651d0](https://github.com/p1ggy929/BigBike/commit/64651d0)，最新源码 [30e8f58](https://github.com/p1ggy929/BigBike/commit/30e8f58) 已同步到 main。交接时无开放 PR。两台电脑都要用协议 8。左脚起步，1.5 秒未接力就侧倾，红条出现后还有 0.7 秒补踩，错过则共同摔车并回检查点。具体判定、例外和修改入口见[限时接力](#限时接力)。

- **试玩包**　本机目录 `builds/cadence.JKXwTRUx/final/0.5.0-relay1/Release/`。Mac 打开 `macos/BigBike.app`，Windows 解压 `BigBike-0.5.0-relay1-Windows.zip` 后保留同目录的 EXE 与 PCK。两包通过 ZIP 校验，manifest 源码摘要与 30e8f58 一致。构建产物不入 Git，其他电脑可按[复测命令](#从仓库根目录复测)重新导出。
- **最终复测**　Mac 32 组回归、24 组帧率对照及源码双进程 `--finish` 全通过。Mac Release 已验证延迟读取、建房、客机补救与共同摔车。本机 `builds/cadence.JKXwTRUx/` 下见 `final-physics.log`、`final-lan.log`、`final-app-mail.log`、`relay.png`。
- **接手先查**　[30e8f58 的 Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52905157667) 已通过 Debug，交接时 Release 仍在执行，物理回放待核对。此次仅更新交接，不会另触发 Windows CI。下一步用实体 Windows 和 Mac 互换房主及腿位，先补踩再故意超时，核对双方跌落数、检查点与延迟感受。未做实体跨端和外网验收。

## 联机测试命令读取

- 基线 `64651d0` 的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/runs/52904576786) 在 Debug 四组换位后，取消连接再建房时仍停留在首页，最后看到序号 96，日志缺少对应建房事件。未进入接力专项、Release 和物理步骤。首次失败缺少命令名和读取结果，无法确认 Windows 根因。
- Mac 给 [测试驱动](native/test_driver.gd) 投递空文件后补写建房命令，旧版确认序号却留在首页。现在只在拿到非空内容后消费序号，并记录最近命令名和延迟读取次数。仅影响 `--bb-test`。按下方环境设置运行 `python3 tools/test_lan.py --app "$GODOT" --project native --mailbox-only`，验证取消连接、空读不前进、原序号建房、双人补救和共同摔车。Mac 通过，首次失败与复测见本机 `builds/cadence.JKXwTRUx/mail-before.log`、`mail-final.log`。常规联机验收时限与断言不变。按修复提交 SHA 另查 Windows。
- 另在 `64651d0` 跑完 Mac 源码 `--route forest-jump`，双进程复位、重连、终点分段、唯一结算和重赛通过，720 个共同物理帧的木闸信号一致（`forest-jump.log`）。

## 限时接力

基线 `8bd2f11`（PR #5 已合并），开工时 GitHub 开放 PR 为 0。独立玩法修订 `0.5.0-relay1`，协议 8，规则 2，Godot 4.5.1 Standard。双端同时升级，旧存档保留，练习与全程按新配置另计。

- **判定**　[曲柄](native/physics/crank.gd)只在有效发力时重置 `relay`。房主 60 Hz 计时，首次踩踏前为 −1。第 90 帧开始危险，第 131 帧仍可补踩，第 132 帧[输入层](native/ride/ride_controls.gd)拒绝迟到踩踏，[关卡](native/ride/course_run.gd)记一次跌落并恢复检查点。双方合刹或双轮离地只冻结尚未进入危险的计时。练习暂停及长断暂停冻结物理。
- **体验**　[车辆](native/physics/bike.gd)通过[操控模型](native/physics/handling.gd)逐渐向上一脚侧倾，补踩后平滑扶正。[面板](native/hud.gd)依据同一份快照显示红条、剩余秒数和接力脚。关提示保留警告。[领骑和 AI](native/ride/riding_line.gd)在滑行时距上一次有效发力达到 1.2 秒后安排轻踩。真人操作见[说明](native/README.md#限时接力)。
- **首轮与修复**　初次沙箱导入报系统证书错误，授权后重新导入正常。规则升级引起三个配置样本变化，更新固定签名后重新验证。原 AI 与领骑回放长时间收脚会超时，改为限时轻踩，松岭、山路、林间桥及延迟回放恢复通过。边界测试起初按上一帧快照注入，实际晚一帧，现同时校验实时曲柄帧和快照。首次全量在 `window` 停车八秒重启失败，将过期拦截从裸曲柄移到房间输入层，保留原断言。首次窗口截图发现旧空踩文字会干扰警告，已覆盖并重新渲染。
- **复测**　运行下方物理回归、源码与 Mac 包的 `--finish`。本机原始日志、截图和包位于 `builds/cadence.JKXwTRUx/`。Mac 源码 32 组回归、24 组帧率对照通过（`physics2.log`）。保留两次 Jolt 作业数上限警告。松岭源码和 Mac Release 同机 ENet 均通过，交换房主各完赛一次，双方各局只结算一次（`lan1.log`、`release-lan.log`）。新增[专项](native/tests/relay.gd)校验空等、错误输入、双向补救与过期复位，[双进程](tools/test_lan.py)验证客机补救后长按不换脚，两端得到同一次摔车。Mac 真实窗口 1280×720 复查右脚提示及车身倾斜（`relay.png`）。两平台 Release 源码摘要一致，Mac 本地签名，Windows 交叉导出。
- **下一步**　按交付 SHA 查 Windows CI。实体双机用相同包交换房主和腿位，左脚先踩，右脚第一次见红条时补踩，下一次左脚不踩，核对共同复位及跌落数。再验林间桥木闸合刹、断桥落地和两条路线。真人反应、实体手柄、跨机延迟和真实外网未测。房主按输入生效帧判定，网络延时会压缩客机看到红条后的可用时间。

## [PR #5](https://github.com/p1ggy929/BigBike/pull/5) 复核 · V0.7 表现层

审查基线 `6672a6d`，原提交 `8489104`。本轮在作者分支修复测试漏读倒计时、相位专项跨房间残留的重连凭据和后轮粒子位置。协议 7、房主物理、网络消息、关卡与正式倒计时均未修改。详见[复测记录](docs/qa/ride-presentation.md#pr-5-macos)。

- Mac 上让 Python 晚读 1.25 秒能复现原报错。两端在测试模式分别记录每帧观察到的倒计时变化，开骑时严格核对 `[3, 2, 1]`。延迟读取通过，故意跳过 2 被拒绝。Windows 原失败的具体原因仍待本机核实。
- 按下方复测命令运行 `tools/test_physics.py` 和 `tools/test_lan.py --finish`。Mac 31 组回归和 24 组帧率对照通过。与其他测试并行时出现一次松岭漏门，原因未定。单独复测两种房主均完赛，两端结算一致，原失败日志已保留。下一步在 Windows 同版本复测完整联机，检查四组双方倒计时、两次完赛和唯一结算。另需补实体双机、真人听感及低配机验证。

## V0.7 表现层合并交付（01、02、03 子项，作者原始记录）

- 将车模、骑手与动作、音效及动态环境合为一次本地提交，基线仍为 `0e784c7`（与上游 `6672a6d` 文件树一致）。保留协议 7、原物理与路线规则，不包含正在单独开发的玩法；交付分支 `Xu-fs/BigBike:feature/forest-environment`。
- 合并后的 Windows 源码版重新导入，5,415 姿态样本、音画专项（headless 和 Compatibility 真实窗口）、29 组自动回归与 24 组帧率对照均通过。复测记录在本机 `builds/qa-v07-integrated-253b54b8/`，保留既有 Jolt 作业数及 headless 退出 ObjectDB 警告。
- 合并后追加 `python tools/test_lan.py --app "$env:GODOT" --project native --finish`：前置练习、配置校验、10 次加入循环、同机双端完整完赛与唯一结算、断线恢复和换房主第一腿位通过；最后换房主第二腿位的倒计时断言失败（等待 `state=3, seconds=3`，最终观察到 `state=4, seconds=0`，客户端仍在运行）。详细日志 `lan.log`，测试退出码 1。尚未定位原因，不能声称合并版完整 LAN 验收通过。未修改联机实现、测试判据或反复重跑以消除失败；保留此前各功能验收的通过记录，建议先以草稿 PR 评审并进一步排查。
- 本次提交不包含本机 Skills、构建产物和预览素材。仍需 macOS、实体双机、真人体验与低配性能正式验收，也不代表完整 V0.7 已发布。原手册 V0.7-01 的 Blender 原始工程仍待补。

## 山地车与骑手（V0.7-01、02 本地表现）

- **入口**　[车架和传动](native/mtb/bicycle.gd)、[装备](native/mtb/cyclist.gd)由 [Rider](native/rider.gd) 组装，主场景把插值后的公共曲柄相位与只读渲染帧交给 Rider。相机和音画模块仍各自读取原有数据。车轮、握把和手脚的变换由 Rider 统一写入。
- **验证**　基线为本地 `0e784c7`，文件树与上游合并提交 `6672a6d` 一致。Windows 通过 5,415 组姿态采样、29 组回归、24 组帧率对照及同机双进程完赛。复测步骤及首轮问题记录见[车模 QA](docs/qa/V0.7-01.md)和[动作 QA](docs/qa/V0.7-02.md)。本地输出位于 `builds/qa-rider-local/`。
- **待验证**　现用程序化分件与双段逆向运动学，GLB 仅含静态装配姿态。尚缺 Blender 原始工程、macOS 实测、实体双机验证及低配机性能数据。

## 音效与动态环境预研（V0.7-03 子项，本地）

- **范围**　基线为 PR #4 合并后的 `6672a6d` 文件树。本次仅实现音画表现，未改变物理、路网、检查点、联机协议或成绩。骑手与自行车模型有独立并行改动，不属于本项。
- **入口**　[本地表现桥](native/presentation/ride_presentation.gd) 接收已有渲染快照，[音频混合](native/presentation/ride_audio.gd) 处理踏频、滑行、路面、制动、落地与结算，[动态环境](native/presentation/forest_fx.gd) 负责林间桥天气和粒子。F6 打开设置，M 静音；音量与天气保存于本机 `user://presentation.cfg`。
- **验证与接手**　[音画专项 QA](docs/qa/ride-presentation.md) 记录 Windows 真实渲染、音频总线和混合录音、动态效果、未测项及复测命令。动态天气仅改变本机视觉和环境声音。正式 V0.7-03 的跨平台实测与后续 V0.7-04 性能验收仍需完成。

## 第四阶段 · 游戏体验（P2，[PR #4](https://github.com/p1ggy929/BigBike/pull/4)）

基线为 PR #3 合并提交 `c1b8def`。本轮来自 `Xu-fs/BigBike:feature/forest-environment` 的 `6b3306c`，通讯协议升级到 7。双方需一起升级，赛道几何和物理参数保持不变。

- **选择与表现**　[HUD](native/hud.gd)、[CourseMap](native/course_map.gd) 新增路线选择及真实路网缩略图、剩余距离、检查点动画和结算；[Main](native/main.gd) 利用原有三秒倒数播放可关闭的开场镜头。
- **体验模块**　[RideExperience](native/levels/ride_experience.gd) 提供只读距离估算、曲线预警、原因映射、分段格式及纪录 key。Pine Ridge 双圈剩余距离按门估算，林间桥分岔前随建议路线变化。H 可关闭游戏内提示。
- **权威计时与重赛**　[CourseRun](native/ride/course_run.gd) 累计 60 Hz 骑行时间与检查点时间，快照由 [Session](native/session.gd) 同步；高速路网快照紧凑编码，完整可靠快照保留诊断字段。结算后练习保留设置一键开跑，双人须双方确认并保留连接与腿位，重新计时。完整赛道纪录文件 `course-results-v1.json` 单独保存，按配置、分支、模式、腿与辅助隔离。
- **验证**　Windows 作者自测和 macOS 复核均通过 29 组回归与 24 组帧率对照。Mac 同机 ENet 跑完松岭、林间桥两条路线及林间桥双人重赛。短程终点测试曾在开局帧注入结算，现等待两端进入后续物理帧再注入，保留原有计时、去重和重赛断言。详情见[第四阶段 QA](docs/qa/forest-experience.md)。
- **下一步**　核对合并提交的 Windows CI，补实体双机、真人首通和低配机帧时间。手册 V0.5-03 仍缺教学提示的分阶段淡出、最长连续交替和共同重试次数。


## 林间桥第三阶段 · 特色玩法（P1，PR #3 已合并）

开发基线 `a92a011`，交付分支 `Xu-fs/BigBike:feature/forest-environment`，第二、第三阶段合并为一次 PR 交付，目标为上游 `main`，队友已在上游合并 PR #3。详见[特色玩法验收](docs/qa/forest-gameplay.md)。

- **地图**　林间桥路线升级 `forest_bridge_v3`。旧 `forest_bridge_v2` 仍只在历史基线存在。紧弯三次交替，木闸及双分支、断桥几何、CP 编号和共同复位语义不变。新版道路总长约 990.74 m（扣除起终点余量，主线实际约 987 m，捷径约 966 m）。
- **模块**　[ForestChallenges](native/levels/forest_bridge/forest_challenges.gd) 作为只读阶段策略统一 AI 节奏、刹车、压车/释放、冲刺和 HUD；[RidingLine](native/ride/riding_line.gd)、[RouteGuide](native/levels/route_guide.gd)、[HUD](native/hud.gd) 消费权威快照。湿木板沿用 Project Tuning 的真实摩擦系数 0.31，硬土为 0.83，不修改旧松岭物理。地图新版签名自动使两端配置不同的联机被拒绝，新练习成绩按路线签名存储，保留旧成绩。
- **美术联动**　新紧弯的地形净空增加弧长采样与二维距离，不再只用同 Z 横向距离。湿桥与干桥色泽区分，方向路标及冲刺箭头沿真实切线摆放。当前 25 地形块、217 批、10,669 植被/岩草实例、1,752 路面采样点最大地形高度差 −0.38 m，装饰无碰撞。
- **回归**　Windows 全量 28 命名测试和 24 组帧率对照通过；低速断桥按原规则复位，加速后可越过，两个玩家共同下压达到 0.078 m 压缩并在坡唇前松开，三套完整骑行均到 CP06 完赛，最后直道峰值约 27.7～28.0 km/h。Windows 同机真实 ENet 双进程的缓坡和断桥完整测试均通过（复位、重连、检查点、唯一结算，各核对 587 个共同 tick 闸门信号）。对两种材质从 6 m/s 合力制动的实际距离为 3.36 m（硬土）/5.68 m（湿木）。最新 QA 日志位于 `builds/qa-forest-gameplay-20261230/`。保留 Jolt 作业上限警告，未定位根因。没有真人、macOS、外网和低配机帧率结论。
- **试玩**　现有 Godot 4.5.1 启动 `native/levels/forest_bridge/forest_bridge.tscn`。先单人或双人走湿桥，随后在练习准备页改 AI 领骑为断桥。H 可关提示。真人试玩仍待补充。后续手册 V0.5-03 的分段教学淡出和共同结算统计未完成。

## 林间桥第二阶段 · 自然环境与美术（P1）

开发基线 `a92a011`（队友 V0.5-02）；分支 `feature/forest-environment`。以下为第二阶段验收时的历史数据；第三阶段已进一步调整地形净空和路线。构建 `0.5.0-02`、协议 6 不变。本轮仅表现层，不替代手册中的 V0.5-03，也不改变路线、碰撞、进度、AI、木闸权威相位或联机配置。详情见[自然环境验收](docs/qa/forest-environment.md)。

- **模型与扩展**　[地形](native/levels/forest_bridge/forest_terrain.gd) 根据两条 Curve3D 路线与固定种子噪声生成分块山地、溪谷和河床；[植被](native/levels/forest_bridge/forest_vegetation.gd) 独立使用 64 m 空间批次和 MultiMeshInstance3D；[装饰](native/levels/forest_bridge/forest_scenery.gd) 负责木桥、木屋、营地、路标、河流与瀑布，保留木闸及断桥警告。地形和装饰没有物理体。未来地图可复用这些表现层思想，具体河流位置和林间桥地标仍是本地图专用。
- **光影与材质**　[Trail](native/trail.gd) 仅对林间桥设置太阳、实时阴影、环境光和距离雾；四个 shader 管理天空云层、土路碎石、地面细节和流水。松岭仍走原有表现分支。
- **验收**　新增 [forest_environment](native/tests/forest_environment.gd) 并纳入 `tools/test_physics.py`；真实 Windows 场景检查 25 个地形块、215 个植被批次、11,037 个植被/岩草实例；1,719 个道路采样点全低于道路，其中最大地形高度差为 −0.269 m。断桥缺口无新碰撞。Windows 全量 27 个测试及 24 组帧率对照通过；Forward+ 和 Compatibility 均成功渲染十个检查视角。Jolt 作业上限警告未中断回归，根因未定位。临时证据见 `builds/qa-forest-art-1798635795992/`（本地、忽略提交）。
- **复测与遗留**　[场景截图脚本](native/tests/forest_art_capture.gd) 必须设置 `BB_QA_DIR`，使用非 headless 模式。画风为程序化低多边形原型，水与远景仅视觉；没有可交互营地、河流物理或天气系统。尚未做 macOS 图形实测、低配机持续帧时间、实体双机及真人首通。
- **下一步**　优先实地双路线试玩，检查分岔可辨识度、坡道视野、断桥速度提示及低配性能；玩法接手继续手册的 V0.5-03 分阶段教学和共同结算。协作使用 Fork 功能分支提交 PR，不直接推送上游 main。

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
export BB_QA_DIR="$TMPDIR"
python3 tools/test_physics.py
# 可选，打开原生窗口，截图保存到 BB_QA_DIR
"$GODOT" --path native --fixed-fps 60 --resolution 1280x720 --log-file "$TMPDIR/relay.log" --script res://tests/relay.gd
python3 tools/test_lan.py --app "$GODOT" --project native --foundation-only --pair-dir "$TMPDIR/foundation"
python3 tools/test_lan.py --app "$GODOT" --project native --finish --pair-dir "$TMPDIR/finish"
python3 tools/test_lan.py --app "$GODOT" --project native --route forest --pair-dir "$TMPDIR/forest"
python3 tools/test_lan.py --app "$GODOT" --project native --route forest-jump --pair-dir "$TMPDIR/forest-jump"
```

macOS 在同一终端继续构建和测试导出包。

```sh
export BB_OUT="$TMPDIR/out"
tools/build.sh 0.5.0-b1 Release both
APP="$BB_OUT/0.5.0-b1/Release/macos/BigBike.app/Contents/MacOS/BigBike"
python3 tools/test_lan.py --app "$APP" --finish --pair-dir "$TMPDIR/app-finish"
python3 tools/test_lan.py --app "$APP" --foundation-only --pair-dir "$TMPDIR/app-foundation"
```

Windows 对应的 PowerShell 命令如下。仅做源码验证可在调用构建脚本前停止。

```powershell
$work = New-Item -ItemType Directory -Force -Path (Join-Path $PWD ("builds/qa-" + [guid]::NewGuid()))
$env:BB_QA_DIR = $env:TMPDIR = $env:TEMP = $env:TMP = $work.FullName
$env:BB_OUT = Join-Path $work.FullName "out"
python tools/test_physics.py
python tools/test_lan.py --app "$env:GODOT" --project native --foundation-only --pair-dir "$env:BB_QA_DIR/foundation"
python tools/test_lan.py --app "$env:GODOT" --project native --finish --pair-dir "$env:BB_QA_DIR/finish"
python tools/test_lan.py --app "$env:GODOT" --project native --route forest --pair-dir "$env:BB_QA_DIR/forest"
python tools/test_lan.py --app "$env:GODOT" --project native --route forest-jump --pair-dir "$env:BB_QA_DIR/forest-jump"
python tools/build.py 0.5.0-b1 Release windows
$exe = Join-Path $env:BB_OUT '0.5.0-b1/Release/windows/BigBike.exe'
python tools/test_lan.py --app $exe --finish --pair-dir "$env:BB_QA_DIR/app-finish"
python tools/test_lan.py --app $exe --foundation-only --pair-dir "$env:BB_QA_DIR/app-foundation"
```

核对两平台 `manifest.json` 的 `build`、`protocol`、`engine` 和 `source_sha256`。保留旧版的独立输出目录。源码还需分别运行 `--experience-only`、`--recovery-only`、`--mailbox-only`，每项单独指定新目录。不要并行跑多条赛道，以免影响帧间隔与失联判断。

### 核对单局日志

自动化每局保存到 `--pair-dir` 下对应局号的子目录。只把 `PASS observed pair` 提示的已完赛目录用于终局比较。松岭 `--finish` 中换房主、换腿、未完成的回座演练均分开保存。重赛用新局号，暂停和回座留在同一局。首次开局输出 `BB_RUN`，`BB_PAIR` 保留原字段，`BB_FOUNDATION` 在终局写盘成功后输出。测试驱动的 `MEASURE` 中 `ride_max_bytes` 为房主统计及轨迹 RPC 参数序列化峰值，`frame_p95_us` 为骑行中进程帧间隔，`save_p95_us` 和 `save_max_us` 为后台单次成功保存的耗时。无头帧间隔与有画面的帧时间分开看。

实体双机按[四组角色](docs/qa/V0.4.1-05.md)分别新建隔离目录，设好各自 `BB_QA_DIR`。在房主端用 `--log-file <绝对路径>/host.log -- --bb-observe` 启动，客机同样指定 `guest.log`。每组补踩、超时、联合复位、回座再完赛，先留存首次完赛的一对日志。重赛和两条林间桥路线另测。每份交给比较器的日志只保留同一局的三类记录，勿分享原始引擎日志、地址或票据。将两份记录放在当前目录，按房主腿位运行一条命令。

```sh
python tools/compare_pair.py host.log guest.log --host-leg left --foundation
python tools/compare_pair.py host.log guest.log --host-leg right --foundation
```

macOS 用 `python3`。要求退出码 0、`matching_finish` 为真、双方团队摘要相同并且个人增量对应本端腿位。另记系统、设备、RTT、卡顿与首次失败。旧日志不带 `--foundation`，只比较原有帧和结算。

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
- **存档**　`user://progress.json` 仅保存联机摘要，尚不能跨房间续关。`user://practice-v1.json` 独立记录个人成绩。练习纪录没有并发写入锁。新增[骑行档案与历史](native/README.md#骑行档案与历史)单独加锁并备份，测试按进程隔离。更多入口见[模块说明](native/README.md#调整赛道与扩展模块)。
