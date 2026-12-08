# 给一个智能体接入 GitHub MCP + 长期记忆

## 适用场景

某台机器上有多个 AI 编码智能体（DSH / Codex / Claude Code / WorkBuddy），需要让它们都具备
原生 GitHub 工具和一份独立的长期记忆，且互不冲突。

## 前置条件

- Node.js 与 npm 可用（`node -v`、`npm -v`）
- 已安装并登录 GitHub CLI（`gh auth status` 显示 Logged in）
- 能访问 `github.com`；若 git/curl 报 `schannel: SEC_E_NO_CREDENTIALS`，先
  `git config --global http.sslBackend openssl`

## 步骤

1. **安装官方 GitHub MCP 服务器**（一次即可，所有智能体共用二进制）

   ```powershell
   gh release download --repo github/github-mcp-server --pattern 'github-mcp-server_Windows_x86_64.zip' --dir $env:TEMP\ghmcp --clobber
   Expand-Archive "$env:TEMP\ghmcp\github-mcp-server_Windows_x86_64.zip" -DestinationPath "$env:TEMP\ghmcp\bin" -Force
   New-Item -ItemType Directory -Path "$env:USERPROFILE\.dsh\mcp\github" -Force | Out-Null
   Copy-Item "$env:TEMP\ghmcp\bin\github-mcp-server.exe" "$env:USERPROFILE\.dsh\mcp\github\" -Force
   & "$env:USERPROFILE\.dsh\mcp\github\github-mcp-server.exe" --version
   ```

2. **保存 token 到用户环境变量**（不要写进对话）

   ```powershell
   [Environment]::SetEnvironmentVariable('GITHUB_TOKEN', (gh auth token), 'User')
   ```

3. **安装记忆 MCP（官方参考实现）**

   ```powershell
   npm install --global '@modelcontextprotocol/server-memory@2026.7.4'
   ```

4. **按智能体注册两个 MCP（各自独立的记忆文件）**

   - Codex：`codex mcp add github --env "GITHUB_PERSONAL_ACCESS_TOKEN=<token>" -- <exe> stdio`
     以及 `codex mcp add memory --env "MEMORY_FILE_PATH=%USERPROFILE%\.codex\memory\memory.jsonl" -- node <server-memory 入口>`
   - Claude：`claude mcp add-json <name> <json> -s user`（JSON 走 stdin 可避免引号问题）
   - DSH / 其他 Cordis profile：在 `cordis.patch.yml` 加 `@deepseek-ai/dsh-mcp-client` 条目，
     `env` 用 `!!js process.env.GITHUB_TOKEN`
   - WorkBuddy：只加载 connectors，本地 stdio MCP 不生效，改用其原生记忆文件

5. **给每个智能体写"调用前先查记忆"的指令**
   Codex → `~/.codex/AGENTS.md`；Claude → `~/.claude/CLAUDE.md`；
   WorkBuddy → `app-config.json` 的 `personalization.customPrompt`；DSH → 技能或 `user-memory`。

6. **校验**

   ```powershell
   codex mcp list         # github / memory 均为 enabled
   claude mcp list        # github / memory 出现在列表
   ```

   在会话里调用 `get_me` 应返回登录账号；调用 `search_nodes` 应返回已写入的偏好实体。

## 注意事项

- 每个智能体用**各自**的 `MEMORY_FILE_PATH`，避免并发写同一文件
- token 明文落在各配置里，泄露风险需自行评估；`gh auth logout` 可整体撤销
- 受限进程（如沙箱）里 `codex exec` 会报 `拒绝访问`，那是环境限制，不代表配置无效

## 验证证据

- `codex mcp list` 输出 github / memory 两行 enabled
- `claude mcp list` 输出 github / memory
- DSH 实际调用 `mcp__github__get_me` 返回 `lw1316258`；`mcp__memory__search_nodes` 返回 sourcing-policy
