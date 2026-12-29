# BigBike 开发交接

2026-12-30 · Godot 4.5.1 Standard · Windows / macOS · 协议 4

重构提交 `f2d85cd` 已推至个人 Fork 的 `refactor/course-modules` 分支。编写交接时，上游 `main` 位于 `a20f43d`，尚未查到这条分支的 PR。接手时请先核对[上游 PR 列表](https://github.com/p1ggy929/BigBike/pulls)，包括已合并和已关闭的记录。

## 先确认分支和协作方式

在仓库根目录运行以下命令。原生工程入口为 [native/project.godot](native/project.godot)，根目录网页仅供历史参考。

```sh
git status -sb
git remote -v
git branch -vv
```

本次交接使用的远端别名为 `origin`（上游）和 `fork`（个人副本）。若本机别名不同，请先按仓库地址核对，再替换以下命令中的别名。

```sh
git fetch origin main
git fetch fork
git log --oneline origin/main..fork/refactor/course-modules
git diff --stat origin/main...fork/refactor/course-modules
```

- 本次贡献采用 Fork 和 PR 流程。将后续修正推至个人 Fork 的功能分支，由上游维护者审核合并。请勿直接推送上游主分支。
- 若尚未提交 PR，打开[跨仓库比较页](https://github.com/p1ggy929/BigBike/compare/main...Xu-fs:refactor/course-modules?quick_pull=1)，确认来源为个人 Fork 的 `refactor/course-modules`，目标为上游 `main`，核对差异后创建 PR。
- 若 PR 仍在评审，先检查评审意见与 CI，在同一分支提交修正。若已合并，从更新后的上游主分支创建下一个功能分支。若已关闭但未合并，先查明原因。
- 本地技能、开发工具和测试日志保留在各自机器的 `.agents/` 和 `.tools/` 中，不随本次提交上传。

## 改动与验证入口

模块职责、配置替换方式与复测步骤见 [native/README.md](native/README.md) 的“调整赛道与扩展模块”。实际改动见 `git show f2d85cd`。进度摘要仍不支持跨房间续玩。现有配置可以调整八字训练场，分岔和自由曲线赛道尚需扩展规则与导航。

| 证据 | 交接时已核对的结果 |
| --- | --- |
| `.tools/final-physics.log` 与 `.tools/baseline-tests.log` | 13 项测试通过。抽取的 33 条物理、镜头和网络记录与重构前一致。 |
| `.tools/verified-lan.log` | Windows 同机 ENet 双进程，四组房主与腿位组合通过，互换房主各完赛一次。断线恢复、联合复位、旧输入丢弃和单次结算通过。 |
| [native/tests/course_modules.gd](native/tests/course_modules.gd) | 临时变体使用 16 道门、61 米复活点与 125 米终点。默认地图保持原值。 |

早期联机测试曾因预热后滑行越过漏门线而误复位。最终测试先核对双方刹停，再开始计时。比较历史数据时留意起始车速，避免直接比较两种起步方式的绝对有效脚数。最终结果以 `verified-lan.log` 为准。上述日志仅在本机可用。macOS、跨平台实体双机及公网未测。

## 之后的开发方向

团队讨论过单人练习、AI 队友和地图编辑，但尚未确定下一项。先确认 PR 进度，再确认下一项开发任务。练习模式可考察 [native/tests/pilot.gd](native/tests/pilot.gd) 的决策逻辑，保持正式双人模式由房主计算车辆运动。若继续首关“林间桥”，从 [BigBike-双平台开发Prompt手册.md](BigBike-双平台开发Prompt手册.md) 的 V0.5-01 开始。版本规划见 [BigBike-开发清单.md](BigBike-开发清单.md)。

## Suggested skills（建议调用的技能）

按下一项任务选择，调用前先读各自的 `SKILL.md`。

- `code-review`、`verification-before-completion` 用于复核 PR 差异、测试和实际推送结果。
- `godot-gdscript-patterns` 用于扩展关卡资源和骑行组件。
- `godot-multiplayer`、`systematic-debugging` 用于排查联机时序、重连和复位问题。
- `level-design`、`physics-tuning` 用于首关路线和跳台调校。部分技能示例使用较新的 Godot API，按 4.5.1 核对。

## 上游复核补记 · PR #1

[PR #1](https://github.com/p1ggy929/BigBike/pull/1) 以 V0.4 提交 `a20f43d` 为基线。上文的提交、PR 状态和待测项是贡献者交接时的记录。接手时请先核对 PR 合并结果和对应提交的 [Windows CI](https://github.com/p1ggy929/BigBike/actions/workflows/windows.yml)。

- 全新检出时，`course_modules` 会通过主场景加载 HUD 的 `wordmark.svg`。打包脚本只在临时副本中导入资源。现由 `tools/test_physics.py` 在测试前自动导入源码工程，设置好 `GODOT` 后可直接运行。
- 在 macOS 上从无导入缓存的源码运行，13 项测试及 30、60、144 FPS 回放通过。同机 ENet 双进程通过四组房主与腿位组合，两位房主分别完成一次全程，每次仅结算一次。
- 下一次实机验证请使用同一提交和构建号的 Windows 与 macOS 客户端，互换房主，核对断线恢复、湿地刹停和完赛结算。跨平台双机及公网仍待实测。
