# 施工日志 · 索引

> **这一页是整条线的入口。** 任何人（包括三个月后的自己）想接上这条线，从这里开始。
>
> **原则：按「我想做什么」索引，不按时间。** 时间线在文末。

---

## 现在在哪（2026-10-22）

| | |
|---|---|
| **离线版** | ✅ 已跑通。`C:\Disco`，中文主菜单可进 |
| **架构** | ✅ 已取证。Decos 平台 / SDF 配置层 / DLL 命令分发 / DMB = 小端 SH3 机器码 |
| **当前停在** | ⏸ **DMB 反编译十字路口**（见 §三「终止点登记」第 3 条） |
| **仓库** | `https://github.com/BigStartByXuyb/disco-reverse-engineering`（私有） |

---

## 一、按任务查

| 我想…… | 去哪 |
|---|---|
| **在这台电脑上把软件跑起来** | `tools\offline-launcher\Start-Disco.ps1` → 见 §二·A |
| 停掉软件 | `tools\offline-launcher\Stop-Disco.ps1` |
| 换一台电脑部署 | 仓库根 `setup.ps1`（会自动建 `C:\Disco` 和 `C:\temp`） |
| **直接打开某一块界面** | §二·B「桥接法」 |
| **查某个按钮点了做什么** | §二·C「按钮追踪法」 |
| 知道配置语言到底能表达什么 | `docs/CONFIG-VS-CODE.md` §1（**46 个动词全量**） |
| 知道一次点击跨了哪几层 | `docs/CONFIG-VS-CODE.md` §0 + §6 |
| 知道哪些模块被界面调用 | `docs/CONFIG-VS-CODE.md` §2（131 个模块 / 755 种命令） |
| 查某个变量什么意思 | `C:\Disco\6000\cver\360\ddf\*.ddf` ← **每个变量都有日/中/英注释** |
| 查配方 / 切深 / 进给 / 步距 | `C:\Disco\6000\cver\360\dev\*.DFD`（纯文本） |
| 查某个界面有几行几列 | `docs/SDF-ARCHITECTURE.md` §3 |
| 改界面文案 / 加语言 | `*.sdf` 的 `@FIELD.*` 段 ← **先看 §二·D 编码警告** |
| 判断某个文件是什么格式 | `docs/SDF-ARCHITECTURE.md` §2 文件类型全景 |
| 重跑架构取证 | `docs\JOURNAL\2026-10-21-架构与DMB取证.md` §八「复现」 |
| 继续 / 放弃 DMB 反编译 | `docs\JOURNAL\2026-10-21-架构与DMB取证.md` §七「终止点」 |

---

## 二、操作口径（照抄即可）

### A. 启动 / 停止

```powershell
# 启动（自愈式：先体检 10 项，能修的自动修，缺的说清楚）
powershell -NoProfile -ExecutionPolicy Bypass -File D:\DISCO\tools\offline-launcher\Start-Disco.ps1

# 停止
powershell -NoProfile -ExecutionPolicy Bypass -File D:\DISCO\tools\offline-launcher\Stop-Disco.ps1
```

> 判据是**进程真的起来了**，不是脚本退出码。启动后应看到：
> `Vm` / `UraLog` / `Kit6000_offline` / `OpePane` / `NTMMM_offline`

### B. 桥接法：直达任意界面

**为什么不能直接指过去**：每屏都依赖 `@MACRO` 段里的 `%%0…%%7`（DLL 绑定），而那是由 STARTUP 屏建立的。
直接把 `SDF_HOME` 指到业务屏 → 会报 `Unsupported command "WMAuto ..."` + 白屏。

**正确做法（只加不改）：**

```powershell
# ① 复制 STARTUP（保持 cp932 编码！）
#    C:\Disco\6000\cver\360\sdf\STARTUP_OFFLINE_TEST.SDF
#    → 同目录 STARTUP_TO_<你的目标>.SDF

# ② 只改最后一行的 MENU 目标：
#    DLLRTN LogDll CompactFinished, MENU MENUOF.SDF
#                                    ↑ 改成你要的屏
#    DLLRTN LogDll CompactFinished, MENU LIGHT.SDF

# ③ 把 SDF_HOME 指过去（bin 目录下）
cd C:\Disco\6000\cver\360\bin
.\sset.exe SDF_HOME STARTUP_TO_LIGHT.SDF
.\scmp.exe SDF_HOME STARTUP_TO_LIGHT.SDF      # 回读校验

# ④ 重启软件
```

**实测可用**：`LIGHT.SDF`（光量调整）已用此法打开过。

### C. 按钮追踪法：从界面反查到代码（5 步）

```sdf
① 在目标 .sdf 的 @FIELD 段找到按钮
   ^B11,^F02,1118, 50, 134, 70,"Z1",

② 在 @FKEY 段找它绑到哪个软键
   ^B11,=^*01

③ 再找软键的命令链
   ^*01,%%0 Initial,UPDATE_VM,NSET ABC_LOOP 1,%%0 MAuto "ABC ABC Z1",MENU ABCLOOPING.SDF

④ 命令链里的 %%n 查 STARTUP_OFFLINE_TEST.SDF 的 @MACRO
   %%0 = DLLRTN CMN        → 模块 = CMN

⑤ 模块名 → 实现
   CMN.dll（bin\）→ 导出函数 MAuto()
   "ABC" → ABC.DMB（dsbin\，199 KB）
```

