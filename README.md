# disco-reverse-engineering

**DISCO DFD6363 划片机控制软件的完整离线运行包**：程序本体 + 离线改造副本 + 自愈式启动器 + 逆向笔记。

> 🔒 **私有仓 / 仅限内部使用。** 含厂商软件本体与同事的离线改造副本，**不要公开、不要外传**。
> 配套的离线运行方法、环境诊断脚本与逆向结论为本仓原创。

![主菜单](docs/img/main-menu.png)

## 一条命令跑起来

```powershell
# ① 部署到 C:\Disco（约 320 MB / 4200 个文件）
powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1

# ② 启动（自愈式：先环境预检，能修的自动修，缺的说清楚，然后启动）
powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Start-Disco.ps1

# ③ 停止
powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Stop-Disco.ps1
```

**为什么必须是 `C:\Disco`**：离线版的配置与部分二进制里写死了绝对路径。换盘符、或套成
`C:\Disco\Disco`，都会起不来。`setup.ps1` 就是干这件事的。

## 仓库里有什么

```
disco/                       ← 完整安装树（部署到 C:\Disco）
  6000/cver/360/             ← 程序本体
    bin/                     ← 可执行与 DLL（含 *_offline.exe 改造副本）
    sdf/                     ← 1341 个屏幕定义（原版 1211 + 离线预览 130）
    cst/ data/ ddf/ dsbin/   ← 常量、数据、数据定义、模块
    bat/                     ← 启停脚本（Start-Offline / Stop-Offline / K2.MSR）
  reverse-engineering/       ← 同事的逆向产物（反汇编 dump、构建脚本、安装器）
  stdcd/                     ← 安装介质附带

tools/offline-launcher/      ← ★ 本仓核心：环境预检 + 自愈式启动器 + 事件桩
tools/sdfview/               ← .sdf/.sds/.sdm 屏幕定义解析实验
tools/vm-data/ vm-holder/    ← .dat 语法摸底 / 环境体检
tools/vm-ring/ shot/         ← VM 环形缓冲读写 / 窗口截图

docs/                        ← 问题清单、项目入门、逆向过程记录、界面截图
  JOURNAL/                   ← ★ 施工日志：00-INDEX.md 是接手入口（按「我想做什么」索引）
                                TEMPLATE.md 是记录模板；每次施工一份记录
  SDF-ARCHITECTURE.md        ← ★ 平台与界面架构（Decos / SDF / 多语言 / 坐标模型，全部取证）
  CONFIG-VS-CODE.md          ← ★ 配置层与业务层的边界（46 个动词全量统计 + PE 导出表对质）
  sdf-lang-geom-diff.csv     ← 多语言段之间的控件几何差异清单（85 个文件 / 562 行）
setup.ps1                    ← 部署脚本
```

## 原版 vs 离线改造版（重要）

这不是原厂原样的软件。离线版的做法是 **"只加不改"**：

| 项 | 状态 |
|---|---|
| 原版 1211 个屏幕定义 | ✅ **逐字节未改动**（0 个不同） |
| 原版数据（cst / data / ddf / dsbin） | ✅ **逐字节未改动**（0 个不同） |
| 原版 `NTMMM.EXE` / `Kit6000.exe` / `LogDBDlg.exe` / `STARTUP.SDF` | ✅ **保留原样**，未被覆盖 |
| **新增**改造副本 | `NTMMM_offline.exe`、`Kit6000_offline.exe`、`LogDBDlg_offline.exe`、`OpMgrOffline.dll`、`DevOffline.dll` |
| **新增** 130 个离线页面 | `AUTO_VIEW` `MAN_VIEW` `MV01–MV14` `BLADEOF` `OPEROFS` `EAxx` `EGxx`… |
| **改动** 3 个配置 | `dev\DEV.LIST`、`dev\GLOBAL_DEV.LIST`（设备清单）、`bat\K2.MSR`（14 KB → 3 KB） |

