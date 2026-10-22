# 配置层与业务层的边界（取证）

> 回答一个问题：**DISCO 的 SDF 组态平台，到底管到哪一层？业务逻辑在不在里面？**
>
> 全部结论来自对 `C:\Disco\6000\cver\360` 的静态分析：1342 个 SDF/SDS/SDM 的全量命令统计 +
> PE 导出表解析。**未运行原厂代码。**
>
> - 取证日期：2026-10-22
> - 样本：`63_SONY_MDD_HIC_301`，`Ver.3.01`，主体二进制编译于 2024-04-06

---

## 0. 结论

> **配置（SDF）只覆盖「界面 + 行为编排 + 跳转 + 显示联动」。**
> **业务逻辑（计算 / 算法 / 设备动作 / 通讯）全部在 DLL 与 DMB 模块里。**

**最硬的一条判据：配置语言一共只有 46 个动词，其中没有一个能做算术、循环或数据结构。**

---

## 1. 证据 A：配置语言的全部动词 —— 46 个

**方法**：扫描全部 1342 个 `.sdf` / `.sds` / `.sdm`，
只取 `@FKEY` / `@LOOP` / `@MAIN` / `@INIT` / `@CLOSE` 段中的 `^` 行，
按逗号（引号内不切）拆字段，取每段首个大写标识符。

### 完整清单（按出现次数）

| 动词 | 次数 | 类别 |
|---|---:|---|
| `MENU` | 4654 | 跳屏 |
| `NSET` | 2460 | 写数值变量 |
| `UPDATE_VM` | 1559 | 控件值 → VM |
| `SSET` | 1309 | 写字符串变量 |
| `NCMP` | 703 | 数值比较 |
| `KEYSIM` | 573 | 模拟按键 |
| `SNCP` | 476 | 字符串比较跳转 |
| `DLLRTN` | 415 | **调用 DLL（有返回）** |
| `DLLNORTN` | 409 | **调用 DLL（无返回）** |
| `DISP_BTN` | 295 | 刷新按钮外观 |
| `READ_VMTEXT` | 280 | VM → 控件（文本） |
| `SCMP` | 180 | 字符串比较 |
| `SECSEVT` | 164 | SECS 事件 |
| `READ_VM` | 139 | VM → 控件 |
| `TEXTUP` | 90 | 刷新文字 |
| `NNCP` | 68 | 数值不等跳转 |
| `DISP_LABEL` | 39 | 刷新标签 |
| `SECS` | 38 | SECS 通讯 |
| `READ_TABLIST` | 32 | 读表格 |
| `RENEWAL` | 29 | 整屏刷新 |
| `READ_VMWK` | 25 | VM → 控件（工作区） |
| `KEYSIMW` | 22 | 模拟按键（宽） |
| `DISP_CMB` | 20 | 刷新下拉框 |
| `EXEC` | 20 | 启动外部程序 |
| `BSET` | 18 | 写布尔变量 |
| `PROCESS` | 18 | 启动进程 |
| `KEYSIMM` | 18 | 模拟按键（多） |
| `READ_VMST` | 14 | VM → 控件（状态） |
| `RESDLL` | 12 | 换资源 DLL |
| `MENUF` | 12 | 强制重画 |
| `RESET_CMB` | 8 | 重置下拉框 |
| `BNCP` | 7 | 布尔不等跳转 |
| `E87` | 6 | SEMI E87 |
| `SDF` | 6 | SDF 内部 |
| `DISP_CMBALL` | 4 | 刷新全部下拉 |
| `READ_VMMK` | 3 | VM → 控件（标记） |
| `SVCMB` | 3 | 保存下拉框 |
| `KEYSIMS` | 2 | 模拟按键（串） |
| `FONT1` | 2 | 字体 |
| `EXIT` | 2 | 退出 |
| `RESET_CMBALL` | 2 | 重置全部下拉 |
| `SVTEXT` | 2 | 保存文本 |
| `DISP_BTN_S` | 1 | 刷新按钮（单） |
| `E87IDREADEND` | 1 | SEMI E87 |
| `E87SLOTMAPEND` | 1 | SEMI E87 |
| `E87CHGACCMODE` | 1 | SEMI E87 |

### 这 46 个里**没有什么**

- ❌ 没有算术：无 `ADD` / `SUB` / `MUL` / `DIV` / `MOD` / `INC` / `DEC` / `CALC`
- ❌ 没有循环：无 `FOR` / `WHILE` / `REPEAT` / `UNTIL`
  （`@LOOP` 是**整屏周期性轮询**，不是程序循环）
- ❌ 没有数据结构：无数组、无本地变量、无自定义函数
- ❌ 没有字符串处理：无拼接、切片、格式化

**⇒ 配置语言能表达的只有：读变量、写变量、比较、逻辑与或、**调用外部函数**、跳屏、刷新控件。**

