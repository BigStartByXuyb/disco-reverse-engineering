# 修整参数表（4.4）Enter 离线查看

2026-10-15 12:46–12:47。

原离线列表 BR04.SDF 保留了原 Enter 命令链：VacCheck 1 → WMAuto COMMON MSPOS → UPDATE_VM → DmRead 所选 DRS → ChkStdDrsDataH → 选择参数页。

12:46:04 实测第一条 VacCheck 1 返回 0，脚本返回 -1，所选程式尚未读取。这是硬件前置条件阻断，并非参数页丢失。

本次只调整独立离线副本：

- BR04 的 Enter 省略真空检查及 COMMON MSPOS 定位请求。
- 保留 UPDATE_VM、实际 DmRead、ChkStdDrsDataH 数据校验与原普通/特殊修整类型分支。
- 目标页改为 BV440.SDF / BV44FLT.SDF；只复制原 MENU440 / MENU440FLAT 字段布局，设置单位，移除原硬件 INIT 及所有动作绑定，仅保留退出返回 BR04。
- 原 MENU44、MENU440、MENU440FLAT 及硬件检查函数保留。未伪造真空成功状态。

实测 S02-Z1Z2 与 S03-Z1 均可 Enter 进入查看：

| 程式 | 显示动作轴 | 步进 | 第一段条数 |
|---|---|---|---|
| S02-Z1Z2 | Z2（文件实际配置） | 0.800 mm | 5 |
| S03-Z1 | Z1 | 0.300 mm | 30 |

两份数据随选择正确变化，第一份已实测退出返回列表，无闪退。普通修整参数页已运行验证；SPECIAL/FLAT 分支已配置独立查看副本，未用实际特殊程式复测。

界面标题为 OFFLINE DRESS PROGRAM - VIEW ONLY。START/ENTER 等图形不绑定执行；本次未恢复实际修整、参数保存或更深层页面。构建逻辑已写入 build-blade-previews.ps1；启动器文件检查已包含两个新增页面。
