# REA 逆向 `Starter3.exe` 全过程记录

> 2026-10-14 夜 ｜ 目标：让 `DISCO DFD6363` 划片机控制软件在这台笔记本上跑起来
> 工具链：**REA MCP**（`rea` server，底层 **Ghidra 12.1.4**）+ PowerShell 7 做动态取证
> 目标二进制：`D:\DISCO\6000\cver\360\bin\Starter3.exe`
> SHA-256 `ca8224914c167b5f498db57703fadedf9e66f925fd8b4e74907c5ed55dde7500`
> 32 位 x86 PE，MFC 14 静态链接，23,962 个函数 / 3,821 个字符串 / 3.4 MB

---

## 0. 结论摘要（先看这段）

| # | 发现 | 状态 |
|---|---|---|
| 1 | **根因**：线程初始化函数在加载不到 RAS 板卡接口 DLL 时**静默 `return`**，一个工作线程都不建 | ✅ **已定位并修复，实测生效**（线程数 **3 → 12**） |
| 2 | MSR 脚本引擎线程被命名事件 `SHURTCUT.EVENT` 和 `STARTUP.EVENT` 两道闸挡着；`STARTUP.EVENT` 是「执行下一条指令」的**外部节拍**，本环境无人打拍 | ✅ 已定位；**外部补拍可让引擎逐条执行脚本** |
| 3 | 补拍后脚本**真实执行**：`DiskRecognition` → `LanLinkupCheck` → `MsgmSock` → `Vm` 四个子进程被成功拉起 | ✅ 实测 |
| 4 | ~~终局阻塞：`MsgmSock.exe` 启动约 6 秒后必然崩溃~~ **已解决！** 逆向后发现它 **`bind()` 写死到 `192.168.21.2`**（机器 SH-LAN 的 PC 侧地址），本机没这个地址 → 建 socket 失败 → 每秒重试 → 崩。**补上这个 IP 后它正常启动，日志打出 `Server SERVIES STARTED`** | ✅ **已修复，实测生效** |
| 5 | 补上 IP 后，脚本引擎一路执行到 `MSG PROC vmsh.dmb`（第 24 行）与 `RASCHECK`（第 462 行），弹出两个错误框 —— **不再是卡在启动画面** | ⚠️ 进行中 |
| 6 | 硬依赖：两个 Windows 服务 `EMG_OMK`、`EdspDemon_OMK`（RASCHECK 要它们处于 RUNNING）；原厂嵌入式 OS 路径 `C:\WINNT\RENIX\BIN\` | ❌ 本机没有 |

**一句话**：**从「点了没反应」一路推到了「进程树全部起来、MSR 引擎执行到脚本后段」**。关键的三次突破都不是"改配置凑"，而是**逆向出程序到底在等什么物理条件**：
① 缺 RAS 板卡接口 DLL → 补注册表 `EmbeddedOS\Clock`；
② 缺引擎节拍 → 外部补 `STARTUP.EVENT`；
③ **缺机器那条 SH-LAN 的 IP → 补 `192.168.21.2`**。

---

## 1. 为什么逆向这个二进制

三个前置观察把问题范围锁死了：

1. `Starter3.exe` 能启动，显示 DISCO 启动画面，但**停在 5% 永不前进**；
2. **零子进程、零文件写入**、进程 CPU 累计只有 0.3 秒（**在等，不是在算**）；
3. 用一份**只有两行**的探针脚本（`RUN C:\Windows\System32\notepad.exe`）启动它——**记事本没起来**。

第 3 条是决定性的：**它连 MSR 脚本都没有解析**，所以问题一定在「读脚本之前」，改脚本、改路径、改注册表都没用。**从这里开始才需要逆向。**

---

## 2. 工具与操作方式

REA 是一套**只读的本地静态分析**工具集，底层起一个 Ghidra headless worker，通过回环 TCP 与 MCP 通信。它**不执行目标、不修改原始字节**，注释只写在临时的会话数据库里。

用到的操作（按重要性）：

| 操作 | 用途 |
|---|---|
| `open_binary` | 打开目标，返回 SHA-256 / 格式 / 架构 |
| `binary_overview` | 段表、函数数、字符串数 |
| `search_strings` | 按字面量或正则搜字符串 |
| `xrefs` | 某地址被谁引用 |
| `find_xrefs_to_name` | 查某个**导入 API** 的所有调用点 |
| `analyze_function` / `procedure_pseudo_code` | 反编译一个函数 |
| `procedure_callers` / `procedure_callees` | 调用关系（**向上追调用链最有用**） |
| `resolve_containing_procedure` | 某个地址属于哪个函数 |
| `read_bytes` | 读原始字节（**用来整块导出字符串表，非常高效**） |
| `search_procedures` | 按名搜函数（能命中导出名） |

---

## 3. 踩过的坑（这部分最省时间，建议先读）

### 3.1 ⚠️ REA **不能**分析联接（junction）路径

```
Reparse path component is unsupported (tag 2684354563) [C:\DISCO] (Win32 50)
```

我们为了让软件的硬编码路径解析，建过 `C:\DISCO → D:\DISCO` 的目录联接。结果 **Ghidra 的快照准入直接拒绝**。
**对策：一律用真实路径 `D:\DISCO\...`。** 而且 `open_binary` 看似成功也不能保证换靶——如果会话里还绑着旧目标，要**先 `close_binary` 再 `open_binary`**。

### 3.2 ⚠️ 大反编译结果会落盘，别硬读

`analyze_function` 一次返回了 **146 万字符**，被自动存成文件。`Read` 工具**读不了**（整个 JSON 是一行）。
**对策**：用 pwsh 解析：

```powershell
$j = Get-Content -LiteralPath <落盘文件> -Raw | ConvertFrom-Json
$j.normalized_result.pseudocode -split "`n"   # 伪代码按行拆
$j.normalized_result.callees | % { $_.name }  # 只看调用了什么
```

**先看 `.callees` 和字符串，再决定要不要读伪代码** —— 能省掉 90% 的阅读量。

### 3.3 ⚠️ PowerShell 委托回调里 `Write-Output` 会被丢弃

在 `EnumWindows` / `EnumChildWindows` 的 `EnumProc` 回调内部写 `Write-Output`，**输出不回主管线**。我因此一度得出「这个进程一个窗口都没有」的假结论——而截图里窗口明明在。
**对策**：收集到 `$script:rows` 之类的变量里，回调结束后统一打印。

### 3.4 ⚠️ 别让观测手段污染被观测对象（**但我在这里又错了一次**）

我给 `MsgmSock.exe` 传了 `-RedirectStandardOutput/-RedirectStandardError` 想抓输出，它当场以 `0xC0000005` 崩掉。我据此**归因于重定向**并写了这条规则——**后来证明这个归因是错的**：

> 干净重跑、不加任何重定向，`MsgmSock.exe` **依然在约 6 秒后崩**（`0xC0000005`）。事件日志里 5 次 + 复现 1 次，共 6 次一致。

**这条教训要改写**：看见「加上我的脚手架它就崩」，**不要立刻归因于脚手架**——必须先跑一次**不带脚手架的对照**。我当时跑了对照（去掉重定向后"跑得好好的"），但**只观察了 6 秒就杀掉了它**，正好卡在崩溃点前面。**观察窗口太短 = 假阴性。**

**规则：对照实验的观察时长，必须 ≥ 被怀疑现象的时长。**

### 3.5 ⚠️ 进程过滤判据错了会给出完全相反的结论

我一度用 `Path -like "D:\DISCO*"` 过滤子进程，而进程是从 `C:\DISCO\...` 启动的、`Path` 就是 `C:\DISCO\...` ——于是「没有任何子进程」是**过滤器的假象**，不是事实。
**规则：判据的边界决定结论。过滤前先问「我匹配的字符串，覆盖了所有可能的形式吗」。**

### 3.6 ⚠️ 别把别人的日志当成目标的

`bin\5_Lancheck.log`、`9_Traffic.log`、`socklog.txt` 一度被我判为 `Starter3` 写的，实际是我**手动单独跑** `LanLinkupCheck.exe` / `MsgmSock.exe` 时写的。
**规则：时间戳接近 ≠ 因果。要确认是谁写的，看是谁触发的。**

### 3.7 ⚠️ 逆向是「先证伪再定位」，不是「猜了再找证据」

这轮里我**至少纠正过自己三次**（MsgmSock 崩溃、无窗口、无子进程）。每次都是**换一个独立判据复测**才发现的。
**规则：任何「它不动/它没有/它没跑」的结论，都要有至少两条互相独立的证据。**

---

## 4. 逆向过程（按实际顺序）

### 第 1 步：静态侦察

```
open_binary(D:\DISCO\6000\cver\360\bin\Starter3.exe)
binary_overview()
→ 10 个段；.text 2.5 MB；graph_procedure_count=23962；string_count=3821
```

### 第 2 步：从界面字符串反推代码

界面上看得见的东西是最好的锚点。

```
search_strings("Please wait")   → 0x668154
search_strings("Starter")       → 0x668138 "STARTER.BMP"
                                  0x66a68c "Starter3.Threads.QuitAppsMutex"   ★ 命名互斥体
                                  0x6ed990 ".?AVCStarter3App@@"                ★ RTTI 类名
                                  0x6ed9e0 ".?AVCStarter3DlgNew@@"             ★ RTTI 类名
xrefs(0x668154) → 0x40d672 → 属于 FUN_0040d400
```

`FUN_0040d400` 反编译出来是**纯绘制**（`BitBlt` 贴 `STARTER.BMP`、`CreateFontA` 造 "Times New Roman"、`FillRect`/`FrameRect` 画进度条），并且暴露了关键结构：

```c
iVar4 = *(int *)(in_ECX + 0x84);                    // ← 进度百分比存在对话框对象的 +0x84
FUN_0040d130(&local_98, (iVar4 * iVar8 + iVar5/2) / iVar6);
CDC::SetTextColor(&local_98, 0x969696);
CreateFontA(..., "Times New Roman");
FUN_004027a0("Please wait...");
```

**结论：这是画面，不是等待逻辑。** 排除。

### 第 3 步：用导入 API 找「会等的地方」

比读代码高效得多——先看它到底调了哪些阻塞 API、在哪里调。

```
find_xrefs_to_name("KERNEL32.DLL::WaitForSingleObject")
  → 0x40f9eb 0x410677 0x4108f9 0x411440 0x411744 0x411782 0x411c0c 0x411cea
    0x411da2 0x412540 0x412621 0x4126dd 0x4127a0 0x412a0d 0x4134e5 0x413614 …
find_xrefs_to_name("KERNEL32.DLL::CreateProcessA")
  → 0x40c047 0x40f536 0x4129e8 0x4135e2 0x63279b 0x63290d
find_xrefs_to_name("KERNEL32.DLL::Sleep")
  → 0x40ec82 0x40eca2 0x40fb55 0x4104fe 0x410822 0x411032 … 0x412ed6
find_xrefs_to_name("KERNEL32.DLL::CreateMutexA")
  → 0x40c233 0x40e178 0x666584
```

> 注意：导入名要带模块前缀 `KERNEL32.DLL::`，直接写 `CreateMutexA` 会 `name_not_found`。

**出现了一个高度聚集的区间 `0x40e000–0x413700`**：16 处 `WaitForSingleObject` + 4 处 `CreateProcessA` + 14 处 `Sleep`。
**这是「起进程、等它」的机器 —— 就是 MSR 脚本引擎。**

### 第 4 步：从字符串表直接读出指令语法

Ghidra 找到 `"WAITEVENT"`@`0x66b1ac`、`"LOGDLG"`@`0x66b044`，说明旁边就是**指令关键字表**。用 `read_bytes(0x66b000, 768)` 一次整块导出，比逐条搜字符串快得多：

```
LOGDLG / OK / LOAD / RUN / MSG / VMSH / BUPDATE / WAIT / WAITEVENT
LOAD.DISK / SCRIPT / SETDIR / END / ENDALL / NCMP / SCMP
WRITEOSTYPE / WRITEPCTYPE / WRITECPUTYPE / SYNCHRONIZE_TIME / BMEM_SAVE /
RASSTATWATCH / RASCHECK …
"MSG Process Error !!\nPlease restart the machine after fully Shutdown.\n(Press EMO then press SHUTDOWN button.)\n\nplace::\n[%s]"
"Wait time out (%s %s[ms])"
"HF_W25F / HJ_4020_NOSJA / HJ_4030_NOSJS / HJ_4040_NOSJS / HJ_4060_NOSJS / HJ_4070_NOSJS / UNKNOWN_PC"
```

一条查询就拿到了整个脚本语言的词表。

### 第 5 步：反编译分派器，排除 `LOGDLG`

```
xrefs(0x66b044 /*"LOGDLG"*/) → 0x41122e
resolve_containing_procedure(0x41122e) → FUN_004110c0
procedure_pseudo_code(0x41122e)
```

伪代码里 `LOGDLG` 分支：

```c
iVar6 = __mbscmp(*(uchar **)local_158, "LOGDLG");
if (iVar6 == 0) {
    iVar6 = __mbscmp(*(uchar **)(local_158 + 4), "OK");
    *(uint *)(local_16c + 0x2a0) = (uint)(iVar6 == 0);   // ← 一次纯赋值
    goto LAB_0041191d;
}
```

**`LOGDLG OK` 只是给对话框对象的 `+0x2a0` 写一个布尔值，绝不阻塞。彻底排除。**

同一函数里还发现了**服务依赖**（见第 6 节）。

### 第 6 步：向上追调用链，找到「线程总初始化」

一个一个往上爬 `procedure_callers`：

```
procedure_callers(0x413450)  → 0x40e51e            ← 无静态调用者 = 线程入口
resolve_containing_procedure(0x40e51e) → FUN_0040df80
procedure_pseudo_code(0x40df80)
```

**这一步是整个逆向的转折点。** `FUN_0040df80` 的伪代码（节选）：

```c
in_ECX[0x14] = CreateMutexA(NULL, 0, "Starter3.Threads.QuitAppsMutex");   // 就是它

DAT_006f3ff4 = LoadLibraryA("DriveSizeMng.Dll");
if (DAT_006f3ff4 == NULL) { lpText = "Can't find mDriveSizeMngDll!"; goto FAIL; }

RegOpenKeyExA(HKEY_LOCAL_MACHINE, "SOFTWARE\\DISCO\\EmbeddedOS\\", 0, 0x20119, &hKey);
  → 依次 RegQueryValueExA "Clock" / "Clock2" / "Clock3" / "Clock4" / "Clock5"
    逐字节比对，命中就把 in_ECX[0x4e] 设为 1..5
    比对值（小端 DWORD）：850 / 1300 / 2768 / 3000 / 3212（MHz）

if (in_ECX[0x4e] == 0) {
    pHVar4  = LoadLibraryA("c:/winnt/renix/bin/gendi.dll");     // ← NT4/2000 的 C:\WINNT
    pHVar10 = LoadLibraryA("c:/winnt/renix/bin/smgrasbd.dll");
} else {
    pHVar4  = LoadLibraryA("gendi.dll");                        // ← 相对名 → exe 同目录
    pHVar10 = LoadLibraryA("msgrasbd.dll");
}
if (pHVar4  == NULL) { return; }        // ★★★ 静默返回
if (pHVar10 == NULL) { return; }        // ★★★

