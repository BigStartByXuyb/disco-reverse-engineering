# DISCO DFD6363 划片机控制软件 — 项目介绍

> 归档日期：2026-10-14 ｜ 载体目录：`D:\DISCO`
> 本文由代码/配置实物取证得出，未依赖厂商文档。**不确定的地方在第 8 节单独标出。**

---

## 1. 这是什么

一套 **DISCO DFD6363 全自动晶圆划片机（dicing saw）的整机控制软件**现场副本，属于 DISCO **6000 系列**，跑在 DISCO 自研的 **Decos** 实时控制平台上。

它不是通用软件，而是**绑定某一台具体机器的装机副本**——目录里带着那台机器的轴参数、刀片库、对心参数、保养记录和操作日志。换句话说，这是一份**设备的数字孪生快照**，而不只是一份安装包。

| 项 | 值 | 依据 |
|---|---|---|
| 机型 | **DISCO DFD6363** | `K2.MSR` 注释 `; DFD6363` |
| 应用 | `APP6363.EXE`（TWOWAY 变体 `APP6363TWOWAY.EXE`），版本 **3.01** | `INST.DEF` 第 47 行 |
| 软件目录版本 | **CVer 3.60**（`6000\CVer\360`） | 目录名 + 各 `.bat` |
| 控制平台 | **Decos**（DISCO 自研实时控制壳） | `vm.EXE` / `vmsh.dmb` / `.DMB` 模块 |
| 规模 | **3,926 个文件 / 229.8 MB** | 全树扫描 |
| 时间跨度 | 2017-10-10 ～ **2024-04-23**（最后一次现场更新） | 文件时间戳 |
| 授权 | USB 加密狗（`KeyUsbDrv.dll`、`DISCOPass.dll`、`License\License.conf`） | 文件名 + 目录 |
| 通信标准 | SEMI **SECS-I / HSMS**，支持 **GEM300** | `DSDHSMS.exe`/`DSDSECSI.exe`/`MMMStandardGEM300.dll` |
| 界面语言 | 日 / 简中 / 繁中 / 韩 / 英 | `cst\FONT_{J,SCX,TC,K,E}.DAT` + `help\html\{ja,sc,tc,kr,en}` |

---

## 2. 目录结构

```
D:\DISCO
├── 6000\
│   ├── bak\                     J_AutoCent.DMB / .sdf / .sdm   （自动对心画面的单独备份）
│   └── cver\360\                ← 软件本体（CVer 3.60）
│       ├── bin\      249 文件   主程序、DLL、命令行工具、启动脚本
│       ├── dsbin\    189 文件   ★ 189 个 .DMB —— Decos 功能模块二进制
│       ├── sdf\     1875 文件   ★ .sdf / .sdm —— 画面定义（Screen Definition）
│       ├── data\      72 文件   ★ .DAT —— 设备参数数据
│       ├── ddf\       41 文件   .ddf —— 上面那份数据的数据结构定义
│       ├── cst\      106 文件   常量表、字体、语言资源
│       ├── DEV\       80 文件   机台设备配置（000.DFD / .ALU / .CLN / .TAG）
│       ├── DRS\  fdrs\  8/6     修整（dress）参数
│       ├── share\     49 文件   含 share\igem\ —— SECS/GEM 通信配置
│       ├── help\    1071 文件   多语言 HTML 帮助
│       ├── log\ 26 / MaintLog\ 66 / MemoRich\  4    运行日志、保养记录、备注
│       ├── License\    1 文件   授权
│       ├── pre\ 7   img\ 78   sound\ 1   update\ 3   DEV\Devicon\ 10
│       └── GemData\ PjRecipe\ script\ tmp\ dc\   空或近乎空
└── stdcd\LogErase\             LogErase.bat + logerase.reg（日志清理工具）
```

**三个值得记住的扩展名**（整棵树都围绕它们）：

- `.DMB` — Decos 二进制模块。启动脚本靠 `MSG STAYLOAD <名字>` 把它们逐个塞进实时壳里。
- `.DAT` + `.DDF` — 数据与它的定义成对出现；`dm.exe s <文件>` 负责装载。
- `.SDF` / `.SDM` — 画面定义 + 其数据模型；1875 个，占了文件数的一半。

