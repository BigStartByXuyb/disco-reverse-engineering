# DISCO DFD6363 · 平台与 SDF 界面架构（取证版）

> 本文全部结论来自对 `C:\Disco\6000\cver\360` 的**静态分析**（读文本文件 + 提取二进制字符串 + PE 头解析），
> **未运行任何 DISCO 原始代码**，未修改任何原厂文件。
>
> - 取证日期：2026-10-21 / 10-22
> - 样本构建：`63_SONY_MDD_HIC_301`（PDB 路径），`Ver.3.01`
> - 二进制编译时间：主体九个 exe 均为 **2024-04-06**
>
> **约定**：每条结论后面标了证据来源；无法确证的写 **⚠ 未取证**，不与已证结论混排。

---

## 0. 一句话

DISCO **不是购买商用组态软件**，而是自研了一套叫 **`Decos`** 的平台：

- **界面**用纯文本 `SDF` 描述 → **可读、可改**
- **设备逻辑**是原生 x86 DLL（`CMN.dll` 等）**+** `DMB` 二进制模块 → **不可改**
- 两者都由 **Decos 运行时**装载执行
- 外层宿主是 **MFC 应用**（`NTMMM.exe` 等）

**配置化只覆盖到「界面 + 操作编排」；真正的设备逻辑是编译产物。**

---

## 1. 平台身份：`Decos`

### 1.1 直接的版本证据

| 文件 | 内容 |
|---|---|
| `data\VERINF.DAT` | `VER_DECOS = "4.27"`、`VER_ETHER = "5.20"`、`VER_NC = "1.23"`、`NT_VERSION = "PAJKP73E1003"` |
| `data\InstLog.dat` | `"Decos4-Dual 4.27+5.02"`、`D_DIR = "..\Decos4\CVerDual"`、`D_RELEASENO = "55645"`、`2024/03/14 09:58:53` |
| `bat\K2.MSR111111` | `DECOS_VER`、`Ver2.50`（更老的平台版本） |
| `cst\constant.dat` | `"Decos Kernel Log"`、`OP_DKL_LOG_INTCPU` |
| `ddf\maker.ddf` | `DECOSTM_USE`（平台开关） |

**⇒ 平台至少从 `Ver2.50` 演进到 `4.27`，到第 4 个大版本。**

### 1.2 组件清单

| 组件 | 证据 | 作用 |
|---|---|---|
| **Decos Kernel** | `Starter3.exe` 内 `"DECOS Log"` / `DecosKernel.%s` / `KernelLog`；`OP_DKL_LOG_*` | 内核 / 运行时 |
| **DecosTM（Terminal）** | `DecosTM.exe`（MFC，「Decos Terminal」）、`CDecosTMCtrl` / `CDecosTMDoc`、`IPYGets.exe` 的 `CDecosTMCtrl::CloseChangeNameForm` | 终端 / 人机层 |
| **Decos Lib** | `dsbin\Verinf.DMB` 内 `DECOSLIB` | 库 |
| **DMB 模块** | 189 个，13.8 MB | 业务逻辑 |
| **SDF 屏幕** | 1342 个，16.6 MB | 界面 |
| **Vm 变量管理器** | `Vm.exe`；`IGEMEQUIP_VM_SHAREDMEM` / `_SEM_WRITE` / `_SEM_READ` / `_SEM_LOCK` | 点表 / 共享内存 |
| **toSDsfm** | 每个 SDF 第一行 `! Created with toSDsfm(ver.1.00)` | 屏幕编辑器 |
| **UpdateApp / UPDATEDECOS** | `UpdateApp.exe` 内 `UPDATEDECOS` / `"DECOS update"` | 平台/固件升级 |

### 1.3 判定：不是商用组态软件