**为什么要改造**：原版在现代 Windows / 现代运行库上有几处兼容性崩溃——
`LogDBDlg` 请求 `IDispatch` 后按 `DBEngine` 虚表调用会**访问异常**；`Kit6000` 用的
`OperationManagerDll` 有同类调用；`NTMMM` 的**历史文件写入会闪退**。离线副本修的就是这些。
**离线版没有引入 bug —— 它是在修原版的 bug。**

## 它为什么能在没有机床的电脑上跑

原版启动链是 `Starter3 → K2.MSR(596行) → EmbeddedOS 注册表 → RAS 板卡 DLL → SH-LAN 对端 → vmsh.dmb`，
最后一环要**真机那条 SH-LAN 上的另一台电脑**。离线版**不走这条链**，直接：

```
Vm.exe → UraLog.exe → dm.exe 逐份装数据 → Kit6000_offline → OpePane → NTMMM_offline
```

## 三个关键技术点（都取过证）

### ① 启动卡点：一个命名事件

```
x86 Access Database Engine (ACE) 缺失
 └→ LogDBDlg_offline 初始化失败，起来就退出
     └→ 没人去压缩日志数据库
         └→ 命名事件 LogDB.Compact.Finished 永远不被置位
             └→ 启动屏的 @LOOP 里 DLLRTN LogDll CompactFinished 永远返回假
                 └→ 永远不执行 MENU MENUOF.SDF
                     └→ 界面永久停在 "Now Log File Under Optimization"
```

**注意**：这道"等日志压缩完才能进主菜单"的门是**原版 `STARTUP.SDF` 第 155 行就有的**，
不是离线版加的（离线版只是把 `MENU00.SDF` 换成了 `MENUOF.SDF`）。

### ② `CompactFinished` 的全部实现只有 61 字节

```c
bool CompactFinished(void)
{
    return WaitForSingleObject(<"LogDB.Compact.Finished" 事件句柄>, 0) == WAIT_OBJECT_0;
}
```

它就是"那个勾打没打上"的查询，没有任何别的依赖 ⇒ **勾可以在外面打**。
`LogCompactStub.ps1` 常驻进程把事件建出来并置位（手工重置 + 初始已置位，一次生效），
启动时跳过日志数据库那一步即可。**不修改任何原版文件。**
代价：日志/历史数据库不可用（"履歴"这类功能）。

### ③ 为什么 x86 ACE 装不上

装有 **x64 Office（Click-to-Run）** 的机器上，注册表：

```
HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration
    ProductReleaseIds : Home2024Retail, …, AccessRuntimeRetail   ← 安装意图被写进去了
    Platform          : x64                                      ← 但平台锁死 x64
```

x86 引导器把产品 ID 写进列表，但 **x86 文件装不进 x64 的 C2R 安装**——
表现为"安装器跑十几分钟、退出码 0、什么都没装"。winget 里的
`Microsoft.AccessDatabaseEngine.2016` 也只有 x64 包。

⇒ 这类机器上要么装 x86 Office，要么用干净环境/虚拟机，要么走**事件桩**。

## 环境要求

| 项 | 要求 |
|---|---|
| 系统 | Windows 10/11 x64（**必须能跑 32 位程序**） |
| 运行库 | **x86** VC++ 2015-2022（64 位系统也必须装 x86 版） |
| `C:\temp` | 必须存在（`Dmd.dll` 的编码数据读取固定用它） |
| Access 数据库引擎 | 有则日志/历史功能完整；**没有也能跑**（自动走事件桩） |

`Check-DiscoEnv.ps1` 会把上面每一项的实际状态列出来，并标明"能不能自动修"。

## 纪律

- **私有仓，内部使用**；不要公开、不要外传、不要用于商业分发。
- **原始厂商文件不要覆盖**：要改就加 `*_offline` 副本，像现有做法一样。
- 仓库里**不含运行时日志**（`*.log`、`socklog.txt`、`*.laccdb` 已在 `.gitignore` 里挡掉）。
