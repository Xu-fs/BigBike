# 林间桥自然环境与美术 · P1 验收

- 基线：a92a011（V0.5-02）；构建 0.5.0-02、协议 6 保持不变。
- Windows / Godot 4.5.1 Standard / NVIDIA RTX 4060 Laptop GPU。
- 范围：表现层独立任务，不改变路线中心线、碰撞层、赛道 ID、输入、物理及网络同步，也不是 V0.5-03 教学和结算任务。

## 实现

| 项目 | 实现 |
| --- | --- |
| 山体和地形 | 约 440 × 982 m，固定种子噪声、河床和道路净空，25 个分块，无新增地形碰撞 |
| 松树、灌木、草地、岩石和碎石 | 固定种子、按路缘和营地区域筛选、64 m 空间 MultiMesh 批次，近景草地距离裁剪 |
| 河流和瀑布 | 溪谷水面、流动波纹及泡沫 shader、岩壁和侧面瀑布；纯视觉 |
| 木桥和木栈道 | 沿缓坡与捷径曲线生成木板、桥墩、横梁和斜撑；避开原断桥缺口 |
| 木屋和营地 | 起点及终点的木板房、双坡屋顶、烟囱、窗门、木桌、柴堆和营火石圈 |
| 路标和警示牌 | 缓坡、弯道、碎石和山顶地标，保留木闸信号、分岔指示及 27 km/h 提示 |
| 天空、太阳、云层、阴影、环境光、远景雾 | 单一 WorldEnvironment、天空 shader、定向灯实时阴影（105 m）、环境色及指数距离雾 |

当前选择低多边形程序化风格，不依赖外部美术资源。山体和装饰只用于渲染，实际可骑范围仍由原赛道碰撞决定。

## 验证结果

| 验证 | 实际结果 |
| --- | --- |
| Windows 全量源码回归 | tools/test_physics.py 退出码 0，27 个命名测试全部通过；24 组 30/60/144 FPS 对照误差均为 0（输出精度） |
| 环境结构 | 25 个地形分块、215 个植被批次、11,037 个植被与岩草网格实例（不是独立树木数量） |
| 双路线净空 | 沿所有路段采样中心和两侧道路边缘共 1,719 点，地形插值与道路最大高度差 −0.268792 m；表现层无新增 PhysicsBody3D / CollisionShape3D |
| 木闸和断桥 | 原有 forest_obstacles 测试通过：刹车等待可穿闸、不刹车触发复位；三组缓坡速度到 CP06；低速断桥触发一次重试，正常加速与高速均一次通过 |
| Forward+ | 1280×720 真正渲染，十个检查视角成功保存，无 shader 或脚本错误 |
| Compatibility | 960×540 真正渲染，十个检查视角成功保存，无 shader 或脚本错误 |
| 本轮新实体双机、真实外网、macOS 导出、低配机性能 | 未测。本次未修改联网逻辑，不将源码快照回放当作新 ENet 完赛实测 |

第一轮表现调试存在 GDScript 无法推断冠层角度变量类型的问题（capture2.log），已用 Vector2i 类型明确循环变量修复并重新渲染。最终全量源码回归过程中 Jolt 输出作业数量上限警告，未中断测试，所有原断言及新增断言通过；保留警告，未定位其根因。截图脚本不是性能基准。

## 复测

从仓库根目录使用 PowerShell，新开终端。GODOT 指向 Godot 4.5.1 Standard 控制台可执行文件，隔离真实存档与回归输出。

```powershell
$qa = New-Item -ItemType Directory -Path (Join-Path $PWD ("builds/qa-art-" + [guid]::NewGuid()))
$env:GODOT = (Resolve-Path ".tools/godot/Godot_v4.5.1-stable_win64_console.exe").Path
$env:BB_QA_DIR = $qa.FullName
$env:APPDATA = $qa.FullName
$env:TEMP = $qa.FullName
$env:TMP = $qa.FullName
python tools/test_physics.py
& $env:GODOT --headless --path native --script res://tests/forest_environment.gd
& $env:GODOT --path native --resolution 1280x720 --script res://tests/forest_art_capture.gd
$compat = New-Item -ItemType Directory -Path (Join-Path $qa.FullName "compat")
$env:BB_QA_DIR = $compat.FullName
& $env:GODOT --path native --rendering-method gl_compatibility --resolution 960x540 --script res://tests/forest_art_capture.gd
```

本地证据在 `builds/qa-forest-art-1798635795992/`（不纳入 Git）：`physics-final.log`、`capture-delivery.log`、`compat-delivery.log`、起点、爬坡、弯道、碎石、木闸、缓坡木桥、断桥、终点、断桥侧面与瀑布 PNG，以及 compat 子目录。除起点外其余为静态检查视角，不代表完整真人骑行录像。

## 接手

- 试玩检查道路标记、分岔视距、断桥可读性、光照色调和不同设备加载时间。需要更逼真的资产时独立迭代，不改变原路线物理。
- 继续 V0.5-03 教学阶段与双方共同结算前，重新检查上游 PR 并同步主分支。