| 判据 | 结果 |
|---|---|
| 组态平台特征词扫描（WinCC / Siemens / Wonderware / InTouch / iFIX / 组态王 / MCGS / 力控 / Citect / FactoryTalk / Rockwell / Iconics / LabVIEW / Pro-face / 三菱 / OMRON / Yokogawa / 研华 / 威纶 …） | **全部二进制零命中** |
| `License\License.conf` 第三方许可 | **只有 `Info-zip` + `7-Zip`** 两个压缩库 |
| PDB 构建路径 | `C:\DISCO\6000\63_SONY_MDD_HIC_301\360\bin\ntmmm.pdb` —— **按客户/机型分叉的自研代码树** |
| 版权年份 | `ntmmm/Vm/MsgmSock` 1998；`OpePane/Kit6000` 2001；`UraLog` 2021 |
| 命名空间 | 全为自家：`DISCO.VM.*` / `DISCO.FILEIO.*` / `IGEMEQUIP_VM_*` / `Disco.ScrLock.*` / `CDisco878` |

**⇒ 判定：自研的组态式专用平台，不是商品化组态软件。**

> **⚠ 限定**：本机这份是 `63_SONY_MDD_HIC_301` —— **针对 SONY 项目的定制构建**。
> 「DISCO 卖给其他客户的版本是否同架构」**未取证**。

---

## 2. 文件类型全景

```
C:\Disco\6000\cver\360\
```

| 扩展名 | 数量 | 总大小 | 角色 |
|---|---:|---:|---|
| `.sdf` | 1342 | 16.58 MB | **屏幕定义（界面）**，纯文本 |
| `.sdm` | 653 | 1.18 MB | 软键条定义，纯文本 |
| `.sds` | 4 | — | 状态栏/框架版面，纯文本 |
| `.ddf` | 35 | 0.30 MB | **变量定义 + 三语注释**，纯文本 |
| `.dat` | 114 | 4.82 MB | VM 数据，纯文本 |
| `.dmb` | 189 | 13.84 MB | **业务逻辑模块（二进制）** |
| `.dll` | 99 | 97.83 MB | 其中约 80 MB 是 `ICON*.dll` |
| `.exe` | 86 | 43.79 MB | 可执行 |
| `.html` | 1056 | 1.92 MB | 错误码帮助（`help\html\{ja,en,sc,tc,kr}`） |

**观察：界面（SDF 16.6 MB 文本）与逻辑（DMB 13.8 MB 二进制）体量相当 —— 两者都是主体，不存在"界面重、逻辑轻"。**

---

## 3. SDF 是什么

### 3.1 不是 XML，是分节脚本

| | XML | **SDF** |
|---|---|---|
| 结构 | 嵌套标签 | **`@SECTION` 平铺分段** |
| 属性 | 命名属性 | **位置参数**（第几个逗号 = 第几个字段） |
| 条件 | 需 XSLT | **内置 `?if / ?else / ?endif`** |
| 行为 | 另写代码 | **`@FKEY` 段里直接写命令链** |

**更准的类比：WinForms 的「窗体定义 + 事件处理代码」合并成一个纯文本文件。**

### 3.2 典型段结构（`AUTO_VIEW.SDF` 真实行号）

```
:1    @INIT                 初始化：SCRNTYPE / STATUS / MENUKEY / 宏绑定
:6    @MAIN                 启用/禁用哪些控件
:9    @FIELD.JAPANESE       日本語
:71   @FIELD.S_CHINESE      简体中文
:134  @FIELD.T_CHINESE      繁体中文
:198  @FIELD.KOREAN         한국어
:261  @FIELD                ★ 无后缀 = 英文基准段
:325  @FIELD.COMMON         ★ 所有语言都叠加绘制
:466  @FKEY                 按键行为 + 跳转
:469  @END
```

其它段：`@MACRO`（DLL 绑定，定义 `%%0`~`%%n`）、`@LOOP`（轮询）、`@CLOSE`（退出）。

### 3.3 控件行格式（位置参数）

```sdf
^B11,^F02,1118, 50, 134,  70,"Z1",
 │    │    │    │   │    │   └─ 文字
 │    │    │    │   │    └───── 高 h
 │    │    │    │   └────────── 宽 w
 │    │    │    └────────────── y
 │    │    └─────────────────── x
 │    └──────────────────────── 父控件 ID
 └───────────────────────────── 本控件 ID
```