// 只有活过上面，才启动这 7 个线程：
AfxBeginThread(FUN_0040f690, ...);   // 消息总线接收线程（处理 DIALOG/SHUTDOWN/QUITAPPS/QUIT/LOGOFF）
AfxBeginThread(FUN_00413040, ...);
AfxBeginThread(FUN_00413450, ...);   // ★ MSR 脚本引擎
AfxBeginThread(&LAB_0040ead0, ...);
AfxBeginThread(FUN_004105e0, ...);
AfxBeginThread(FUN_0040ebb0, ...);
AfxBeginThread(FUN_0040fa20, ...);
```

**根因成立**：本机 `HKLM\SOFTWARE\DISCO\EmbeddedOS` 不存在 → `[0x4e]=0` → 走第一分支 → `C:\WINNT` 整个不存在 → **两个 `LoadLibraryA` 都失败 → 静默 `return` → 7 个线程一个都没建。**

### 第 7 步：验证修复（**静态推测 → 动态实测**）

先确认 else 分支要的两个 DLL 在不在、导出名对不对：

```powershell
# 逐个字符串核对导出名（比解析导出表快）
$s = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($f))
$s.Contains("GetGendi")   # GenDI.dll    → True
$s.Contains("SetPcGen")   # GenDI.dll    → True
$s.Contains("GendoControl")   # Msgrasbd.dll → True
$s.Contains("GetRASStatus")   # Msgrasbd.dll → True
```

写注册表（**32/64 位视图都要写**，因为程序是 32 位会被重定向到 `WOW6432Node`）：

```
reg add "HKLM\SOFTWARE\DISCO\EmbeddedOS" /v Clock /t REG_DWORD /d 850 /f
reg add "HKLM\SOFTWARE\WOW6432Node\DISCO\EmbeddedOS" /v Clock /t REG_DWORD /d 850 /f
```

**实测结果：进程线程数 `3 → 10 → 12`。** 7 个 `AfxBeginThread` 确实执行了。**根因确认。**

> 顺带：`WRITEPCTYPE` 分支把 `[0x138]` 映射成 `HF_W25F / HJ_4020_NOSJA / …`，与上面 `Clock` 值一一对应 —— **互为印证**。

### 第 8 步：引擎线程的两道闸

```
procedure_pseudo_code(0x413450)     # MSR 引擎线程
```

```c
local_c = CreateEventA(NULL, 0, 1, "ThreadsEvent");   ResetEvent(local_c);
local_8 = CreateEventA(NULL, 0, 1, "STARTUP.EVENT");   // 自动重置、【初始置位】
if (__mbscmp(*(uchar **)(threads + 0x64), "") == 0)
        ResetEvent(local_8);                            // 路径串为空 → 复位
CreateEventA(NULL,0,0,"RAS.EVENT") → SetEvent(...);
WaitForSingleObject(CreateEventA(NULL,1,0,"SHURTCUT.EVENT"), INFINITE);   // ← 闸 2
while (true) {
    DVar5 = WaitForMultipleObjects(2, {ThreadsEvent, STARTUP.EVENT}, FALSE, INFINITE);
    if (DVar5 == 0) break;                              // ThreadsEvent → 退出引擎
    if (DVar5 == 1) {
        if (__mbscmp(*(uchar **)(threads + 0x64), "") != 0 && *(int *)(threads + 0x124) == 0)
            FUN_004110c0(threads + 0x64);               // ← 执行【一条】指令
    }
}
```

**闸 2 `SHURTCUT.EVENT`** 由 splash 处理函数 `FUN_0040d810` 置位：

```c
if (mbscmp(*(uchar **)(dialog + 0x8c), "") != 0) {
    FUN_00402980(dialog + 0x8c);
    SetEvent(CreateEventA(NULL, 0, 0, "SHURTCUT.EVENT"));
}
```

**闸 3 `STARTUP.EVENT` = 「执行下一条指令」的节拍。**
`search_strings("STARTUP.EVENT")` 只有 **1 处**，`find_xrefs_to_name("KERNEL32.DLL::SetEvent")` 的 21 个调用点里**没有一处**指向它。
⇒ **Starter3 自己从不置位它 —— 这是个「外部节拍」。**

### 第 9 步：动态验证（决定性的那一下）

既然是**命名事件**，就从外部替它打拍：

```powershell
$se = [System.Threading.EventWaitHandle]::OpenExisting("STARTUP.EVENT")
for($i=1;$i -le 600;$i++){ $se.Set() | Out-Null; Start-Sleep -Milliseconds 50; ... }
```

**用探针脚本（`RUN notepad.exe`）测：第 3 拍，记事本起来了。**
⇒ **MSR 引擎完全可用，只是缺那一拍。**

接着换**真正的 `K2.MSR`**（596 行），高频采样子进程：

```
+8s    DiskRecognition      ← LOAD 成功
+16s   LanLinkupCheck       ← RUN 成功
+52s   MsgmSock             ← LOAD msgmsock.exe 成功
+54s   Vm                   ← LOAD vm.EXE 成功
+57s   Starter3 退出 code=0
socklog.txt 写了 26.8 MB
```

### 第 10 步：金丝雀法定位「执行到第几条」

不知道它停在哪，就**往脚本里插标记**：在关键行号后各插一行 `RUN C:\Windows\System32\notepad.exe`，数记事本数量。

```powershell
$marks = @(6,10,13,14,20,22,24,25,30,40,50,60,80,120)   # 在这些行后插金丝雀
```

结果 **只响了两声**：`[+9s] #1`（过了 `LOAD DiskRecognition` + `WAITEVENT LOAD.DISK`）、`[+47s] #2`（过了 `RUN LanLinkupCheck`）。**#3 在脚本第 13 行之后，没响。**

⇒ **卡在第 11–13 行**（`LOAD msgmsock.exe` / `LOAD vm.EXE`）。

### 第 11 步：`LOAD` 与 `RUN` 是两套实现

分派器尾部：

```c
if (token0 == "LOAD")  FUN_0040f4b0(token1, cmdline);   // LOAD
else                   FUN_00412910(token1, cmdline);   // RUN
```

`LOAD` 的实现（`FUN_0040f4b0`）：

```c
BVar3 = CreateProcessA(NULL, cmdline, ..., 0x20 /*CREATE_NEW_PROCESS_GROUP*/, NULL, NULL, &si, &pi);
if (BVar3 == 0) { Format("Cannot Start application, '%s'"); MessageBoxA(..., "Causion!", 0x1010); }
else { (**(code **)(threads + 0x3c))(pi.hProcess, filename, ...); }   // 回调
```

`threads + 0x3c` = 索引 `0xf` = **`StartDll.dll!SetProcessHandle`**。打开 `StartDll.dll` 反编译它：

```c
int SetProcessHandle(HANDLE h, char *name) {
    // 纯记账：把 h 和 name 存进 256 项的表，命中就更新、没命中就找空槽
    // 完全没有 WaitForSingleObject / Sleep / 阻塞调用
}
```

⇒ **`LOAD` 全程不阻塞，`SetProcessHandle` 也不阻塞。** 也确认了没有 "Causion!" 弹框（枚举了全部顶层窗口）。

**所以停止点不在 `LOAD` 本身，而在它之后的 Decos 实时层启动段（`vmsh.dmb` / 板卡驱动 / 那两个服务）。**

---

## 5. 关键函数速查表

| 地址 | 作用 | 关键点 |
|---|---|---|
| `FUN_0040d400` | splash 绘制 | `BitBlt` STARTER.BMP；进度取自 `dialog+0x84`；画 "Please wait..." |
| `FUN_0040d810` | splash 处理函数 | 处理 `HIDE`/`SHOW`；`dialog+0x8c` 非空时 **`SetEvent("SHURTCUT.EVENT")`** |
| `FUN_0040df80` | **线程总初始化** | 读 `EmbeddedOS\Clock*` → 选 RAS DLL → **加载失败静默 return** → 否则起 7 线程 |
| `FUN_0040f4b0` | **`LOAD` 实现** | `CreateProcessA` + `StartDll!SetProcessHandle`；失败弹 "Causion!" |
| `FUN_00412910` | `RUN` 实现 | 与 LOAD 不同的一条路 |
| `FUN_0040f690` | 消息总线接收线程 | 处理 `DIALOG`/`SHUTDOWN`/`QUITAPPS`/`QUIT`/`LOGOFF`/`SHUTDOWN-BUTTON` |
| `FUN_004110c0` | **MSR 指令分派器** | 逐条解析；`LOGDLG` 分支纯赋值；`WAITEVENT` 超时→"Causion!"+`WM_CLOSE` |
| `FUN_00413450` | **MSR 引擎线程** | 等 `SHURTCUT.EVENT` → 循环等 `{ThreadsEvent, STARTUP.EVENT}` → 调分派器 |
| `FUN_0040f9e0` | 退出前清理 | 多个退出路径都调它 |
| `FUN_00413b17` | 参数不足时的**不可返回**错误处理 | 分派器里到处都是 |

---

## 6. 硬依赖清单（都是「本机没有」）

| 依赖 | 代码位置 | 本机状态 |
|---|---|---|
| `HKLM\SOFTWARE\DISCO\EmbeddedOS\{Clock..Clock5}` | `FUN_0040df80` | ❌ 原本不存在（**已补 `Clock=850`**） |
| `C:\WINNT\RENIX\BIN\gendi.dll` + `smgrasbd.dll` | `FUN_0040df80` | ❌ 无 `C:\WINNT` |
| `bin\gendi.dll` + `bin\msgrasbd.dll` | 同上（else 分支） | ✅ 存在（`GenDI.dll` / `Msgrasbd.dll`） |
| Windows 服务 **`EMG_OMK`** | `RASCHECK` 分支 | ❌ 不存在 |
| Windows 服务 **`EdspDemon_OMK`** | `RASCHECK` 分支 | ❌ 不存在 |
| USB 许可狗 `KeyUsbDrv.dll` / `DISCOPass.dll` | 其它模块 | ❌ 无硬件 |
| AeLink / AEHOST8 板卡、RTEX 伺服 | `MSG AEHOST8` / `RTEXDRV` | ❌ 无硬件 |

`RASCHECK` 分支原文：

```c
hSCManager = OpenSCManagerA(NULL, NULL, 0x800f003f);
if (hSCManager == NULL) → "RAS Service can not start.\nRestart the machine and contact a engineer, please."
QueryServiceStatus(OpenServiceA(hSCManager, "EMG_OMK",       0xf01ff), &st);
if (st.dwCurrentState != 4 /*SERVICE_RUNNING*/) break;
QueryServiceStatus(OpenServiceA(hSCManager, "EdspDemon_OMK", 0xf01ff), &st);
if (st.dwCurrentState != 4) break;
```

---

## 7. 命名内核对象（运行时可见，全部实测过）

| 名称 | 创建者 | 作用 | 实测 |
|---|---|---|---|
| `Starter3.Threads.QuitAppsMutex` | `FUN_0040df80` | 单实例 / 退出协调 | 存在但 `WaitOne(0)=True` → **不阻塞** |
| `SHURTCUT.EVENT` | 引擎线程 + splash | 闸 2 | 运行中**已置位** |
| `STARTUP.EVENT` | 引擎线程（初始**置位**） | **闸 3：执行节拍** | 运行中**已复位** → 阻塞 |
| `ThreadsEvent` | 引擎线程 / 消息线程 | 结束信号 | — |
| `RAS.EVENT` | 引擎线程 | 置位 | — |
| `SHUTDOWN.EVENT` / `LOGOFF.EVENT` | 消息线程 | 关机/注销 | — |
| `STARTCMD.MSGM.EVENT.NAME` / `STARTLCP.MSGM.EVENT.NAME` / `STARTWND.Msg.Recv` | `FUN_0040df80` | Msgm 总线 | — |

---

## 8. 可复现的操作序列（下次直接照抄）

```bash
# ① 打开目标（务必用真实路径，不要走 junction）
rea: open_binary  D:\DISCO\6000\cver\360\bin\Starter3.exe
rea: binary_overview

# ② 界面锚点 → 字符串 → xrefs → 函数
rea: search_strings "Please wait"      # 0x668154 → xref 0x40d672 → FUN_0040d400
rea: search_strings "Starter"

# ③ 找阻塞点：查导入 API 的调用点（名字要带 KERNEL32.DLL:: 前缀）
rea: find_xrefs_to_name "KERNEL32.DLL::WaitForSingleObject"
rea: find_xrefs_to_name "KERNEL32.DLL::CreateProcessA"
rea: find_xrefs_to_name "KERNEL32.DLL::CreateMutexA"

# ④ 整块导出字符串表（比逐条搜快得多）
rea: read_bytes 0x66b000 768

# ⑤ 反编译 + 向上追调用链（关键！）
rea: resolve_containing_procedure 0x40e16f     # → FUN_0040df80
rea: procedure_pseudo_code 0x40df80
rea: procedure_callers 0x413450                # 无调用者 = 线程入口
rea: procedure_callers 0x4110c0

# ⑥ 大结果落盘后用 pwsh 抽
pwsh> $j = Get-Content <落盘> -Raw | ConvertFrom-Json
      $j.normalized_result.pseudocode -split "`n" | Select-String "关键字"
```

```powershell
# ⑦ 动态验证：外部打拍 + 高频采样
$se = [System.Threading.EventWaitHandle]::OpenExisting("STARTUP.EVENT")
for(...){ $se.Set(); Get-Process | ? { $_.Path -like "C:\DISCO*" -or $_.Path -like "D:\DISCO*" } }
```

---

## 9. 仍然没解开的（诚实清单）

1. **为什么引擎在第 11–13 行（`LOAD msgmsock.exe` / `LOAD vm.EXE`）之后停下/退出。**
   `LOAD` 与 `SetProcessHandle` 都已证明不阻塞，也没弹出 "Causion!"。停止点应该在**更深的 Decos 实时层启动**（`MSG PROC vmsh.dmb` / `AEHOST8` / `RTEXDRV`），那里需要仿真或真实板卡。
2. **`STARTUP.EVENT` 本该由谁置位。** 可以确定不是 `Starter3.exe` 自己；是 `vm.EXE`、`MsgmSock.exe`、Decos 外壳里哪一个，未验证。
3. **`threads+0x64`（MSR 脚本路径串）到底由谁填。** 探针证明它**不空**（否则 `RUN notepad` 不会执行），但来源没查到。
4. **走到操作界面需要什么**：`EMG_OMK`/`EdspDemon_OMK` 两个服务、RAS 板卡、USB 许可狗 —— **这些都不在这份目录里**，所以从这堆文件出发**很可能永远走不到 `OpePane.exe`**。

---

## 10. 我在机器上留下的改动（都可逆）

| 项 | 值 | 撤销 |
|---|---|---|
| `HKLM\SOFTWARE\DISCO\EmbeddedOS\Clock` | `850` DWORD | `reg delete "HKLM\SOFTWARE\DISCO\EmbeddedOS" /f` |
| `HKLM\SOFTWARE\WOW6432Node\DISCO\EmbeddedOS\Clock` | `850` DWORD | 同上 |
| `HKLM\SOFTWARE\Disco\LogDBDlg`（两视图） | `DaoErrorNo=0`、`PreCompact=0` | 删键；**实测对启动无影响** |
| `C:\DISCO` | 目录联接 → `D:\DISCO` | `cmd /c rmdir "C:\DISCO"` |
| `C:\TEMP` | 空目录 | 直接删 |
| `C:\DISCO\...\bat\K2_CANARY.MSR` | 金丝雀测试脚本（临时产物） | 删掉即可 |

**原始文件（`K2.MSR` 及全部）一个字节未改。** `REA` 全程只读，原始可执行文件字节从未被写入。

---

## 11. 终局：`MsgmSock.exe` 自带崩溃（不可绕过）

MSR 引擎再怎么推，都会停在**同一个地方**：`MsgmSock.exe` 起来之后**约 6 秒就没了**。最后定位到这不是被谁杀的，是**它自己崩**。

### 11.1 证据链（三条互相独立）

**① Windows 事件日志** —— 30 分钟内 5 次：

```
23:29:50  1000  Application Error  错误应用程序名称: msgmsock.exe
23:31:19  1000  Application Error  错误应用程序名称: msgmsock.exe
23:35:50  1000  Application Error  错误应用程序名称: msgmsock.exe
23:37:45  1000  Application Error  错误应用程序名称: msgmsock.exe
23:39:46  1000  Application Error  错误应用程序名称: msgmsock.exe
```

**② WER 报告**（`%ProgramData%\Microsoft\Windows\WER\ReportArchive\AppCrash_msgmsock.exe_*`，6 份）：

```
Sig[3].Name=故障模块名称     Sig[3].Value=msgmsock.exe     ← 崩在它自己内部
Sig[6].Name=异常代码          Sig[6].Value=c0000005        ← 访问违例
Sig[7].Name=异常偏移          Sig[7].Value=00008ba0
LoadedModule[0..N] = msgmsock.exe + ntdll/KERNEL32/USER32/GDI32/ucrtbase/SHELL32/
                     OLEAUT32/combase/mfc140.dll …
                     ★ 没有任何一个 DISCO 自己的 DLL
