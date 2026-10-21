# SDF 启动阻断逐项确认

2026-10-15。

## 1. 已确认并隔离的 SDF 调用

NTMMM 主线程栈同时出现 CMN.dll+0x27766、`PROC TransVibCheck LOG_WRITE` 与 STARTUP.SDF。对应原 STARTUP.SDF 第 130 行：

```text
%%0 ToShell "PROC TransVibCheck LOG_WRITE"
```

生成 STARTUP_OFFLINE_TEST.SDF，仅将这一行加 `!` 注释；原 STARTUP.SDF 未修改。在当前 VM 中以 sset 设置 SDF_HOME 为测试副本后，重启本轮 NTMMM。测试界面立即进入可见的 Now Final Loading 页面。再次采集主线程已转入 UI 消息循环，不再显示原 SH 等待调用。这为该命令阻挡启动提供了修改前后的交叉证据。

## 2. 当前下一处阻断

页面显示日志优化等待，对应测试 SDF @LOOP 中：

```text
DLLRTN LogDll CompactFinished, MENU MENU00.SDF
```

启动 LogDBDlg 后观察到错误对话框：

```text
Access Database Engine Initialize error
Please check if the software is installed.
```

因此日志数据库组件未正常初始化，日志优化完成条件尚未满足。该错误不能通过把 CompactFinished 强制改为真来视作功能已恢复。本轮没有安装 Access 组件或修改数据库。

## 3. 本轮改动边界

- 新增独立测试 SDF，只注释一条 ToShell，不覆盖原文件。
- SDF_HOME 修改只在当前 VM 运行状态中；重启并重新加载 constant.dat 会恢复其原配置。
- 未删除登录、权限检查，也未把设备状态强制设为初始化成功。
- 原 Start-Offline.ps1 仍会按 constant.dat 配置读取原 STARTUP.SDF；尚未自动使用该测试副本。
- 测试进程继续保留，完整主菜单及功能仍未验证成功。

当前已从“数据加载失败”推进到“界面已出现，但日志数据库初始化失败”；后续需解决匹配本程序架构的数据库运行依赖，并继续核对 MENU00 自身的设备调用。