**控件类型前缀**（观察所得）：
`^L` 标签 · `^B` 按钮 · `^T` 文本/输入 · `^C` 下拉框 · `^D` 下拉项 · `^N` 数值/图标 · `^F` 框 · `^I` 图片 · `^K` 复选框

### 3.4 命令动词（全部在 `NTMMM_offline.exe` 字符串中命中）

```
MENU / MENUF        跳转 / 强制重画当前屏
NSET / SSET         写数值变量 / 写字符串变量
NCMP / SCMP         数值比较 / 字符串比较
DLLRTN / DLLNORTN   调用 DLL（有/无返回值）
KEYSIM / KEYSIMS    模拟按键
RESDLL              切换资源 DLL（图标）
PROCESS / RunCmd    启动进程 / 发命令
```

> **⚠ 未取证**：`@MACRO`、`@CLOSE`、`?else`、`?endif` 未在 `NTMMM_offline.exe` 检出
> （可能存法不同或在别的模块）。段名 `@INIT/@FIELD/@FKEY/@LOOP/@MAIN/@END` 与全部命令动词**均有命中**，
> 因此可判定**解释器主体在该 exe 内**。

---

## 4. 坐标模型：绝对坐标

### 4.1 画布尺寸 = 1266 × 841（由边框线反推）

`BASIC.sds:86-89`：

```sdf
^L1,,   5, 170,   1,670,"",FONT0,0,,,"RGB",,,,,128,128,128    ← 竖线 x=5，   y 170~840
^L2,,   5, 840,1260,  1,"",FONT0,0,,,"RGB",,,,,128,128,128    ← 横线 y=840， x 5~1265
^L3,,1105, 210,   1,630,"",FONT0,0,,,"RGB",,,,,128,128,128    ← 竖线 x=1105（右侧按钮栏分界）
^L4,,1265, 170,   1,670,"",FONT0,0,,,"RGB",,,,,128,128,128    ← 竖线 x=1265（右边界）
```

### 4.2 三条独立反证：坐标是绝对的

**证据 ①：子控件按相对解释会掉到父框外**

```
AUTO_VIEW.SDF:40  ^F02,^L06,100,255, 490, 260,"Blade status"        ← 框 x 100~590, y 255~515
AUTO_VIEW.SDF:41  ^L12,^F02,105,280, 480,  20,"Since blade…"        ← 子标签
```

- 绝对：`(105, 280)` → 框内左上缩进 (5, 25) ✅
- 相对：`(100+105, 255+280) = (205, 535)` → **y=535 超过框底 515** ❌

**证据 ②：按相对父按钮解释会跑到屏幕外一倍**

```
ABCLOOP.sdf:34  ^B11,^F02,1118, 50,134,70
ABCLOOP.sdf:35  ^B12,^B11,1118,128,134,70    ← 父是按钮
```

- 相对：`(1118+1118, 50+128) = (2236, 178)` → **画布只有 1266 宽** ❌

**证据 ③：两个并排框按相对解释会错位**

```
^F02 (100,255) x 100~590
^F03 (600,255) x 600~1090      ← 父就是 ^F02
```

- 绝对：并排同高，中间 10px 缝 ✅
- 相对：`(700, 510)` → 掉到父框下面 ❌

### 4.3 父字段不是坐标容器

**父可以是任何控件类型**：框（`^F02`）、按钮（`^B11`）、标签（`^L51`）、文本框（`^T11`）。
按钮和文本框从来不是容器 ⇒ **父只能是分组/归属关系**。

**最强证据**：全库比对中发现 **8 个控件 x/y/w/h 四项完全相同、只有 `parent` 不同**
（例：`DEVDAT36.sdf @FIELD.S_CHINESE ^L14`）。
**改父不改变位置 ⇒ 父字段对坐标零影响。**