---

## 2. 证据 B：所有"跨出去"的调用都走 `DLLRTN` / `DLLNORTN`

**统计：`DLLRTN` 415 次 + `DLLNORTN` 409 次 = 824 次显式外部调用。**

### 桥接点：`STARTUP_OFFLINE_TEST.SDF:3-11` 的 `@MACRO`

```sdf
@MACRO
%%0 = DLLRTN   CMN
%%1 = DLLRTN   DMD
%%2 = DLLRTN   DevOffline
%%3 = DLLRTN   DDL
%%4 = DLLRTN   IPD
%%5 = DLLNORTN IPD
%%6 = DLLNORTN OPEDLL
%%7 = DLLRTNBRK CMN

?if SCMP $OP_GEM300 YES
%%10 = DLLRTN MMMStandardGEM300
%%11 = DLLRTN MMMPipeTool
?endif
%%13 = DLLRTN GemFunc
%%17 = DLLRTN EAD_CMN
```

**⇒ 这是整个系统唯一的「配置 → 代码」接口。**

调用语法：

```
%%n  <函数名>  [参数1] [参数2] …
 │      │
 │      └─ 目标 DLL 的导出函数名
 └─ @MACRO 里登记的模块
```

实例（`ABCLOOP.sdf:45`）：

```sdf
^*01,%%0 Initial,UPDATE_VM,NSET ABC_LOOP 1,NSET ABC_LOOP_TEST 0,%%0 MAuto "ABC ABC Z1",MENU ABCLOOPING.SDF
       │                                  │
       │                                  └─ 调 CMN.dll 的 MAuto("ABC ABC Z1")
       └─ 调 CMN.dll 的 Initial()
```

---

## 3. 证据 C：被调用的函数**确实**在原生 DLL 的导出表里

**方法**：解析 `CMN.dll` 的 PE 导出目录（Data Directory[0]）。

```
CMN.dll   478,720 B   MZ ✅  PE ✅   导出函数 328 个   55 8B EC = 1,158
```

### 配置里实际写过的调用名，逐个在导出表里命中

| 配置里写的 | 在 CMN.dll 导出表中 |
|---|---|
| `Initial` | ✅ |
| `MAuto` | ✅ |
| `CAuto` / `CAuto1` / `CAuto_Ct` / `CAuto_Han` / `CAuto_St` / `CAuto_St_Han` | ✅ |
| `WMAuto` | ✅ |
| `CWAuto` / `CWAuto1` / `CWAuto_Ct` / `CWAuto_Han` / `CWAuto_St` / `CWAuto_St_Han` | ✅ |
| `LogW` / `PowerOnLogW` / `InstallLogWrite` | ✅ |
| `RunCmd` | ✅ |
| `OppBlade` | ✅ |
| `Menu21PbInitial` | ✅ |

### 导出表里的业务函数（样本）

```
AbcCleanTimingChk    AliPosChk        AutoAbrasionChg    AutoFlagChk
AxisDefParaRead      AxisDrvInfoCheck AxisDrvInfoSet     AxisParaDatRead
AxisParamWR          BcrComCheck      BcrDriverCmd       BcrDriverInit
BinEdgeAliCheck      BldOpCheck       CCSetupMent        CheckABCStatus
CheckABCTMPMove      CheckAbcReused   CheckAlign         CheckCarrierStatusChanged
CheckConditioning    CheckElevatorStatusChanged        CheckLongDown
CheckMTBA            CheckManualLsdMeasure            CheckPCStatus
CheckPbData          CheckReserveVerify                CheckTwoWay
CassetteClear        ChaneTimeNumToStr ChangeExhibitionMode
ChangeKerfLight      …
```

**⇒ 这些全是设备级动作：对准检查、ABC 状态检查、轴参数读写、载具清除、切缝灯切换……
它们**不在配置里**，配置只能调用它们。**

---

## 4. 证据 D：连"通讯 SDK"都是独立 DLL

`CmnLib.dll`（81,920 B）导出 **141 个 C++ 修饰名**，类结构一目了然：

```
CDevBase        设备基类
CDevEthernet    以太网设备
CDevRs232c      串口设备
CDevUsb         USB 设备
CApiBinaryCommand   二进制命令（带 GetProgress / CloseConnection）
CUtilDebug      调试/日志
```

**⇒ 这就是"设备通讯 SDK"本体。SDF 里没有任何一行涉及 socket / 串口 / 协议包。**

---

## 5. 证据 E：配置只**搬运**变量，不**计算**变量

设备参数（切深、进给、步距…）的来源是：

```
配方文件 .DFD（纯文本）  →  VM 变量  →  SDF 显示/编辑  →  DLL 读取执行
  CH1_HEI = 50000 (µm)       #CH1_HEI      ^T01,…,CH1_HEI     CMN.dll
```