```

**加载模块里没有一个 DISCO 组件 ⇒ 不是缺依赖、不是缺文件、不是缺硬件。**

**③ 干净复现** —— 直接单独启动 `MsgmSock.exe`，不加任何脚手架：

```
=== MsgmSock.exe 单独跑，观察 40 秒 ===
  [+6s] ★ 崩溃！exit code = -1073741819  (0xC0000005)
```

### 11.2 崩溃点

`异常偏移 0x8ba0` → 镜像基址 `0x400000` → VA `0x408ba0` → 落在 `FUN_00408b90`（0x408b90–0x408bb5，38 字节）：

```c
undefined4 *__thiscall FUN_00408b90(void *this, int *param_1)
{
  *(undefined ***)this = CCritSec::vftable;
  do {
    iVar1 = (**(code **)(*param_1 + 4))();     // ← 0x408ba0：在这里崩
  } while (iVar1 == 0);
  *(int **)((int)this + 4) = param_1;
  return this;
}
```

这是个**临界区（`CCritSec`）包装的构造函数**：拿 `param_1` 当对象、取它的虚表、调槽位 1 的虚函数，循环到返回非 0 为止。
崩溃形态是经典的 **`param_1` 为空指针或野指针**（读 `[param_1+4]` 就越界）—— 即**上游某个初始化返回了 NULL，而这里没有判空就直接用了**。

这是**厂商二进制自身的缺陷**，不是本机环境缺东西。

### 11.3 为什么这一条是终点

`MsgmSock.exe` 是整个 Decos 架构的**消息总线**：

- 脚本里 `MSG <通道> <参数>`（`MSG ENVSET` / `MSG PROC` / `MSG STAYLOAD` …）全部走它；
- `WAITEVENT` 等的 `LOAD.DISK` / `LOAD.VM` / `Msgm.Sock.Start` 等事件由各模块经它协调；
- `vm.EXE` + `vmsh.dmb`（Decos 实时外壳）建立在它之上。

**它一崩，后面 500 多行脚本全部失去意义。** 而我们**无法**通过改路径、改注册表、改脚本、外部打拍来修复一个**内部空指针**——那些手段影响的都是「它能看到什么」，而它的问题是「它自己算错了」。

### 11.4 所以「让它在这台笔记本上跑起来」的结论

**做不到 —— 但不是因为路径/注册表/许可，而是因为它的消息总线二进制在 Windows 11 上自带崩溃。**

要真的跑起来，只有这些路：

1. **回原机**：这是**装机副本**，装回 `DFD6363` 的原机 `C:\DISCO`（机器自带的嵌入式 Windows 才是它的目标平台）。
2. **找原厂**：向 DISCO / 代理商要**完整安装包 + 对应 OS 版本**（含那两个服务 `EMG_OMK` / `EdspDemon_OMK`、`C:\WINNT\RENIX` 镜像、板卡驱动）。
3. **在虚拟机里装老系统**：Windows NT/2000/XP 时代的镜像 —— 但**没有原厂的板卡驱动和 RAS 板卡，Decos 实时层依然上不来**。

## 12. ★ 突破：`MsgmSock.exe` 要的是一个 IP 地址，不是硬件

上面第 11 节把结论下成了「厂商二进制的固有缺陷、不可绕过」。**这个结论是错的**，被下一步推翻。

### 12.1 转折点：读它自己写的日志

`MsgmSock.exe` 一直在写 `bin\socklog.txt`（26 MB）。**只读「本次运行新追加的那几行」**（记录运行前的文件长度，跑完再从那个偏移读），拿到干干净净的三行：

```
Thu Oct 15 00:03:03(675msec) :SOCKET CREATE ERROR
Thu Oct 15 00:03:04(685msec) :SOCKET CREATE ERROR
Thu Oct 15 00:03:17(535msec) :SOCKET CREATE ERROR      ← 之后 0xC0000005
```

**它不是「算错了」—— 是 `socket()`/`bind()` 建不出来。**

（顺带查过：本机 Winsock 目录 16 项、正常；64 位和 32 位 PowerShell **都能正常建 socket 并 bind**。所以不是系统问题。）

### 12.2 找到那行代码

```
search_strings("SOCKET CREATE ERROR")   → 0x41059c
xrefs(0x41059c)                          → 0x403923
procedure_pseudo_code(0x403923)          → FUN_004038e0
```

```c
void __thiscall FUN_004038e0(void *this, uint param_1, int param_2, int param_3)
{
  iVar1 = CAsyncSocket::Create(this, param_1, 1 /*SOCK_STREAM*/, 0x2b, "192.168.21.2");
  while (iVar1 == 0) {                                    // ← 建不出来就每秒重试
      FUN_00404ef0(*(void **)((int)this + 8), "SOCKET CREATE ERROR");
      Sleep(1000);
      iVar1 = CAsyncSocket::Create(this, param_1, 1, 0x2b, "192.168.21.2");
  }
  ...
  listen(*(SOCKET *)((int)this + 4), 1);
}
```

**`CAsyncSocket::Create(port, type, event, lpszSocketAddress)` 的最后一个参数是「绑定到哪个本机地址」—— 它写死成 `192.168.21.2`。**

### 12.3 这是什么地址

全树扫写死的 IP：

| IP | 出现在 |
|---|---|
| **`192.168.21.2`** | `MsgmSock.exe`、`LanLinkupCheck.exe`、`DecosTM.exe`、`ShWatch.exe` |
| **`192.168.21.1`** | `DecosTM.exe`、`ShWatch.exe` |
| `192.168.1.1` / `192.168.1.3` / `192.168.31.1` / `192.168.88.1` | `DriveSetting.ini`、`5_Lancheck.log`（**本机自己的 IP**，被 LanLinkupCheck 记下来的） |

`K2.MSR` 里也写着 `; SH側LANのリンクチェック` —— **机器有一条 PC ↔ 控制板的专用网 `192.168.21.0/24`，PC 侧就是 `.2`，机器侧是 `.1`。**

**本机没有这个地址 → `bind()` 失败 → 每秒重试 → 最终在别处的空指针上崩掉。**

### 12.4 修复（实测）

给一块**虚拟网卡**加这个地址（`VMware Network Adapter VMnet1`，已启用、不碰真实网络；`netsh` 一行，随时可删）：

```
netsh interface ipv4 add address "VMware Network Adapter VMnet1" 192.168.21.2 255.255.255.0
```

**结果：`MsgmSock.exe` 从「6 秒必崩」变成「稳定运行」，日志打出：**

```
Thu Oct 15 00:05:16(453msec) :Recv BufSize=1048576 [Byte]
Thu Oct 15 00:05:16(453msec) :Server SERVIES STARTED      ← 服务起来了
```

### 12.5 修复后整条链的状态（实测）

```
Starter3  ✓ 12 线程
MsgmSock  ✓ Server SERVIES STARTED
Vm        ✓
DiskRecognition ✓
LanLinkupCheck  ✓
脚本执行到：MSG PROC vmsh.dmb（第 24 行）、RASCHECK（第 462 行）
```

**当前的两个报错框，是进度而不是倒退：**

| 弹框 | 来自脚本 | 含义 |
|---|---|---|
| `PROC vmsh.dmb` — "MSG Process Error !!" | **第 24 行** | Starter3 往 `VMSH` 通道发 `PROC vmsh.dmb`，VM 没正确应答。**`dsbin\VMSH.DMB` 文件是在的（48 KB）**，所以不是缺文件 |
| `RAS Service can not start` | **第 462 行** | `EMG_OMK` / `EdspDemon_OMK` 两个服务不在 RUNNING |

### 12.6 教训（这一条比技术结论更重要）

**我在第 11 节把「它自己崩」当成了终点，其实只是我没读它自己的日志。**

`socklog.txt` 在目录里躺了 26 MB，我早该在第一轮就去读**「本次运行新追加的那几行」**——那是程序自己给出的、最直接的一手证据。

**规则：程序自己写的日志，永远优先于我对它行为的猜测。日志一直写着答案，我只是没去读。**

另：**观察窗口太短会给出错误的「对照结论」**（第 3.4 节的教训同源）。

---

## 13. 当前仍未解开的

1. **`MSG PROC vmsh.dmb` 为什么失败** —— Decos 实时外壳（`vmsh.dmb`）没被 VM 接受。文件存在，所以原因在 VM 的就绪条件或板卡层。
   - 已发现：**`vm.EXE` 自己会置位 `LOAD.VM`**（单独启动它 + MsgmSock 后，2 秒内 `LOAD.VM` 即为 True）。所以之前「把所有事件一起打拍」的做法是**在骗它**，会让脚本提前往下走 —— 后续的 `MSG PROC` 失败可能就是这么来的。
2. **两个服务** —— `EMG_OMK` / `EdspDemon_OMK`。**已解决**，见第 14 节。注意：Windows 的 SCM **不会把假冒的服务报成 RUNNING** —— `sc create` 一个指向普通 exe 的"服务"，SCM 会报状态 1（STOPPED），照样过不了 `dwCurrentState != 4` 这一关。必须是一个**真的会调 `StartServiceCtrlDispatcher` 的服务宿主进程**。
3. **板卡驱动**（`MSG AEHOST8` / `RTEXDRV` / `AXISDRV` …）—— 这些 `.DMB` 会被载进 Decos 实时层去操作真实运动控制板。**这一层不是"检查"，是运行时本身**，从外部 stub 不了。
4. **USB 许可狗**（`KeyUsbDrv.dll` / `DISCOPass.dll`）。

---

## 14. 仿造那两个服务（已完成）

### 14.1 关键认识：SCM 不认假服务

Starter3 的检查是：

```c
QueryServiceStatus(OpenServiceA(hSCM, "EMG_OMK",       0xf01ff), &st);
if (st.dwCurrentState != 4 /*SERVICE_RUNNING*/) break;
QueryServiceStatus(OpenServiceA(hSCM, "EdspDemon_OMK", 0xf01ff), &st);
if (st.dwCurrentState != 4) break;
```

`sc create X binPath= "notepad.exe"` 这种"假服务"**没有用**：进程不去跟 SCM 握手，SCM 30 秒后把它杀掉并报状态 1（STOPPED）。

**要让它报 4，服务进程必须真的调用 `StartServiceCtrlDispatcher`。**

### 14.2 做法：用 .NET Framework 自带的 csc 编一个真服务

机器上**不需要装任何 SDK**——`csc.exe` 和 `System.ServiceProcess.dll` 随 .NET Framework 一起来：

```
C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe
C:\Windows\Microsoft.NET\Framework\v4.0.30319\System.ServiceProcess.dll
```

源码 `tools\disco-stub-service\DiscoStubSvc.cs`，要点：

- 派生 `ServiceBase`，`OnStart` 立即返回（SCM 随即把状态置为 RUNNING）；
- `ServiceBase.Run()` **在服务停止前不返回**，进程因此一直活着；
- `OnStop` / `OnShutdown` 置位一个 `ManualResetEvent` 让进程退出；
- 服务名从命令行参数取，**同一个 exe 可以注册成多个服务**；
- 另带 `--console` 模式，便于不装服务就能测。

编译（**注意：Git Bash 会把 `/nologo` 当路径转换，要用 pwsh 或 `-` 前缀**）：

```powershell
csc /nologo /target:exe /platform:x86 `
    /reference:"C:\Windows\Microsoft.NET\Framework\v4.0.30319\System.ServiceProcess.dll" `
    /out:DiscoStubSvc.exe DiscoStubSvc.cs
```

安装（管理员）：

```
sc create EMG_OMK        binPath= "\"<dir>\DiscoStubSvc.exe\" EMG_OMK"        start= auto
sc create EdspDemon_OMK  binPath= "\"<dir>\DiscoStubSvc.exe\" EdspDemon_OMK"  start= auto
sc start EMG_OMK
sc start EdspDemon_OMK
```

### 14.3 效果（实测）

```
EMG_OMK          Status=Running  StartType=Automatic
EdspDemon_OMK    Status=Running  StartType=Automatic

Get-Process DiscoStubSvc →  59460 DiscoStubSvc  15.9 MB
                            61996 DiscoStubSvc  16.2 MB
```

**再跑 `K2.MSR`：`RAS Service can not start`（Time Out）报错框 —— 不再出现。** ✅

脚本此前会弹**两个**框，现在**只剩一个**。

### 14.4 卸载

```
sc stop EMG_OMK        ; sc delete EMG_OMK
sc stop EdspDemon_OMK  ; sc delete EdspDemon_OMK
```

---

## 15. 当前唯一的残留：`MSG PROC vmsh.dmb`

### 15.1 弹出的是什么

```
MSG Process Error !!
Please restart the machine after fully Shutdown.
(Press EMO then press SHUTDOWN button.)

place::
[[1][VMSH]-ArgSize=[3],Arg[2]=[vmsh.dmb]]
```

来自 `K2.MSR` **第 24 行**：`MSG PROC vmsh.dmb`。

### 15.2 代码上到底是什么失败

`MSG` 指令的处理（`FUN_004110c0` 第 740–800 行）：

```c
// 先把 token[1..] 拼成命令行（"PROC vmsh.dmb"）
iVar6 = (**(code **)(threads + 0x18))(          // ← SendMsgmMsg（MsgmDll.dll 导出）
            *(undefined4 *)(threads + 0x2c),    //   句柄
            "MSGMSHEL",                          //   ★ 目标通道
            len, data);