> **⚠ 未取证**：父字段**具体**控制什么（连带显隐？连带启用？Z 序？属性继承？）。

### 4.4 变更方式：全部手写，运行时零计算

语言段之间可以有不同的坐标 —— 但那是**人手工写在那个语言段里的常量**，
不是运行时算出来的。实例：

```
英文段 (@FIELD)        ^L31,^L30,100, 16, 100, 20
日文段 (@FIELD.JAPANESE) ^L31,^L30,100, 11, 100, 20   ← 有人把 16 改成了 11
```

---

## 5. 多语言：一个文件里写 5 遍

### 5.1 段名与语种

| 段 | 语种 |
|---|---|
| `@FIELD.JAPANESE` | 日本語 |
| `@FIELD.S_CHINESE` | 简体中文 |
| `@FIELD.T_CHINESE` | 繁体中文 |
| `@FIELD.KOREAN` | 한국어 |
| `@FIELD`（无后缀） | **英文（基准段）** |
| `@FIELD.COMMON` | **所有语言叠加绘制**（背景块、退出按钮、图标等语言无关件） |

> 二进制里还支持 `@FIELD.CHINESE`（见 `NTMMM_offline.exe` 字符串），
> 但**没有任何 .sdf 使用它**，且对应资源 `ICON_C.dll` **不存在** ⇒ **死分支（历史遗留）**。

### 5.2 触发变量与切换链

**变量**：`MACHINE.DDF:206`

```sdf
LANG  = "" $Now    ; 日本語^英語の切り替え
```

**选择界面**：`EG74.SDF:330-335`（下拉框）

```sdf
^C01,^L21,815, 65, 220, 350,LANG,S, 10,*,,35
^D01,^C01,"JAPANESE"
^D02,^C01,"ENGLISH"
^D25,^C01,"T_CHINESE"
^D26,^C01,"S_CHINESE"
^D27,^C01,"KOREAN"
```

> **条目编号 `D01/D02/D25/D26/D27` 不连续** ⇒ 日/英为原始两种，中日韩为后续追加。
> 这与 `MACHINE.DDF` 注释「日本語^英語の切り替え」一致。

**切换动作链**（`MENUOF.SDF:381-385`，离线主菜单 *91~*95；`EG74.SDF:371` 同构）：

```
① DLLNORTN CMN Get_IconRes        取图标资源
② SSET LANG <值>                  写 VM 变量
③ %%1 DmWrite "...MACHINE DAT..." 写盘持久化
④ %%0 Sdf_ChgLang                 通知 SDF 层
⑤ %%1 DmRead $FONT_DAT_FILE       ★ 重读字体表（编码随语言变化）
⑥ %%6 OpeLangChk                  操作面板语言检查
⑦ RESDLL $LANG_RES                ★ 换图标 DLL
⑧ %%0 RunCmd "COMMON CHG_LANG"    通知下层
⑨ MENUF $PRESENT_SDF              ★ 强制重画当前屏（不是跳转）
```

### 5.3 图标也是按语言打包

`STARTUP_OFFLINE_TEST.SDF:30-36`：

```sdf
RESDLL ICON.DLL
SCMP $LANG JAPANESE  && RESDLL "ICON_J.DLL"
SCMP $LANG CHINESE   && RESDLL "ICON_C.DLL"     ← 该文件不存在，死分支
SCMP $LANG S_CHINESE && RESDLL "ICON_SC.DLL"
SCMP $LANG T_CHINESE && RESDLL "ICON_TC.DLL"
SCMP $LANG KOREAN    && RESDLL "ICON_K.DLL"
```

实测各 DLL 大小：`ICON.dll` 14.4 MB / `ICON_J` 14.3 / `ICON_K` 17.5 / `ICON_SC` 17.0 / `ICON_TC` 16.7 —— **合计约 80 MB，全量复制五份**。

图标在 SDF 里是**数字 ID**（如 `1216` 退出钮、`1806` 状态图标），
同一 ID 在五个 DLL 里各存一份 ⇒ **全局数字命名空间 + 按语言整体替换**，不是"一页一套资源"。