---

## 3. 软件入口

**唯一入口：`6000\cver\360\bin\Starter3.exe`**，带一个参数——启动脚本 `..\bat\k2.msr`。

现场机器上那个快捷方式的原始内容（`bin\Shortcut to Starter3.exe.lnk`）：

```
Target : C:\disco\6000\CVer\360\Bin\Starter3.exe
Args   : ..\bat\k2.msr
WorkDir: C:\Disco\6000\Cver\360\BIN
```

`Starter3.exe` 本身只是个**引导器**：它读 `.MSR` 宏脚本，按脚本一行行拉起整套系统。真正的业务逻辑在 `dsbin\*.DMB` 和 `OpePane.exe` 里。

### 启动链（`K2.MSR`，596 行，日文注释）

```
LOGDLG OK                     起「启动日志」窗口
DiskRecognition.exe           ─┐ 磁盘/驱动识别
  WAITEVENT LOAD.DISK           ┘（等事件，注释说"文件大会慢，大概等 10 分钟"）
LanLinkupCheck.exe            SH-LAN 链路检查
msgmsock.exe                  ★ 消息套接字 —— 整套架构的 IPC 总线
vm.EXE  → WAITEVENT LOAD.VM   ★ Decos 虚拟机
  MSG ENVSET CD  → C:\DISCO\6000\CVER\360\DSBIN
  MSG PROC vmsh.dmb             载入 Decos 外壳
dm.exe s <…>.dat              逐个装载：constant/icon/super/maker/SETUP/
                              SiChipInf/BladeInf/MACHINE/thair/gem/aval/
                              USER_PASS_ID/MemoRichData …
MSG STAYLOAD <NAME> ×50+      逐个载入功能模块（见下表）
MSG AEHOST8 / RTEXDRV / AXISDRV / SPNDLDRV / VALVEDRV / BBDDRV / EMDRV …   驱动
MSG Syoki.dmb XYZNFESVWPOBU   各轴初始化
MSG PROC ERRM / AUTO / SCHEDULE    错误管理 / 自动运行 / 排程
iGEMComm / DSDGEM / DSDHSMS|DSDSECSI        SECS/GEM 通信
Opepane.exe                   ★ 操作面板 —— 操作员看到的那个 HMI
NTMMM.EXE / ProcessMonitor.EXE / MemoRich / ShWatch / VpnMng / CopyLog   常驻边车
```

`MSG STAYLOAD` 拉起的模块名能直接读出这台机器具备哪些工艺能力：

| 类别 | 模块 |
|---|---|
| 对准 | `ALI` `ALI_FAST` `ALI_3EDGE` `ALI_3EDGE_LITE` `ALI_CSP` `ALI_NSD` `ALI_LSD` `FINDEDGE` `ADJEDGE` `THETA` `CENT` |
| 切割 | `CUT` `CUT_AR` `CUT_CIRCLE` `CUT_CSP` `FULLAUTO` `AUTO` `IDLING` |
| 对焦/高度 | `FOCUS` `WTCCS` |
| 轴/机械 | `SPNDL` `INDEX` `CTVAC` `STVAC` `ENTRY` `TEACH` `MANUALI` |
| 水/清洗 | `WATER` `WATERES` `CLEAN` `J_CLNWET` |
| 其他 | `LIGHT` `DISP` `COMMON` `SYSINIT` `SETUP` `IOCHECK` `SELF` `KERFC` `TAPEHAIR` `TRANSVIBCHECK` `PIXELM` `AUTO1` `ALI_DUAL` |

同一个脚本还按 **机台选项**（`SCMP $OP_xxx YES`）分支：`$OP_GEM300`、`$OP_UVLED`、`$OP_ABC`、`$OP_DBG`（半切）、`$OP_DIAGNOSIS`、`$OP_RAID`、`$OP_HEIGHT_ORDER`、`$OP_ACT_3EDGE`、`$FLOW_INDEP_CTRL`……**这些开关就是这台机器的配置单**。