**SDF 里对 `CH1_HEI` 能做的只有：显示、输入、`NSET`/`SSET` 塞值、比较。**
**它不能算 `CH1_HEI = 刀片半径 - 法兰厚度` 这种式子 —— 那是 DLL 的事。**

---

## 6. 边界表

| 能力 | 配置（SDF） | 代码（DLL / DMB） |
|---|:---:|:---:|
| 比较两个变量 | ✅ `NCMP` / `SCMP` | |
| 逻辑与或 | ✅ `&&` / `\|\|` | |
| **算术运算** | ❌ | ✅ |
| 顺序执行多条命令 | ✅ 逗号分隔 | |
| **循环 / 迭代** | ❌ | ✅ |
| **数组 / 历史 / 状态机** | ❌ | ✅ |
| 条件分支 | ✅ `?if` / `&&` / `\|\|` | |
| **字符串处理** | ❌ | ✅ |
| 决定跳哪一屏 | ✅ `MENU` | |
| 刷新控件 / 启用禁用 | ✅ `DISP_*` / `UPDATE_VM` / `@MAIN` | |
| **设备动作** | ❌ | ✅ |
| **通讯（网口 / 串口 / USB）** | ❌ | ✅ `CmnLib.dll` |
| **算法（对准、切割、换刀）** | ❌ | ✅ `ALI.DMB` / `CUT.DMB` / `ABC.DMB` |

---

## 7. 反证：配置里"看起来像业务"的部分

配置确实**能判断**，但只能判断，不能计算。

`LIGHT.SDM`：

```sdf
^*05,NCMP #AUTO_L_FLAG 0 && %%0 MAuto "LIGHT AUTO" || NSET AUTO_L_FLAG 2
```

读法：**「若 AUTO_L_FLAG == 0 则调 MAuto，否则把 AUTO_L_FLAG 置 2」**

`BASIC.sds:97`（更长的守卫链）：

```sdf
^*55, NNCP #AUTO_TASK 0 && %%0 LogW "MANU AlarmClr", %%0 RunCmd "COMMON ARMCLR",
      SNCP $RECSDF "", NSET BLDDSPF 0, NCMP #JCLN_WAIT 0,
      SSET ERRSDF $PRESENT_SDF, MENU $RECSDF
   || %%0 LogW "MANU ForcedAlarmClr", NSET BUZZER_OFF 1
```

**⇒ 这是「业务规则」吗？—— 是「操作规则」，不是「业务算法」。**
它决定**先做什么、失败走哪条路**；但每一步具体怎么做，仍然全在 DLL 里。

---

## 8. 与流水线 B（MTSLG 页面 XML）的对照

| 维度 | DISCO SDF | MTSLG 页面 XML（作业 B） |
|---|---|---|
| 界面结构 | ✅ 配置 | ✅ 配置 |
| 控件 → 行为绑定 | ✅ `^B11,=^*01` | ✅ `IOCommand="..."` |
| **行为内容** | ✅ **配置（46 动词命令链）** | ❌ C#（ViewModel） |
| 跳屏 | ✅ 配置（`MENU X.SDF`） | ❌ 框架 / 宿主 |
| 条件分支 | ✅ 配置 | ❌ |
| 控件刷新联动 | ✅ 配置（`DISP_*` / `UPDATE_VM`） | ❌ ViewModel |
| 业务逻辑 | ❌ 代码 | ❌ 代码 |

**⇒ 两者是同一族（配置驱动 + 能力接口化），但 DISCO 多走了两步：
把「行为」和「跳转」也做成了配置。**

---

## 9. 未取证

- [ ] DMB 模块内部是否也通过同一批 DLL 工作（`Dmd.dll` 疑似加载器，未验证）
- [ ] 是否存在通过 `DLLRTN` 之外途径调用的原生代码
- [ ] `E87*` 系列（SEMI E87）是否为特殊内建命令
- [ ] 配置语言是否支持未被任何现有 SDF 使用的动词（解释器可能比实际用法更宽）

---

## 10. 复现方法

| 步骤 | 做法 |
|---|---|
| 统计动词 | 扫 1342 个 `.sdf/.sds/.sdm` 的 `@FKEY/@LOOP/@MAIN/@INIT` 段，按逗号切字段，取首词 |
| 导出表 | 解析 PE：`e_lfanew`(0x3C) → `PE\0\0` → COFF+16 的 OptionalHeader 大小 → DataDirectory[0] |
| 桥接映射 | 读 `STARTUP_OFFLINE_TEST.SDF` 的 `@MACRO` 段 |
| 原生性判定 | `MZ`/`PE` 头 + `55 8B EC` 函数序言计数 |

---

*本文档只使用只读静态分析；未修改任何原厂文件。*
