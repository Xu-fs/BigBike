# BigBike 原生客户端

安装 [Godot 4.5.1 Standard](https://godotengine.org/download/archive/4.5.1-stable/) 和匹配的 4.5.1.stable 导出模板。Windows 与 macOS 打开同一份 project.godot，用 F5 启动。命令行可从仓库根目录执行 `godot --path native`。右键拖动环绕，滚轮调节距离。

V0.1 只测试脚踏动作，骑手在固定台架上。车辆前进与受力属于 V0.2。

## 桌面构建

使用 Python 3.10+、Godot 4.5.1 Standard 及同版本导出模板。GODOT 环境变量指向编辑器的可执行文件。Windows PowerShell 在仓库根目录运行下方命令。

```powershell
$env:GODOT = 'C:\Godot\Godot_v4.5.1-stable_win64.exe'
./tools/build.ps1 0.1.0-02 Debug windows
```

macOS 终端可从同一份源码生成两个平台的包。

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
tools/build.sh 0.1.0-02 Debug both
```

参数顺序为构建号、Debug 或 Release、windows / macos / both。省略目标时构建当前平台。默认写到 builds/构建号/模式/平台/，可用 BB_OUT 替换目录前缀。输出包含 manifest.json 和导出日志。Windows 上导出 Mac 目标使用 ZIP 保留执行权限。Mac 使用本地临时签名，公开发行仍需签名及公证。

## 局域网试玩

1. 同一可信局域网内两台电脑运行相同构建。一边选择「创建房间」，另一边输入房主界面显示的同网段 IPv4 地址并选择「加入房间」。默认 UDP 27431。若有多个网卡，选择对方可访问的地址。单机双开可填 127.0.0.1。
2. 分别选择左腿与右腿，已被占用的一侧不可选。再次点击自己的位置可以释放。双方点击准备，等待 3、2、1 结束。
3. 双方交替按空格，观察蓝色左脚和黄色右脚、累计次数与按下状态。鼠标右键拖动和滚轮仅改变本端镜头。点击离开房间结束本次测试。
4. 测试时从仓库根目录执行 `python3 tools/test_lan.py --app "$GODOT" --project native`。对导出包执行时将 --app 指向 BigBike.exe 或 BigBike.app/Contents/MacOS/BigBike，省略 --project。测试只在显式 --bb-test 模式启用，使用临时文件向本机各进程发操作，进程之间走 ENet。