---

## 4. 架构要点

**三层结构**，界限很清楚：

1. **引导层** — `Starter3.exe` + `.MSR` 脚本。纯文本、可读、可改，是理解整套系统的说明书。
2. **实时层** — `vm.EXE` 里的 Decos 内核 + 189 个 `.DMB` 模块。模块之间不直接调用，全部走 `MSG <通道>` 消息。运动控制最终落到 `AEHOST8`（AeLink 板卡）和 `RTEXDRV`（松下 RTEX 实时以太网伺服）。
3. **Win32 边车层** — GEM 通信、日志、备份、VPN、监视器。这些是可以独立起停的普通 Windows 进程，也是唯一能被单独调试的部分。

**数据与画面分离**很彻底：`.DAT`（值）/ `.DDF`（结构）/ `.SDF`+`.SDM`（画面）三件套各管一段，改参数不用改画面，改画面不用碰数据。

---

## 5. 硬编码 `C:\disco\`（重要）

**这套软件只能放在 `C:\DISCO\`。**这不是安装习惯问题，是写死在二进制里的。

全树 3,926 个文件逐字节扫描，`c:\disco` 出现在 **196 个文件**中，其中包括 **15 个以上编译后的 exe/dll**：

| 文件 | 命中次数 |
|---|---|
| `bin\UpdateApp.exe` | 25 |
| `bin\IPYGets.bat` | 22 |
| `bin\IPU21.exe` | 8 |
| `bin\DeviceSearch.dll` | 8 |
| `bin\Kit6000.exe` | 7 |
| `bin\RevCheck.exe` / `laserDllSwitcher.exe` / `J_AUTOCMD.exe` | 6 / 5 / 5 |
| `bin\MachineDetect.exe` / `RollBack.exe` / `SelfDiag.exe` / `Bldsel.dll` / `AutoDebug.exe` | 各 3 |
| `bin\RecDprDataDll.dll` | 2 |

**结论：改启动脚本（`K2.MSR`）不管用**——`K2.MSR` 里的 107 处路径只是冰山一角，exe 和 dll 里的那些改不动。正确做法就是让软件出现在 `C:\DISCO`。

---

## 6. 本机部署现状（2026-10-14 实际操作记录）

原始位置 `E:\DISCO`（外接盘），现已不在机器上；当前唯一副本在 `D:\DISCO`。

为了让硬编码路径成立，做了两件事：

| 操作 | 内容 | 可逆性 |
|---|---|---|
| 建目录联接 | `C:\DISCO` → `D:\DISCO`（NTFS Junction，**未复制数据**） | `rmdir C:\DISCO` 即可 |
| 建临时目录 | `C:\TEMP`（`K2.MSR`：`MSG ENVSET BMEM_DIR MMFILEIO/C:\TEMP`） | 可直接删 |

`C:\DISCO` 建成后，`C:\DISCO\6000\cver\360\bin\Starter3.exe` 与 `...\bat\K2.MSR` 均可达，启动脚本里 107 处路径全部自然解析。

> 若后续要把 `C:\DISCO` 换成真目录（不用联接），把 `D:\DISCO` 整个复制到 `C:\DISCO` 即可，其余不变。

---

## 7. 运行观察（2026-10-14 实测）

### 能到哪一步

- **能起来**：`Starter3.exe` 正常启动，显示 DISCO 启动画面（`STARTER.BMP`，3.9 MB）+ 进度条 + 「Please wait...」。
- **然后停死。** 进程建出一个**不可见**的窗口并一律不再推进：

  | | |
  |---|---|
  | 类 | `#32770`（标准对话框） |
  | 标题 | `Log` |
  | 可见性 | **`IsWindowVisible = False`** |
  | 子控件 | `Button "OK"`、`Button "Quit Starter"`、`ListBox`（日志区，**空**） |

  这个对话框就是 `K2.MSR` 第一行 `LOGDLG OK` 要的东西——一个「启动日志确认框」，操作员看完点 `OK` 继续、或点 `Quit Starter` 中止。

  **但它不是卡点**（见下）。它的样式是 `0x84C800C4` = `WS_POPUP | WS_CLIPSIBLINGS | WS_CAPTION`——**`WS_VISIBLE` 没被设上**，是程序自己把它建成隐藏的；父/属主是全屏 splash 窗口（`0,0 - 1707,1067`），那个是可见的。

