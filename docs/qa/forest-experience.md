# 第四阶段 · 游戏体验（P2）

基线：上游 PR #3 已合并（c1b8def），本地 ec08421 的文件内容与该合并提交一致。本轮仅修改本地源码，未提交、推送或发布构建。Godot 4.5.1 Standard；通讯协议从 6 更新到 7，两端必须同时更新。

## 实现

| 功能 | 入口及行为 |
| --- | --- |
| 地图选择、缩略图 | 首页「选择地图」，松岭与林间桥均可预览真实路网；林间桥金色线为断桥分支。方向键 / 手柄方向键 / 鼠标选择。 |
| 开场镜头 | 准备后利用原有三秒倒数推近起点，纯表现，与房主开始时刻解耦；选择地图页可关闭镜头，当前运行会保留设置。暂停恢复不重复播放。 |
| 检查点动画 | 权威 CP 增长时弹出提示与本段成绩，短暂淡出；关闭提示后不显示。 |
| 剩余距离与分段时间 | 林间桥根据权威路线总长与里程计算；分岔前按当前建议线路估算，松岭双圈基于已通过标记门估算。房主 60 Hz 累计骑行 tick，复位保留，暂停及倒计时不计入。 |
| 弯道预警 | 从当前路段与明确后继的曲线水平切线预判未来约 16～42 m 内转向，未决定分支不强行预测。松岭按当前圈及进圈距离提示。 |
| 摔车原因 | 根据实际规则枚举解释撞闸、断桥跌落、失衡、漏门/离路与主动复位；不是额外的物理事故分类器。 |
| 结算与最佳 | 终点统一显示总用时、分段、有效踩踏、跌落和跳跃。course-results-v1.json 复用原纪录的完整性检查和原子写入；按完整赛道配置、实际分支、协作/AI、腿位与辅助档隔离，旧 practice-v1.json 不删除。 |
| 快速重赛 | 单人全程直接进入新一轮倒数，保留 AI、腿位与辅助档；四项专项保留原准备页重试；联网双方确认后同房间开始，任一方可取消，尝试标识递增，计时清零。 |

## 验证

- 从仓库根目录执行 `python tools/test_physics.py`，新增 `native/tests/ride_experience.gd` 验证地图、镜头、时间格式、左右弯、失败提示、结算单次记分、记录隔离和重试。
- `python tools/test_lan.py --app "$GODOT" --project native --experience-only` 是明确的 QA 终点夹具，验证真实 ENet 上的两端成绩、保存、重复结算过滤、双人确认和撤销；不是全程骑行。
- `python tools/test_lan.py --app "$GODOT" --project native --finish` 检查松岭原有联机/练习流程。
- `python tools/test_lan.py --app "$GODOT" --project native --route forest` 和 `--route forest-jump` 检查两条完整路线、同步分段与重赛。
- 使用非 headless 的 Godot 执行 `--path native --script res://tests/ride_experience.gd --rendering-method gl_compatibility`，设置隔离的 BB_QA_DIR，截图为地图选择、开场、检查点、结算。截图中的检查点和结算使用合成测试状态，不是实际跑出的成绩。

## Windows 本地验收记录（2026-12-30）

日志均在 `builds/qa-experience-20261230/`（不进入 Git）。

- 原 28 组自动回归及 24 组帧率对照通过（physics.log）；最终版本 29 组自动回归与 24 组帧率对照全部通过（physics-final.log）。新增体验专项、最终协议导入和实际 OpenGL 渲染通过（experience-final.log、experience-render-final.log）。导入首轮出现 CourseMap visited 类型推断错误，明确 bool 后通过。
- 松岭实际 ENet 首轮在相位采样阶段读取状态文件超时，保留 lan-pine.log；完整重测通过（lan-pine-rerun.log），包含启停、练习、配置拒绝、十次连接、复位、重连、两种房主完赛与唯一结算。
- 林间桥缓坡实际 ENet 完赛，两端权威 tick 与七段时间一致：[14136,945,3066,6264,8078,9252,12363,14136]（lan-forest.log）。首轮发现一次 1408 字节的不可靠包超过 1392 字节 MTU；压紧路网运动包，移除未消费的 velocity、可推导的 wheel_rate 冗余，分段数组并入 trail。可靠快照保留完整数据。
- 断桥路线已在紧凑协议下实际 ENet 完赛并核对七段时间（lan-jump.log）：[12874,947,3069,6269,8091,9268,11098,12874]，两端一致；该次未发现 MTU 超限警告。两个长路线旧版测试脚本先等房主开骑、再等待客机已结束的倒数，导致重赛断言超时；实际双方已进入 attempt=4、CP0。已修正测试为先等待两端倒数，再等待两端开骑；新增最终协议短程真实 ENet 夹具在松岭和林间桥均通过（lan-experience.log、lan-experience-forest.log），确认纪录仅写一次、单边确认可取消、双方确认后新计时与原腿位均正确。旧长路线脚本的退出断言失败保留，不将其整体标作通过。
- 截图文件：map-selection.png、intro.png、checkpoint.png、settlement.png。均是实际窗口渲染；展示结果中的数据为明确的 QA 夹具。尚未进行 macOS、实体双机、外网、真人首通，不以模拟截图代替真人完赛。
