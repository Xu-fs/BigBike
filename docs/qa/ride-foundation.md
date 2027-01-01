# 骑行档案合并验收

[PR #6](https://github.com/p1ggy929/BigBike/pull/6) 的 `856a292` 合到主线 `a8f18fe`。15 个冲突文件已核对，保留主线清单、手册和交接进度。合并态开发协议 13，最终包以构建清单为准。原分支没有 PR 工作流和阻塞评审，后文旧包和 Windows 结果均来自原作者。

## macOS 集成回归

本机 Godot 4.5.1，证据在 `builds/coop.vMKOutlT/`，隔离环境变量见[交接](../../BigBike_HANDOFF.md#从仓库根目录复测)。

- `python3 tools/test_physics.py` 首两轮 `merge-phys.log` 和 `merge-phys2.log` 暴露 macOS 对非子进程和已回收 PID 查询报错。改用同进程判断及 Unix ps 探测，未知状态保留锁。退出时解除输入信号引用。第三轮发现倒数末帧已收到开局时丢失回座资格，按活动记录保留。第四轮 `merge-phys4.log` 通过，含归档、重放、写入中断与进程锁。并发测试出现一次 Jolt 任务队列警告。
- `python3 tools/test_lan.py --app "$GODOT" --project native --finish` 首轮合并的测试驱动缩进错误，修正后 `merge-lan2.log` 通过。两进程互换房主和左右脚，完赛 3616、3675 帧，各端仅归档一次。接力危险、补踩、摔车、复位通过。
- 改用 `--foundation-only --pair-dir "$TMPDIR/merge-pairs2"`。第一次客端误将轮换票据视作新局，已在验证票据后明确返回原对局编号。第二次 `merge-foundation2.log` 通过，两次夹具结算均有双方档案和观察对照，含丢包、补发、重连、重赛和旧结算。
- 分段练习不建立整关档案。服务进程向两个连接发布权威事件，仅在客户端按席位存档。后续专服连续骑行见 V0.8 验收。此处未测实体双机与 Windows 合并包。

---

# B 阶段 · 骑行基础架构验证

基线 `c65eae5`，Windows，Godot 4.5.1 Standard，Python 3.12.10。依据[设计](../superpowers/specs/2026-12-31-ride-foundation-design.md)与[实施计划](../superpowers/plans/2026-12-31-ride-foundation.md)。下列 `builds/` 路径均相对本地仓库，产物不随源码分发。

## 改动前

- 在 `builds/b-stage/baseline/` 用基线提交的 native 和 tools 独立副本运行 `python tools/test_physics.py`。32 组脚本与 24 组帧率对照通过。Jolt 作业数上限警告保留。见 `builds/qa-b-2622b276-2855-4d91-85fb-32eebf07be71/physics.log`。
- 原 PowerShell 矩阵的单一参数被展开为字符，`--finish` 参数解析退出 2。修订计划的参数数组类型，保留原断言。首次失败记录在同目录 `finish.log`。
- 本机缺少导出模板，按 Windows CI 固定 SHA-256 校验 Godot 官方 4.5.1 模板后提取到仓库本地 SDK。构建包装脚本发现 py 启动器却找不到其 Python 环境，改用 `python tools/build.py 0.5.0-relay1 Release windows` 成功。见 `builds/b-stage/exports/0.5.0-relay1/Release/windows/manifest.json`，协议 8。
- 帧时间对照使用本地 `builds/b-stage/bench.gd`，RTX 4060 Laptop，Compatibility，1280×720，关闭垂直同步，60 FPS 固定步长，林间桥 AI 同一输入，1200 帧去掉前 120 帧。帧间隔 P95 为 24.718 ms，最大 27.952 ms。见 `builds/qa-b-0f9ec65b-5d62-4c2a-a88c-eb7845addca5/bench.log`。退出出现 ObjectDB 警告。单次采样仅用于对照。

## B01 · 对局身份

首轮缺少 `events`。实现后 `Test-RideCase b_identity` 通过，见 `builds/qa-b-6ed5e842-3f6d-41e4-ac66-f3d2619c6392/case.log`。补测 relay、rejoin、practice 通过，见 `builds/qa-b-e1b06632-e5fe-4525-8977-809ceab5683a/`。确认取消倒数不建局、同帧有序、回座与复位不换局、重赛换局。此处重赛为本地投票夹具。

B01 首次缺接口日志在 `builds/qa-b-a746fc38-0b8c-4890-a617-ad1229251e36/case.log`，夹具加返回值校验后复红在 `builds/qa-b-53da4c55-432f-49cf-9525-635b477993b3/case.log`。两次均由运行器判定失败。

## B02 · 踩踏与分腿事件

- `Test-RideCase b_inputs` 首次缺 fact，改从物理帧起步后确认预期失败。首轮实现另有两处布尔类型推断问题。直接回放时发现自动卸力序号重复会留下缓存，改为依据输入流和曲柄的已消费序号生成下一序号。
- 依次见 `builds/qa-b-e04b6735-ca86-4c17-8d97-fa340105dcf1/case.log`、`builds/qa-b-09a51cc2-c041-4bd6-a370-072f89eebeb9/case.log`、`builds/qa-b-b5604e2e-527b-4bbb-ba31-63a882e58013/case.log` 和通过的 `builds/qa-b-1318c85c-073e-40c8-b985-95b33ecbc3ca/case.log`。覆盖 90、131、132 帧，缓存命中和过期、重叠区间、真实失误与系统卸力。relay、rejoin、b_identity、window 通过，见 `builds/qa-b-83bddb39-9475-4183-8f69-78d104e5697b/`。

## 协议 8 对照

- 原版 Windows Release 两次交换进程建房、加入成功，日志在 `builds/qa-b-45fa4a2f-aa08-4600-b28b-f103842c06d9/`。
- 源码林间桥断桥测试通过。缓坡已通过合流、唯一结算和重赛，但出现 1396 字节的不可靠运动包，超过 1392 字节限制，因此整项失败。原记录见 `builds/qa-b-2622b276-2855-4d91-85fb-32eebf07be71/forest.log` 和 `forest-jump.log`。保留原 MTU 检查。

修正参数后单独验 `--experience-only`、`--recovery-only`、`--mailbox-only` 均通过。协议 8 `--finish` 原始日志见 `builds/qa-b-81d64883-d865-425e-abe8-b6c524aa2626/finish.log`。首组相位 6.96/6.96，首次收敛 1015 ms。随后脚本等双刹停车时，双方已经因接力超时共同摔车，期望 attempt 1，实际 2。需要区分测试输入时序与真实操作，不改变接力时限或相位判据。

## B03 · 关卡事件和轨迹

`Test-RideCase b_history` 首红缺 RideHistory.step，见 `builds/qa-b-2f7624d3-9a57-49bd-baaa-044ad8f357f7/case.log`。补测接力时夹具无路面，车辆双轮离地，计时按规则暂停，导致断言失败，见 `builds/qa-b-feea42c2-a803-43f4-83c7-9a74d84fd0c7/case.log`。补入真实训练场路面后，`tools.test_physics.compare_history` 三档均得到 9 条同序事件、300 个周期样本、120000 mm。另测六次复位、三次跌落、终局幂等，及 b_identity、b_inputs、relay、branches、course_modules、rejoin、ride_experience 通过，见 `builds/qa-b-efeecf4e-1cac-4dcb-981d-ef5b4c19d2c8/checks.log`。保留首次 30 FPS 的 Jolt 警告。

## 分支与兼容性决定

暂停期间上游更新至 `1245d6f`（协议 10）。按用户指示保留 `c65eae5` 上的本地改动，不同步主线。B 改用独立协议 1009。协议 10 对照包从独立目录导出，未合入当前工作区源码。

在 B 的协议接入前，先将未修改的协议 8 和 10 包相连作对照。Godot 在 Session RPC 校验阶段报错，未进入正常版本提示。见 `builds/qa-b-b36e9cff-bc75-4ec2-8623-947bb984a399/`。这两个版本的 RPC 方法表不同。后续分别记录 B 与各版本测试，不能把引擎拒绝等同于应用层版本提示。

B01～B03 接入后的 `python tools/test_physics.py` 全量回归退出 0，含原 32 项与 24 组帧率对照，见 `builds/qa-b-b9afe025-87f0-4338-be0f-34cb8388a715/physics.log`。

## B04 · 接收、补发与终局

首轮 `Test-RideCase b_receiver` 缺接收器，见 `builds/qa-b-56242ffd-9142-47ef-abd2-7425ba109288/case.log`。首次实现通过后，三档和关联用例见 `builds/qa-b-6332ecd9-dd23-49c1-bd98-8f5b148bce52/checks.log`。独立审查补测 65 条乱序溢出后再次丢号、旧帧缓存行失效后重发。首轮均复现卡住，见 `builds/qa-b-425ae5b7-0810-4c67-a73b-b77b25f85297/case.log`。修复请求上界释放后，三档全部通过，60 FPS 证据 `builds/qa-b-da70b27b-ecc9-4d5f-9ee4-974ecbd97545/case.log`。

## B05 · 个人成长累计

`Test-RideCase b_profile` 首轮缺 apply_summary，见 `builds/qa-b-1aceb1b5-e1fe-41c5-a230-1bf834f19a7b/case.log`。首次接入后测试错误沿用上一局腿位，未完成局计数断言失败，见 `builds/qa-b-6d48c1d9-45bd-4e13-9315-b4f7f14c0917/case.log`。改按本局座位取腿位，JSON 重载、同号滑行、换腿、AI 操作剔除和未完成局保留成长通过。三档与前四项关联回归见 `builds/qa-b-b76349f2-c649-4851-b285-f7d7d8911df8/checks.log`。

## B06 · 存档、备份与写入互斥

`Test-RideCase b_storage` 初次缺模块，随后夹具名 seed 冲突。修正后追加异常注入，发现替换失败会多留备份，运行中档案全坏时不能继续写。首次与复现见 `builds/qa-b-fd0182a9-25a9-4fe0-87ae-266eb7a72108/case.log`、`builds/qa-b-4095fa62-f2db-427d-838c-bfdd000407aa/case.log`、`builds/qa-b-f39577e2-532f-4758-8fdb-018f60bac77b/case.log`。修正后，Windows 真实子进程锁冲突、退出接管、后台保存、内容校验、3 份备份、新版只读、失败重试和退出等待均通过。三档与前五项回归见 `builds/qa-b-120d60da-b311-42a7-8d64-6c595e2a913e/checks.log`。未做物理断电试验。

复核轮在 `builds/qa-b-5414dadf-190b-417e-8de6-6a9183f3b272/case.log` 复现混合大小写新版档被覆盖、校验字段类型错误、写入阻塞时原锁被接管仍可写。改为检查实际文件名及字段类型，在替换前重验锁标记。三档复测和 B05 回归通过，见 `builds/qa-b-ad56fcc5-d467-454d-8a88-c23b8a2ed581/checks.log`。进程间目录锁适用于遵守协议的写入者，外部强行移除锁与文件替换之间仍有极短时间差。

## B07 · 历史保留与恢复

`Test-RideCase b_retention` 首次缺模块。补齐类型后通过基础清理，扩测发现重启重发改变分组与缺口、备份同版重试卡住和无关 pending 被改名。证据在 `builds/qa-b-9bfadb53-4910-4acd-baab-12d278838d34/case.log` 与 `builds/qa-b-8ba8dcea-a061-4c34-bcc6-9424e863cec9/case.log`。修复后通过三档、存档和前序回归，见 `builds/qa-b-de8a1326-09bc-46ea-a465-5e767819abb7/checks.log`。构造 501 局普通摘要、31 局明细后保留 500 和 30，另保留最佳、收藏、回座及多重保护记录。测试覆盖两处索引发布中断、回退和重建，未测 500 次完整骑行。独立 Windows 目录联接检查见 `builds/qa-b-bbf96fed-0c72-496f-9688-e6127a5d2a46/case.log`，链接目标未被改写。

满额后刷新最佳再回退、删除时中断、取消收藏失败三类组合原本会丢失明细或留下失效引用。故障注入见 `builds/qa-b-e36ac27d-13b5-444c-b240-615538282370/case.log`。现在保留每份有效备份对应的最佳，先更新索引与摘要，再删除对应块。补测 3 份备份轮转、收藏重试和重启，见 `builds/qa-b-401138cf-a112-4739-b322-106fe8b1ceff/case.log`。三档和相关回归见 `builds/qa-b-7911c207-633d-4df4-b555-1df42e9ca2f7/checks.log`。

第二轮故障注入使单条收藏持续写入失败，见 `builds/qa-b-944525e4-047f-487a-a26f-723c9aa856fc/case.log` 和 `builds/qa-b-c9453f51-97cf-4ecd-8aff-5c11550a5b20/case.log`。改为按局隔离失败请求，其他局终局与成长照常写入，未完成的收藏支持在关闭档案前重试。60 FPS 分项见 `builds/qa-b-a53df458-a1ae-4f6d-837d-12523e26fe61/case.log`、`builds/qa-b-8c5f7820-ef9e-46e9-8484-fb85cf26b950/case.log`，其余复测见 `builds/qa-b-5669bd42-2a94-4517-8107-4bd013edefe7/checks.log`。

B01～B07 组合回归在当前工作区文件的独立副本中运行 `python tools/test_physics.py`，39 个不同脚本、轨迹三档与原 24 组帧率对照全部通过，见 `builds/qa-b-a2d994fb-fe8f-475d-97c0-2dfa9adc7d02/physics.log`。

## B08 · 协议 1009、轨迹与回座

保留本地分支，独立协议 1009。统计可靠分批，轨迹另走通道，运动帧只压缩键名，解码后保持原字段、类型与字节。`Test-RideCase b_sync` 首次缺接口，见 `builds/qa-b-4c79dec9-1c5e-4c1a-b225-172149a6b73e/case.log`。`python tools/test_lan.py --app $env:GODOT --project native --foundation-only --pair-dir "$env:BB_QA_DIR/pair"` 初次发生脚本重名，修正后确认缺少摘要。分别见 `builds/qa-b-7c2b0a6c-3b9a-417e-a662-f881750bab56/lan.log`、`builds/qa-b-cc030288-5c92-49ae-9757-2c922b06e680/lan.log`。

- 补发窗口为 256 条。1～300 中游标 44 补发 45～300，游标 43 改用累计值并保留缺口。采样时序异常和键类型不一致见 `builds/qa-b-3dbac949-1633-4ba3-9980-1eff15146160/case.log` 与 `builds/qa-b-3c63aa75-8cd4-4cc6-8351-21f101fe3afd/case.log`。修正后 30、60、144 FPS 均通过，依次见 `builds/qa-b-660e0add-a512-443d-9c35-65eba66c1977`、`builds/qa-b-adb7a5ea-2cc4-4558-b397-0d5e788260ab`、`builds/qa-b-3d6c38df-dc2a-4cd3-911e-c89f6c368d23` 中的 `case.log`。夹具统计参数最大 980 字节，森林运动字典 1360 → 1072 字节。
- 松岭 `--finish` 初测通过，见 `builds/qa-b-f6b37696-3d33-4b1f-af96-c99a25047778/lan.log`。修正后的 `--foundation-only` 见 `builds/qa-b-db19fcf4-7168-4a69-a4f3-99889cc76b81/lan.log`。回座后双方同局 seq 5、有效各 1、最长 2，夹具终局 seq 6，重发十次只关闭一次。旧局终局不影响重赛。真实归档另测。

森林两条路线在 `builds/qa-b-06a0b841-4db0-46da-b8fe-ea677ce41089` 下保留。`--route forest` 与 `--route forest-jump` 均完赛、重赛成功，共同闸门信号帧分别为 582 和 719。见 `forest.log`、`forest-jump.log`。新增用例在 B10 另核对断线之前的补发进度。

## B09 · 正式存档与退出恢复

Windows 同机双进程额外检查使用 `python builds/b-stage/crash.py --app $env:GODOT --project native`。先让房主发力，客机断开，等待暂停进度写入档案和索引。强制结束该测试房主进程，保留隔离目录原件和锁，再在该目录重新启动客户端。`builds/qa-b-fb6a863a-348b-4947-8b76-eb67f7ec313a/crash.log` 显示同一局号和 seq 3，76 帧、38 mm、1 次有效发力、0 次完赛，状态从 active 变成 incomplete，版本只推进一次。只验证了最近完整保存后的进程中断，未做物理断电。

### 同机窗口帧时间与 AI 实际记录

与基线同一 `builds/b-stage/bench.gd`、设备、显卡、画质和镜头，运行 `& $env:GODOT --path native --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 --disable-vsync --fixed-fps 60 --quit-after 2400 --log-file "$env:BB_QA_DIR/bench.log" --script (Resolve-Path builds/b-stage/bench.gd)`。对照组替换为 `--path builds/b-stage/baseline/native`。每次独立目录并重定向测试环境。两组均在第 832 帧起跳，随后失误复位，1200 帧末位置为 18.078208 m。

| 轮次 | 帧间隔 P95 / 最大值（ms） | 本地证据 |
| --- | --- | --- |
| B09 首次 | 13.993 / 19.107 | `builds/qa-b-97cb3284-b6d3-41be-91fb-032326792ee7/bench.log` |
| 基线紧邻复测 | 13.328 / 19.765 | `builds/qa-b-344c81c9-a181-4d47-93ad-d8076f974d68/bench.log` |
| B09 紧邻复测 | 13.185 / 40.609 | `builds/qa-b-46bb4764-98c3-4fbc-ac0f-3252b5c5e5f4/bench.log` |

最初基线与本轮间隔较长，P95 明显不同。相邻复测的 P95 接近，B09 有一次最大帧间隔偏高，原因未定位，样本不足以判断提速或排除偶发卡顿。基线退出再次出现 ObjectDB 警告。B09 首次运行后按索引读取 `ride-foundation/ride-history` 全部块，核对 188 条连续事件、100 个 12 帧等间隔样本，个人有效 12 次，AI 10 次没有计入个人。

### 生命周期专项与重连

- `Test-RideCase b_lifecycle` 首次缺少录制器，随后 Windows 路径斜杠比较失败。修正后第一次通过。依次见 `builds/qa-b-554af9f9-834e-4bb3-864c-9ddf9b2c1576`、`builds/qa-b-05306434-bf66-413a-aa2a-75372ac82f46`、`builds/qa-b-65341258-1257-4e79-b898-96ae72efc953` 中的 `case.log`。
- 扩测暴露开局已收但进入骑行状态前断开会清票据、直接 attach 未校验隔离目录。另修正测试对 JSON 浮点数字类型的期望。复现见 `builds/qa-b-2dd64467-414d-4732-a945-5fb59c00f2df/case.log`，修正后见 `builds/qa-b-5b3e6b31-d7de-4bc9-97ff-cf09536e44c8/case.log`。三档和十项关联回归见 `builds/qa-b-d7d05c08-d155-414a-aff3-4de186b91faa/checks.log`，同目录的第二个 Session 只读符合预期。覆盖 14999/15000 ms、检查点、同号终局、失败专项、跨局重试和四份旧档原字节不变。
- `--experience-only`、`--recovery-only` 见 `builds/qa-b-c7906e1e-f784-4a7e-ad57-ce41833e23b0` 与 `builds/qa-b-05e680fe-1e26-42ba-86d4-4ada19badf86`。座位释放观测间隔 29.985 和 29.921 秒，旧凭据拒绝后可重新加入。无 QA 目录的临时场景只读路径探针见 `builds/qa-b-98bb21a1-08f1-43a0-bbab-1d2aea96f34b/prod-path.log` 和 `builds/qa-b-7bff0726-e8aa-4345-8a46-593e34d247d3/test-path.log`。普通启动选择 `user://`，测试启动禁写。若磁盘持续不可写，退出后无法保留内存里的未保存进度。

加帧号和后台写入回调的诊断副本 `builds/b-stage/profile_frames.gd` 跑相同输入，见 `builds/qa-b-11fd34d1-f336-418b-bd6c-7d998fe84371/bench.log`。P95 为 13.246 ms，最慢帧 20.040 ms 出现在第 836 帧，后台一次保存耗时 96.525 ms，在第 987 帧收到完成信号。本次未重现 40.609 ms 的峰值，不能将其归因于存档。

### 30 秒回座边界与跨局路线

独立审查后新增回放，`builds/qa-b-75b4cc7f-b7e9-4097-a978-d30272825561/case.log` 复现客机独自过期后无法续记、下一局首个运动帧前沿用上局路线。暂停不会写入成绩分组，但极早终局会。现由房主决定是否回座，客机本地截止时按未完成保存，同一进程仅在票据、地址、局号、腿位、版本和恢复消息都匹配时续记，按当前累计创建更新版本。新局清空旧路线。

`builds/qa-b-06f495cb-df8f-4f99-9cb2-c7587ff462ab/case.log` 和 `builds/qa-b-8155250b-04f2-4a0f-9d60-3e8c09e4b597/case.log` 通过。三档回放和关联回归见 `builds/qa-b-50986e5b-16a7-4b60-b3a4-fc717df4e500/checks.log`。同机 ENet 的 `--foundation-only`、`--recovery-only`、`--experience-only` 见 `builds/qa-b-f89c49de-d44a-4d06-9ca5-b8fde9c095f1`。旧凭据在 30.0 秒后被拒绝。跨截止时间的极端时序由 Session 固定回放验证，同机 ENet 未注入临界延迟。

### 同机 ENet 临界回座补测

在上述回放之后，用独立回环 UDP 转发脚本只延迟客机断开方向的报文。`python builds/b-stage/delay.py --app $env:GODOT --project native` 首轮在回座后 6 秒内等待全部补发进度写盘失败，见 `builds/qa-b-66319978-319e-4c7f-bd7a-367fe38223f8/delay.log`。客机已恢复在原局，临时关档撤回的版本 7 已存，补发进度版本 8 仍等待 15 秒周期。客机断线后房主还会多骑一段，因此时间、里程应与房主暂停值核对。

`python builds/b-stage/delay2.py --app $env:GODOT --project native` 先核对完整摘要与序号，再跨一次保存周期等待实际写盘。见 `builds/qa-b-3b9f175e-682d-4063-85cb-64954e269837/delay.log`。房主于 1.953 秒暂停，客机 30.093 秒存为未完成，获准回座后于 44.109 秒确认写入 154 帧、40 mm、seq 6、版本 9。终局夹具两端同局 seq 7、版本 10，各记 1 次有效发力和 1 次完赛。没有改变房间、个人保存周期或原有断言。仅验证同机回环和夹具终局。

## B10 · 联机与归档验收

### Windows 源码矩阵

按[计划](../superpowers/plans/2026-12-31-ride-foundation.md)在仓库根设置隔离目录。物理命令为 `python tools/test_physics.py`，联网命令为 `python tools/test_lan.py --app $env:GODOT --project native <参数> --pair-dir "$env:BB_QA_DIR/<组名>"`。本轮把矩阵分进程运行，日志相对 `builds/`。观察器后续针对重赛再断线的复核另列。

| 内容 | 实际结果 | 证据 |
| --- | --- | --- |
| 物理与轨迹 | 32 个原脚本加 9 个 B 脚本均出现通过标记，30/60/144 FPS 轨迹一致，24 组帧率对照均完成 | `qa-b-a9741ac2-aaac-4c1e-b05b-a815a85e0c91/physics.log` |
| 松岭 `--finish` | 10 次握手与混版拒绝，交换房主和腿位，两局各一次结算。左腿房主 seq 780，有效 40/39，右腿房主 seq 714，有效 41/40。双方各局各记 1 次救车 | `qa-b-b1969ee3-eee5-47bf-a40c-b73ed03efbab/finish.log` |
| `--experience-only`、`--recovery-only`、`--mailbox-only` | 旧成绩、协作重赛、邮箱延迟通过。30.016 秒后旧票据被拒绝，可重新加入 | 同目录下三个同名 `.log` |
| `--foundation-only` | 双方 seq 9、有效 1/1、救车 0/1、重试 1、跌落 1。个人救车增量分别为 0 和 1，重复终局与重赛无重复归档 | 同目录 `foundation-only.log`，夹具局号 `84190d4e9f3b9f35d2f903afe79dced1` |
| `--route forest-jump` | 断桥完赛 seq 4181、有效 147/146、重试 1，629 个共同比对帧的闸门信号一致，两端同意重赛 | `qa-b-607b9a4d-d9bf-4f65-97f9-0829d0bd08c9/forest-jump.log` |
| `--route forest` 首次 | 与物理、断桥、松岭及导出并行。回座后尝试 3 在检查点 1 再次进入保护暂停，客机最后收到 tick 28，房主 tick 90。300 秒等待完赛超时。并行负载是可能因素，未证明直接原因 | `qa-b-c8c930ef-6445-4785-91e0-ec2cdf79d34e/forest.log` 与 `forest/6da89403e5a272af0883b8a0556117e8/` |

物理日志保留 16 条同目录多个 Session 竞争单写锁的只读提示，另有 Jolt 作业数上限和 ObjectDB 退出警告。联机首轮确认完成的 5 对日志分别以默认参数和 `--foundation` 运行 `python tools/compare_pair.py <host.log> <guest.log> --host-leg left`，右腿改为 `right`。全部返回 `matching_finish=true`。按局号目录只保留 BB_RUN、BB_PAIR 和 BB_FOUNDATION，检查未发现回环地址、重连票据或用户文件路径。

统计 RPC 的序列化参数最大 1000 字节，不含网络头。松岭四个客户端各 9 次后台写入，分别测得 P95 198.237、190.517、187.539、178.435 ms，样本较少，均等于各自最大值。断桥两端为 24、25 次，P95 分别为 189.933、193.673 ms，最大值为 196.813、194.533 ms。数值为队列工作线程单次写入用时。窗口帧间隔见 B09。

### 重赛观察与构建

`builds/qa-b-888f6c1c-7de9-4562-9582-ec4543670e01/probe.log` 复现首局完赛、重赛再回座后，实际档案正确但客机 BB_PAIR 结算次数显示 0。重置观察器计数基准，补第二局回座夹具。`builds/qa-b-604323d8-a7ed-43d1-ab47-1c7a393eb75a/lan.log` 显示普通补发在断线前补齐至 3，重赛后两局各有独立终局证据。反向松开边沿见 `builds/qa-b-86fefe23-355b-41e9-8883-b2a1f2284780/case.log`。

- 早期导出见 `builds/qa-b-4b646989-ec04-46a9-b028-92ccff3ad3fb/build.log`。观察器修正后另设 `BB_OUT=builds/b-stage/verified` 的绝对路径运行 `python tools/build.py 0.5.0-b1 Release both`，见 `builds/qa-b-62889f48-c743-48c5-a81b-bfa2c5bafc58/build.log`。两端 manifest 对应 Godot 4.5.1、协议 1009、构建 0.5.0-b1。对 native 目录复算源码摘要与两份 manifest 一致，`e9932f5961e12b89af9443b4046cc5a836cfbfc39c829112bf93494318f18b0d`。
- `python builds/b-stage/pkg-verified.py 0.5.0-b1` 校验两个 ZIP 的完整性、Windows 包内三个文件与导出原件一致、macOS 包内含可执行文件及资源。产物均在 `builds/b-stage/verified/`。Windows 压缩包 `BigBike-0.5.0-b1-Windows.zip`，macOS 交叉导出包 `0.5.0-b1/Release/macos/BigBike.zip`。未进行 macOS 原生启动或签名可信度验证。

### 首次包测及异常复核

- `--foundation-only` 的初次失败为缺少比较器，见 `builds/qa-b-cac07566-e6a9-4ba1-8bd4-4cfe9afe24db/lan.log`。实现后首绿见 `builds/qa-b-87e3c2fc-3fcb-420b-b3db-a4345cdfbad3/lan.log`，默认和增加 `--foundation` 的两份输出见 `builds/qa-b-d41fc19e-3526-43ca-ba58-0d3152912648/`。反例只修改内存中的副本，重试计数差异被拒绝。
- `builds/qa-b-468e6e3b-41b9-41d6-80ce-ace030570cb4` 保留 `builds/b-stage/check_version.py` 将上面导出的包与 8、10 旧包交换房主的四份日志。协议 8 两个方向均明确拒绝版本。协议 10 两个方向均未开骑，Session RPC 表校验报错，一端显示连接中断，另一端显示超时，版本提示检查失败。协议 8 与 10 旧包之间也有此差异，见 `builds/qa-b-b36e9cff-bc75-4ec2-8623-947bb984a399` 中 host0 与 guest0 的 godot.log。早期 B 包交叉复核见 `builds/qa-b-3ec69fd9-4313-429f-ad39-bce7848fe223`。未合入另一条开发线，双方须使用相同构建与协议。
- `builds/qa-b-33832b9d-1c87-4a0d-a25e-46e4972e6547/forest.log` 第二轮缓坡单独启动，后半程存在构建及另一组联机活动。尝试 3 在里程 783.30 m 离地，随后在检查点 5 发生 miss。最终双方 seq 6311，17145 帧，已结算一次，但多一次复位，实际尝试 4、重试 2，因此原判据未通过。事发前约 7 秒物理时间处，双方有一次约 1.24 秒的观测间隙。相关分析见 `builds/qa-b-4b84a3ed-5a78-4f6d-9c31-3bd8f4fe9c9a/forest-audit.log`，没有足够证据确定具体失误原因。
- 上述 `verified` 目录的 Windows 包初次 `--finish` 在第四组双刹松开阶段接力超时，客机观察到尝试 2，预期 1。见 `builds/qa-b-97a35370-23d3-4269-9173-e5fc1882405b/finish.log`。首组全程完赛，没有将整轮判通过。此包及中间源码摘要只用于定位问题。

### 林间桥串行对照

单独运行 `--route forest`，不与其他路线或构建同时启动，保留原 300 秒时限、尝试号 3 和一次复位断言。`builds/qa-b-2c1f904b-29ef-4908-9db1-aea0ef1727d4/forest.log` 通过。双方有效 177/176，各一次共同重试、零跌落，719 个共同帧的闸门信号一致。针对 `forest/ae5c0a93bec381fada9efc457dbf2ad1` 的两个日志，默认比较与 `--foundation` 都通过，578 个共同运动帧。统计参数最大 1000 字节，房主 25 次保存 P95 135.290 ms、最大 145.601 ms，客机 26 次 P95 135.927 ms、最大 156.652 ms。

用 `builds/b-stage/capture.py serial-forest` 单独保留隔离测试的房主事件和轨迹块。重赛后目录有两局，诊断脚本最初按单局解包失败，改为读取块最多的首局。`python builds/b-stage/trace.py serial-forest` 验证 5680 条事件连续，14928 帧正好有 1244 个周期采样，缓坡路段没有自动卸力事件。本轮通过说明串行条件下可以满足原判据，前两轮异常仍保留。此轮使用更改测试状态文件发布方式之前的测试驱动。

### 测试状态发布与终局观察器复核

- 初版观察器在首次终局后停止采样，可能隐藏随后多出的一次结算。补测 `b_sync` 的失败与修正见 `builds/qa-b-6396c12d-bf80-4a1b-aa6d-670f3ee9a11c/case.log`、`builds/qa-b-a68ae5f8-c942-443b-8951-b8cbc615d56d/case.log`。同局同身份的结算计数改变时继续记录，换局、换座或离房后不拼接旧日志。
- 右腿房主预热探针在 `builds/qa-b-d32fb4ae-0943-40f1-8924-dabd30449770/warmup.log` 中捕获 487 次读取里 399 次空串，双松脚一次等待耗时 719 ms。测试驱动原本先清空 state.json，再写序列化后的快照。现改为完整写完临时文件再替换，命令立即确认，普通状态每 16 ms 最多发布一次。保持物理、输入、850 ms 判据不变。修改后 `builds/qa-b-49f7ec98-46bf-40ac-b91d-6b32d89cd614/warmup.log` 407 次读取没有空串，解除双刹两端仍为尝试 1，曲柄相位 6.96/6.96。`builds/qa-b-b82c2678-d0af-4fec-b92e-4b00c59f34a4/locked.log` 验证 Windows 占用 240 ms 时旧文件不变，放开后正常获得新命令确认。源码重赛及回座专项见 `builds/qa-b-ece4de1c-11ff-4e10-a9a6-e3e1b6f896a1/lan.log`。

### 交付包

最终两端使用 `BB_OUT=builds/b-stage/release-b` 的绝对路径，`python tools/build.py 0.5.0-b1 Release both` 和 `python builds/b-stage/pkg-release-b.py 0.5.0-b1`。见 `builds/qa-b-11ddbe5f-a3a1-41a6-a0aa-1a3c735f7669/build.log`。两侧 manifest 与本地 native 重新计算的源码摘要相同，`e5c78546f05fc64fe2abb65fd7d5f887d7878dfbda4d73248f7b9697ec6de036`。交付包请用下表版本，前述中间构建只用于诊断。

| 相对 builds/b-stage/release-b/ 的文件 | SHA-256 |
| --- | --- |
| `BigBike-0.5.0-b1-Windows.zip` | `d6dee164a3cd03935a7e3e74c8d92568cfbfdee082fda9186acc28e0e64051bf` |
| `0.5.0-b1/Release/macos/BigBike.zip` | `8dbd54f00288fce752b30ab8034f8f42e4d0e4970f2db2b3ce530eeef35b92a1` |

`builds/qa-b-6fec74d3-4220-4545-856d-fd11ca547475/foundation-only.log` 显示 Windows Release 两组夹具分别为 `b1c947cc0a4242e86dcceb5a0067b543` 和 `1c8af3ec3cd69f54df2c6061c818a11f`。两局各自唯一结算，断线、补发与回座通过。

### 最终 Windows 包串行复测

使用 `release-b/0.5.0-b1/Release/windows/BigBike.exe`，每轮单独设置 `BB_QA_DIR`。该包的 macOS 与 Windows manifest 均为 Godot 4.5.1、协议 1009、构建 0.5.0-b1，重新计算的源码摘要与两份清单一致，两个 ZIP 的 SHA-256 也与上表一致。

- 原 `qa-b-6fec74d3-4220-4545-856d-fd11ca547475/finish.log` 在第二位房主前往 CP2 时按用户要求退出。恢复后首轮 `qa-b-03cbdea0-d572-4fe6-b518-55b03d6d1884/finish.log` 首位房主完赛，第四组在 859 ms 读取到 6.92 / 6.73 rad，超过 0.02 rad 判据，退出码 1。失败前约 300 ms 内两端重复读到同一时刻的快照，随后物理帧恢复推进。20 个共有物理帧的权威源角差为 0，约 984 ms 后显示角收敛。观测停顿的原因未确定。
- 单独执行 `python -u tools/test_lan.py --app $exe --finish --phase-trace "$env:BB_QA_DIR/phase.jsonl" --pair-dir "$env:BB_QA_DIR/finish"`，退出码 0。四组均为 6.96 / 6.96 rad，未取整角的最大差为 0.003083 rad。`python tools/phase_probe.py "$env:BB_QA_DIR/phase.jsonl"` 离线复核四组通过，四个人为增加 0.07 rad 的反例均被拒绝。日志位于 `builds/qa-b-71271673-f76c-4d21-9eb1-e0a4c428e59f/`。
- 在上述目录的 `finish/<局号>/`，用 `python tools/compare_pair.py <host.log> <guest.log> --host-leg <left|right> --foundation` 独立核对两局，输出为 `compare-left.json`、`compare-right.json`。双方各过 24 道门，每局各结算并归档一次，两个比较均为 `matching_finish=true`。主客机的轨迹缺口分别为左腿房主局 0/1、右腿房主局 0/2，均有记录，累计与终局摘要一致。

| 房主腿位 | 局号 | 终局序号 | 骑行帧 | 共同运动帧 | 权威源角最大差 |
| --- | --- | --- | --- | --- | --- |
| 左 | `2b581b385a1048a6348c7a092f647e2c` | 868 | 3619 | 288 | 0 rad |
| 右 | `12a48c6132a61f49c0ee9ff704e93d76` | 865 | 3660 | 285 | 0 rad |

最终 Windows 包与 `exports/0.5.0-relay1/Release/windows/BigBike.exe`（协议 8）互换房主。两次均在客机见到“版本不匹配，请使用相同构建”，房主仍处于等人状态。证据位于 `builds/qa-b-4b5b95bf-2ed6-4623-ad3d-eb551e35ebd7/mixed-0.log` 和同目录 `mixed-1.log`。在新隔离目录用 `builds/b-stage/check_version.py $exe $old` 复测，分别设 `$env:DIRECTION` 为 `0` 和 `1`。

### 平台缺口和变更清单

- 测试机只有 Windows，缺少 Mac 与独立第二台电脑。未测 Mac 原生启动、实体双机四种组合、外网和低配设备。按[实施计划 B10 第 5、6 步](../superpowers/plans/2026-12-31-ride-foundation.md)和[实机矩阵](V0.4.1-05.md)补测。双方同构建，各自设置独立的绝对 `BB_QA_DIR`，`-- --bb-observe` 启动，每次只取一局。`python tools/compare_pair.py host.log guest.log --host-leg left --foundation`，右腿改 `right`，核对退出码 0、`matching_finish=true` 与同一份团队统计。
- 修改 16 个文件。文档为根目录手册、开发清单、BigBike_HANDOFF.md、CHANGELOG.md、README.md 和 native/README.md。原生代码为 native 下 build_info.gd、net/ride_observer.gd、physics/crank.gd、ride/course_run.gd、ride/ride_controls.gd、session.gd、test_driver.gd。工具为 tools 下 compare_pair.py、test_lan.py、test_physics.py。
- 新增 39 个文件。含本页及链接的设计、计划，以下 18 个脚本各自附带同名 .uid。native/net 下 ride_receiver、ride_sync。native/ride 下 history_store、player_profile、profile_store、ride_events、ride_facts、ride_history、ride_recorder。native/tests 下 b_history、b_identity、b_inputs、b_lifecycle、b_profile、b_receiver、b_retention、b_storage、b_sync。原有 .agents 文件未纳入本任务，builds 目录为本地测试材料。
- 在 `feature/forest-environment` 的 `c65eae5` 基线上完成本地验收。验收后按用户要求单独提交 B 阶段，由用户自行推送和创建 PR。验收期间仅做远端只读检查，未触发远端 CI。