- **判定「停死」的证据**（三条独立且都成立）：
  1. 90 秒采样窗口内，系统里**只有 `Starter3` 一个 DISCO 进程**，无任何子进程；
  2. `D:\DISCO` 全树在该时间窗内**零文件写入**；
  3. 对话框的 `ListBox` 为空——程序自己一行日志都没产生。

- 手动 `ShowWindow()` 强行把它显示出来后截图确认了外观；随后对 `OK` 发 `BM_CLICK`，进程**仍不前进**，对话框状态又回到不可见。

### 缺什么（已核查）

| 检查项 | 结果 | 含义 |
|---|---|---|
| `HKLM\SOFTWARE\Disco\LogDBDlg` | **不存在** | 厂商自带的 `logerase.reg` 会写 `DaoErrorNo` / `PreCompact` 两个 DWORD，说明程序预期这个键存在。这是**安装态**留下的东西，而本目录只是**装机副本**，没有安装过程。 |
| `bin\*.MDB` / `*.LDB` | **一个都没有**，也不生成 | 日志数据库不存在。`LogErase.bat` 专门删这两种文件，说明正常运行时会有。 |
| `License\License.conf` | 只是第三方组件清单 | 内容为 Info-zip / 7-Zip 的许可声明（路径还写着 `C:\disco\...`），**不是激活/授权文件**。 |
| `d3dx9_43.dll` | 已存在 | 启动画面用的 D3D9 没问题。 |
| `drivers\davmmm.sys` | 不存在 | DISCO 自带的杀毒模块（`SCMP $OP_DAV`），属可选组件。 |

> 上表这几条在写这份文档时还是「待验证的嫌疑」。**后来已全部实测**：已提权把 `logerase.reg` 的两个键写进 `HKLM`（32/64 位视图都写），**不解卡**。详见下面「已排除的可能」。

### 决定性的判别实验：探针 MSR

上面那些只能说明「它不动」，说明不了**卡在哪一层**。于是做了一次能把问题一刀切开的实验：

> 写一份只有两行的 MSR —— `RUN C:\Windows\System32\notepad.exe` + `WAIT 20000` —— 用 `Starter3.exe` 跑它。

**结果：记事本根本没起来。**

这条结果的含义是确定的：**`Starter3.exe` 卡在它自己的初始化阶段，连 MSR 脚本的解析/执行都还没开始。** 所以：

- 改 `K2.MSR` 里的路径、注释掉 `LOGDLG`、点那个 OK —— **全都无效**，因为它们都在引擎真正跑起来之后才起作用；
- 中途「注释掉 `LOGDLG OK` 后进程 30 秒退出」的现象也由此得到解释：它根本没在处理那条指令。

### 已排除的可能（都做过了）

| 假设 | 做法 | 结果 |
|---|---|---|
| 路径不对 | 建 `C:\DISCO` 联接，107 处路径全部解析 | **不解卡** |
| 缺安装态注册表 | 提权写入 `HKLM\SOFTWARE\Disco\LogDBDlg`（32/64 位视图都写） | **不解卡** |
| 缺 DAO/Jet 引擎 | 实测 `msjet40.dll`、`dao360.dll` 均在；且进程**根本没加载**它们 | **不是** |
| `LOGDLG` 对话框在等点击 | 强行显示 + `BM_CLICK` + **真实鼠标事件**点 OK | **不解卡** |
| D3D9 缺失 | `d3dx9_43.dll` 在 System32 与 SysWOW64 均存在 | **不是** |

### 已掌握的内部状态