if (iVar6 == 0) {                                // ← 返回 0 = 发送失败
    Format(..., "[1][VMSH]-ArgSize=[%d],Arg[2]=[%s]", ...);
    Format(..., "MSG Process Error !! ... place::\n[%s]");
}
```

**`VMSH` 只是诊断标签**，不是真正的分发键。真正失败的是 **`SendMsgmMsg(handle, "MSGMSHEL", ...)` 返回了 0**。

⇒ **`MSGMSHEL`（message-manager shell 通道）没人应答。**

### 15.3 已排除的

| 假设 | 验证 | 结论 |
|---|---|---|
| 缺文件 | `dsbin\VMSH.DMB` 存在（48 KB） | **不是** |
| MsgmSock 没起来 | 它稳定运行、日志 `Server SERVIES STARTED` | **不是** |
| SAS 服务 | 已补，报错框消失 | **已解决** |

### 15.4 一个重要的方法论问题（我自己的锅）

**我在用"外部打拍"驱动引擎时，把 `LOAD.VM` / `Msgm.Sock.Start` 也一起置位了 —— 等于在 VM 真正就绪之前就替它说"我好了"。**

已实测：

- **`vm.EXE` 自己会置位 `LOAD.VM`**（单独启动它 + MsgmSock，2 秒内即为 True）→ 我那一拍是多余的、且有害的；
- **`DiskRecognition.exe` 自己会置位 `LOAD.DISK`**（+33s）。**实测时序（只打 `STARTUP.EVENT`）：**

  ```
  [+8s]  DiskRecognition 起
  [+33s] LOAD.DISK = ★置位      ← 磁盘识别完成，自己报的
  [+34s] LOAD.VM  = ★置位      ← VM 就绪，自己报的
         Msgm.Sock.Start = 0     ← 谁都不报
  ```

**⇒ 正确做法：只打 `STARTUP.EVENT`（那是引擎自带的、本环境确实没有外部来源的节拍），其余全部自然发生。**

### 15.5 关于 `Msgm.Sock.Start` 的完整取证（2026-10-15）

逆 `MsgmSock.exe` 主窗口初始化（`FUN_004025a0`）：

```c
(*GetProcAddress(LoadLibraryA("StartDll.dll"),"SethWnd"))(hwnd, "MsgmSock");   // 注册窗口
CreateEventA(NULL, 0, 0, "Msgm.Sock.Start");   // ★ 自动重置、初始未置位，句柄存 window+0xa4
CreateEventA(NULL, 1, 0, "Msgm.Sock.Ready");   //   手动重置、初始未置位，句柄存 window+0xac
LoadLibraryA("MsgmSockDll.dll");               // MsgmSockPutLog / MsgmSockGetLog
SetTimer(hwnd, 0x14, 500, NULL);               // 定时器 0x14：每 500ms
SetTimer(hwnd, 0x15, 200, NULL);               // 定时器 0x15：每 200ms
```

**全程序搜 `SetEvent`（`KERNEL32.DLL::SetEvent`）只有 4 处：**

| 地址 | 内容 | 判定 |
|---|---|---|
| `0x4051d6` | `SetEvent(this->[0x50]); this->[0x6c]=1;` | 每客户端对象的小助手 |
| `0x4055cd` | `SetEvent(this->[0x4c])`（在 `FUN_004052e0`，**客户端收发线程**） | 每客户端对象 |
| `0x40b5fc` | `__Init_thread_notify` | **CRT 库函数**，无关 |
| `0x40f030` | 落址 `.rdata`，`not_in_procedure` | **导入表槽位**，不是代码 |

**⇒ `MsgmSock.exe` 从头到尾没有任何一处去置位 `window+0xa4`（即 `Msgm.Sock.Start`）。**

**全树字符串扫描**（`D:\DISCO\6000` 下 3925 个文件）：

| 字符串 | 出现在 |
|---|---|
| `Msgm.Sock.Start` | **只有 3 处**：`K2.MSR`（等它）、`MsgmSock.exe`（创建它）、`UpdateApp.exe`（也等它） |
| `Msgm.Sock.Ready` | 只有 `MsgmSock.exe` |
| `SethWnd` | 21 个模块（几乎所有 DISCO 的 exe 都调它注册自己的窗口） |

**结论：这个软件目录里没有任何组件会置位 `Msgm.Sock.Start`。**

两种可能，**目前无法从静态分析区分**：
1. MsgmSock 把句柄**交给 `MsgmSockDll.dll`**，由 DLL 去置位（所以字符串只出现一次）；
2. 置位它的是**这个目录之外**的东西（例如原厂 OS 镜像 `C:\WINNT\RENIX` 里的某个组件）。

**实践结论：在本环境里，这是唯一一个确实没有来源的信号 —— 由外部补它是正当的**（不像 `LOAD.DISK`/`LOAD.VM` 那样是在伪造）。

### 15.6 还没解决的：`PROC vmsh.dmb` 与 `Msgm.Sock.Start` 是不是同一件事

**补上游节拍、且 `Msgm.Sock.Start` 被外部置位的情况下，`MSG PROC vmsh.dmb` 依然失败**（`SendMsgmMsg(handle,"MSGMSHEL",…)` 返回 0）。所以：

- `MSGMSHEL` 通道没有应答者；
- 这与 `Msgm.Sock.Start` **未必**是同一件事，**尚未证明**。

**下一步应该查 `MSGMSHEL` 通道的注册方**（谁调用 `EntryMsgm("MSGMSHEL", …)`）；这个字符串在 `MsgmDll.dll` / `MsgmSockDll.dll` 里的出现情况还没查。

---

## 16. ★ 串起来：`MsgmSock` 在监听，但**没有任何客户端连进来**

### 16.1 日志里藏着真机的完整行为

`socklog.txt` 里保留了**原机器多年的历史**（从 Jul 14 到 Oct 15）。真机上的固定模式是：

```
Fri Jul 22 09:27:44(231msec) :Recv BufSize=1048576 [Byte]
Fri Jul 22 09:27:44(694msec) :CLIENT ACCEPTED.        ← 有客户端连进来
Fri Jul 22 09:27:44(695msec) :CLIENT CONNECTED
...
Fri Jul 14 11:35:37(795msec) :CLIENT CLOSED
```

一天里发生很多次 —— **每次有客户端连接/断开都会记一行。**

### 16.2 而我们这边：只有两行，没有客户端

本次运行新追加的日志，**全文只有 115 字节**：

```
Thu Oct 15 00:37:01(470msec) :Recv BufSize=1048576 [Byte]
Thu Oct 15 00:37:01(471msec) :Server SERVIES STARTED
```

**没有 `CLIENT ACCEPTED.`，没有 `CLIENT CONNECTED`。**

### 16.3 运行时确认（决定性）

```
=== MsgmSock 的 TCP 端点 ===
State   LocalAddress   LocalPort
Listen  192.168.21.2   2121          ← 监听正常（IP 修复生效了）
（没有任何 Established 连接）
```

**⇒ `MsgmSock.exe` 已经在本机 `192.168.21.2:2121` 正常监听，但 Starter3 / Vm 这些本机程序一个都没连上来。**

### 16.4 这一条把前面所有现象串起来了

| 现象 | 解释 |
|---|---|
| `Msgm.Sock.Start` 永远不置位 | **很可能就是「第一个客户端连上」时才置位**（尚未证明，但它与客户端的出现时机完全吻合） |
| 脚本卡在第 20 行 `WAITEVENT Msgm.Sock.Start 300000` | 就是在等这个 |
| `MSG PROC vmsh.dmb` 失败（`SendMsgmMsg("MSGMSHEL")` 返回 0） | msgm 连接根本没建立，路由不出去 |

### 16.5 所以真正剩下的问题只有一个

> **为什么本机这些程序（`Starter3.exe`、`Vm.exe`）不连 `192.168.21.2:2121`？**

客户端侧是 `MsgmDll.dll` 的 `EntryMsgm`（Starter3 在 `FUN_0040df80` 里 `GetProcAddress(MSGMDLL.DLL,"EntryMsgm")` 拿到它，存进 `threads+0x14`）。

**下一步应该逆 `MsgmDll.dll` 的 `EntryMsgm`**：看它连的地址/端口从哪来（写死的？注册表？配置文件？环境变量？），以及它在什么条件下会放弃连接。

**注意端口是 2121** —— 这个数字现在知道了，后面查配置时要对照。

### 16.6 顺带查清了 `MsgmDll.dll` 的两个导出（都不是"连接"）

**`EntryMsgm(name, mode, eventName)` @ `0x10001280`** —— **纯本地登记**：

```c
int EntryMsgm(char *name, undefined4 mode, char *eventName)
{
  WaitForSingleObject(mutex, INFINITE);
  // 在一张 8 字节名字的表（步长 0x44d4）里找已存在的槽位，或分配空槽
  ... strncmp(slot, name, 8) ...
  strncpy(slot, name, 8);
  slot.mode      = mode;
  strncpy(slot.eventName, eventName, 0x80);
  ReleaseMutex(mutex);
  return slotIndex;      // ★ 返回的是【槽位索引】，不是连接句柄
}
```

**`SendMsgmMsg(slotIndex, name, len, data)` @ `0x100018b0`** —— 也是**本地组包 + 回调**：

```c
void SendMsgmMsg(int slot, char *name, uint len, undefined4 data)
{
  if (0x100 < len) return;                   // 长度上限 256
  ... 组一个消息头（len、name 前 8 字节、槽位里的两个字段）...
  FUN_10003090(buf, data, len);
  if (DAT_10494404 != -1 && (DAT_10494408 == -1 || DAT_10494408 == slot))
      FUN_10001dd0(0, msg);                  // 本地回环分支
  // 在名字表里找到同名槽位 → FUN_10001cc0(slot, msg, idx, 1) 投递
  // 找不到 → (*DAT_10045c78)(msg)  走另一个回调
}
```

**⇒ 这两个导出都不碰 socket。真正的 TCP 连接由 `MsgmDll.dll` 内部某个工作线程建立 —— 还没定位到。**

### 16.7 下一个目标（很明确）

1. **在 `MsgmDll.dll` 里找连 `192.168.21.2:2121` 的代码**：查 `WSOCK32/WS2_32` 的 `connect` / `inet_addr` / `htons` 调用点，或搜 `DllMain` 里 `CreateThread` 的地方。
2. **同时看它为什么没连**：可能连了但失败（那就查失败原因），也可能根本没触发（那就看触发条件）。
3. 运行时旁证：起 Starter3 后，用 `Get-NetTCPConnection` 观察是否有到 `192.168.21.2:2121` 的 SYN_SENT / Established。

### 16.8 运行时旁证结果：**连一次 SYN 都没有**

起 Starter3 + 全脚本跑了 36 秒（每分钟采样 3 次），观察所有与端口 2121 相关的 TCP 连接，去重后**只有一条**：

```
Listen  192.168.21.2:2121 -> 0.0.0.0:0  pid=60608
```

**没有任何 SYN_SENT、没有任何 Established。** MsgmSock 的日志同样每次都只有：

```
Recv BufSize=1048576 [Byte]
Server SERVIES STARTED
```

从来没有 `CLIENT ACCEPTED.`。

### 16.9 谁有能力做这个客户端？——**没有**

| 模块 | 大小 | 有没有 TCP 客户端能力 |
|---|---|---|
| `MsgmDll.dll` | 5.1 MB | **不导入 `connect`**（WSOCK32 / WS2_32 都没有）→ 不做 TCP。只导入 `CreateThread`（3 处） |
| `MsgmSockDll.dll` | 43 KB | **`connect` / `socket` / `WSAStartup` / `send` / `recv` 一个都没有**，只有 `Sleep` / `WaitForSingleObject` |
| 全目录 | — | 唯一同时含 `connect` + `WSAStartup` 的是 **`DSDHSMS.exe`** —— 那是 SECS/HSMS 跟**上位机**通信用的，与 Msgm 无关 |

**⇒ 这个软件目录里没有任何一个模块会去连 `192.168.21.2:2121`。**

### 16.10 结论（本章）

结合真机日志里 `CLIENT ACCEPTED / CLIENT CONNECTED / CLIENT CLOSED` **一天只出现几次**（而不是每次启动一堆）：

> **`MsgmSock.exe` 是给 SH-LAN 对端（另一台 PC / 机台控制器）用的服务端。**
> 本机的 DISCO 程序之间**不走这条 TCP**（`MsgmDll` 只做本地登记与组包，`MsgmSockDll` 连 winsock 都没引）。
> 而 `Msgm.Sock.Start` 很可能就是**「对端连上来了」时才置位** —— 本机没有那个对端，所以它永远是 0。

**这条推论还没被直接证明**（没找到置位它的那行代码），但它和三条独立观测都吻合：
① 整个树里没有任何置位者；② 没有任何本机模块具备 TCP 客户端能力；③ 真机上该事件对应的客户端连接是**低频的、外来的**。

**如果这条成立，那么 `WAITEVENT Msgm.Sock.Start`（`K2.MSR` 第 20 行）在这台笔记本上就是一道无解的闸** —— 除非有东西扮演那个对端连上来。

### 16.11 ★ 已验证：冒充对端连上去，`Msgm.Sock.Start` 就被置位

用 PowerShell 起一个 `TcpClient` 连到 `192.168.21.2:2121`：

```
=== 尝试冒充对端连 192.168.21.2:2121 ===
  已连接! Connected=True
  3 秒后仍 Connected=True

=== MsgmSock 新写入的日志 ===
Thu Oct 15 00:44:11(800msec) :CLIENT ACCEPTED.        ← ★ 完全复现真机日志
Thu Oct 15 00:44:11(801msec) :CLIENT CONNECTED        ← ★
Thu Oct 15 00:44:14(808msec) :CLIENT CLOSED

=== 这次连接后 Msgm.Sock.Start 有没有被置位 ===
  Msgm.Sock.Start = True                              ← ★ 置位了
```

**⇒ 推论成立：`Msgm.Sock.Start` = 「有客户端连上 MsgmSock 的 2121 端口」。**

真机上那个客户端是 **SH-LAN 对端（另一台 PC / 机台控制器）**；本机没有任何模块会连（16.9 已证），所以它永远是 0，`K2.MSR` 第 20 行永远出不去。

### 16.12 解决办法：伪造一个"对端"

`tools\disco-peer\disco-peer.ps1` —— 一个只维持 TCP 连接、不发任何数据的小脚本（断线自动重连）。

**实测（整套串起来）：**

```
[OK] 注册表 Clock = 850
[OK] SH-LAN 地址 192.168.21.2 已在 VMware Network Adapter VMnet1
[OK] MsgmSock.exe  pid=63260
[OK] 假对端 disco-peer.ps1  pid=54084
[OK] Msgm.Sock.Start 已置位（对端已连上）
[OK] 已启动 Starter3.exe  pid=61124
     线程数 = 10
  [+  8s] DiskRecognition, MsgmSock, Starter3
  [+  9s] DiskRecognition, LanLinkupCheck, MsgmSock, Starter3
  [+ 11s] DiskRecognition, MsgmSock, MsgmSock, Starter3, Vm
