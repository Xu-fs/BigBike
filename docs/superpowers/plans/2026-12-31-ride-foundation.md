# BigBike B 阶段 · 骑行基础架构 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 同一局的补踩、复位、回座和终点在两端都有可复核的唯一记录，每端只累计自己的个人成长，B 独立通过后再启动 C。

**Architecture:** 房主在实际操作判定处采集事实，以整局骑行时钟排序。房主本机、离线 AI 与客机使用同一个接收器和个人记账逻辑，可靠事件与可缺失的轨迹分开传输。存档在主线程外写入，HUD 不参与新增记账。

**Tech Stack:** Godot 4.5.1 Standard、类型化 GDScript、Jolt、ENet、Python 3.10+ 标准库、Windows x86_64 与 macOS Universal 2。

**Spec:** [已获用户批准的 B 设计](../specs/2026-12-31-ride-foundation-design.md) · 2026-12-31 · 计划已通过，实施中。

## Global Constraints

- 仓库根目录 `E:\BigBike\BigBike`。计划基线 `c65eae5`，当前分支 `feature/forest-environment`。执行前复核 [项目约定](../../../AGENTS.md)、[交接](../../../BigBike_HANDOFF.md)、[清单](../../../BigBike-开发清单.md)、[手册](../../../BigBike-双平台开发Prompt手册.md#v05) 和前序 [V0.5-02](../../qa/V0.5-02.md)。
- 只保存本地。每任务开始核对工作区、分支、origin、`git fetch origin main` 和全部开放 PR（含草稿）。保留用户改动，禁止自动切分支、合并、暂存、提交、推送和写远端。每任务结束用本地复核替代提交。
- 物理 60 Hz、运动快照 30 Hz、轨迹 5 Hz。回座 30 秒。第 90 帧危险，第 131 帧仍能补踩，第 132 帧超时。沿用现有输入、物理、AI 和路线判据。
- 存档周期 15 秒，3 份有效备份，30 局普通明细、500 局普通摘要。保留 `progress.json`、`practice-v1.json`、`course-results-v1.json`、`presentation.cfg` 的格式与用途。
- B 只做记录和基础设施。禁止提前做教学、语音、Combo、评分、徽章、随机事件或 HUD 改版。协议 8 在 B08 联机接入时升至 1009，不改物理规则版本。B 不勾选 V0.5-03。
- 首次失败、修复及重跑分开保存。未取得的平台证据标注未测，自动回放、同机 ENet 和实体跨端分别记录。

## Review Focus

1. **取消倒数与恢复倒数**都可能经过开局路径。前者没有记录，后者继续原局。见 B01。
2. **缓存踏板和断线卸力**可能在接收输入后才产生判定。缓存命中只记一次，自动卸力不记个人失误。见 B02。
3. **同一序号下的时间增长和终局**仍须入账。不得因最后一脚已经收到而漏掉滑行里程或终局归档。见 B04、B05。
4. **更新版本的主档与较旧备份并存**时停止写入，不能用旧备份覆盖新版。见 B06。
5. **明细清理时最佳、收藏、恢复中身份重叠**，释放一种保护不应误删另一种保护的记录。见 B07。

---

## 文件与依赖

以下均为仓库相对路径。新增脚本沿用项目的 `preload` 模式，配套 Godot 生成的 `.gd.uid` 同步复核。除明确标注的生产入口外，测试工具只在隔离目录写文件。

| 任务 | 主文件与职责 | 依赖 |
| --- | --- | --- |
| B01 | `native/ride/ride_events.gd` 整局编号、序列和累计值 | 现有 Session、CourseRun |
| B02 | `native/ride/ride_facts.gd` 收集曲柄与操作边沿 | B01 |
| B03 | `native/ride/ride_history.gd` 路段、复位、轨迹、里程 | B01、B02 |
| B04 | `native/net/ride_receiver.gd` 有序接收、差错恢复和终局封账 | B01、B03 |
| B05 | `native/ride/player_profile.gd` 本端累计与幂等更新 | B04 |
| B06 | `native/ride/profile_store.gd` 单写入者、快照、备份和恢复 | B05 |
| B07 | `native/ride/history_store.gd` 明细、索引和保留策略 | B03、B06 |
| B08 | `native/net/ride_sync.gd` 协议 1009 和回座补发 | B04 |
| B09 | `native/ride/ride_recorder.gd` 串联本机、AI 和客机生命周期 | B05～B08 |
| B10 | `tools/test_lan.py`、`native/test_driver.gd`、QA 与交接 | B01～B09 |

按表顺序执行。B01～B03 先产生内存记录，B04～B07 用固定数据独立验证，B08 验证真实网络，B09 才接通正式存档。首次联机协议变更前后各保留同配置的实测结果。

## 执行约定与基线

在执行获批后，先从仓库根目录启动新的 PowerShell 会话。以下函数为每次运行建立独立目录。首次执行基线和最终回归都要运行完整矩阵。命令失败就保留现场，修复后使用新目录。macOS 使用同一 Python 脚本，按交接导出 `GODOT`、`TMPDIR` 和 `BB_QA_DIR`，将 `python` 换为 `python3`。

```powershell
$env:GODOT = (Resolve-Path '.tools/godot/Godot_v4.5.1-stable_win64_console.exe').Path
function New-RideQaDirectory {
    $dir = (New-Item -ItemType Directory -Path (Join-Path $PWD ("builds/qa-b-" + [guid]::NewGuid()))).FullName
    $env:BB_QA_DIR = $env:TMPDIR = $env:TEMP = $env:TMP = $dir
    Write-Host $dir
}
function Test-RideCase([string]$Name, [int]$Fps = 60) {
    New-RideQaDirectory
    $log = Join-Path $env:BB_QA_DIR 'case.log'
    & $env:GODOT --headless --path native --fixed-fps $Fps --quit-after 80000 --log-file $log --script "res://tests/$Name.gd"
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $log) -or
        (Select-String -LiteralPath $log -Pattern 'ERROR:|FAIL ') -or
        !(Select-String -LiteralPath $log -SimpleMatch "PASS $Name")) { throw "Failed $Name at $log" }
}
function Test-RideMatrix {
    New-RideQaDirectory
    $base = $env:BB_QA_DIR
    python tools/test_physics.py 2>&1 | Tee-Object -FilePath "$base/physics.log"
    if ($LASTEXITCODE -ne 0) { throw 'physics failed' }
    foreach ($mode in 'finish','forest','forest-jump','experience-only','recovery-only','mailbox-only') {
        [string[]]$flags = if ($mode -like 'forest*') { @('--route',$mode) } else { @("--$mode") }
        python tools/test_lan.py --app $env:GODOT --project native @flags --pair-dir "$base/$mode" 2>&1 |
            Tee-Object -FilePath "$base/$mode.log"
        if ($LASTEXITCODE -ne 0) { throw "LAN failed $mode" }
    }
}
Test-RideMatrix
```

- 基线应看到 32 组原生脚本和 24 组帧率对照通过。核对松岭两位房主唯一结算、林间桥两条路线及闸门共同帧、双人重赛、30 秒过期和延迟读取。失败时先区分基线问题和 B 引入的问题。
- B01 开始前用 `New-RideQaDirectory` 和 `$env:BB_OUT = Join-Path $env:BB_QA_DIR 'out'` 隔离输出，执行 `python tools/build.py 0.5.0-relay1 Release windows`，保存协议 8 包供混版测试。无模板时标注缺口。使用同一窗口尺寸、同一路线、同一输入记录基线帧时间。B 新增消息与存档在基线无对应样本，标为不适用。
- 下文测试块给出测试函数名与核心断言。每个新测试文件采用 `native/tests/relay.gd` 的 `SceneTree`、`check(ok: bool, label: String)` 和退出码写法。夹具在本文件构造，函数全部执行且通过后才打印 `PASS <文件名去掉扩展名>`。在 `tools/test_physics.py` 的脚本列表和 `markers` 同步注册。禁止向普通脚本附加会启用命令邮箱的 `--bb-test`。
- 每一步失败验证都要核对指定断言或尚未提供的接口。路径、资源导入、环境错误不算预期失败。每个任务末尾检查 `git diff --check`、`git --no-optional-locks status --short -uall`，单独阅读新增文件与相关差异，在本地 `docs/qa/ride-foundation.md` 追加命令、日志位置及结果。

## 逐项实施

### B01 · 整局身份与单调序列

**文件** 新建 `native/ride/ride_events.gd`、`native/tests/b_identity.gd`、`docs/qa/ride-foundation.md`。改 `native/ride/course_run.gd` 的实例字段、`native/session.gd` 的 `_new_run / spawn / _resume / _rematch` 和测试注册表。

**接口** 输入为 `CourseRun.ride_ticks`、`Session.config_id() -> String` 与 `seats`。每个 CourseRun 持有 `events`。输出 `RideEvents.begin(meta: Dictionary) -> String`、`append(tick: int, kind: String, leg: int, data: Dictionary) -> Dictionary`、`summary() -> Dictionary` 和 `signal recorded(row: Dictionary)`。

- [x] **1 写测试**。用练习取消倒数、真实开跑、复位、暂停恢复、再来一次，另用双人重新准备覆盖重赛。夹具在每个对应时刻读取 `summary()`。

```gdscript
# test_one_id_per_start
check(cancelled.run_id == "" and first.seq == 1, "start only")
check(first.run_id == reset.run_id and reset.run_id == resumed.run_id, "keep run")
check(replay.run_id != first.run_id and replay.seq == 1, "fresh replay")
check(two.seq == one.seq + 1 and two.tick == one.tick, "same-tick ordering")
```

- [x] **2 验证失败**。`Test-RideCase b_identity` 应报告缺少 `events` 或局号不符合预期。
- [x] **3 实现身份**。只在房主首次 `spawn("start")` 放置车辆后调用 `begin`。用 `Crypto.new().generate_random_bytes(16).hex_encode()` 产生 32 位十六进制局号。倒数、构造房间、恢复时都不分配。保存配置签名、路线版本、练习类型、腿位副本、辅助档。启动事件为序号 1。
- [x] **4 固定数据契约**。事件用 `run_id,seq,tick,kind,leg,segment,cp,pos,data`，腿位用 -1 团队、0 左、1 右，`pos` 为三个有限数。摘要用 `run_id,meta,seq,tick,mm,valid,rescues,streak,best,retries,falls,splits,status`，分腿计数用长度 2 的数组，状态为 `active / finished / drill / incomplete`。整局结算时在本地另计 `finishes`，不混入个人历史。只发深拷贝。保留现有 `attempt`、`event_id` 各自语义。
- [x] **5 复测**。`Test-RideCase b_identity` 出现 `PASS b_identity`，修改外部拿到的数组不影响下次摘要。

### B02 · 分腿输入、补踩与真实失误

**文件** 新建 `native/ride/ride_facts.gd`、`native/tests/b_inputs.gd`。改 `native/physics/crank.gd` 的 `input / begin / miss / balance_step / advance`、`native/ride/ride_controls.gd` 的 `apply / release / suspend`、`native/session.gd` 的 `spawn / _release_remote / _clear_controls` 及 B01 事件累计。

**接口** 接 B01 的 `append`。曲柄和控制器各发 `signal fact(kind: String, leg: int, data: Dictionary)`。`RideFacts.bind(bike: Bike, controls: RideControls, run: CourseRun) -> void` 在新车进入树、曲柄已创建后连接。`RideFacts.detach() -> void` 解除上辆车的连接。

- [x] **1 写测试**。参照 `native/tests/relay.gd` 读取当帧 `bike.crank.relay`，同一输入序号重放一次。对照缓存过期、缓存命中、松脚后再按、自动卸力和双方按压。

```gdscript
# test_relay_edges_and_buffer
check(warn_at == 90 and at131.valid == [1,1] and at131.rescues == [0,1], "rescue once")
check(at132.valid == [1,0] and at132.rescues == [0,0], "late rejected")
check(buffer_hits == 1 and buffered_misses == 0 and expired_misses == 1, "buffer")
check(overlap_ticks == [17,23] and auto_misses == 0, "overlap and unload")
```

- [x] **2 验证失败**。`Test-RideCase b_inputs` 应缺少 `fact` 或补踩计数为零。
- [x] **3 采集曲柄结果**。仅 `begin` 发 `stroke`，重置计时前读取 `rescue`。`miss` 携带 wrong_leg、busy、expired 或 cancelled 原因。缓存等最终结果。`relay` 首次跨 90 发一次 `danger`。长按、过期输入序号和第 132 帧被拦截的按键不记有效踩踏。
- [x] **4 采集其他动作**。按生效前后值去重，记录 pedal 松开、lean、brake、crouch 边沿。双人重叠从第二人按下到任一人释放，17～23 帧的夹具只出一对边沿。系统卸力、暂停、换车标明来源并关闭重叠区间，系统取消缓冲不计真实失误。保持现有物理执行顺序。
- [x] **5 更新严格连续数并复测**。仅相邻不同腿有效发力递增，真实失误清当前值，保留整局最大值。用 `Test-RideCase b_inputs` 得到 `PASS b_inputs`，并用现有 `relay` 回归核对第 132 帧仍只跌落一次。

### B03 · 关卡事件、5 Hz 轨迹与里程

**文件** 新建 `native/ride/ride_history.gd`、`native/tests/b_history.gd`。改 `native/ride/course_run.gd` 的 `advance / begin_attempt`、`native/session.gd` 的 `_physics_process / _on_flight / spawn`、`native/ride/ride_events.gd` 和 `tools/test_physics.py`。

**接口** 接 B01 的 `append / summary` 和 B02 的 `fact`。`RideHistory.step(tick: int, frame: Dictionary, segment: String) -> Dictionary` 每步积分，非采样帧返回空字典。`RideHistory.cut(tick: int) -> void` 断轨。`RideEvents.update_run(tick: int, mm: int, falls: int, splits: Array[int]) -> void` 更新无操作时也会变化的累计值。

- [x] **1 写测试**。3600 步恒速，前半程 +2 m/s，后半程 −2 m/s，第 1800 步后插入暂停和 100 m 复位跳变。另测投票复位、撞闸、漏门、跌落、超时、断桥失败各一次，强制相同输入在不同渲染帧率回放。

```gdscript
# test_fixed_clock_and_respawn
check(samples.size() == 300 and samples[0].tick == 12 and samples[-1].tick == 3600, "5 Hz")
check(total.mm == 120000 and cuts == 1, "no teleport")
check(retry.retries == 6 and retry.falls == 3 and retry.streak == 0 and retry.best == 6, "retry causes")
check(drill.status == "drill" and full.status == "finished", "distinct outcomes")
```

- [x] **2 验证失败**。`Test-RideCase b_history` 应报告缺少 `step` 或里程不匹配。
- [x] **3 采集整局事实**。输入进入 `run.advance` 前用该次待结算步的帧号，关卡变更用递增后的 `ride_ticks`，同帧按 `seq` 排序。对比 `trail.history` 前后，记录分支、合流、检查点、起跳与落地。`advance` 返回非空原因后、`spawn` 前记录旧车位置、原因和累计跌落，每次实际重生仅记一次 retry。开局与回座除外。超时沿用 `retry` 的 `reason=relay`，不得再次计入跌落。区分全程终点和专项结束，终局只发一次。
- [x] **4 实现采样**。每个有效步在冻结或换车前累计 `abs(speed) / 60.0` 米，保留小数累计值，导出时才四舍五入为整数毫米。每 12 步记录位置、速度、heading、pitch、roll、surface、分支和断轨段号，Combo 和默契度留空值。开局、复位、终点标记不占采样额。
- [x] **5 复测**。`30,60,144 | ForEach-Object { Test-RideCase b_history $_ }` 全部出现 `PASS b_history`。脚本另输出 `B_TRACE` 加 JSON，含固定输入的 `tick,kind,leg,seq` 序列和样本数。`tools/test_physics.py` 在三档回放比较这些字段，排除随机局号，原 `rates` 的 24 组比较完整保留。

### B04 · 事件顺序、补齐和终局去重

**文件** 新建 `native/net/ride_receiver.gd`、`native/tests/b_receiver.gd`。

**接口** 消费 B01 摘要和事件。`RideReceiver.open_run(head: Dictionary, resume: bool) -> bool`、`push_batch(rows: Array) -> int`、`reconcile(head: Dictionary) -> bool`、`push_trace(points: Array) -> void`。返回最高连续序号或是否采纳。开局摘要以 `seq=1` 建立起点并记录开局一次。输出 `signal missing(run_id: String, after_seq: int)`、`signal accepted(row: Dictionary)`、`signal updated(head: Dictionary)`、`signal gap(first: int, last: int, track: bool)`。

- [x] **1 写测试**。从序号 1 注入 3、3、2，再补一个截到 9 的摘要，再发序号 10，最后注入相同序号的终局两次和上一局的迟到包。

```gdscript
# test_gap_reconcile_and_terminal
check(applied == [1,2,3] and requests == [1], "buffer and dedupe")
check(missing_events == [[4,9]] and accepted_after == 10, "resume at next seq")
check(final_count == 1 and old_run_applied == 0, "close once")
check(trace_gaps == [[24,36]] and trace_ticks == [12,48], "missing samples stay missing")
```

- [x] **2 验证失败**。`Test-RideCase b_receiver` 缺接收器或重复归档断言失败。
- [x] **3 实现有序接收**。只接受已确认开局或同局恢复。校验局号、序号、帧、腿位、非负计数及数组长度。最多暂存 64 个乱序事件，同一缺口只申请一次，溢出改请求完整摘要。安装摘要时仅标出真正缺失的事件，保留较新的连续尾部。轨迹按 12 帧间隔去重，接纳的轨迹点发 `signal sampled(point: Dictionary)`，独立标记缺样。
- [x] **4 处理相同序号**。允许相同 `seq` 的更新帧推进时间与里程，允许相同 `seq/tick` 的首次终局。已关闭的局拒绝再次打开或计数。若存在未补齐序号，普通 update 延后到补齐再应用。旧摘要不得回滚累计值，严格连续数可在失误后合法下降。
- [x] **5 复测**。`Test-RideCase b_receiver` 出现 `PASS b_receiver`。补测 65 个乱序事件、旧摘要和错误腿位，确认有界恢复且档案不变。

### B05 · 个人累计与中断续记

**文件** 新建 `native/ride/player_profile.gd`、`native/tests/b_profile.gd`。

**接口** 订阅 B04 的 `updated`。`PlayerProfile.apply_summary(head: Dictionary, local_leg: int) -> bool`、`snapshot() -> Dictionary`、`restore(doc: Dictionary) -> Error`。腿位从本局座位减 1 取得，不能从是否房主推断。持久化格式 v1。

- [x] **1 写测试**。第一局玩家右腿，`valid=[8,5]`、`rescues=[2,1]`，600 帧时为 20000 mm，先保存重载，再在相同序号下从 600 帧滑行到 660 帧。第二局 AI 陪练，玩家左腿完成 3 脚、AI 完成 4 脚，第二局没有救车。

```gdscript
# test_restore_and_swap
check(first.valid == 5 and first.rescues == 1, "own leg")
check(coast.ticks == 660 and coast.mm == 21000, "same seq 20000 to 21000")
check(after.valid == 8 and after.rescues == 1, "AI excluded")
check(closed.finishes == 1 and incomplete.finishes == 0, "full course only")
```

- [x] **2 验证失败**。`Test-RideCase b_profile` 应缺少 `apply_summary` 或在重载后重复累计。
- [x] **3 实现单份快照**。`version,revision,totals,cursor,last_closed` 一起保存。`cursor` 含局号、本端腿位、截止序号、上次入账的有效帧、毫米、个人有效脚、救车和结束状态。每次只加新累计值减已入账值，最佳连续数取最大值。仅 `finished` 使 `totals.finishes` 加 1，首次终局以同一 revision 关闭游标。拒绝负差、旧局、局内换腿。切局只经 B04 确认的开局，旧局关闭后再初始化游标。
- [x] **4 复测**。`Test-RideCase b_profile` 应输出 `PASS b_profile`。专项、退出、超时均保留已确认个人数据，全程完赛数不增加。

### B06 · 安全落盘、锁和备份

**文件** 新建 `native/ride/profile_store.gd`、`native/tests/b_storage.gd`。仅在 `BB_QA_DIR` 的独立子目录注入损坏、并发与失败。

**接口** 使用 B05 的 `snapshot / restore`。`ProfileStore.open_root(path: String) -> Error`、`load_latest() -> Dictionary`、`enqueue(doc: Dictionary, history: Dictionary) -> void`、`drain() -> Error`、`close() -> void`，`signal saved(revision: int, error: int, elapsed_usec: int)`。B06 的 history 传空字典，B07 接入同一写入队列。

- [x] **1 写测试**。连续写 5 个不同版本号的 v1 快照，在替换前模拟写失败，破坏主档后重开。另测两进程争用、残留锁、备份全坏、主档为未来版本 2。

```gdscript
# test_atomic_profile_and_compatibility
check(backups == [4,3,2] and recovered.revision == 4, "newest valid")
check(second_open != OK and first_content_unchanged, "single writer")
check(newer_read_only and newer_bytes == after_bytes, "never downgrade")
check(dirty_after_failure and retry_revision == 6, "retry latest snapshot")
```

- [x] **2 验证失败**。`Test-RideCase b_storage` 应缺存储模块或替换失败后丢失快照。
- [x] **3 实现单写入者**。用同目录排他创建的锁目录及进程号、实例标识占用写权，关闭时只释放自己的锁。确认原进程已退出才可接管，争用时重新争取排他创建。归属不明时保留现场并提示只读。用 `OS.create_process` 启动同一脚本的持锁子模式，指定独立日志和同一隔离目录，由就绪文件确认占用，核对进程退出后的恢复。
- [x] **4 实现存档**。单一工作线程按 revision 顺序处理深拷贝，主线程只接收结果。临时文件与 `player-profile.json` 同目录，写完刷新关闭、读回并校验 v1 字段后替换。旧有效主档按 revision 留最近 3 份。首次启动目录为空时正常创建新档。坏档先保留原件，再按新到旧恢复。遇未来版本立即停写。无可恢复副本时只读。失败保留待写版本，下次保存重试，旧完成回调不得覆盖新状态。
- [x] **5 复测**。`Test-RideCase b_storage` 出现 `PASS b_storage`。验证后台写入期间物理帧仍前进，关闭前等待队列完成，失败可报告且不无限等待重试。

### B07 · 历史明细、归档与保护策略

**文件** 新建 `native/ride/history_store.gd`、`native/tests/b_retention.gd`。改 `native/ride/profile_store.gd` 的写入队列。读取现有 `native/levels/ride_experience.gd` 的 `record_revision` 分类。

**接口** B03 轨迹和 B04 事件进入 `HistoryStore.write_batch(batch: Dictionary) -> Error`。另提供 `rebuild_index() -> Error`、`set_favorite(run_id: String, enabled: bool) -> Error`、`prune() -> Error`。均在 B06 同一写入者中运行。

- [x] **1 写测试**。造 501 条普通摘要、其中 31 条有明细，再额外添加最佳、收藏、回座中及三重保护记录。模拟主档提交后索引写入中断。

```gdscript
# test_protected_history
check(ordinary_summaries == 500 and ordinary_details == 30, "limits")
check(best_exists and favorite_exists and reserved_exists and unstarred_best_exists, "protect")
check(indexed_once and total_before == total_after and foreign_file_exists, "rebuild only")
```

- [x] **2 验证失败**。`Test-RideCase b_retention` 应缺保留策略或错误删除保护记录。
- [x] **3 实现归档**。`ride-history/<run_id>/` 下保存摘要和按序号区间、采样帧区间命名的不可变数据块，索引为 `ride-history/index.json`。批次携带局号、revision、摘要、事件、轨迹、缺口。先写块和待发布摘要，再提交带 revision 的个人快照，再发布索引。重启仅恢复已提交版本，不重放成长。重复批次复用原块。跨局或终局的未写批次不能被后来一次自动保存覆盖。
- [x] **4 实现保留策略并复测**。完整通关用 `record_revision(config,frame,practice)` 加本端腿位与辅助档分组，耗时较短者为当前最佳。按完成顺序保留普通记录，交叠保护取并集，未确认提交不清理。只处理索引中格式合法的本模块文件，不跟随链接或越界路径。`Test-RideCase b_retention` 出现 `PASS b_retention`，刷新最佳后旧最佳仍受其余保护。

### B08 · 协议 1009、可靠统计和回座补发

**文件** 新建 `native/net/ride_sync.gd`、`native/tests/b_sync.gd`。改 `native/build_info.gd`、`native/session.gd` 的 `_ready / _hello / _restore / _publish / _event / _resume`、`native/test_driver.gd`、`tools/test_lan.py`。不修改 `_hello(version,build,key)` 的签名、`_motion_payload` 的结构和现有 `_critical` 去重。

**接口** B01、B03 输出经 `RideSync.publish(head: Dictionary, rows: Array, points: Array) -> void` 发送给 B04。新增同路径子节点 `Session/RideSync`，房主专发 `_head(mode: String, head: Dictionary)`、`_rows(run_id: String, rows: Array)`、`_trace(run_id: String, points: Array)`，唯一客机请求 `_request_since(run_id: String, after_seq: int)`，均返回 void。`mode` 仅允许 open、resume、update、repair、close。

- [x] **1 写测试**。模拟最近 256 事件窗口，序号 1～300，分别从 44 和 43 之后请求。双进程加入测试专用 `--foundation-only` 分支，覆盖正常重连、跳过一批统计、重复终局、轨迹缺样、重赛后重放旧局。复用 `bad` 命令模拟协议 8。

```gdscript
# test_resend_boundary
check(sent_first == 45 and sent_last == 300, "within window")
check(repaired.seq == 300 and gap_marked, "outside window")
check(ignored_foreign_peer and ignored_future_cursor, "guest only")
check(max_payload_bytes <= 1000 and motion_fields_unchanged, "bounded batches")
```

- [x] **2 验证失败**。`Test-RideCase b_sync` 应缺接口。运行 `python tools/test_lan.py --app $env:GODOT --project native --foundation-only`，记录统计还未到达的失败。先建立测试参数与断言，不把未知参数当作有效失败。
- [x] **3 接通发送端**。握手协议升级为 1009，沿用现有版本拒绝提示。统计走默认可靠有序通道，轨迹走独立不可靠有序通道 4，避免与既有通道冲突。按序列化后的参数字节拆包，单批暂定不超过 1000 字节。每 6 帧发送缓存事件，开局、检查点、复位、暂停和终局立即发送，持续滑行每 60 帧也发一次摘要。可靠缓存保留最近 256 条事件，接收端通过 `sampled` 交出轨迹点。轨迹每 2 个点发一批，终局发送剩余点。房主和 AI 同步进入本端接收器，离线不发 RPC。
- [x] **4 接通恢复端**。只允许已握手的当前客机请求当前局已存在的区间。回座先验证局号与本地游标，再补连续缺失事件，最后核对摘要。超出窗口用 repair 对齐并保留缺口。普通 update 遇到缺号先请求补发，不抢先跳号。终局 close 可直接结清。可靠摘要与轨迹分通道，迟到的最后轨迹点不得再次触发结算。
- [x] **5 复测**。`Test-RideCase b_sync` 及上面的双进程命令分别报告 `PASS b_sync`、`PASS foundation sync`。核对二进制包无 MTU 警告，双方统计一致。追加 `--finish` 跑原有握手与错误版本拒绝用例。真正协议 8 旧包的互连测试另记证据。

### B09 · 接入正式存档与退出恢复

**文件** 新建 `native/ride/ride_recorder.gd`、`native/tests/b_lifecycle.gd`。改 `native/session.gd` 的 `_ready / leave / _lost / _departed / _expire_reservation / _exit_tree`、`tools/test_physics.py` 的测试目录隔离及 B08 的接收端绑定。`native/test_driver.gd` 仅暴露测试可读的局号、已保存 revision、终局和确认序号。

**接口** `RideRecorder.attach(receiver: RideReceiver, root_path: String) -> Error`、`tick(now_ms: int) -> void`、`suspend_run(deadline_ms: int) -> void`、`flush(reason: String) -> void`、`shutdown() -> Error`。依赖 B04～B08，录制器随 Session 存活，跨 `_reset_room` 保留待恢复游标。仅在离开场景或关闭进程时关闭存储。

- [x] **1 写测试**。注入可控时钟，分别覆盖正常退出、短断回座、30 秒超时、退出前写入尚未完成、重新打开、专项失败、重赛、两个客户端使用独立目录。用旧档样本对比新模块写入前后字节。

```gdscript
# test_save_boundaries_and_rejoin
check(at14999 == 0 and at15000 == 1 and checkpoint_flushes == 1, "save triggers")
check(back.run_id == before.run_id and back.rescues == 1, "same rescue")
check(timed_out.status == "incomplete" and timed_out.finishes == 0, "expiry")
check(legacy_untouched and qa_paths_disjoint and no_secrets, "isolation")
```

- [x] **2 验证失败**。`Test-RideCase b_lifecycle` 应缺少录制器或没有隔离档案。首次保存计时从开骑开始，测试计数不含初始化。
- [x] **3 接通记录**。开局按 `seats[local_index()] - 1` 绑定本端腿位，先确认座位再记账。收到 `accepted / updated / gap` 和 `sampled` 轨迹点时写入当前批次。房主、客机和 AI 各走一次接收器。每 15000 ms 有变化才保存，检查点、暂停断开、终局及主动退出立即排队。普通退出结束未完成局，暂时断开保留游标，回座核对原局，超时或进入其他新局时关闭旧局。
- [x] **4 隔离与恢复**。生产使用 `user://`。存在 `BB_QA_DIR` 时使用其绝对路径下的独立 B 子目录，`tools/test_physics.py` 每次 `run` 为新增档案指定独立子目录，既有 CSV 和日志位置不变。`--bb-test` 或测试脚本没有合法隔离路径时禁写并报告，绝不回退到用户目录。只持久化列出的业务字段，不写地址、票据、节点或原始输入包。异常重启时保留最近完整成长，未确认终点的旧局记未完成。沿用现有通知渠道提示只读或失败。
- [x] **5 复测**。`Test-RideCase b_lifecycle` 出现 `PASS b_lifecycle`。再跑 `--experience-only` 与 `--recovery-only`，确认旧成绩只写一次、30 秒座位过期后不能复用旧凭据。

### B10 · 双进程验收、双平台证据与交接

**文件** 改 `tools/test_lan.py` 的 `relay_pair / mountain / rematch / suite`、`native/test_driver.gd`、`native/net/ride_observer.gd`、`tools/compare_pair.py`、`docs/qa/ride-foundation.md`、`BigBike_HANDOFF.md`、`BigBike-开发清单.md`、`BigBike-双平台开发Prompt手册.md`、`native/README.md`、`README.md`、`CHANGELOG.md`。只更新与 B 直接相关的状态、协议、存档及复测说明，保留历史版本证据。

**接口** `assert_foundation_pair(host: dict, guest: dict) -> None` 放在 `tools/compare_pair.py`，供 `tools/test_lan.py` 和实机日志比较共用。观察器在 `--bb-observe` 下按局输出脱敏的 `BB_FOUNDATION` 终局摘要，`tools/test_lan.py` 在 `--pair-dir` 同时保留两类记录。原 `BB_PAIR` 格式和默认比较行为保留。新参数 `--foundation` 要求两个日志各有一份同局终局证据。

- [x] **1 写联机反例**。延伸 `--foundation-only`，先在复制的客机摘要上改动一个计数，断言比较器拒绝。再走客机救车、掉线回座、超时复位、重复终点和重赛。等真正的已保存 revision，不用固定睡眠推测落盘。

```python
# test_foundation_pair
assert host["run_id"] == guest["run_id"] != replay["run_id"]
assert host["rescues"] == guest["rescues"] == [0, 1]
assert owner_delta == 0 and guest_delta == 1
assert host["retries"] == guest["retries"] == 1
assert host["finishes"] == guest["finishes"] == 1
```

- [x] **2 验证失败**。运行 B08 专项，先确认缺少新落盘证据或比较器漏检。将伪造差异限制在比较器反例，禁止改实际日志。
- [x] **3 完成工具**。双方比较 `run_id,seq,tick,mm,valid,rescues,streak,best,retries,falls,splits,status`，另核对每局唯一归档和各自个人增量。轨迹允许有已标记的缺口。输出最大序列化消息字节、相同视角帧时间 P95、单次档案写入耗时 P95 与最大值。每组保存独立日志，临时目录销毁前复制脱敏证据到 `--pair-dir`，不复制重连票据。
- [x] **4 Windows 回归**。源码矩阵分项完成 B01～B09、原 32 组回归、24 组帧率对照和各条路线。最后一次测试驱动与观察器修正后，重跑相关专项及最终 Windows 包的松岭全程，保留原判据。见[矩阵与异常记录](../../qa/ride-foundation.md#b10--联机与归档验收)和[最终包复测](../../qa/ride-foundation.md#最终-windows-包串行复测)。

```powershell
New-RideQaDirectory
python tools/test_lan.py --app $env:GODOT --project native --foundation-only --pair-dir "$env:BB_QA_DIR/foundation"
$env:BB_OUT = Join-Path $env:BB_QA_DIR 'out'
python tools/build.py 0.5.0-b1 Release windows
$exe = Join-Path $env:BB_OUT '0.5.0-b1/Release/windows/BigBike.exe'
python tools/test_lan.py --app $exe --finish
python tools/test_lan.py --app $exe --foundation-only
```

- [x] **5 核对导出与旧包**。`0.5.0-b1` 是本地 QA 构建标签。两端 manifest 的 `source_sha256`、协议和版本一致。Windows 以最终发行包和协议 8 老包互换房主，两个方向均在开骑前拒绝加入并显示版本提示。
- [ ] **5 补 macOS 原生复测**。Mac 在独立 `BB_OUT` 下用 `tools/build.sh 0.5.0-b1 Release both`，对 `BigBike.app/Contents/MacOS/BigBike` 执行同样的包测试。
- [ ] **6 实体双机**。按 [四种组合](../../qa/V0.4.1-05.md) 互换房主和腿位，每组新建两个隔离目录和独立日志，用 `-- --bb-observe` 运行。先验证补踩、故意超时、双人复位、回座、松岭完赛。留存首次完赛日志后单独验证重赛，避免旧比较器把两局混算。另开局测林间桥缓坡与断桥。每份日志只取一局已完赛记录。运行 `python tools/compare_pair.py host.log guest.log --host-leg left --foundation`，右腿改 `right`。需退出码 0、`matching_finish=true` 和相同团队摘要。另记录两端设备、RTT、明显卡顿与首次失败。
- [x] **7 本地交付复核**。QA 记录版本、平台、命令、实际值、证据路径及设备缺口。已核对最终包两局的累计、唯一归档和操作归属，保留首次失败及复测结果。实机复核仍按第 5、6 步补证。

## B 完成判定

设计第 2～3 节由 B01～B03 验证，第 4 节由 B04、B08、B09 验证，第 5 节由 B05～B07、B09 验证，第 6 节由 B10 汇总。缺少实机时单列“本地回归通过、跨端未测”，不得写成跨端通过。B 独立验收完成后，再按已确认的顺序进入 C 的教学设计。本计划不执行 C。