- 进程类型：**32 位 x86**（`machine=0x014C`），链接 **MFC 14.0**（`mfc140.dll`）——**2024 年重新编译的现代构建**，不是老二进制。
- 已加载的关键自有模块：`MsgmDll.dll`(5 MB)、`MsgmSockDll.DLL`、`VMDLL.dll`、`StartDll.dll`、`DriveSizeMng.Dll`；另有 `WSOCK32`、`WINMM`、`WINSPOOL.DRV`、`UxTheme`、`gdiplus`、`comctl32`。
- 线程：主线程 **`Wait, UserRequest`**（闲在消息循环里，程序是「活着但不动」）；另有 **2 个线程 `Wait, EventPairLow`**（在等事件对象，疑似通信/设备线程）。
- 全程 CPU 时间仅 **2.3 秒**——它不是在死循环，是在**等**。

### 结论（2026-10-14 深夜：已通过逆向 `Starter3.exe` 定位到根因，见第 9 节）

**真正的原因不是路径、不是注册表缺失、不是对话框**，而是：**线程初始化函数在加载不到 RAS 板卡接口 DLL 时，会静默 `return`——一个工作线程都不创建。**

已定位并**验证**的修复：补上注册表 `HKLM\SOFTWARE\DISCO\EmbeddedOS\Clock`，让它改走相对路径分支（那两个 DLL 在 `bin` 里是齐的）。**效果：进程线程数 3 → 12，那 7 个 `AfxBeginThread` 真的起来了。**

完整逆向过程、三道闸门的代码证据、以及还没过的那道闸，见 **第 9 节**。

### 四条方法论更正（记在这里免得后人重踩）

1. **别用错进程判据**：中途我按 `Path -like "D:\DISCO*"` 过滤子进程，而进程是从 `C:\DISCO\...` 启动的，`Path` 是 `C:\DISCO\...` —— 于是「没有任何子进程」是我过滤器的假象。正确的是同时匹配 `C:\DISCO*` 与 `D:\DISCO*`。
2. **别把别人的日志当成它的**：`bin\5_Lancheck.log`（19:19:07）、`9_Traffic.log`、`socklog.txt`（19:19:55）一度被我判为 Starter3 写的，实际是我**手动单独跑** `LanLinkupCheck.exe` / `MsgmSock.exe` 时写的。Starter3 至今没写出任何文件。
3. **别让观测手段污染被观测对象**：早期我给 `MsgmSock.exe` 传了 `-RedirectStandardOutput/-RedirectStandardError`，它当场以 `0xC0000005` 崩掉，我据此错判「IPC 总线是硬阻塞」。去掉重定向后它跑得好好的。**这是「自身扰动」的典型。**
4. **PowerShell 委托回调里 `Write-Output` 会被丢弃**：在 `EnumWindows` 的 `EnumProc` 回调内部写 `Write-Output`，输出不回主管线，表现为「一个窗口都没有」——而截图里窗口明明在。必须收集进 `$script:` 变量再统一打印。

---

## 8. 不确定 / 未核实

