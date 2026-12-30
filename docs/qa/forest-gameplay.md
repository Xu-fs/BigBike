# 林间桥第三阶段 · 特色玩法（P1）验收

- 2026-12-30；Windows / Godot 4.5.1 Standard；上游基线 a92a011，保留第二阶段自然环境的本地修改。
- 交付分支 Xu-fs/BigBike:feature/forest-environment；第二、第三阶段合并为一次 PR。开始开发时上游无待处理 PR。
- 这是用户图片清单中的 P1 第三阶段，不是项目手册 V0.5-03 的完整教学和共同结算任务。基线发布包仍为 0.5.0-02、协议 6，本地未导出新包。新版路线 ID forest_bridge_v3，旧版客户不能混用配置。

## 玩法和实现

| 项目 | 玩法设计 | 本地实现 |
| --- | --- | --- |
| 移动木闸 | 观察红黄绿信号，共同判断冲过或刹车等待 | 保留 TimberGate 的房主物理帧相位、占位优先、扫掠检测和 CP04 复位；共享策略读取相位决定刹车 |
| 断桥飞跃 | 交替加速、双方下压、坡唇前同时卸载 | 共享阶段策略：目标至少 27 km/h，AI 加速上限目标 9 m/s；前 9 m 下压、距坡唇 1.4 m 松开；原 gap、坡口、轮胎落点判定和 CP05 复位保留，不强制添加人为按键门槛 |
| 湿滑木桥 | 低抓地力，判断操控和刹车时机 | 保留路面编号 2、湿木摩擦 0.31 与硬土 0.83，AI 建议 3.6 m/s 和超速刹车滞回，HUD 滑移提示、冷灰低粗糙度湿木板与路标 |
| 双路线 | 新手左转绕行，熟练者直行飞跃 | 保留真实骑行决定分岔与 CP06 合流，CP05 复位锁住已选路线 |
| 连续发卡弯 | 左右玩家轮流控制转向 | 改写 bends 曲线控制点，形成三次交替紧弯，最小采样转弯半径约 5.19 m。AI 控速目标 3.6 m/s，指示牌朝向实际切线。保持原碰撞建模与检查点断言 |
| 山顶冲刺 | 双人最后直道交替加速 | 最后 34 m 进入冲刺相位，AI 配速目标 10 m/s（不是保证达到值），HUD 为双方显示轮到谁踩、出发线、前行箭头；真实终点判定不变 |

新模块 [forest_challenges.gd](../../native/levels/forest_bridge/forest_challenges.gd) 为只读阶段策略，供 AI、HUD 和路线提示复用；控制、赛道进度和物理仍由已有房主权威系统处理。路线 ID 和签名变更隔离不同旧版配置，练习记录用新签名建立新记录键，不清空原存档。未来仍可对路线、材质或提示独立迭代。

## 回归结果

| 范围 | 实际数据 |
| --- | --- |
| 全量 Windows 源码回归 | 28 个命名测试通过，24 组 30/60/144 FPS 数据对照误差在输出精度下为 0；最后练习记录隔离修改后追加记录、完整骑行、玩法与环境专项测试，均通过 |
| 路线尺度 | 主线几何 990.74 m、捷径 969.74 m，扣除起终点余量后实际骑行约 987 / 966 m，保留原小于 1,000 m 的断言 |
| 完整单人+AI 回放 | 左腿缓坡 232.85 s；右腿缓坡逐 CP 复位 240.67 s；左腿捷径 211.78 s；三次全到 CP06 并只结算一次 |
| 紧弯 | 高曲率方向序列 [-1, 1, -1]；完整回放实际左右转把双向触发 |
| 真实轮胎制动 | 同样初始速度 6 m/s（21.6 km/h）、双人刹车，硬土停距 3.3646 m，湿木停距 5.6804 m；真实力上限与负载之比 0.83 / 0.31 |
| 断桥 | 双人同时下压的实际压缩量 0.078 m，坡唇前双松开；4.2 m/s 低速失败后复位成功，7.5 / 9 m/s 配速组一次通过 |
| 冲刺 | 全程三组冲刺峰值 7.69–7.76 m/s（约 27.7–28.0 km/h），两腿继续分别增加 7 次有效踩踏 |
| 新地形净空 | 25 地形块、217 植被批次、10,669 网格实例、1,752 个道路净空采样点，地形最大高度差 −0.38 m；断桥缺口不被填补 |
| 图形检查 | Windows Forward+ 和 Compatibility 十个视角渲染成功，检查新版发卡弯路标、湿木桥色泽、断桥缺口、冲刺箭头 |
| 同机 ENet 完赛 | 缓坡 forest 和断桥 forest-jump 均通过真实双进程 ENet：复位、重连、CP 推进和唯一结算；两次各核对 587 个共同 tick 的木闸信号。使用本轮路线与策略，之后仅修改了本地练习记录键、角色提示和冲刺箭头并专项复测 |
| macOS 图形和导出、实体双机/真人、真实外网、低配机帧时间 | 未测 |

第一次紧弯方案（ride1.log）三套骑行均通关，但主线几何长度超过原 1,000 m 限制，未放宽断言。缩小横向控制点后（ride2.log）全部旧断言通过。最初的场景检查（environment.log）发现锐弯处高度插值比路面高 0.228 m，改用 1 m 弧长采样和二维距离避让；environment2.log 复测通过，原断言保留。全量回归仍有 Jolt 作业数量上限警告，测试未中断，未定位引擎警告根因。截图为检查视角，不是真人通关录像。

## 复测

从仓库根目录新开 PowerShell，隔离用户目录与输出：

```powershell
$qa = New-Item -ItemType Directory -Path (Join-Path $PWD ("builds/qa-gameplay-" + [guid]::NewGuid()))
$env:GODOT = (Resolve-Path ".tools/godot/Godot_v4.5.1-stable_win64_console.exe").Path
$env:BB_QA_DIR = $qa.FullName
$env:APPDATA = $qa.FullName
$env:TEMP = $qa.FullName
$env:TMP = $qa.FullName
python tools/test_physics.py
python tools/test_lan.py --app "$env:GODOT" --project native --route forest
python tools/test_lan.py --app "$env:GODOT" --project native --route forest-jump
& $env:GODOT --path native --resolution 1280x720 --script res://tests/forest_art_capture.gd
```

本地证据目录 `builds/qa-forest-gameplay-20261230/`（不入 Git）：全量回归 physics.log、route ride1/ride2/ride-final.log、gameplay1/gameplay-final.log、净空检查 environment*.log、练习记录 records-final.log、渲染 capture*.log、compat*.log、两次双进程 lan-*.log、十个 PNG 以及 compat 子目录。

真人建议：先左转走湿桥，检查弯道指示、队友角色、木闸时机；再尝试断桥，双方按提示一起蓄力、释放。最后冲刺应靠交替踏板，不是自动加速。确认通过后再决定是否提交/上传。