### 5.4 覆盖率（全部 1342 个 SDF 扫描）

| 段 | 覆盖文件数 | 占比 |
|---|---:|---:|
| `@FIELD`（英文） | 1265 | 94.3% |
| `@FIELD.COMMON` | 1262 | 94.0% |
| `@FIELD.JAPANESE` | 1202 | 89.6% |
| `@FIELD.S_CHINESE` | **834** | **62.1%** |
| `@FIELD.T_CHINESE` | **834** | **62.1%** |
| `@FIELD.KOREAN` | **786** | **58.6%** |

| 文件数 | 语言组合 |
|---:|---|
| **786** | 全 5 语 + COMMON（完整翻译） |
| **365** | 只有 日 + 英 |
| 54 | 只有英文 |
| 46 | 日 + 简 + 繁（无韩） |
| 46 | 只有 COMMON |
| 26 | 无 `@FIELD` |

**⇒ 翻译是逐屏推进的，缺口约 434 个屏没有中文。**

> **⚠ 未取证**：当 `LANG=S_CHINESE` 而某屏无 `@FIELD.S_CHINESE` 段时，运行时行为
> （回落英文？显示空？沿用上一段？）**未验证**。可用 `MENUOF` 的 *94 现场测。

### 5.5 ⚠ 施工警告：**一个文件里混用 4 种编码**

实测（逐行解码验证）：

| 段 | 编码 | 实测样例 |
|---|---|---|
| `@FIELD.JAPANESE` | **Shift-JIS (cp932)** | `"ブレード交換から"` ✅ |
| `@FIELD.S_CHINESE` | **GBK** | `"刀片状况"` / `"用户设定数据(装置全般)"` ✅ |
| `@FIELD.T_CHINESE` | **Big5** | `"單品種全自動切割"` / `"已加工晶片數"` ✅ |
| `@FIELD.KOREAN` | **EUC-KR** | `"블레이드 파손검출 장치조절"` ✅ |
| `@FIELD`（英文） | ASCII 正文 + **cp932 注释** | — |
| `@FIELD.COMMON` | cp932（日文注释） | — |

**⇒ 任何外部编辑都必须做「字节级替换」，绝不能"另存为 UTF-8"。**
一次 UTF-8 保存会同时破坏日文、简中、繁中、韩文四段。
DISCO 自己的 `toSDsfm` 之所以能做，是因为它**按段知道该用哪种编码**。

> **⚠ 未取证**：解析器如何决定"读这一段用哪种编码"（按段名硬编码？还是由 `$FONT_DAT_FILE` 携带？）。

---

## 6. 多语言之间的布局差异（全库比对）

### 6.1 总体

834 个文件有 ≥2 个可比语言段：

| | 文件数 | 占比 |
|---|---:|---:|
| 所有语言段几何**逐字相同** | **749** | **89.8%** |
| **至少一处不同** | **85** | **10.2%** |

> 口径：只比 `@FIELD.*` 语言段（`COMMON` 是叠加的，排除）；
> 重复控件 ID 按**多重集**处理（SDF 中确实存在同一 ID 定义两次，如 `BASIC.sds` 的 `^L73`）。

### 6.2 按字段分类（150 个「文件 × 语言 × 控件」）

> 计数单位：同一 `(文件, 语言, 控件ID)` 只算一次。SDF 中存在同一 ID 同段定义两次的情况，
> 重复次数差异单独列为 `dup_count`，不混进几何差异。

