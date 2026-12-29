# BigBike 原生客户端

安装 [Godot 4.5.1 Standard](https://godotengine.org/download/archive/4.5.1-stable/) 和匹配的 4.5.1.stable 导出模板。Windows 与 macOS 打开同一份 project.godot，用 F5 启动。命令行可从仓库根目录执行 `godot --path native`。右键拖动环绕，滚轮调节距离。

V0.3 的松岭训练场包含左右两个不同半径的弯道、三种路面、坡唇和检查点。房主计算车辆运动，两个玩家各控制自己的一条腿。暂未开放公网匹配。

## 操作与路线

|操作|左腿玩家|右腿玩家|
|---|---|---|
|轮流踩踏|空格或右扳机|空格或右扳机|
|向自己一侧压弯|A|D|
|制动|S|S|
|下压并在坡唇松开|W|W|
|确认复位|R|R|

房主在选腿时用 B 切换入门、标准、关闭三档低速辅助。调整后双方重新准备。左脚先踩，两人同时转向会相互抵消。建议入门档先低速尝试，短按修正方向。小地图白箭头是车头朝向，白圈是下一道标记门。

1. 沿蓝线向左绕一圈回到交点，再沿橙线向右绕一圈。每圈 12 个门，绕完后直行。提前驶入直道会回到上个检查点。
2. 经过碎石路，驶上湿木板再按 S 合力刹停，松开后重新轮踩。注意道路两侧会落崖。
3. 通过 CP 03 加速，接近跳台时按住 W，接近坡唇时松开。落地后通过 CP 04 抵达终点。刹停和跳台成绩单独记录。
4. 翻车或跌落会自动复位。双方在五秒内分别按 R 也可回到最近检查点。先松开旧按键，左脚重新起步。H 切换提示和小地图，C 切换本机落地震动，F3 显示接地标记。

## 桌面构建

使用 Python 3.10+、Godot 4.5.1 Standard 及同版本导出模板。GODOT 环境变量指向编辑器的可执行文件。Windows PowerShell 在仓库根目录运行下方命令。

```powershell
$env:GODOT = 'C:\Godot\Godot_v4.5.1-stable_win64.exe'
./tools/build.ps1 0.3.0-05 Release windows
```

macOS 终端可从同一份源码生成两个平台的包。

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
tools/build.sh 0.3.0-05 Release both
```

参数顺序为构建号、Debug 或 Release、windows / macos / both。省略目标时构建当前平台。默认写到 builds/构建号/模式/平台/，可用 BB_OUT 替换目录前缀。输出包含 manifest.json 和导出日志。Windows 上导出 Mac 目标使用 ZIP 保留执行权限。Mac 使用本地临时签名，公开发行仍需签名及公证。

## 局域网试玩

1. 同一可信局域网内两台电脑运行相同构建。一边选择「创建房间」，另一边输入房主界面显示的同网段 IPv4 地址并选择「加入房间」。默认 UDP 27431。若有多个网卡，选择对方可访问的地址。单机双开可填 127.0.0.1。
2. 分别选择左腿与右腿，已被占用的一侧不可选。再次点击自己的位置可以释放。双方点击准备，等待 3、2、1 结束。
3. 蓝色左脚先踩，黄色右脚接力。按住空格或手柄右扳机，踩到底再松开，轮到自己再按。长按只计一脚。H 切换提示，F3 显示接地点。鼠标右键拖动和滚轮仅改变本端镜头。点击离开房间结束本次测试。
4. 测试时从仓库根目录执行 `python3 tools/test_lan.py --app "$GODOT" --project native`。对导出包执行时将 --app 指向 BigBike.exe 或 BigBike.app/Contents/MacOS/BigBike，省略 --project。测试只在显式 --bb-test 模式启用，使用临时文件向本机各进程发操作，进程之间走 ENet。

## 物理回归

设置 GODOT 指向编辑器后执行 `python3 tools/test_physics.py`（Windows 使用 `python`）。在联机测试命令后追加 `--finish` 可让两个进程轮流当房主，分别跑完全程。详见 [V0.3 数据和复测步骤](../docs/qa/V0.3-05.md)。