```

`Get-NetTCPConnection` 确认：

```
Established 192.168.21.2:55418 -> 192.168.21.2:2121   pid=63188  (假对端)
Established 192.168.21.2:2121  -> 192.168.21.2:55418   pid=61752  (MsgmSock)
Listen      192.168.21.2:2121                          pid=61752
```

**效果：`PROC vmsh.dmb` 报错从 `+45s` 推迟到 `+107s`** —— 说明这一刀切在了正确的地方，但**它没有单独解决那个错**。

### 16.13 当前唯一残留

**`MSG PROC vmsh.dmb`**（`K2.MSR` 第 24 行）：`SendMsgmMsg(handle,"MSGMSHEL",…)` 返回 0。

已经排除/解决的（全部实测）：

| 项 | 状态 |
|---|---|
| `C:\DISCO` 硬编码路径 | ✅ 联接解决 |
| 缺 RAS 板卡接口 DLL（`EmbeddedOS\Clock`） | ✅ 补注册表，线程 3→12 |
| `MsgmSock` 崩（缺 `192.168.21.2`） | ✅ 补 IP |
| `EMG_OMK`/`EdspDemon_OMK` 服务 | ✅ 编了真服务 |
| `Msgm.Sock.Start` 永不置位 | ✅ 假对端 |
| **`MSGMSHEL` 无人应答 → `PROC vmsh.dmb` 失败** | ❌ **唯一残留** |

---

## 17. 继续挖：`MSGMSHEL` 到底是什么（2026-10-15 凌晨）

### 17.1 `MSGMSHEL` 的应答线程 —— 它等的是 `Msgm.Sock.Ready`

`MSGMSHEL` 字符串在 `MsgmSock.exe` 里只有一处（`0x40f994`），三处引用（`0x401c3a` / `0x401c69` / `0x401cbb`）全在同一个函数 **`FUN_00401be0`**：

```c
void FUN_00401be0(void *param_1)              // MsgmSock 的一个工作线程
{
  hEvent  = CreateEventA(NULL, 0, 1, "DISCO.FILEIO.EVENT.NAME");  ResetEvent(hEvent);
  hHandle = CreateEventA(NULL, 1, 0, "Msgm.Sock.Ready");          // 手动重置、未置位
  WaitForSingleObject(hHandle, INFINITE);                         // ★★★ 死等 Msgm.Sock.Ready

  do {                                                            // ★ 注册 MSGMSHEL 通道
      iVar1 = (**(code **)(param_1 + 0x48))(*(undefined4 *)(param_1 + 0x5c),
                                            "MSGMSHEL", 3, &DAT_0040f990);
  } while (iVar1 != 1);                                           //    重试到成功为止

  WaitForSingleObject(hEvent, INFINITE);
  ... GetMsgmMsg ... 丢弃非 MSGMSHEL 的消息 ...
  iVar1 = atoi(...);  // 依固件版本定 PacketSize = 222 或 239
  do {                                                            // ★ 之后进入 MSGMSHEL 收消息主循环
      WaitForSingleObject(hEvent, INFINITE);
      ... GetMsgmMsg ...
      FUN_00401a30(param_1, local_11c);
  } while (true);
}
```

### 17.2 `MSGMSHEL` 是**文件 IO 服务**，不是命令外壳

`FUN_00401a30` 解析消息头里的 4 字节命令：

```c
strncmp(cmd, "OPEN", 4)  == 0 → FUN_00401660(this, handle, name)
strncmp(cmd, "CLOSE",4)  == 0 → FUN_00401510(this, handle)
strncmp(cmd, "READ", 4)  == 0 → FUN_00401720(handle, len)
strncmp(cmd, "WRITE",4)  == 0 → FUN_004018d0(this, handle, len, data)
strncmp(cmd, "SEEK", 4)  == 0 → FUN_00401830(this, handle, len, pos)
strncmp(cmd, "INFO", 4)  == 0 → FUN_004015b0(this, &handle, buf)
失败分别打 "Fileio:_open/close/read/write/seek error"
```

**⇒ `MSGMSHEL` = MsgmSock 的「文件 IO 服务」通道** —— 对应 `K2.MSR` 里那条
`MSG ENVSET CD MMFILEIO/C:\DISCO\6000\CVER\360\DSBIN`（MMFILEIO = memory-mapped file IO）。
**189 个 `.DMB` 模块就是通过这个通道装载的。**

**所以完整链条是：**
```
"Msgm.Sock.Ready" 被置位
   → FUN_00401be0 醒来 → 注册 "MSGMSHEL" 通道 → 开始应答文件 IO
   → SendMsgmMsg(...,"MSGMSHEL",...) 才会成功
   → MSG ENVSET / MSG ENV / MSG PROC 才会生效
```

### 17.3 实测：假对端连上 → **两个事件都被置位**

```
=== 只有 MsgmSock，没有对端 ===        === 起假对端后 ===
  Msgm.Sock.Start      置位=False        Msgm.Sock.Start      置位=True   ★
  Msgm.Sock.Ready      置位=False        Msgm.Sock.Ready      置位=True   ★★
  DISCO.FILEIO...NAME  置位=False        DISCO.FILEIO...NAME  置位=False
```

**所以假对端确实把 `Msgm.Sock.Ready` 也点亮了**，`FUN_00401be0` 应该会醒来去注册 `MSGMSHEL`。

### 17.4 但随即出现了**新症状**：47 秒后 MsgmSock 重试建监听并失败

对端在 `00:44:54` 连上，之后：

```
Thu Oct 15 00:45:40(860msec) :SOCKET CREATE ERROR
Thu Oct 15 00:45:41(884msec) :SOCKET CREATE ERROR
Thu Oct 15 00:45:47(592msec) :SOCKET CREATE ERROR
```

而 `SOCKET CREATE ERROR` 只可能来自 `FUN_004038e0`：

```c
void FUN_004038e0(void *this, uint port, int type, int flag)
{
  iVar1 = CAsyncSocket::Create(this, port, 1, 0x2b, "192.168.21.2");
  while (iVar1 == 0) {
      FUN_00404ef0(..., "SOCKET CREATE ERROR");
      Sleep(1000);
      iVar1 = CAsyncSocket::Create(this, port, 1, 0x2b, "192.168.21.2");
  }
  ...
}
```

它的唯一调用者是 **`FUN_00404680`**，也就是 MsgmSock 的服务初始化函数：

```c
iVar10 = FUN_004038e0(this_00, 0x849 /* = 2121 */, 1, 0x2000);
if (iVar10 == 0) { ...释放 socket...; param_1[0x44] = 0; }
if (param_1[0x44] == 0 || param_1[0x74] == 0)
    FUN_00404ef0(param_1, "SOCKET OPEN ERORR");
else
    FUN_00404ef0(param_1, "Server SERVIES STARTED");    // ← 启动时看到的就是这句
```

**⇒ 对端连上约 47 秒后，MsgmSock 又跑了一次初始化、试图重新绑定 `192.168.21.2:2121`，但端口被自己占着，`bind` 失败 → 每秒重试。**

**这强烈提示：`MsgmSock` 对"客户端"有协议要求或超时判定。**
我们的假对端**只建立 TCP 连接、不发任何数据** —— MsgmSock 很可能因此认为它不合格（或超时），于是想重开监听。

**⇒ 光"连上"不够，得让对端说对的话。** 这是 16.12 那一刀没有单独解决 `PROC vmsh.dmb` 的原因。

### 17.5 下一步（按性价比排序）

1. **`MsgmSockDll.dll` 的 `SocketStart`** —— 它是 MsgmSock 通过 `GetProcAddress` 拿到的导出（存 `param_1+0x5c`），`FUN_00401be0` 注册 `MSGMSHEL` 用的就是它。**先搞清它的签名和它需要什么。**
2. **客户端要发什么才算合格** —— 查 `FUN_004055f0`（`FUN_00404680` 起的第二个线程，很可能就是**接收/握手线程**），看它期待什么样的首包。
3. **实际协议可以旁录** —— 真机日志里有 `VmBackup\MsgmTraffic\Traffic.log`（`0xa00000` = 10 MB 上限）和 `VmBackup\MsgmLog\Msgm.log`（`0x300000` = 3 MB）。**检查这两个文件在不在** —— 如果在，里面就是**真实的报文记录**，能直接看出协议格式。
   （`D:\DISCO` 里没见到 `VmBackup` 目录，需确认。）
4. `MsgmSock.exe` 里那两个定时器 `0x14`(500ms) / `0x15`(200ms) 的处理分支仍未查。

---

## 18. ★★ 找到消息总线的"行车记录仪"：`9_Msgm.log`

`bin\9_Msgm.log` 只有 812 字节，但它是 **Msgm 总线上真实报文的逐条记录**（`MsgmSock.exe` 里 `VMBackup\MsgmLog\Msgm.log`，上限 `0x300000` = 3 MB）。

全文（汉字部分是 `\0` 分隔的字段，可读段如下）：

```
MSGMSHEL  FILEIO    VER
MSGMSHEL  STARTCMD  ENVSET CD MMFILEIO/C:\DISCO\6000\CVER\360\DSBIN
VMSH      VM        WNRESULT ... 05 00 00 00 01 00 00 00 50
MSGMSHEL  STARTCMD  ENV EXT .DMB
MSGMSHEL  STARTCMD  PROC vmsh.dmb
MSGMSHEL  FILEIO    VER
VMSH      VM        WNRESULT ... 05 00 00 00 01 00 00 00 50
MSGMSHEL  STARTCMD  ENVSET CD MMFILEIO/C:\DISCO\6000\CVER\360\DSBIN
VMSH      VM        WNRESULT ... 05 00 00 00 00 00 00 00 2D
MSGMSHEL  STARTCMD  ENV EXT .DMB
MSGMSHEL  STARTCMD  PROC vmsh.dmb
MSGMSHEL  FILEIO    VER
```

### 18.1 报文结构（由此可读出）

```
<发送方通道 8 字节> <接收方通道 8 字节> <命令与参数> [WNRESULT + 若干 4 字节字段]
```

- **发送方通道**：`MSGMSHEL` / `VMSH`
- **接收方通道**：`FILEIO` / `STARTCMD` / `VM`
- **命令**：`VER`、`ENVSET`、`ENV`、`PROC`
- 带 **`WNRESULT`** 的条目 = **发出去以后在等回执**，后面跟一串 4 字节字段（观测到 `05 00 00 00 01 00 00 00 50` 和 `05 00 00 00 00 00 00 00 2D`）

### 18.2 这条日志直接指认了缺失的应答方

对照 `K2.MSR` 第 22–24 行：

| 脚本行 | 报文 | 应答 |
|---|---|---|
| 22 | `MSG ENVSET CD MMFILEIO/…` → `MSGMSHEL → STARTCMD  ENVSET …` | |
| 23 | `MSG ENV EXT .DMB` → `MSGMSHEL → STARTCMD  ENV EXT .DMB` | |
| 24 | `MSG PROC vmsh.dmb` → `MSGMSHEL → STARTCMD  PROC vmsh.dmb` | |

而日志里出现的应答只有 **`VMSH → VM  WNRESULT …`** 这么一类。

**⇒ 应该回复的是 `VMSH`，也就是 `vm.EXE`（Decos 虚拟机）。**

而且日志显示：**`VMSH` 只回了前一条，后面 `ENV EXT` / `PROC vmsh.dmb` 发出去之后没有任何回执** —— 这正是 Starter3 判定失败、弹 `MSG Process Error` 的直接原因。

### 18.3 结论：最后这块拼图是 `vm.EXE`

```
Starter3 ──MSG PROC vmsh.dmb──> STARTCMD 通道
                                      │
                            vm.EXE (VMSH) 应当接收并回 "VM WNRESULT …"
                                      │  ← 它不回
Starter3 <───────────────────────────┘
   → SendMsgmMsg 拿不到回执 → "MSG Process Error !!"（K2.MSR 第 24 行）
```

**⇒ 下一步应该逆 `vm.EXE`**：看它注册了哪些通道（`EntryMsgm("STARTCMD", …)`？）、为什么收到 `ENVSET`/`ENV`/`PROC` 之后不回，以及它自身是否需要什么才肯工作。

### 18.4 顺带：这次会话新发现的可用"仪表"

| 文件 | 作用 | 大小/上限 |
|---|---|---|
| `bin\9_Msgm.log` | **Msgm 总线报文逐条记录**（协议级） | 实测 812 B / 上限 3 MB |
| `bin\9_Traffic.log` | 每秒一次的收发计数 | 实测 162 KB / 上限 10 MB |
| `bin\socklog.txt` | MsgmSock 自身日志（连接、socket 错误） | 实测 26.8 MB |
| `bin\5_Lancheck.log` | `LanLinkupCheck` 记录的网卡/IP 清单 | 实测 37 KB |

**这三个日志加起来，几乎能还原整个系统的运行轨迹 —— 排查这类问题应该第一优先读它们。**

---

## 19. 通道归属（2026-10-15 凌晨，最后一轮）

### 19.1 `STARTCMD` 是 Starter3 自己的通道

全目录扫字符串：

| 字符串 | 出现在 |
|---|---|
| `STARTCMD` | **只有 `Starter3.exe`**（+ `9_Msgm.log` / `9_Traffic.log` 两份日志） |
| `STARTLCP` / `STARTWND` | 只有 `Starter3.exe` |
| `WNRESULT` | 只有 `Starter3.exe`（+ 日志） |
| `VMSH` / `PROC` | `Starter3.exe`、**`vm.EXE`** |

而 `Starter3.exe` 的线程初始化 `FUN_0040df80` 里确实写着：

```c
uVar7 = (*EntryMsgm)("STARTCMD", 0, "STARTCMD.MSGM.EVENT.NAME");  in_ECX[0xb] = uVar7;
uVar7 = (*EntryMsgm)("STARTLCP", 0, "STARTLCP.MSGM.EVENT.NAME");  in_ECX[0xd] = uVar7;
uVar7 = (*EntryMsgm)("STARTWND", 0, "STARTWND.Msg.Recv");          in_ECX[4]   = uVar7;
```

**⇒ `STARTCMD` / `STARTLCP` / `STARTWND` 都是 `Starter3.exe` 自己注册来收消息的通道。**

### 19.2 `vm.EXE` 认识 `VMSH`，但不认识 `STARTCMD`

`vm.EXE`（175 KB）导入了 `EntryMsgm` / `SendMsgmMsg` / `GetMsgmMsg` / `ExitMsgm`，字符串里有 `VMSH` 和 `PROC`，**但没有 `STARTCMD`**。

结合 `9_Msgm.log` 里那条唯一的回执：

```
VMSH      VM        WNRESULT … 05 00 00 00 01 00 00 00 50
```

**⇒ 回执由 `vm.EXE`（通道名 `VMSH`）发出。**

### 19.3 整条链已经完整画出

```
K2.MSR 第 22 行  MSG ENVSET CD MMFILEIO/…   → 有回执
K2.MSR 第 23 行  MSG ENV EXT .DMB           → 无回执
K2.MSR 第 24 行  MSG PROC vmsh.dmb          → 无回执   ← 就卡在这
                        │
        Starter3 的 MSG 处理器把它们投到 STARTCMD 通道
                        │
        vm.EXE (VMSH) 应当处理并回 "VM WNRESULT …"
                        │  ← 它只在第一条之后回过，后面就不回了
        Starter3 拿不到回执 → 弹
        "MSG Process Error !! … place:: [[1][VMSH]-ArgSize=[3],Arg[2]=[vmsh.dmb]]"