1. **这台 DFD6363 实体机现在的状态、位置、是否还在服役** —— 目录里没有任何线索，无法判定这是一次备份、退役留档还是准备迁移。
2. **能否在无硬件环境下起出操作界面** —— 未验证。已知的硬依赖：USB 许可狗（`KeyUsbDrv.dll`）、AeLink/AEHOST8 运动控制板、RTEX 实时以太网伺服。Decos 实时层的启动顺序（`WAITEVENT LOAD.VM` / `Msgm.Sock.Start`）本身也可能要求硬件握手。
2b. **「缺少安装态」到底是不是解卡的关键** —— 本目录是**装机副本**而非安装产物，注册表 `HKLM\SOFTWARE\Disco\LogDBDlg` 缺失、日志库 `.MDB` 不存在。这两者与当前的卡死**是否因果**，只有拿到管理员权限导入 `logerase.reg` 并复测才能判定，目前只是最可疑的一条线。
3. **`6000\bak\J_AutoCent.*` 为什么单独备份** —— 只能看出是「自动对心」画面的备份（`.DMB`+`.sdf`+`.sdm` 三件套齐全），是谁、为什么放的，无记录。
4. **`INST.DEF` 里 `XP=NG,Win7=NG` 的含义** —— 该文件表头声明第 5/6 参数分别是「NT 条件」「XP 条件」，但取值语义未在文件内说明，不做推断。
5. **`stdcd` 这个目录名的由来**（是机台编号？标准 CD？）—— 无依据，不猜。
6. **`dc\`、`pre\`、`update\Ether`、`update\RTEXNC` 的具体作用** —— 只知与更新包/预处理有关，未展开。

---

## 附：目录里几样值得单独说

- **`stdcd\LogErase\LogErase.bat`** —— 日志清理工具。删 `bin\*.MDB`、`bin\*.LDB`，并用 `logerase.reg` 重置注册表 `HKLM\SOFTWARE\Disco\LogDBDlg` 的 `DaoErrorNo` / `PreCompact` 两个 DWORD（这是日志数据库损坏时的复位手段）。跑完要求重启机器。
- **`bin\socklog.txt`** —— `msgmsock` 的消息总线日志，本机观察到已增长到 **26.8 MB**，是排查模块间通信的第一手材料。
- **`help\html\{en,ja,kr,sc,tc}\`** —— 五语帮助共 1071 个文件，是这套软件最完整的自带文档，也是唯一能解释各工艺模块含义的地方。
- **`bin\` 里的 install 脚本族** —— `instbat.bat` / `instbin.bat` / `instcst.bat` / `instddf.bat` / `instsdf.bat`：各自用 `XCOPY /D` 把对应子目录同步到装机位置，是版本升级的粒度划分（BAT / BIN / CST / DDF / SDF 五路独立）。

---

# 9. 逆向 `Starter3.exe`：为什么启动不起来

> 2026-10-14 深夜。目标 `Starter3.exe`，SHA-256 `ca8224914c167b5f498db57703fadedf9e66f925fd8b4e74907c5ed55dde7500`，32 位 x86 PE，MFC 14 链接，23,962 个函数。
> **注意：逆向工具不能走 `C:\DISCO` 联接（`Reparse path component is unsupported`），要用真实路径 `D:\DISCO\...`。**

## 9.1 根因（已证）

**`FUN_0040df80` 是线程总初始化函数**（也就是创建 `Starter3.Threads.QuitAppsMutex` 的那个）。它的结构：

```c
// ① 从注册表读本机的 PC 硬件代次
RegOpenKeyExA(HKEY_LOCAL_MACHINE, "SOFTWARE\\DISCO\\EmbeddedOS\\", ...)
   → 依次读 Clock / Clock2 / Clock3 / Clock4 / Clock5
     匹配上就把 threads->[0x4e] 设为 1..5
     比对值（小端 DWORD）：850 / 1300 / 2768 / 3000 / 3212（MHz）

// ② 按代次选一套 RAS 板卡接口 DLL
if (threads->[0x4e] == 0) {
    h1 = LoadLibraryA("c:/winnt/renix/bin/gendi.dll");     // ← NT4/2000 时代的 C:\WINNT
    h2 = LoadLibraryA("c:/winnt/renix/bin/smgrasbd.dll");
} else {
    h1 = LoadLibraryA("gendi.dll");                        // ← 相对名，落在 exe 同目录
    h2 = LoadLibraryA("msgrasbd.dll");
}
if (h1 == NULL) return;      // ★ 静默返回：没有对话框、没有日志、没有报错
if (h2 == NULL) return;      // ★

