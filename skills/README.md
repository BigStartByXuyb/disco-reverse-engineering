# skills/

本目录是**随仓库分发的 agent skill** 的镜像。

---

## 为什么要放进仓库

| 理由 | 说明 |
|---|---|
| **换电脑** | 装了 Notion 但没装 skill → agent **不知道 `ntn` 存在**，永远不会去调它 |
| **换 agent** | skill 是纯文本，任何支持 skill 的机制都能读 |
| **可审计** | skill 里的命令会影响 agent 行为，应当可 diff、可回溯 |

---

## 怎么装

```powershell
# Claude Code（全局 skills 目录）
Copy-Item -Recurse .\skills\notion-journal "$env:USERPROFILE\.claude\skills\notion-journal"
```

装完**新开一个会话**（或重启 agent）即生效。

---

## 现有 skill

| Skill | 作用 | 触发条件 |
|---|---|---|
| `notion-journal` | 把施工日志同步到 Notion / 从 Notion 读回当前进度 | **仅**在用户提到「同步到 Notion」「更新 Notion」「换电脑交接」「notion」时 |

---

## 写 skill 的两个要点

1. **`description` 决定它什么时候被自动加载。**
   写太宽 → 到处误触发；写太窄 → 永远不触发。
   `notion-journal` 的 description 里明确写了「不要用于其他 Notion 操作，也不要用于普通文档编辑」。

2. **skill 是给 agent 看的操作手册，不是给人看的文档。**
   要写成「什么时候 → 做什么 → 出问题怎么办」的形式，含具体命令。

---

## 与 MCP 的区别

| | MCP | Skill |
|---|---|---|
| 提供什么 | **工具** | **何时用 + 怎么用** |
| 谁决定触发 | 模型看工具描述自己判断 | `description` 匹配任务 |
| 换 agent 成本 | 每个 client 单独配 | 纯文本，复制即可 |

**本项目的选择：`ntn` CLI + `notion-journal` skill**，而不是 Notion MCP ——
因为目标是「频繁换 agent」，而 MCP 是 per-client 配置。