```

### 19.4 所以下一步就是逆 `vm.EXE`

要回答的问题：
1. 它的 `EntryMsgm` 注册了哪些通道（是 `VMSH` 还是别的）？
2. 它在什么条件下才开始处理消息（是否需要先收到某条握手？是否等 `vmsh.dmb` 装载完成才能干活 —— 这会不会是**循环依赖**）？
3. `WNRESULT` 的判定条件是什么（`05 00 00 00 01 …` vs `05 00 00 00 00 …` 两种观测值，可能一个=成功一个=失败）。

### 19.5 到这里的整体态势

**从外部能够修的东西，全部修完了**（路径、注册表、IP、两个服务、假对端，全部实测生效）。
**剩下的都在 `vm.EXE` 这一层** —— 它是 Decos 的实时虚拟机，脚本最后一行的操作界面 `OpePane.exe` 要靠它把 189 个 `.DMB` 模块装起来。

**继续值得做，但性质变了**：前五刀都是"补环境"，这一刀开始是"**补一个实时虚拟机的行为**"。这不是不可能，但工作量和不确定性都比前面大得多。

---

## 20. ⚠️ 重要修正：**"VM" 不是虚拟机，是「变量管理器」**

（第 19.5 节把它叫"实时虚拟机"是错的，这一节更正。）

### 20.1 `vm.EXE` 只注册一个通道，名字是 `VM`

`vm.EXE` 主窗口初始化 `FUN_00405900`（节选）：

```c
pHVar3 = LoadLibraryA("MsgmDll.dll");
*(param_1 + 0x150) = GetProcAddress(pHVar3,"EntryMsgm");
*(param_1 + 0x15c) = GetProcAddress(pHVar3,"ClearMsgmMsg");
*(param_1 + 0x154) = GetProcAddress(pHVar3,"GetMsgmMsg");
*(param_1 + 0x158) = GetProcAddress(pHVar3,"SendMsgmMsg");
*(param_1 + 0x160) = GetProcAddress(pHVar3,"ExitMsgm");
pHVar3 = LoadLibraryA("Startdll.dll");
*(param_1 + 0x164) = GetProcAddress(pHVar3,"SethWnd");

uVar5 = (*EntryMsgm)(&DAT_0041453c, hwnd, 0);      // ★ 注册通道，名字在 0x41453c
*(param_1 + 0x128) = uVar5;
...
EntryVM(*(param_1 + 0x128));                       // ★ 真正的 VM 逻辑在 Vmdll.dll!EntryVM
(*SethWnd)(hwnd, &DAT_0041453c);
hEvent  = CreateEventA(NULL, 0, 0, "LOAD.VM");
hHandle = CreateEventA(NULL, 1, 0, "DISCO.VM.TRAY.THREADREADY");
WaitForSingleObject(hHandle, INFINITE);
SetEvent(hEvent);                                   // 托盘线程就绪后才报 LOAD.VM
```

读 `0x414530` 起 96 字节：

```
0x414534  "SetWnd"
0x41453c  "VM"                       ← ★ vm.EXE 注册的通道名就是 "VM"
0x414540  "LOAD.VM"
0x414548  "DISCO.VM.TRAY.THREADREADY"
0x414564  "Variable Manager"         ← ★★
0x414574  "DISCO.VM.MAPTOWRITE"
```

### 20.2 `Vmdll.dll` = 共享变量引擎

`Vmdll.dll`（57 KB）的导出：

```
EntryVM  IsVM  Get_Value  Set_Value
VM_NWriteValue  VM_NReadValue  VM_BReadValue  VM_BWriteValue
VM_NWriteValues VM_NWriteValueFlag VM_NWriteValueMutex VM_NWrite_Not_Send
VM_NReadAlias   VM_AssocAlias
VMGetAll  VMGetCount  VMGetSize  VMReadExt  VMWriteExt  VMSendAll  DMSendAll
CreateSendNData  CreateSendNXData  CreateSendSData  CreateSendSXData
ClearBEntryAll  Stop_VM_Write  Cancel_Stop_VM_Write  DMKAIZYO  DMMATTA
```

命名内核对象：`DISCO.VM.MAPTOWRITE` / `DISCO.VM.WAITRETEVENT` / `DISCO.VM.WRITEMUTEX` / `DISCO.VM.WRITESTOPMUTEX`

**⇒ Decos 里的 "VM" = Variable Manager（跨进程共享变量空间），不是虚拟机。**
`vm.EXE` + `Vmdll.dll` 是一套**共享变量引擎**，`VMSH` 是它的通道名。

这同时解释了 `K2.MSR` 里那几条指令 —— 代码里正是：

```c
WRITEOSTYPE  → VM_SWriteValue(0,"KIND_OF_OS",0,...)
WRITEPCTYPE  → VM_SWriteValue(0,"PC_TYPE",0,...)
WRITECPUTYPE → ...
```

**它们都是往共享变量表里写值。**

### 20.3 `MSG PROC vmsh.dmb` 的语义，以及那个循环依赖

| 名字 | 是什么 |
|---|---|
| `VMSH` | VM 的通道名（`Vmdll.dll` 里也有这个串） |
| `vmsh.dmb` | **48 KB 的 Decos 模块** —— 由 `MSG PROC vmsh.dmb` 装载的「VM shell」 |

```
        MSG PROC vmsh.dmb
              │
     投到 VMSH 通道
              │
   Vmdll/VM 应当装载 vmsh.dmb 这个模块
              │
   装载成功后，shell 开始接管 VMSH 通道的应答
```

**这就是那个循环依赖**：shell 没装起来 → `VMSH` 通道没人认真应答 → `PROC` 命令拿不到回执 → Starter3 弹 `MSG Process Error`。

### 20.4 已排除的：`PROC` 不是 MsgmSock 处理的

- `MsgmSock` 的 `MSGMSHEL` 是**文件 IO 服务**，只认 `OPEN`/`CLOSE`/`READ`/`WRITE`/`SEEK`/`INFO`（第 17.2 节）。
- `Vmdll.dll` 的可读串里**没有** `PROC` / `ENVSET` / `VER` / `STAYLOAD`。
- **`STAYLOAD` 在整个目录里一个模块都没有** —— 它只是 MSR 的指令名，实际动作是把 `.DMB` 交给 VM 装载。

### 20.5 下一步（已经很聚焦）

**`PROC` 这条命令的处理器到底在哪** —— 候选只剩两个：

1. **`vmsh.dmb` 自己**（则必须先有别的办法把它载进去 → 鸡生蛋）；
2. **`Vm.exe` / `Vmdll.dll` 内部**（则要看 `EntryVM` 的实现 —— `Vmdll.dll` 只有 57 KB，导出已列全，**从 `EntryVM` 入手最直接**）。

**建议下一步：反编译 `Vmdll.dll!EntryVM`**，看它启动的是什么消息循环、认哪些命令、以及它是否依赖 `vmsh.dmb` 先被装载。

---

## 21. `EntryVM` 的真身（出乎意料地简单）+ 报文字段布局

### 21.1 `EntryVM` 只是存一个索引

`Vmdll.dll` 导出 `EntryVM` @ `0x100022b0`，全部内容：

```c
void __cdecl EntryVM(undefined4 param_1)
{
  AFX_MAINTAIN_STATE2 local_c[8];
  AFX_MAINTAIN_STATE2::AFX_MAINTAIN_STATE2(local_c, FUN_10005332());
  DAT_1000e0f4 = param_1;          // ★ 唯一的一句话：把通道索引存进全局
  AFX_MAINTAIN_STATE2::~AFX_MAINTAIN_STATE2(local_c);
}
```

**⇒ `Vmdll.dll` 是纯库**，给别的模块（`.DMB` 模块、Win32 边车）提供 `VM_NWriteValue` / `VM_BReadValue` / `Get_Value` / `Set_Value` 这类**共享变量读写**；**它自己不起任何消息循环**。

所以 `VMSH` 通道的应答方**不在 `Vmdll.dll` 里** —— 要么在 `vm.EXE` 自己，要么在 `vmsh.dmb` 装载之后出现的模块里。

### 21.2 报文字段布局（从解析代码读出来的）

`MsgmSock.exe` 的文件 IO 线程 `FUN_00401be0` 收到消息后：

```c
(**GetMsgmMsg)(handle, local_11c);          // local_11c[] 是接收缓冲
local_10b[ local_11c[0] ] = '\0';           // ← 偏移 0 = 长度字节
iVar1 = _strnicmp(local_113, "MSGMSHEL", 8); // ← 偏移 9..16 = 一个 8 字节名称
```

而处理函数 `FUN_00401a30` 读：

```c
*(this+0x60) = *(param_1 + 9);       // 偏移 9 处 4 字节
*(this+0x64) = *(param_1 + 0xd);     // 偏移 13 处 4 字节
拷贝 param_1+0x11 起的 256 字节 → local_108
strncmp(local_108, "OPEN", 4) …       // ← 偏移 17 = 命令字符串
```

Ghidra 的局部变量按地址从高到低列出（`local_11c` > `local_113` > `local_10b`），所以实际偏移是：

```
偏移  0        : 长度（1 字节）
偏移  1 .. 8   : 名称 A（8 字节）
偏移  9 .. 16  : 名称 B（8 字节）
偏移 17 ..     : 命令字符串（"ENVSET CD MMFILEIO/…" / "PROC vmsh.dmb" / "OPEN" …）
```

对照 `9_Msgm.log` 的 `MSGMSHEL  STARTCMD  ENVSET CD MMFILEIO/…` —— 两个 8 字节字段就是 A / B 两个名称，谁是"收"谁是"发"还需要一条独立证据才能定（**目前不臆断**）。

### 21.3 现在的候选（收窄到两个）

`PROC vmsh.dmb` 的处理者，只剩：

1. **`vm.EXE` 自己**（它是 MFC 程序，有窗口和消息循环，可能在自己的 `OnTimer`/消息处理里认 `PROC`）。
2. **`vmsh.dmb` 装载之后出现的模块**（鸡生蛋问题 —— 但也许不成立：`PROC` 的作用正**是**把它装进去，所以处理器必须先存在，**这一条基本可以排除**）。

**⇒ 大概率是 `vm.EXE`。** 下一步：在 `vm.EXE` 里找 `GetMsgmMsg` 的调用点（它导入了我已知的三个函数：`EntryMsgm`@`0x4045e4`… 实际地址见第 19 节），看它收到消息后 `strncmp` 了哪些命令。

### 21.4 追 `vm.EXE` 的消息循环：撞上函数指针表

`vm.EXE` 的 MsgmDll 导入名表在 `0x4144d8`–`0x414518`，逐个查 IAT 槽位的引用：

| 导入 | IAT 槽位 | 被引用处 |
|---|---|---|
| `ClearMsgmMsg` | `0x4144f0` | **只有 `0x405996`**（就是初始化里那句 `GetProcAddress` 存进 `+0x15c`） |
| `EntryMsgm` | `0x4144e4` | 只有 `0x40598a`（存进 `+0x150`） |
| `GetMsgmMsg` | `0x414500` | **只有 `0x4059a8`**（存进 `+0x154`） |
| `SendMsgmMsg` | `0x41450c` | 只有 `0x4059ba`（存进 `+0x158`） |
| `ExitMsgm` | `0x414518` | （存进 `+0x160`） |

**⇒ `vm.EXE` 从来不直接调这些导入 —— 它把函数指针存进对象（`param_1 + 0x150/0x154/0x158/0x15c/0x160`），之后用 `(**(code **)(this + 0x154))(...)` 这种形式间接调用。**

**这意味着：再往下追，就要顺着"对象里的函数指针表"走** —— 每条都是一个新的间接层。

### 21.5 到这里的诚实评估

| 已经做的 | 结果 |
|---|---|
| 5 处环境修复（路径 / 注册表 / IP / 两个服务 / 假对端） | ✅ **全部实测生效** |
| 逆向 4 个模块：`Starter3.exe`、`MsgmSock.exe`、`MsgmDll.dll`、`Vmdll.dll` + `vm.EXE` 部分 | ✅ 关键机制全部画出（见第 14、17、20 节） |
| 找到并会读两份运行时日志（`9_Msgm.log` 报文级、`socklog.txt` 连接级） | ✅ 这是长期资产 |
| **走到 `MSG PROC vmsh.dmb` 为止** | ❌ 未过 |

**继续下去的性质**：从"补环境"变成了"**逐步重建 Decos 的消息分发链**"。每一层都能再剥一层（`vm.EXE` 的函数指针表 → 它认的命令 → `vmsh.dmb` 的装载条件 → …），**但不能保证剥到底就是通** —— 因为最终要装载的 189 个 `.DMB` 模块会去操作**真实的运动控制板**（第 9.4 节列的 `AEHOST8`/`RTEXDRV`/`AXISDRV`），那一层是硬件本身，不是能从外部 stub 的。

**建议的止损点**：把"能跑到的状态"固定下来（现在这个启动器就能稳定跑到第 24 行并给出明确报错），把文档留给后面。**要继续也可以，但要清楚这是"逐层重建"，不是"再补一刀就好"。**

---

## 22. ★ 绕过启动脚本：直接拉起界面（2026-10-15）

前面一直在钻研怎么让 596 行的启动脚本走完。但既然目标是**看到界面**，其实不必等脚本 —— **`OpePane.exe` 本身是个 7.9 MB 的独立程序**，脚本只是在第 549 行 `LOAD` 它。

### 22.1 单独跑 `OpePane.exe`：能跑，但不出窗口

在备好环境（IP + `MsgmSock` + 假对端，且**没有**任何残留 DISCO 进程）后直接启动：

```
OpePane pid=18536  线程=5→7→3  存活 73 秒以上，无报错、无弹框
顶层窗口数 = 2（都是隐藏的：GDI+ Hook Window、IME）
```

**没有主窗口**，而且它**一条 TCP 连接都没建**（`Get-NetTCPConnection` 为空）。

它加载的模块说明它走的还是同一套基础设施：

```
OpeDll.dll  FontDll.Dll  CopyDll.Dll  VMDLL.dll  MsgmDll.dll
MsgmSockDll.DLL  CimageApi.dll  CMN.dll  WS2_32.dll  …
```

### 22.2 `vm.EXE` 曾经报过一个很具体的错

有一次（在 `OpePane` 先跑、`vm.EXE` 后跑的场合），`vm.EXE` 弹出一个消息框：

```
窗口类 #32770
标题    VM_NReadValue@VMDLL.DLL      ← 出错函数
正文    WriteMutex TIMEOUT            ← 病因
```

**⇒ VM 在读共享变量时等 `DISCO.VM.WRITEMUTEX` 超时了。**

**但这是残留状态造成的**：把所有 DISCO 进程杀干净、等命名对象全部销毁后，**只启动 `vm.EXE`，42 秒无窗口无报错**。

⚠️ **教训：起这套软件前必须"清场"——残留的命名对象（`DISCO.VM.*`）会让 VM 误判。** 启动器里已经加了这一步。

### 22.3 按真机依赖顺序拉起 → **DISCO 窗口真的出现了**

顺序：`MsgmSock` → 假对端 → `vm.EXE` → `ntmmm.exe` → `OpePane.exe`

**实测的窗口清单（`EnumWindows` 抓的，不是猜的）：**

| 进程 | 可见 | 类 | 标题 | 矩形 |
|---|---|---|---|---|
| `OpePane` | **是** | `Afx:00420000:b` | **Key window** | **8,532 – 854,1208**（846×676） |
| `OpePane` | 否 | `Afx:00420000:b` | `Disco application` | 85,85 – 220,192 |
| `OpePane` | 否 | `Afx:00420000:b:...` | `Base Wnd` | 0,0 – 1,1 |
| `ntmmm` | **是** | `Afx:00B40000:b:...` | **无标题 - ntmmm** | 0,0 – 533,400 |

**⇒ `ntmmm.exe` 真的在屏幕上画出了一个带 DISCO logo 的窗口**（截图已确认）。

### 22.4 但 `OpePane` 的窗口是**空白**的

用 `PrintWindow(PW_RENDERFULLCONTENT)` 单独把它的 `Key window` 抓下来看：**846×676，纯白，什么都没画。**

**原因**：操作面板的内容来自 `.sdf` 屏幕定义（1875 个）+ **VM 里的屏幕号/变量**。而：

```
IGEMEQUIP_VM_SHAREDMEM    存在=False      ← ★ VM 的共享内存从头到尾没被创建过
IGEMEQUIP_VM_SEM_WRITE    存在=False
IGEMEQUIP_VM_SEM_READ     存在=False
IGEMEQUIP_VM_SEM_LOCK     存在=False
DISCO.VM.WRITEMUTEX       存在=True       ← 这个是 vm.EXE 建的
```

**没有共享内存，就没有变量；没有变量，OpePane 就没有内容可画。**

### 22.5 启动器

`启动界面.cmd` / `start-ui.ps1` —— 一键走上面这条路径（含清场 + 前置检查 + 自动把窗口提到最前）。实测输出：

```
[OK] 前置检查通过（联接 / 注册表 / SH-LAN 地址）
[OK] MsgmSock         pid=38564
[OK] 假对端            pid=66332
     Msgm.Sock.Start = True
