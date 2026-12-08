---
name: user-memory
description: 用户长期记忆。在任何任务开始时先检索记忆中的偏好、环境与规则；用户提到“记住”“偏好”“约定”“上次”“规则”时也使用。记忆通过 memory MCP（mcp__memory__*）读写，存储于 C:\Users\ttkll\.dsh\memory\memory.jsonl。
---

# 用户长期记忆

任务开始前先检索记忆；任务中出现值得长期保留的事实（偏好、约束、环境、决定）时写回。这是用户的长期记忆层，不是临时笔记。

## 检索（任务开始时）

优先用 memory MCP 工具：

1. `mcp__memory__search_nodes` — 用任务关键词搜索（实体名、类型、观察内容都参与匹配，大小写不敏感）。
2. 或 `mcp__memory__read_graph` — 记忆量不大时直接读全图。
3. 命中 `user-preference` 类型的实体时，把其中约束当作硬性要求执行；命中 `environment` 类型时，把路径、端口、账号等作为事实使用，不要凭空推断。

MCP 工具不可用时，直接读 `C:\Users\ttkll\.dsh\memory\memory.jsonl`（每行一个实体的 JSON）。

## 写入（出现新事实时）

- 已有实体有新信息：`mcp__memory__add_observations`
- 新的主题：`mcp__memory__create_entities`（`entityType` 用 `user-preference`、`environment`、`project`、`decision` 之一）
- 实体之间有关联：`mcp__memory__create_relations`

只写结论性、可复用的事实，一句话一条；不要写过程流水、不要写读取失败时的猜测。

## 当前已记录的要点

- **选型规则**：本地镜像库优先 → 本地没有只查官方上游 → 采纳前验证成熟度、安全性、版本匹配 → 不满足就降级为只读参考或询问用户 → 交付时写明来源（仓库、tag/commit、许可证）。
- **环境**：DSH 在 `D:\Users\z桌面\ttkll\AppData\Local\Programs\DeepSeek Harness`，`DSH_HOME=C:\Users\ttkll\.dsh`；受限进程内 schannel 不可用，GitHub 走 gh CLI 或 MCP。
- **工作方式**：中文交流；直接执行；改动要可回退、先备份；不得影响系统正常运行。

以上与 `memory.jsonl` 不一致时，以 `memory.jsonl` 为准。