// ③ 只有活过 ②，才会启动这 7 个工作线程
AfxBeginThread(FUN_0040f690, ...);
AfxBeginThread(FUN_00413040, ...);
AfxBeginThread(FUN_00413450, ...);   // ★ 这一个就是 MSR 脚本引擎
AfxBeginThread(&LAB_0040ead0, ...);
AfxBeginThread(FUN_004105e0, ...);
AfxBeginThread(FUN_0040ebb0, ...);
AfxBeginThread(FUN_0040fa20, ...);
```

在这台机器上：

| 条件 | 实测 |
|---|---|
| `HKLM\SOFTWARE\DISCO\EmbeddedOS` | **不存在**（32/64 位视图都没有）→ `threads->[0x4e]` 保持 **0** → 走**第一分支** |
| `C:\WINNT\renix\bin\gendi.dll` | **不存在**（`C:\WINNT` 整个都没有）→ **静默 `return`** |
| 结果 | **一个工作线程都没创建**，进程只剩 3 个线程，纯 MFC 消息循环空转 |

**这一条把「splash 停在 5%、零子进程、零文件、日志框空白、CPU 只 0.3 秒」全部解释干净了。**

## 9.2 修复（已实测生效）

补上那个注册表键，让它走 **else 分支**。而 else 分支要的两个 DLL —— **`bin` 里都有**：

| 要求 | 文件 | 导出验证 |
|---|---|---|
| `gendi.dll` → `GetGendi`、`SetPcGen` | `bin\GenDI.dll` **存在** | 两个导出名**都在** |
| `msgrasbd.dll` → `GendoControl`、`SetPcGen`、`GetRASStatus` | `bin\Msgrasbd.dll` **存在** | 三个导出名**都在** |

写入（两个视图都写，程序是 32 位会被重定向到 `WOW6432Node`）：

```
reg add "HKLM\SOFTWARE\DISCO\EmbeddedOS" /v Clock /t REG_DWORD /d 850 /f
reg add "HKLM\SOFTWARE\WOW6432Node\DISCO\EmbeddedOS" /v Clock /t REG_DWORD /d 850 /f
```

**效果（实测）**：线程数 **3 → 10 → 12**，那 7 个 `AfxBeginThread` 确实被创建了。

## 9.3 但后面还有两道闸

线程起来了，MSR 引擎仍然没执行指令。继续逆向，引擎线程 `FUN_00413450` 的完整逻辑是：

```c
undefined4 FUN_00413450(int *param_1) {
  threads = param_1[1];
  ...
  local_c = CreateEventA(NULL, 0, 1, "ThreadsEvent");   ResetEvent(local_c);
  local_8 = CreateEventA(NULL, 0, 1, "STARTUP.EVENT");  // 自动重置、【初始置位】
  if (__mbscmp(*(uchar **)(threads + 0x64), "") == 0)     // ← 门 3：MSR 脚本路径串
      ResetEvent(local_8);                                //    路径为空就把它复位
  CreateEventA(NULL, 0, 0, "RAS.EVENT") → SetEvent(...);
  WaitForSingleObject(CreateEventA(NULL, 1, 0, "SHURTCUT.EVENT"), INFINITE);  // ← 门 2
  while (true) {
      DVar5 = WaitForMultipleObjects(2, {ThreadsEvent, STARTUP.EVENT}, FALSE, INFINITE);
      if (DVar5 == 0) break;
      if (DVar5 == 1) {
          if (__mbscmp(*(uchar **)(threads + 0x64), "") != 0 && *(int *)(threads + 0x124) == 0)
              FUN_004110c0(threads + 0x64);     // ← 执行【一条】MSR 指令
      }
  }
}
```

- **门 2 —— `SHURTCUT.EVENT`**：命名事件，手动重置、初始**未置位**，引擎无限期等它。置位它的是 splash 的处理函数 `FUN_0040d810`：

  ```c
  // FUN_0040d810，splash 对话框（CStarter3DlgNew）的处理函数
  if (mbscmp(*(uchar **)(dialog + 0x8c), "") != 0) {     // dialog+0x8c 这个 CString 非空时
      FUN_00402980(dialog + 0x8c);
      SetEvent(CreateEventA(NULL, 0, 0, "SHURTCUT.EVENT"));   // ★ 置位
  }
  ```

  **实测**：该事件在进程运行中确实已被置位（我 `OpenExisting` 后 `WaitOne(0)` 返回 True），说明门 2 已经过了。**外部手动 `Set()` 也试过，无效**——因为挡路的是门 3。

- **门 3 —— MSR 脚本路径串（`threads + 0x64`）**：它为空 → `STARTUP.EVENT` 被复位 → 引擎在 `WaitForMultipleObjects` 上**永久阻塞**。同时执行前还要 `threads + 0x124 == 0`。

  我试过**相对路径**（照 `.lnk` 的 `..\bat\k2.msr`）和**绝对路径**两种传法，**引擎仍未执行**。所以 `threads+0x64` 未必直接来自 `argv[1]`，也可能由别的线程/消息填。**这就是目前剩下的最后一个未解开的闸。**

## 9.4 MSR 脚本引擎的指令表（从字符串表 `0x66b000` 解出）

```
LOGDLG / OK / LOAD / RUN / MSG / VMSH / BUPDATE / WAIT / WAITEVENT
LOAD.DISK / SCRIPT / SETDIR / END / ENDALL / NCMP / SCMP
WRITEOSTYPE / WRITEPCTYPE / WRITECPUTYPE / SYNCHRONIZE_TIME ...
"MSG Process Error !!\nPlease restart the machine after fully Shutdown.\n(Press EMO then press SHUTDOWN button.)\n\nplace::\n[%s]"
"Wait time out (%s %s[ms])"
```

`LOGDLG OK` 的语义（`FUN_004110c0` 里）：纯粹是 `dialog->[0x2a0] = (token1 == "OK")` —— **一次赋值，绝不阻塞**，彻底排除。

## 9.5 另外查到的硬依赖

- **两个 Windows 服务必须有**：`EMG_OMK`、`EdspDemon_OMK`。代码在 `0x411000` 一带（对应 `K2.MSR` 第 462 行的 `RASCHECK` 指令）：

  ```c
  hSCM = OpenSCManagerA(NULL, NULL, 0x800f003f);
  if (hSCM == NULL) → "RAS Service can not start.\nRestart the machine and contact a engineer, please."
  QueryServiceStatus(OpenServiceA(hSCM, "EMG_OMK",    0xf01ff), &st); if (st.dwCurrentState != 4) break;  // 4 = RUNNING
  QueryServiceStatus(OpenServiceA(hSCM, "EdspDemon_OMK", 0xf01ff), &st); if (st.dwCurrentState != 4) break;
  ```

  **本机两个服务都不存在。**

- **命名内核对象**：`Starter3.Threads.QuitAppsMutex`、`SHURTCUT.EVENT`、`ThreadsEvent`、`STARTUP.EVENT`、`RAS.EVENT`、`STARTCMD.MSGM.EVENT.NAME`、`STARTLCP.MSGM.EVENT.NAME`、`STARTWND.Msg.Recv`。其中 `QuitAppsMutex` 实测**存在但可立即取得**（`WaitOne(0)=True`），**不是阻塞点**。

- **`C:\WINNT\RENIX\BIN\`** —— 代码里写死的嵌入式系统路径，指向机器原厂 OS 镜像（对应注册表 `SOFTWARE\DISCO\EmbeddedOS`）。**这就是「这是装机副本、不是安装包」的铁证。**

## 9.6 本次为分析而做的系统改动（都可逆）

| 项 | 值 | 撤销 |
|---|---|---|
| `HKLM\SOFTWARE\DISCO\EmbeddedOS\Clock` | `850` (DWORD) | `reg delete "HKLM\SOFTWARE\DISCO\EmbeddedOS" /f` |
| `HKLM\SOFTWARE\WOW6432Node\DISCO\EmbeddedOS\Clock` | `850` (DWORD) | 同上（WOW6432Node 路径） |
| `HKLM\SOFTWARE\Disco\LogDBDlg`（两视图） | `DaoErrorNo=0`、`PreCompact=0` | 删键即可；**经实测对启动无影响** |
| `C:\DISCO` | 目录联接 → `D:\DISCO` | `cmd /c rmdir "C:\DISCO"` |
| `C:\TEMP` | 空目录 | 直接删 |

`K2.MSR` 与其它原始文件**一个字节都没改**（MD5 `44255C0AF29AD0D5B7FB41E99906C194` 已核回）。
