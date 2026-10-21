# 切割参数表（3.0）Enter 故障确认

2026-10-15，离线运行环境实测。

## 两处独立问题

1. 主界面闪退：NTMMM.exe 写入历史记录配置失败后，仍向未打开的 CStdioFile 写文本，触发运行库无效参数终止。
   - Windows 事件：ucrtbase.dll + 0x8AD52，异常 0xC0000409，异常数据 5。
   - 动态栈：NTMMM + 0x63AB3 → MFC → ucrtbase；栈中实际文件名 C:\NtmmmHistory.ini，实际内容 [HISTORY_TBL]、000-SUBCT。
   - 静态代码：0x463A4D 调用文件 Open，未检查结果；0x463AAE 随后调用 WriteString。
   - 该问题在列表切换附近也可出现，不能认为所有闪退都只由 Enter 触发。

2. Enter 无法进入：MENU30.sdf 的 ^ENT 执行 DDL SelData D 后，调用 DEVICE R；该调用等待 IPU 应答超时，返回失败，中断后续命令。
   - 9_NtmmmView.log：12:18:11 调用 DEVICE R，12:18:21 返回 0，脚本返回 -1；12:18:23–12:18:33 重复同一结果。
   - 动态主线程栈位于 IPD.dll + 0x28E8。
   - IPD 静态代码 0x100028D7 设置等待 10000 毫秒，0x100028E8 比较 WAIT_TIMEOUT (0x102)。RunIPUCmd 超时分支返回 0。
   - 因此无法继续执行 NowDev Set、ChkStdDevDataH、SetDevOpenSdf、PassChk 与 MENU。

## 已实施的最小修复

- 原始 ntmmm.exe 保留，SHA256：007B4A558A8544749FE5B4B27F80DE53B46473FDB7154AF0550CDFE38629DEEF。
- 独立副本 bin\NTMMM_offline.exe：将历史记录构造改为直接赋值 C:\Disco\H.ini。
- 修改字符串文件偏移 532308；将 RVA 0xA341 的 CString 追加调用 FF 15 58 19 48 00 改为赋值调用 FF 15 F8 1B 48 00。
- 副本 SHA256：F258D76E4BED5413C973C6BC31A84AA869652F88A8AFC9EF750F18D0F45AA001。
- Start-Offline.ps1 已改用该副本并增加重入检查；备份为 Start-Offline.ps1.before-history-fix.bak。

## 验证与限制

修复副本成功进入主菜单和切割参数表，Enter 后创建了 C:\Disco\H.ini，内容包含选中的 000-SUBCT；本次复测未再出现原来的历史记录写入闪退。

上述首次复测时，Enter 仍受 DEVICE R / IPU 应答失败阻断。后续修复和验证见下。

证据：menu30-crash-trace2.txt、menu30-enter-fixed-stack.txt、IPD.disasm.txt、ntmmm.exe.disasm.txt，以及 bin\9_NtmmmView.log。

## 12:21 后续修复验证通过

- 新建独立 DevOffline.dll，基于原 Device.dll，仅将 RVA 0xAF20 的条件跳转改为无条件跳转到 0xAFD0，复用函数已有的省略 IPU 同步分支。
- 只省略 LOAD2 图像硬件同步及其应答处理，后续 DMD 参数读取及其失败检查保留；未删除 DEVICE R 命令，未修改密码验证逻辑。
- STARTUP_OFFLINE_TEST.SDF 的 %%2 模块别名改绑 DevOffline。原 STARTUP.SDF、Device.dll 保留。启动测试脚本的改动前备份为 STARTUP_OFFLINE_TEST.SDF.before-device.bak。
- Start-Offline.ps1 增加 DevOffline.dll 文件检查，继续通过 Start-Offline.cmd 启动。
- 可重建脚本：build-offline-device.ps1。DevOffline.dll SHA256：8A55FC804669EAFD29E71B75E08E2DF1BD98C35AA2ECB00FC9B580F36785B6B5。
- 12:21:13，000-SUBCT 成功进入切割参数（3.1.2）：MM-SUBCT-SAMPLE、Fullcut(Height)、进刀速度 20 mm/s、75×75 mm。
- 12:21:39，返回列表后选择 000，再次 Enter 成功进入切割参数（3.1.2）：MM-SAMPLE、Halfcut(Depth)、进刀速度 100 mm/s、圆形 300 mm，确认显示内容随实际参数文件改变。
- 日志 12:21:38：DevOffline R 返回 1，脚本命令返回 0，随后进入 MENU312_SDF。
- 两次复测均未出现原先闪退。本次验证范围是离线参数读取与页面打开，未验证修改保存和硬件运行。