| 改了哪些字段 | 次数 | 实例 |
|---|---:|---|
| **x** | 74 | `AXISADJ.sdf ^L02`: `250 → 240` |
| **y** | 38 | `AUTO_VIEW.SDF ^L31`: `16 → 11` |
| **w** | 12 | `FullConf.sdf ^L12`: `550 → 350` |
| **仅 parent 不同** | 8 | `DEVDAT36.sdf ^L14`：四个数完全相同 |
| **x + w** | 4 | `J_AUTOAXADJ6450.sdf ^L22`: `(530,40,10,20) → (285,40,80,20)` |
| **y + w + h** | 4 | `J_CUT_NCS.sdf ^L17`: `(120,585,100,40) → (120,595,180,20)` |
| **h** | 3 | `ABCTEACHING.sdf ^F100`: `380 → 80` |
| **x + y + w** | 3 | `J_AUTOAXADJ6450.sdf ^L20`: `(150,40,60,20) → (390,240,20,20)` |
| **y + w** | 3 | `J_AUTOAXADJ6750.sdf ^L01`: `(30,30,100,20) → (30,40,125,20)` |
| **x + y** | 1 | `PASSBAT.sdf ^N01`: `(420,100,20,30) → (665,140,20,30)` |
| **合计** | **150** | |

**⇒ 不只是上下：x / y / w / h 全都会变，连 `parent` 都会变。**
**最大偏移：375px（`J_AUTOAXADJ6450.sdf @FIELD.S_CHINESE ^L20`）。**

### 6.3 更严重的一类：控件集合不同

除"挪坐标"外，还有**控件增减**（按 文件 × 语言 × 控件ID 计）：

| 类型 | 次数 | 含义 |
|---|---:|---|
| `missing_in_lang` | **237** | 参照段有此控件，该语言段没有 |
| `extra_in_lang` | **113** | 只在某语言段出现 |
| `dup_count` | **62** | 同一 ID 在某语言段被定义两次、另一段只一次 |

实例：

`ABCDATAMNT_SP.sdf` —— 日文段比英文段**多 4 个控件**：

```sdf
^L12,^L11,115,465,345, 20,"---------------------------"      ← 分隔线
^L13,^L12,120,495,455, 20,"センサー間余裕量"                   ← 传感器间余裕量
^L27,^L12,435,470,110, 20,"上昇時[mm]"
^L28,^L12,560,470,110, 20,"降下時[mm]"
```

**⇒ 日文版有这一整组标注，英文版根本没有 —— 不是翻译问题，是信息/功能不对称，且无任何报错。**

完整差异清单见同目录 `sdf-lang-geom-diff.csv`。

---

## 7. 逻辑层：原生 DLL + DMB 模块

### 7.0 两类载体（重要）

**"设备逻辑"不是只有 DMB。** 实测：

| 载体 | 样例 | 判据 |
|---|---|---|
| **原生 x86 DLL** | `CMN.dll` 478,720 B（**1,158** 个 `55 8B EC`）、`CmnLib.dll` 81,920 B（66 个）、`Dmd.dll` 124,928 B（294 个）、`GemFunc.dll` 150,528 B（524 个） | **MZ + PE 头 ✅，且含大量 x86 函数序言** |
| **DMB 模块** | 189 个 / 13.8 MB | **无 PE/ELF，零 x86 序言**（见 7.1） |

**调用关系**（`STARTUP_OFFLINE_TEST.SDF:3-11` 的 `@MACRO`）：

```sdf
%%0 = DLLRTN  CMN            ← %%0 绑定到 CMN 模块
%%1 = DLLRTN  DMD
%%2 = DLLRTN  DevOffline
%%3 = DLLRTN  DDL
%%4 = DLLRTN  IPD
%%5 = DLLNORTN IPD
%%6 = DLLNORTN OPEDLL
%%7 = DLLRTNBRK CMN
```

⇒ `%%0 MAuto "ABC ABC Z1"` = 调用 **`CMN.dll` 的导出函数 `MAuto`**。

> **⚠ 未取证**：`Dmd.dll` 是否就是 DMB 模块的加载/执行器（由 `%%1 = DLLRTN DMD` 与命名推断，未验证）。

### 7.1 DMB 模块：**不是 x86 原生代码**