**⇒ 一句话：`^Bxx` → `=^*yy` → `^*yy,...` → `%%n` → `@MACRO` → 模块名 → 实现文件。**

### D. ⚠ 改 SDF 的编码警告（最容易踩的坑）

**一个 `.sdf` 文件里混用 4 种编码：**

| 段 | 编码 |
|---|---|
| `@FIELD.JAPANESE` | Shift-JIS (cp932) |
| `@FIELD.S_CHINESE` | **GBK** |
| `@FIELD.T_CHINESE` | **Big5** |
| `@FIELD.KOREAN` | **EUC-KR** |
| `@FIELD`（英文） | ASCII 正文 + cp932 注释 |
| `@FIELD.COMMON` | cp932 |

> **绝对不要「另存为 UTF-8」** —— 一存会同时毁掉日文、简中、繁中、韩文四段。
> 要改就做**字节级替换**，或只改 ASCII 部分。

---

## 三、终止点登记

> 「终止点」= **有意停下的地方**。每一条都要写清「为什么停」和「要重启从哪进」。

| # | 方向 | 停在哪 | 为什么停 | 重启入口 |
|---|---|---|---|---|
| 1 | **自写 SDF 渲染器** | 已废弃 | 用户喊停：先跑通原版 | ❌ **不要再捡起来** |
| 2 | **原版 Starter3 → EmbeddedOS/RAS 启动链** | 已放弃 | 同事文档明说不要走这条路；我花大力气攻过，方向错 | ❌ 不要走 |
| 3 | **DMB 反编译** | ⏸ **停在这里** | 已判定为小端 SH3 机器码；但**没有 SH 板卡就无法验证**，且不影响"能打开"这个目标 | 见 §四 |
| 4 | **虚拟机补日志功能** | 暂不做 | 已取证 x86 ACE 装不上（x64 Office C2R 阻断）；虚拟机只多给"日志/历史"一个功能，成本 1.5–2 h | 见 `离线版-问题清单与启动器改进.md` §5.3 |

---

## 四、DMB 那条线：如果要重启

**已确定的部分**（不用重做）：

- `DMB1` 魔数 + 模块名（36 字节头）
- 符号/字符串表：22 字节记录，索引步进 0x10（ABC 1480 条 / CUT 4139 条）
- 之后是 SH3 代码段
- 整体熵 6.5 ⇒ **未加密、未压缩**
- **小端 SH3**（大端命中全 0）

**要继续，需要：**

1. SH3 反汇编器（Ghidra 有 SuperH 模块，但需自己接 `DMB1` 容器格式）
2. 接受一个前提：**只能读，不能跑，无法验证**
3. 建议从最小样本 `LightDrv.DMB`（42 KB）入手，不要从 `CUT.DMB`（933 KB）开始

**替代路径（性价比更高）：**

| 想知道 | 看哪里 |
|---|---|
| 设备怎么动 | `.DFD` 配方 + `.ddf` 变量注释 |
| 流程顺序 | SDF 的 `@FKEY` 命令链（755 种组合已统计） |
| 参数含义 | `.ddf` 的三语注释 |

---

## 五、踩过的坑（别再踩）

| 坑 | 正确做法 |
|---|---|
| 判 `dm.exe` 退出码 1 = 失败 | **退出码不可信**（`Dmd.dll!DmRead2` 签名是 `void`，dm.exe 在读垃圾 EAX） |
| 用 `Semaphore.Release()` 探存在性 | 满的信号量会抛异常被 catch 成"不存在" ⇒ **恒报阴性** |
| `.ps1` 存 UTF-8 无 BOM | Windows PowerShell 5.1 按 GBK 读 ⇒ **带中文注释必须带 BOM** |
| `-PassThru` 跨进程边界 | 对象被序列化成字符串 ⇒ **必须同进程调用** |
| 两份 DISCO 同时跑 | **抢同名 VM 同步对象** ⇒ `dm.exe` 挂死 |
| 启动判据用脚本退出码 | **数进程** |

---

## 六、时间线

| 日期 | 里程碑 | 记录 |
|---|---|---|
| 2026-10-15 | 拿到同事离线包，开始逆向 | — |
| **2026-10-16** | **离线版跑出中文主菜单**（事件桩绕过 x86 ACE） | `2026-10-16-离线版跑通.md` |
| 2026-10-20 | 切割流程 / 配方三层顺序 | 见 `docs/SDF-ARCHITECTURE.md` 相关段 |
| 2026-10-21 | 建私有仓库；SDF 架构取证 | `2026-10-21-架构与DMB取证.md` |
| **2026-10-22** | **判定 DMB = 小端 SH3 机器码**；配置层/业务层边界取证 | 同上 |
| 2026-10-22 | 建本日志体系 | 本文件 |