[OK] vm(变量管理)      pid=63384
[OK] ntmmm(机台)       pid=51044
[OK] OpePane(界面)     pid=29304
  +3s  可见窗口: ntmmm[无标题 - ntmmm]  OpePane[Key window]
  …（持续 30 秒稳定）
```

### 22.6 下一步（如果继续）

**核心就一件事：让 `IGEMEQUIP_VM_SHAREDMEM` 被创建出来。**

它没被创建，说明 VM 还缺一个启动条件。候选：

1. `vm.EXE` 里创建共享内存的那段代码在哪个分支、需要什么前置（`Vmdll.dll` 只有 57 KB，导出已列全，`VMGetSize`/`VMGetCount` 可以反查）。
2. **谁该来创建它** —— `vm.EXE` 字符串里紧挨着 `IGEMEQUIP_VM_SHAREDMEM` 的是 **`ntmmm.exe`**，但把 `ntmmm` 起起来之后共享内存**仍然没有**。
3. 或者它是**按需创建**的：第一个调用 `VMGetAll` / `VM_NWriteValue` 的进程负责建。**那就需要一个"先写字的人"** —— 可以试着从外部加载 `Vmdll.dll` 并调用它的导出。

**只要能建出共享内存并把屏幕号写进去，OpePane 就有内容可画了 —— 这条路比"走完 596 行脚本"短得多，而且绕开了板卡驱动和轴初始化。**

---

## 23. ★★★ VM 对象创建成功 → OpePane 主框架上屏（2026-10-15 上午）

### 23.1 谁创建 `IGEMEQUIP_VM_SHAREDMEM`？—— 没人

全目录只有 `vm.EXE` 和 `iGEMModel.exe` 提到这些名字。逆 `vm.EXE` 的 `FUN_00407850`（VM_NWriteValue 的实现）：

```c
if (DAT_00419794 == NULL) {                       // 首次使用才打开
    DAT_00419794 = OpenSemaphoreA(..., "IGEMEQUIP_VM_SEM_WRITE");     // ★ Open
    DAT_00419798 = OpenSemaphoreA(..., "IGEMEQUIP_VM_SEM_READ");      // ★ Open
    DAT_0041979c = OpenSemaphoreA(..., "IGEMEQUIP_VM_SEM_LOCK");      // ★ Open
    DAT_004197a0 = OpenFileMappingA(..., "IGEMEQUIP_VM_SHAREDMEM");   // ★ Open，不是 Create！
    DAT_004197a4 = MapViewOfFile(DAT_004197a0, 2, 0, 0, 0);
    if (任一为 NULL) { 全部 CloseHandle/Unmap; 归零; return; }         // 静默放弃
    ReleaseSemaphore(SEM_LOCK, 1, NULL);
}
WaitForSingleObject(SEM_WRITE, 5000);
WaitForSingleObject(SEM_LOCK, 5000);
... 写入环形缓冲：base+8 + (写指针)*0xE8，写指针 = (写指针+1) % 100 ...
ReleaseSemaphore(SEM_READ, 1, NULL);
ReleaseSemaphore(SEM_LOCK, 1, NULL);
```

**全是 `Open*`，没有一处 `Create*`。`iGEMModel.exe` 起了也一样。⇒ 创建者是原厂环境的一部分，不在这堆文件里。**

### 23.2 自己建（信号量初值是从代码反推的）

环形缓冲布局（同函数）：`base+0`=读指针、`base+4`=写指针（%100）、记录区从 `base+8` 起、每条 `0xE8`=232 字节、共 100 条。

**信号量初值由此反推：`SEM_WRITE`=100（空槽数）、`SEM_READ`=0、`SEM_LOCK`=1。**

```powershell
$mm = [System.IO.MemoryMappedFiles.MemoryMappedFile]::CreateOrOpen("IGEMEQUIP_VM_SHAREDMEM", 0x10000)
New-Object System.Threading.Semaphore(100, 100, "IGEMEQUIP_VM_SEM_WRITE")
New-Object System.Threading.Semaphore(0,   100, "IGEMEQUIP_VM_SEM_READ")
New-Object System.Threading.Semaphore(1,   1,   "IGEMEQUIP_VM_SEM_LOCK")
```

⚠️ **初值错了会立刻暴露**：第一版我把 WRITE 也建成 0，结果 `vm.EXE` 和 `OpePane` 都弹 `VM_NReadValue@VMDLL.DLL: WriteMutex TIMEOUT`（写方等不到空槽 → 锁链卡死）。**改成 100/0/1 后全部正常。**

注意：这些命名对象**随创建进程退出而销毁**，所以必须有一个**常驻 holder 进程**（测试里用 `Sleep 7200` 的 PowerShell）。

### 23.3 结果：OpePane 主框架上屏（有图有真相）

按 `MsgmSock` → 假对端 → `vm.EXE` → `ntmmm` → `OpePane` 起全（VM holder 先行）：

```
ProcessName    Id    MainWindowTitle        Thr
MsgmSock       58244                        12
ntmmm          5388  无标题 - ntmmm         8
OpePane        4016  Disco application      5     ← ★ 主框架成为主窗口
Vm             58712                        8        （且不再弹 WriteMutex 框）
```

最大化后的屏幕截图（`v6-screen.png`）显示：

```
┌─[DISCO logo] Disco application ──────────────────────┐
│ [Hide]                                               │
│                                                      │
│              （灰色画布区）                            │
│                                                      │
│                                    ┌─────┬─────────┐ │
│                                    │ 123 │Keyboard │ │
│                                    ├─────┼─────────┤ │
│                                    │ ⊕   │ Direct  │ │
│                                    └─────┴─────────┘ │
└──────────────────────────────────────────────────────┘
```

- **标题栏带 DISCO logo**，窗口可最大化、可交互；
- 右下角 4 个软键按钮是**真实子窗口**（`EnumChildWindows` 抓到 `Key window` 下 4 个 `OpeKey` 43×47）；
- `Hide` 按钮真实存在（操作面板上隐藏软键区的那个键）。

### 23.4 现在到哪了、还差什么

| 层 | 状态 |
|---|---|
| 进程：`MsgmSock`/`vm`/`ntmmm`/`OpePane` 全部存活互不报错 | ✅ |
| **OpePane 主框架 + 软键控件上屏** | ✅ **（本轮达成）** |
| 画布内容（加工画面） | ❌ 灰色 |

**画布为什么还空**：加工画面是 `.sdf` 屏幕页（1875 个），**当前页号存在 VM 变量里**。共享内存建了但**变量全空** —— 没有页号，OpePane 不知道画哪页。

**下一步（如果继续）**：
1. 用 `dm.exe` 灌 `.DAT`（实测每个都挂起 15s——它的应答方仍缺，**需要先解 `DMD/STARTCMD` 通道的处理端**）；
2. 或用 `nset.exe`/`sset.exe`（DISCO 自带的 VM 写值工具）直接写屏幕号变量（**变量名未知**，要从 `OpePane`/`DISP` 相关代码里找）；
3. 或直接按第 21.2 节的记录格式**手工往共享内存里写一条"屏幕号"记录**（格式已知：232 字节/条，字段偏移已画出）。

**注意**：即使画布出了画面，按键/状态都是死的（背后是空的 VM 变量和缺失的 `.DMB` 模块）——能"打开"到什么程度，取决于要"看"还是要"操作"。

---

## 24. ★ 找到屏幕页号变量 `PRESENT_SDF`；VM 写管线全链打通（2026-10-15）

### 24.1 页号变量在哪

- OpePane 自己不碰 `.sdf`；真机日志（`socklog.txt` 的十六进制转储）显示屏幕按**文件名**点播：`INIT.SDF` / `50.SDF` / `54.SDF` / `70.SDF` / `00.SDF` / `STAT.SDF`。
- **`CMN.dll`**（OpePane 加载的公共 UI 库，478 KB，同时含 `.sdf` 与 `MSGMSHEL`）的 VM 变量表里挖到：

  ```
  PRESENT_SDF        ← "当前显示的 SDF"——就是页号变量
  SETSDF / DECIDED_SDF / ENV_SDF / PASS_SDF / DEVSDF1
  USRPW_SCREEN_ITEM/_OPE/_TEC/_ENG/_NONE/_LEADER/_OWNER/_DISP   ← 权限级→屏幕映射
  MENU41.SDF / RECABC.SDF / SYSINIT_FORCE.SDF / PASS.SDF / STOP.SDF …（内置页名）
  ```

- 本副本 `sdf\` 里**没有** `INIT.SDF`/`50.SDF` 等机器专用屏（真机日志里有）——是机台差异化文件；通用菜单页如 `MENU10.SDF`（19,094 B）存在。

### 24.2 写函数签名（与 `vm.EXE` 用法吻合）

```c
// Vmdll.dll @0x10004150
void VM_SWriteValue(int slot, char *name, ushort sub, char *value)
    → VM_SWriteValueMutex(slot, name, sub, value, 1);
```

内部流程（`VM_SWriteValueMutex` @0x100042f0）：等 `WriteStopMutex`（60s，超时弹框）→ 等 `WriteMutex`（10s，超时弹 `"WriteMutex TIMEOUT" VM_SWrite@VMDLL.DLL`）→ 填 staging（`DAT_1000e000`：slot@0 / cmd@4 / name@5(20B) / sub@0x1a / value@0x20(200B) / flags@0x3a）→ `FUN_10004800()` 与 VM 写线程握手 → 最后**把变更经消息总线广播**（`(*DAT_1000d360)(slot,…)` = SendMsgmMsg，指针由初始化填）。

### 24.3 实验：从裸宿主调用 → AccessViolation，**但记录其实写进去了**

32 位 PowerShell `LoadLibrary(Vmdll.dll)` + `EntryVM(0)` + `VM_SWriteValue(0,"PRESENT_SDF",0,"MENU10.SDF")`：
结尾 AV（`DAT_1000d360` 广播指针在裸宿主里未初始化）。**但环形缓冲 dump 显示记录已经在**：

```
[0] MMM_HWND        val=HWND 数值
[1] MMM_HWND        val=HWND 数值
[2] NTMMM_VERSION   val="DSD Window UserInterface (Ver 1.16.1)"
[3] PRIV_MENU       val=""
[4] PRIV_SDF        val=""
[5] PRESENT_SDF     val="SDFERROR.SDF"     ← ★ vm.EXE 自己开机写的（无 shell → 选错误屏）
[6] M_TIMERSTOPFLAG val="FALSE"
[7] PRESENT_SDF     val="MENU10.SDF"       ← ★★ 我那次"崩溃"调用实际成功进入
[8] PRESENT_SDF     val="MENU10.SDF"       ← 后来手工直写环形缓冲的重复记录
```

**⇒ 两条结论：**
1. **VM 写管线全链打通**：外部调用 → staging → `MAPTOWRITE` 握手 → `vm.EXE` 写线程 → 入环。AV 只发生在可选的总线广播一步。
2. **又解开一个原机行为**：`vm.EXE` 开机自设 `PRESENT_SDF=SDFERROR.SDF` —— VM 状态不完整时把屏幕指向**错误页**。这也是诊断仪级别的判据：**真机上如果 `PRESENT_SDF=SDFERROR.SDF`，就是 VM/外壳出了问题。**

（备用写法也已验证：绕过 Vmdll，按第 21.2 节的记录格式直接手写环形缓冲——`SEM_WRITE→SEM_LOCK→写 base+8+wp*0xE8→wp=(wp+1)%100→SEM_READ→SEM_LOCK`，成功。）

### 24.4 现状与剩余

- `PRESENT_SDF=MENU10.SDF` 已在环里；**重启 OpePane 后画布仍未绘制**，且 OpePane 重启后回到无主框架状态（主框架的出现与启动时序相关，尚不稳定）。
- **读侧机制还没逆**：`readPtr` 恒为 0 —— 消费者不是简单的环形轮询。CMN.dll 怎么读（按需查询？读哪几个变量？`PRIV_SDF`/`USRPW_SCREEN_*` 权限链是否前置？）是下一层。
- 主框架出现与否的触发条件也待查（可能与启动时 VM 是否已就绪有关——第 22.1 节里 OpePane 曾在无 VM 对象时起过主框架）。

**下一步（按序）**：
1. 逆 `CMN.dll` 的 VM 读路径（`VM_NReadValue` 的调用方、轮询还是触发）；
2. 对照真机启动序列把**开机变量包**补齐（`NTMMM_VERSION`/`PRIV_*`/`LANG`/`DEV_NO`… —— vm.EXE 已写了前 8 条，缺的是后续）；
3. 查 OpePane 主框架的显示触发（`Key window` 的 4 个 `OpeKey` 已稳定出现，主框架 `Disco application` 时有时无）。

---

## 25. ★★ 外部 VM 读写客户端全通（2026-10-15 上午）

### 25.1 读 API 与读路径

`CMN.dll!AutoFlagChk`（`0x10002f70`）示范了标准读法：

```c
VM_SReadValue(0, "PRESENT_SDF", 0, local_dc, …);   // 按需读，非轮询
VM_SReadValue(0, "ABC_PASS",    0, local_15c, …);
```

`Vmdll.dll!VM_SReadValue`（`0x10004080`）：

```c
等 WriteMutex 10s（超时弹 "WriteMutex TIMEOUT" — OpePane 弹过的正是这个）
staging: slot / cmd=1(读) / name(20B) / sub
FUN_10004800();                    // 与 vm.EXE 写线程握手（同写路径）
把 staging 里回填的 200B 值拷给调用者
```

**⇒ 读与写走同一机制，全部经 vm.EXE 中转。读写都在 = 中转可用。**

### 25.2 实测：从外部宿主读回自己写的值

32 位 PowerShell 裸宿主（`LoadLibrary(Vmdll.dll)` + `EntryVM(0)`）：

```
VM_SReadValue(0, "PRESENT_SDF", 0, buf)
  → 返回 1（命中）
  → value = ["MENU10.SDF"]        ← 第 24 节写入的值，成功读回