```
文件头：        DMB1 + 模块名（补齐 36 字节）+ 类型化记录
PE / ELF / MZ： ❌ 全都没有
x86 函数序言（55 8B EC / 55 89 E5）计数：

  CUT.DMB        933,514 B  →  0 / 0
  ALI.DMB        201,744 B  →  0 / 0
  ABC.DMB        203,744 B  →  0 / 0
  Common.DMB     225,864 B  →  0 / 0
  vmsh.DMB        48,368 B  →  0 / 0
  LIGHT.DMB       67,462 B  →  0 / 0
  LightDrv.DMB    42,202 B  →  0 / 0
```

**一个 933 KB 的 `CUT` 模块里零个 x86 函数序言，不可能是原生代码。**

模块内含：符号名（`WORK_` / `BLADE_ID` / `OP_CH_CHG` / `CUT_D` / `NOW_D`）、
格式串（`Decos Ver %d.%02D` / `Invalid number`）、消息名（`LIGHT.Msg.Recv`）
⇒ **符号表 + 编译后的代码**，形态与"目标文件/字节码容器"一致。

> **⚠ 未取证（重要）**：DMB 的执行目标**未确定**。两条候选：
> **(a)** Decos Kernel 在 x86 上解释执行的字节码；
> **(b)** 下载到机床 SH 板卡上执行的 SH3 机器码。
> 旁证：`vmsh.DMB` 内含 `"Disco Variable manager for SH3"`；`MsgmSock.exe` 内有 `"SH BOAD"` 字样
> ⇒ **确实存在 SH 板卡**。但 `Vm.exe` 又在 Windows 侧提供同一批变量，两边分工**未取证**。

### 7.2 模块清单（前 20，共 189 个 / 13.8 MB）

```
CUT_AR.DMB        938 KB        ALI_CSP.DMB       255 KB
CUT.DMB           912 KB        Common.DMB        221 KB
FullInternal.DMB  391 KB        SubCtMeasure.DMB  218 KB
FullAuto.DMB      391 KB        Setup.DMB         209 KB
KERFC.DMB         370 KB        Ali_Lsd.DMB       203 KB
                                ABC.DMB           199 KB
                                ALI.DMB           197 KB
                                ALI_3EDGE.DMB     192 KB
                                ENTRY.DMB         153 KB
                                ErrM.DMB          146 KB
                                PBCOMMON.DMB      144 KB
                                CCSetup.DMB       136 KB
                                FSD.DMB           133 KB
                                PBDDRESS.DMB      118 KB
                                Index.DMB         110 KB
```

> 模块**用途**由命名 + 对应 `.DFD` 变量推断（`CUT`=切割、`ALI`=对准、`ABC`=自动换刀、
> `KERFC`=切缝检查、`Dress`=修整）。**具体实现未取证。**

---

## 8. 分层边界：谁能改什么

| 层 | 文件 | 形式 | 能否外部修改 |
|---|---|---|---|
| **界面布局** | `.sdf` / `.sds` / `.sdm` | **纯文本** | ✅ **可以**（有 toSDsfm；也能直接改文本） |
| **界面行为/跳转** | `.sdf` 的 `@FKEY` / `@LOOP` | **纯文本命令链** | ✅ **可以** |
| **变量定义** | `.ddf` | 纯文本 + 三语注释 | ✅ 可以 |
| **配方 / 数据** | `.dat` / `.DFD` / `.ddf` | 纯文本 | ✅ 可以 |
| **设备逻辑** | `.dll`（原生 x86）+ `.dmb` | DLL = 原生代码；DMB = 非 x86 二进制 | ❌ **不行**（需源码 + 编译器；产品里未带编译器） |
| **底层动作** | FPGA / 板卡固件 | 固件 | ❌ 不行 |

**⇒ `Decos` 是"平台"，不是"低代码工具"。平台上有两种东西：**
- **配置（SDF）** ← 这才是低代码，改文本即可
- **程序（DMB）** ← 传统开发，编译目标不是 Windows 而是 Decos

**类比：**

```
Java 世界：  .java（源码） → javac → .class（字节码） → JVM 运行
DISCO：      内部源码      → 编译器 → .dmb（字节码）  → Decos 运行
             界面另有：    .sdf（配置，无需编译）      → Decos 直接读
```

