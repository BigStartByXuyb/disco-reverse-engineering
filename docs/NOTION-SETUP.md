# Notion 同步方案

> 场景：**需要在不同电脑之间切换 agent**，仓库文件带不过去。
> 结论：**仓库仍是唯一真源，Notion 是它的镜像。**

---

## 0. 一条铁律

> **只允许「仓库 → Notion」单向流动。**
> **绝不在 Notion 里改内容再往回同步。**

理由：一旦双向编辑，两边必然分叉，下次谁也不知道哪边对。
**仓库有 git，能证明每个字是什么时候、谁、为什么改的；Notion 不能。**

---

## 1. 为什么要镜像

| | 仓库（GitHub/Markdown） | Notion |
|---|---|---|
| 跨电脑 | ⚠️ 要能访问 github.com | ✅ 浏览器即可 |
| 在手机上看 | ⚠️ | ✅ |
| 不写代码的人看 | ⚠️ | ✅ |
| 可 diff / 可回溯 | ✅ | ❌ |
| 断网可用 | ✅（本地 clone） | ❌ |
| agent 直接读 | ✅ 零配置 | ⚠️ 需 MCP/API |

**⇒ 两者互补，不要二选一。**

---

## 2. 建库步骤（10 分钟）

### ① 建一个页面：`DISCO 逆向 · 作战室`

### ② 在页面里建一个 Database（表格视图），命名 `施工日志`

**字段设计：**

| 字段名 | 类型 | 说明 |
|---|---|---|
| **标题** | Title | 例：`2026-10-22 DMB 判定为 SH3` |
| **日期** | Date | 施工日期 |
| **状态** | Select | `进行中` / `已停` / `已废弃` / `已完成` |
| **方向** | Select | `启动器` / `界面配置` / `逻辑层` / `多语言` / `配方` / `文档` |
| **执行 agent** | Select | `Claude Code` / `Codex` / `Cursor` / `人` |
| **停在哪** | Text | ← **最重要** |
| **为什么停** | Text | ← **最重要** |
| **重启入口** | Text | ← **最重要** |
| **前置条件** | Text | 需要什么设备/工具/授权 |
| **关联文件** | Text | 仓库里的路径 |
| **置信度** | Select | `取证` / `强旁证` / `推断` / `未取证` |

> **后三列不是装饰。** 没有它们，下一个人接手时等于从零开始。

### ③ 建三个 View

| View | 过滤 | 用途 |
|---|---|---|
| **当前状态** | 状态 ≠ 已完成 | 一眼看到还开着什么 |
| **终止点** | 状态 = 已停 | 哪些方向停过、为什么 |
| **按方向** | 分组 = 方向 | 想看"界面那摊事"就筛这一列 |

### ④ 再建一个页面：`交接台`

只放一件事：**「现在从哪开始」** —— 每次收工更新这一页，3 行以内。

```markdown
现在在哪：<一句话>
下一步：<一句话>
不要碰：<一句话>
```

---

## 3. 每次的动作

### 收工（在仓库里）

```powershell
# ① 按模板写今天的记录
Copy-Item docs\JOURNAL\TEMPLATE.md docs\JOURNAL\YYYY-MM-DD-<简题>.md
# ② 填好第 7 节「终止点」
# ③ 提交推送
git add -A; git commit -m "journal: ..."; git push
# ④ 生成 Notion 导入包
powershell -NoProfile -ExecutionPolicy Bypass -File tools\export-to-notion.ps1
```

### 换电脑（在 Notion 里）

1. 打开 `交接台` → 看「现在在哪 / 下一步 / 不要碰」
2. 打开 `施工日志` 的 **终止点** 视图 → 确认不要重走死路
3. **让新 agent 读 `AGENTS.md`**（从仓库或从 Notion 里的副本）

---

## 4. 导出脚本

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\export-to-notion.ps1
```

产物：`notion-import.zip`（在仓库根，**不进 git**）

**导入方法：** Notion → 右上 `⋯` → `Import` → `Markdown & CSV` → 选这个 zip。
Notion 会保留目录结构，`docs/JOURNAL/*.md` 会变成子页面。

---

## 5. 已知限制

| 项 | 说明 |
|---|---|
| 图片 | 仓库里的 `docs/img/*.png` 会一起打包；Notion 导入时会转成它自己的托管图 |
| 表格 | 简单表格能保留；嵌套太深的可能被拍平 |
| 代码块 | 保留 |
| **中文文件名** | Notion 能处理，但导入后建议改成「日期 + 简题」（模板已经这么命名） |
| **同步频率** | 建议**每次收工一次**，不要频繁导；频繁导会产生重复页面 |

---

## 6. 替代方案（如果在国内网络不稳）

本机 `git push` 已经遇到过多次 TLS 中断；Notion 在国内也常有延迟。

| 方案 | 优势 | 成本 |
|---|---|---|
| **飞书文档** | 国内最稳；**本会话已接飞书 MCP，可以直接写** | 0（已有） |
| GitHub 仓库 | 已有；但要能访问 github.com | 0 |
| Notion | 界面好、数据库强 | 需账号 + 网络 |

**⇒ 如果只是"换电脑能看"，飞书是更省事的选择。**
需要的话可以把同样的内容同步成飞书文档。

---

## 7. agent 互通：三条路，成本差很多

| 方式 | 是什么 | **换 agent 的成本** | **换电脑的成本** | 需要什么 |
|---|---|---|---|---|
| **文件**（底座） | 仓库里的 Markdown | **0** | `git clone` | 文件系统 |
| **CLI `ntn`**（写入通道） | Notion 官方命令行 | **0** —— 任何 agent 都能跑同一条命令 | 装一次 + `ntn login` | Node / winget |
| **MCP** | `@notionhq/notion-mcp-server`（官方） | **每个 client 都要配一遍** | 每台机器都要配 | Node + token |

### 为什么"换 agent"时 CLI 比 MCP 划算

```
MCP   = per-client 配置  → Claude Code 配一次、Cursor 配一次、Codex 再配一次…
CLI   = 系统级命令        → 装一次，任何 agent 用 shell 都能调
```

**⇒ 如果目标是「换 agent 能接上」，CLI 是唯一做到"配一次到处能用"的方式。**

### 共同前提：Integration Token（MCP 和 CLI 都要）

1. 打开 <https://www.notion.so/my-integrations> → **New integration**
2. 复制 token（形如 `ntn_...` 或 `secret_...`）
3. **回到目标页面 → 右上角 `...` → `Connections` → 连上这个 integration**
4. ⚠️ **第 3 步不做，API 一律返回 404** —— 这是最常见的坑，且报错看起来像"页面不存在"

### 安装 CLI

```powershell
# 方式一：winget（清单里有 Notion.ntn）
winget install --id Notion.ntn --source winget

# 方式二：npm
npm i -g ntn

# 然后登录（会开浏览器）
ntn login
```

### 安装 MCP（可选，只在某个 agent 特别需要结构化操作时）

```powershell
# Claude Code
claude mcp add notion -- npx -y @notionhq/notion-mcp-server
# 再按官方 README 设置 token 环境变量（NOTION_TOKEN）
```

### 推荐组合

```
仓库 Markdown   =  真源（唯一能改的地方）
ntn CLI         =  同步到 Notion 的唯一通道（agent 用 shell 调）
MCP             =  可选；加了会在"换 agent"时多一份配置负担
```