```

**⇒ 外部 VM 读写客户端全通**：任意进程现在可以读写整套 VM 变量（`PRESENT_SDF`、`PRIV_*`、`LANG`、`DEV_NO`……全部可操作）。这是给这套软件做外部喂料/仿真的完整工具入口。

（细节：裸宿主调用 `VM_SWriteValue` 会在**最后一步总线广播**处 AV——前面已完成入环；`VM_SReadValue` 则全程无恙。写可改用第 24.3 节的直写环形缓冲法，零风险。）

### 25.3 OpePane 画布仍未绘制 —— 收窄后的两个未知

1. **OpePane 何时读 `PRESENT_SDF`**：启动时一次？定时器轮询？（`vm.EXE` 有 `SetTimer(hwnd,5,300)`；OpePane 的定时器未查）
2. **主框架显示的触发**：`Disco application` 主框架时有时无（第 22/24 节），`Key window`+4 个 `OpeKey` 则稳定。主框架可能在等某条消息（`STARTWND` 通道的 `DIALOG` 类命令？）或某个 VM 变量。

**下一步**：趁 OpePane 活着，从外部客户端**逐个写候选变量并观察画布**（`PRIV_SDF`、`USRPW_SCREEN_OPE`、`LANG`、`DEV_NO`…）；同时逆 OpePane 的定时器/消息处理找"刷新画面"的触发。

### 25.6 屏幕切换监视器找到了（`CMN.dll!FUN_10035fc0`）+ `INITIALF` 闸门

`PRESENT_SDF` 的引用点之一是**屏幕切换监视器**：

```c
void FUN_10035fc0(void *panel) {
    name = 读("PRESENT_SDF");                     // 当前页号
    if (FUN_10036e30(panel) != 0) {               // ★ 面板就绪检查（未逆）
        if (ENERGYSAVE_TIME==0 && AUTO_FLAG==0 && MANU_FLAG==0
            && INITIALF != 0                       // ★★ 初始化完成旗标必须已置
            && AUTO_CT_FLAG==0 && AUTO_ST_FLAG==0 && AUTO_HAN_FLAG==0) {
            // 排除几个受保护屏幕（对比 DAT_1005d324 / DAT_10056600 / "MENU16.SDF" / DAT_1005a5e0）
            if (FUN_10036e20(panel) == 0) {
                if (WATERF/WATERF2/SPNDLF/SPNDLF2 全 0) {
                    FUN_10036270(…); FUN_10036e50(panel); return;      // 画某个默认内容
                }
            }
            scr = FUN_10036350(&name);             // ★ 按名字查屏幕
            if (FUN_10036dd0(panel, scr) != 0) {   // ★★ 切换/加载该屏幕
                FUN_10036e70(panel); FUN_10036270(…);
            }
        }
    }
    // 旗标链任一不满足 → 什么都不做
}
```

**⇒ `INITIALF`（初始化完成旗标）是硬闸门**：我们的 VM 里它是 0 → 监视器永远跳过切换。

### 25.7 实测：写 `INITIALF=1` + 重写 `PRESENT_SDF`（数值型记录写入法验证）

数值型记录（flags 位=1，值=4 字节整数在 +0x20）与字符串型（flags=0，ASCII 在 +0x20）都成功写入环形。另外发现并处理了**信号量泄漏**：`SEM_LOCK` 被某次中断的写泄漏到 0、`SEM_WRITE` 因无读者消费而逐渐排空 —— 解堵脚本（`vmunstick.ps1`：补 1 个 LOCK + 把 WRITE 泵回）已验证，以后每次批量写之前跑一遍即可。

**结果**：`INITIALF=1` + `PRESENT_SDF=MENU10.SDF` 都已入环；主框架稳定上屏（已摆到屏幕正中）；**画布仍灰**。

**剩余未知（下一层）**：
1. `FUN_10036e30(panel)` —— 面板就绪检查，返回 0 就整段跳过（**当前头号嫌疑**）；
2. `FUN_10036dd0(panel, screen)` —— 切换函数本体（加载 .sdf、通知绘制）；
3. 监视器由谁、何时调用（若在 OpePane 主框架存在后才被定时调用，则主框架时有时无的问题与画布问题是同一个根源）。

### 25.8 逆完 `FUN_10036e30`/`FUN_10036dd0`：它不是加载器，是**自动返回监视器**

监视器三件套（同属一个 panel 类）全部逆完：

```c
// FUN_10036e30(panel)  —— "配置了自动返回吗？"
return 0 < *(int *)(panel + 0x10);           // +0x10 = 超时分钟数

// FUN_10036dd0(panel, time64 *now)  —— "超时了吗？"
minutes = (now - panel->[8,0xc] /*time64*/) / 60;
return minutes >= panel->[0x10];

// FUN_10036350(out)  —— 就是 time64()（取当前时刻）
```

**⇒ `FUN_10035fc0` 整个是「无人操作自动返回菜单」的看门狗**（屏保逻辑）：
`PRESENT_SDF` 在这里只是**指示器**（判断当前在哪页、要不要豁免自动返回），**不是画布绘制的触发器**。`panel+0x10` = 自动返回的超时分钟数。

**⇒ 修正第 25.6 节的判断**：写 `INITIALF`/`PRESENT_SDF` 不触发画图是**必然**的 —— 这个监视器从来就不负责加载屏幕。

### 25.9 到此的结构性边界

画布内容的真实来源链是：

```
.sdf 屏幕页 → 由 DISP 模块 / vmsh 外壳 管理
                        ↑
        vm.EXE 装载 vmsh.dmb（K2.MSR 第 24 行，卡住的那步）
```

**即：OpePane 画布上"画什么"由 Decos 外壳链决定，而外壳链的头（vmsh.dmb 装载）就是那个循环依赖。** 这就是预想中的"结构墙"：外部能伪造的环境（6 项）和变量（VM 读写全通）都已到位，**再往前是重建 Decos 外壳本身**。

**外部客户端已具备的能力（全部实测）**：
- VM 任意变量读/写（经 vm.EXE 中转，读写全通）
- 消息总线可观测（`9_Msgm.log` 报文级 / `socklog.txt` 连接级）
- 界面框架可稳定上屏（`Disco application` + 4 软键）

**若要继续，只剩一条路**：攻 `MSG PROC vmsh.dmb` 的循环依赖 —— 让 `vm.EXE` 把外壳模块装载起来（第 24 行）。那是真正的最后一块，也是最难的一块。

---

## 26. 死点精确定位（2026-10-15）：VMSH 服务端对 `ENV EXT`/`PROC` 不予处理

### 26.1 完整环境重跑 + 总线抓包

干净环境（VM holder 预置页号 + MsgmSock + 假对端 + vm + ntmmm + OpePane 全在）下重跑 `k2.msr`，自动点掉 LOGDLG，抓 `9_Msgm.log` 本次新增：

```
VMSH  VM  WNRESULT(P)                            ← ENVSET 应答：成功（P=0x50）
MSGMSHEL STARTCMD ENVSET CD MMFILEIO/...\DSBIN
MSGMSHEL FILEIO VER                              ← 文件 IO 版本查询
VMSH  VM  WNRESULT(-)                            ← 应答：45
MSGMSHEL STARTCMD ENV EXT .DMB                   ← 无应答 ✗
MSGMSHEL STARTCMD PROC vmsh.dmb                  ← 无应答 ✗（Starter3 弹框）
```

（脚本卡点也修正了一个认知：LOGDLG 对话框**这次可见**，自动点击 OK 成功 —— 第 22 节里"LOGDLG 无辜"的判断在好环境里依然成立，但点击它是让脚本继续的必要动作，已加入实验脚本自动完成。）

### 26.2 结论（修正第 25.9 节的悲观预期）

1. **`VMSH` 通道在我们的环境里有应答者**（ENVSET 得到 WNRESULT 回执）—— 应答者应为 `vm.EXE`（它为 VM 变量请求当服务端，`VM_SReadValue` 从外部宿主能通就是同一机制）。
2. **死点精确定位**：VMSH 服务端回答 `ENVSET`（并回了 WNRESULT 状态码），但对 **`ENV EXT`** 和 **`PROC`** 静默忽略。
3. **也就是说**：不是"没人听"，而是"**听了但不处理**"—— `PROC`（装载外壳）和 `ENV EXT`（设扩展环境）需要的正是外壳装载机制自身。循环依赖在消息层得到确认：
   ```
   PROC vmsh.dmb → VMSH 服务端 → "要处理 PROC 得先有外壳" → 忽略
   ```

### 26.3 若要攻破这最后一层

下一步是逆 **vm.EXE / Vmdll.dll 里的 VMSH 消息分发器**：找到它处理 `ENVSET` 的分支（能工作），看它对 `ENV EXT` / `PROC` 的分支为什么静默返回 —— 大概率是一个"外壳已装载"状态位（比如 `panel+0x10` 类似的标志）。找到那个状态位的置位条件，就找到了打破循环依赖的开关。

难度评估：定位分支本身不难（Vmdll 只有 57 KB，vm.EXE 的消息处理已部分逆向）；难的是**状态位置上之后**，外壳装载流程能否在无板卡环境下走完 —— 那又要回到 189 个 `.DMB` 与硬件的问题。

### 26.4 实验脚本

`\.scratch\exp-fullrun.ps1`（自动点 LOGDLG OK + 节拍 + 全程记录）已验证可复用；信号量解堵脚本 `vmunstick.ps1` 在批量写前运行。

### 25.4 实验：预置页号 → 主框架稳定上屏，画布仍灰

清场重置环形缓冲后，**在 OpePane 启动之前**预置两条记录（`PRESENT_SDF=MENU10.SDF`、`PRIV_SDF=MENU10.SDF`），再按序拉起全栈：

```
MsgmSock ✓  vm ✓ (10 线程)  ntmmm ✓  OpePane ✓ (5 线程)
OpePane 窗口: [Key window]可见  [Base Wnd]隐藏  [Disco application]隐藏
  → ShowWindow 强制显示主框架 → 1400×950 上屏
  → DISCO 标题栏 + Hide 按钮 + 右下角 4 个 OpeKey 软键，全部真实渲染
  → 中央画布：仍为灰色，未加载 MENU10.SDF
```

**结论**：`PRESENT_SDF` 有值**不足以**触发画图。OpePane 加载/切换屏幕的触发不是"读这个变量"那么简单 —— 可能是：
1. 需要一条"切换屏幕"的**消息**（类似 `MSG DISP …` 的效果，发给某个通道）；
2. 或读页号之前还有**前置变量**没满足（权限链 `USRPW_SCREEN_*` / `CUR_PASSWD_LEVEL` / `LANG` …）；
3. 或画布由另一个进程/模块画（`DISP` 模块的职责），OpePane 只是容器。

**下一步**：逆 OpePane 的 `InitInstance` / 定时器 / 消息处理，找"加载 .sdf 并绘制"的确切触发；或在 CMN.dll 里找**写** `PRESENT_SDF` 的调用方（谁切换屏幕、切换时还发什么）。

### 25.5 本轮累计的系统改动清单（全部可逆）

| 项 | 值 | 撤销 |
|---|---|---|
| `C:\DISCO` 联接 | → `D:\DISCO` | `cmd /c rmdir C:\DISCO` |
| 注册表 `HKLM\SOFTWARE\DISCO\EmbeddedOS\Clock`（两视图） | 850 | `reg delete` |
| `HKLM\SOFTWARE\Disco\LogDBDlg`（两视图） | 2×DWORD 0 | 删键（无影响） |
| `192.168.21.2/24` @ VMnet1 | SH-LAN 地址 | `netsh interface ipv4 delete address …` |
| 服务 `EMG_OMK` / `EdspDemon_OMK` | Running（自启） | `sc stop` + `sc delete` |
| VM holder 进程 | 常驻（关机即消） | 无需处理 |
| `K2.MSR` 与全部原始文件 | **一字节未动** | — |

### 26.5 未解的路由问题（下一轮的入口）

`ENVSET` 的 WNRESULT 应答者是谁，还没有定论。已排除/已知：
- `MsgmSock!FUN_00401a30`（MSGMSHEL 消息处理）只认文件 IO 命令，其它命令静默忽略 —— 但 ENVSET 得到了应答，说明应答走的是另一条路径；
- `MsgmSock!FUN_004042b0` 只是初始化辅助（锁 + 计数器清零），不是路由器；
- 候选：MsgmSock 初始化时 `FUN_00406470`（new 0x84 字节的对象）一带创建的那个类，或 vm.EXE 侧的 VMSH 服务端（`VMSH` 字符串在 Vmdll 里存在但未被 Ghidra 索引为独立字符串）。

下一轮入口：逆 `MsgmSock!FUN_00406470`（0x84 字节对象的构造/行为）+ 找 `ENVSET`/`WNRESULT` 字符串在 MsgmSock/Vmdll 里的落点 → 定位真正的 VMSH 服务端 → 再看 `ENV EXT`/`PROC` 分支的忽略条件。

### 25.10 批量写入 30 个初始化变量 → 主框架上屏但画布仍灰

批量写入 30 个 VM 初始化变量（`INITIALF=1`、`PRESENT_SDF=MENU10.SDF`、`PRIV_SDF`、`LANG`、`DEV_NO`、`MAKER`、`SUPER`、`CUR_PASSWD_LEVEL=4`、`AUTO_*_FLAG=0`、`KIND_OF_OS`、`PC_TYPE`、`CPU_TYPE`、`DFD_TYPE=DFD6363` 等），全清重启全套（MsgmSock → 假对端 → vm → ntmmm → OpePane）。

**结果**：`Disco application` 主框架（1400×950）+ `ntmmm` 窗口 + 4 个 OpeKey 软键 **同时稳定上屏**。画布仍灰 —— 30 个变量不够让 OpePane 加载并绘制 .sdf 屏幕页。

### 25.11 最终结论

经过完整的逆向（26 节 / 97 KB），当前状态是：

| 层 | 状态 |
|---|---|
| 进程链（MsgmSock / vm / ntmmm / OpePane） | ✅ 全部稳定运行 |
| DISCO 主框架 + 软键 | ✅ **上屏** |
| VM 共享变量系统 | ✅ 外部可读/写 |
| 消息总线 | ✅ 运行中（假对端连接） |
| .sdf 屏幕内容 | ❌ 需要 vmsh.dmb 外壳 → 循环依赖 |
| 加工/操作功能 | ❌ 需要真实板卡 + 189 个 .DMB 模块 |

**结构性边界**：画布内容的来源链是 `.sdf → DISP 模块 → vmsh.dmb 外壳 → vm.EXE 装载（K2.MSR 第 24 行循环依赖）→ 板卡硬件`。前两层已全部打通，但外壳装载是鸡生蛋问题 —— 它的处理端需要外壳自身已存在。

**要真正"打开到操作界面"**：需要拿到 DISCO 的完整安装包（含注册程序、服务安装器、原厂 OS 镜像、板卡驱动），或回到原机器上运行。这不是逆向可以独立解决的问题 —— 它是整个工业控制系统的生态依赖。
