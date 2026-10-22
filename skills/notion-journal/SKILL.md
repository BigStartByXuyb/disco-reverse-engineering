---
name: notion-journal
description: 把 DISCO 逆向项目的施工日志同步到 Notion，或从 Notion 读回当前进度。仅在用户明确提到「同步到 Notion」「更新 Notion」「Notion 上看进度」「换电脑交接」「notion」时使用。不要用于其他 Notion 操作，也不要用于普通文档编辑。
---

# DISCO 施工日志 ↔ Notion

## 何时用

| 触发 | 动作 |
|---|---|
| 用户说「同步到 Notion」「更新 Notion」 | 走 §流程 A |
| 用户说「换电脑了」「接上之前的进度」 | 走 §流程 B |
| 用户说「Notion 上现在是什么状态」 | `ntn pages get <page_id>` |
| 用户要在 Notion 里建/改施工日志记录 | §命令速查 |

**不要用**：普通文档编辑、代码任务、只是问 Notion 怎么用、给别的项目建 Notion 页面。

---

## 铁律

> **只允许「仓库 → Notion」单向。**
> **绝不在 Notion 里改内容再往回同步 —— 两边会分叉。**
> 仓库有 git，能证明每个字是什么时候、谁、为什么改的；Notion 不能。

---

## 环境

| 项 | 值 |
|---|---|
| CLI | `ntn`（Notion 官方，已装 v0.23.23，安装在 `C:\Users\xuyb\AppData\Local\Microsoft\WinGet\Links\ntn.exe`） |
| 账号 | `XU YiBo` / `bigstarbyxyb@gmail.com` |
| 工作区 | `XU YiBo的工作空间` · `5286f59e-c8ba-8160-8d7d-00033b14cc27` |
| 配置目录 | `C:\Users\xuyb\AppData\Roaming\notion` |
| 真源仓库 | `D:\DISCO\repo` |
| 日志目录 | `D:\DISCO\repo\docs\JOURNAL\` |
| 入口文档 | `D:\DISCO\repo\docs\JOURNAL\00-INDEX.md` |

---

## 命令速查（已实测）

```powershell
# 检查登录
ntn whoami

# 体检
ntn doctor

# 读页面（返回 Markdown）
ntn pages get <PAGE_ID>

# 从 Markdown 建页面
ntn pages create --parent page:<PARENT_PAGE_ID> --content "<markdown 字符串>"

# 用 Markdown 覆盖编辑页面
ntn pages edit <PAGE_ID> --content "<markdown 字符串>"

# 查数据库
ntn datasources resolve <DATABASE_ID>
ntn datasources query <DATA_SOURCE_ID>

# 文件上传（beta，用于附件）
ntn files create ...
ntn files list
```

> **CLI 仍是 beta**，子命令可能随版本变化。不确定时先跑 `ntn <cmd> --help`。

---

## 流程 A：收工后同步

```powershell
# ① 确认今天的日志已写
Get-ChildItem D:\DISCO\repo\docs\JOURNAL\*.md

# ② 生成导入包（含 AGENTS / README / JOURNAL / 三份架构文档 / 截图）
powershell -NoProfile -ExecutionPolicy Bypass -File D:\DISCO\repo\tools\export-to-notion.ps1

# ③ 交给用户拖进 Notion（或下面这条推单篇）
#    注意：--content 走命令行，单篇建议 < 20 KB
$md = Get-Content D:\DISCO\repo\docs\JOURNAL\2026-10-22-xxx.md -Raw -Encoding UTF8
ntn pages create --parent page:<作战室页面ID> --content $md
```

**给用户的收尾提示：**
> 「导入包已生成：`D:\DISCO\repo\notion-import.zip`。拖进 Notion 即可。」

## 流程 B：换电脑接手

1. 先在 Notion 找 `DISCO 逆向 · 作战室`
2. 读 **「交接台」** 页（现在在哪 / 下一步 / 不要碰）
3. 读 JOURNAL 的 **「终止点」** 列表 —— 确认哪些路已经走过、不要重走
4. 再回到本地仓库干活

**如果这台电脑还没有仓库：**
```powershell
git clone https://github.com/BigStartByXuyb/disco-reverse-engineering.git D:\repo-tmp
# 然后跑 setup.ps1 部署到 C:\Disco
```

---

## 坑

| 现象 | 原因 | 处理 |
|---|---|---|
| `401 Unauthorized` | token 过期 | `ntn login` 重新授权 |
| `404` 但页面明明存在 | 页面没分享给 integration | 页面右上 `...` → `Connections` → 连上 |
| `BigStart` 源报错 | 本机有自定义 winget 源 | 装包时加 `--source winget` |
| `--content` 报错/截断 | 命令行长度上限（Windows 约 32K 字符） | 改用导入包，或拆分后 `ntn pages edit` 追加 |
| 中文乱码 | 未用 UTF-8 读 | `Get-Content ... -Encoding UTF8` |

---

## 已知限制

- **`--content` 走命令行**，不是读文件。超长内容要用导入包。
- **`ntn` 是 beta**，v0.23.23 有 0.23.25 可用；升级命令 `ntn update`。
- **单向同步**：Notion 端的编辑**不会**回流到仓库。如果用户想在 Notion 里改，必须先说明这会分叉。

---

## 页面对照（已回填）

| 名称 | Notion page id |
|---|---|
| **DISCO 逆向 · 作战室** | `4016f59e-c8ba-8159-bde0-eebbb26d4b36` |
| 交接台 | 已写在作战室首屏（无独立页面） |
| 施工日志（database） | 尚未创建 |

> 页面链接：<https://app.notion.com/p/DISCO-4016f59ec8ba8159bde0eebbb26d4b36>

---

## 三条通道（同一账号，同一批页面）

| 通道 | 用在哪 | 认证 |
|---|---|---|
| Claude Code plugin `notion@claude-plugins-official` | Claude Code 会话内 | OAuth（首次） |
| **`ntn` CLI** | **任何 agent（shell）** | ✅ 已登录 |
| Codex `[mcp_servers.notion]` | Codex / ChatGPT 桌面端 | OAuth（`mcp-remote` 首次） |

> **Codex 侧必须写三份配置** —— `launch-chatgpt.ps1` 会用
> `config.custom.toml` / `config.native.toml` 覆盖 `config.toml`。
> 详见仓库 `docs/NOTION-SETUP.md` §8.3。
