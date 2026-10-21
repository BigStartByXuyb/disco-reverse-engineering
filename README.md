# disco-reverse-engineering

DISCO DFD6363 划片机控制软件的**离线运行研究**：环境体检、自愈式启动器、"事件桩"补缺、文件格式分析与逆向笔记。

> ⚠️ **本仓库不包含任何 DISCO 原版程序、数据文件或反汇编产物。**
> 全部脚本为原创，配合**合法持有**的离线副本使用；仅供内部学习与研究。

![主菜单](docs/img/main-menu.png)

## 背景

同事做了一套"离线查看版"（改造了若干 exe/dll，绕开整机硬件链）。把它部署到一台新电脑时，
卡在**启动器的环境检查**上——报错只给结果不给原因。本仓库是我们针对这件事做的三样东西：

1. **环境预检**（一次列全、每项标"能不能自动修"）
2. **自愈式启动器**（能装的自动装、装不了的报清楚，不早退）
3. **事件桩**（绕过一个缺失组件的取证与方案）

成果：在一台**没有装 x86 Access Database Engine、也无法安装它**的机器上，
离线版照常跑到中文主菜单（见上图），只损失"履歴/日志数据库"一个功能。

## 快速开始

```powershell
# ① 体检（只读，10 项一次列全，每项标 ✓通过/可自动修/阻塞/仅报告）
powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Check-DiscoEnv.ps1

# ② 启动（自愈式：先修后起；ACE 缺失时自动走"事件桩"路线并告知代价）
powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Start-Disco.ps1

# ③ 停止（先停软件，再收事件桩，带复核）
powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Stop-Disco.ps1
```

前提：离线副本位于 `C:\Disco`（配置与部分二进制写死了绝对路径），且 `C:\temp` 存在。

## 三个关键技术点（都取过证）

### ① 卡点的完整因果链

```
x86 Access Database Engine (ACE) 缺失
 └→ LogDBDlg_offline（日志数据库组件）初始化失败，起来就退出
     └→ 没人去压缩日志数据库
         └→ 命名事件 LogDB.Compact.Finished 永远不被置位
             └→ 启动屏的 @LOOP 里 DLLRTN LogDll CompactFinished 永远返回假
                 └→ 永远不执行 MENU MENUOF.SDF
                     └→ 界面永久停在 "Now Log File Under Optimization"
```

### ② `CompactFinished` 的全部实现只有 61 字节

```c
bool CompactFinished(void)
{
    return WaitForSingleObject(<"LogDB.Compact.Finished" 事件句柄>, 0) == WAIT_OBJECT_0;
}
```

它就是"那个勾打没打上"的查询，没有任何别的依赖 ⇒ **勾可以在外面打**：
`LogCompactStub.ps1` 常驻进程把事件建出来并置位（手工重置 + 初始已置位，一次生效），
启动时跳过日志数据库那一步即可。**不修改任何原版文件。**

### ③ 为什么 x86 ACE 装不上（换新机器最常见的坑）

这台机器装有 **x64 Office（Click-to-Run）**，注册表：

```
HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration
    ProductReleaseIds : Home2024Retail, …, AccessRuntimeRetail   ← 安装意图被写进去了
    Platform          : x64                                      ← 但平台锁死 x64
```

x86 引导器把产品 ID 写进列表，但 **x86 文件装不进 x64 的 C2R 安装**——
表现为"安装器跑十几分钟、退出码 0、什么都没装"。winget 里的
`Microsoft.AccessDatabaseEngine.2016` 也只有 x64 包。
⇒ 在这类机器上，要么装 x86 Office，要么用**虚拟机/干净环境**，要么走**事件桩**。

## 目录

```
tools/
  offline-launcher/   ← 核心：Check-DiscoEnv / Start-Disco / Stop-Disco
                       LogCompactStub（事件桩）/ Start-Offline-NoLogDb（跳步启动）
  sdfview/            ← .sdf/.sds/.sdm 屏幕定义解析实验（Python，探索性）
  vm-data/            ← .dat 变量文件语法摸底
  vm-holder/          ← 环境体检（进程/命名内核对象/总线/服务）
  vm-ring/            ← VM 共享内存环形缓冲读写实验
  shot/               ← 窗口枚举与截图工具
docs/
  离线版-问题清单与启动器改进.md   ← 问题分类 + 启动器设计 + 三个方案对比
  PROJECT-INTRO.md                ← 软件与项目入门
  REA-逆向过程记录.md             ← 完整逆向过程笔记（启动链/消息总线/VM/屏幕引擎）
```

## 更多截图

![装载中](docs/img/loading.png)

## 纪律

- 本仓库**永不**收录：DISCO 原版程序、`.sdf/.dat/.DFD` 数据、反汇编 dump、同事的改造版二进制。
- 脚本只做**环境侧**的事（检测/补目录/装运行库/置位事件），**不改原版任何文件**。
- 与仓库配合的离线副本，通过原渠道（加密传输）分发，不上 git。