---

## 9. 版本与年龄

| 项 | 值 | 来源 |
|---|---|---|
| 安装定义文件创建 | **2007-04-19**（`by y.Kajihara`） | `INST.DEF:1-4` |
| 机种 | **DFD 6363** | `INST.DEF:47` |
| 安装版本 | **3.01** | `INST.DEF:47` |
| 运行时软件版本 | **`Ver.3.01`** | `cst\constant.dat:281` |
| 构建标识 | **`PAJKP73E1003`** | `data\VERINF.DAT` |
| Decos 平台版本 | **4.27** | `data\VERINF.DAT` |
| `Vm.exe` 编译 | 2021-10-18 | PE 时间戳 |
| `LogDll.dll` / `BBDLogDLL.dll` | 2023-10-05 | PE 时间戳 |
| 主体九个 exe/dll | **2024-04-06** | PE 时间戳 |

**每屏自带修订号**（标题栏）：

```
MENU18.sdf   "…デバイス表登録リスト    (1.8)"
EG74.SDF     "ユーザー設定データ(装置全般)     (7.4)"
BV02.SDF     "ブレード破損検出装置 調整     (4.2)"
AUTO_VIEW    "Single Device Full Automation  (1.0)"
```

**⇒ 屏是逐个演进到 7.4 版的，不是一次性生成。**

---

## 10. 施工须知（改 SDF 前必读）

1. **先备份，且只做字节级替换** —— 见 §5.5，一次性 UTF-8 保存会毁四段。
2. **不要假设各语言段同构** —— 10.2% 的屏有几何差异，123 处有控件增减。改之前先跑差异比对。
3. **不要直接指定 `SDF_HOME` 到业务屏** —— `%%0`~`%%7` 宏由 STARTUP 屏的 `@MACRO` 建立，
   必须先桥接（复制 STARTUP、只改最后一行 `MENU xxx.SDF`）。
4. **坐标是绝对的、父字段不参与定位** —— 想移动控件就改 x/y，改 parent 不会移动它。
5. **没有布局引擎** —— 加控件不会挤开邻居；文字变长会溢出/被裁；换行要么手写 `\n`（仅见按钮），要么另摆控件。
6. **改完重启整个软件栈** —— 只重启 NTMMM 是否足够**未单独验证**。

---

## 11. 未取证清单

- [ ] `parent` 字段的确切语义（连带显隐？启用？Z 序？）
- [ ] 框内文字是否自动折行（强旁证：他们手写 `\n`，但未渲染验证）
- [ ] 段编码的选择机制（按段名硬编码？还是由 `$FONT_DAT_FILE` 携带？）
- [ ] `LANG` 指向缺失语言段时的回落行为
- [ ] **DMB 的执行目标**（Decos 字节码 vs SH3 板卡机器码）— **最重要的一条**
- [ ] `63_SONY_MDD_HIC_301` 中 `HIC` / `MDD` 的含义
- [ ] DISCO 其他客户/机型是否同架构
- [ ] 2024-04 之后是否仍沿用此架构

---

## 12. 取证方法（可复现）

全部为只读静态分析：

| 手段 | 用途 |
|---|---|
| 按编码逐行解码文本（cp932 / GBK / Big5 / EUC-KR） | 段结构、多语言、坐标 |
| 正则解析 `^` 控件行（含引号内逗号处理） | 几何比对 |
| 二进制可读串提取（ASCII + UTF-16LE） | 平台名、命令动词、符号 |
| PE COFF `TimeDateStamp` | 编译时间 |
| 多重集比对（`collections.Counter`） | 处理重复控件 ID |
| 组态平台特征词扫描 | 排除商用组态 |

分析脚本在同仓 `tools/sdfview/` 与 `tools/vm-data/`（如需重跑）。

---

*本文档由静态分析得出，结论分级已在每条后标注。原始厂商文件未被修改。*
