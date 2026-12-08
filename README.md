# dsh-bootstrap

在一台新的 Windows 电脑上把 DSH 配置成和主机一致。

## 用法

1. 下载本仓库 ZIP 并解压
2. 把解压出的目录改名为 `.dsh-sync`，放到 `C:\Users\<你的用户名>\.dsh-sync`
3. 双击 `bootstrap\setup-desktop.cmd`

脚本会：恢复 MCP 配置、下载二进制依赖、建立技能联接、安装 `dshsync` 命令。

## 之后手动

- 安装 DSH 本体
- 设置 → 插件 → 添加插件，选 `.dsh-sync\plugins\dsh-computer-use` 和 `dsh-device-bridge`
- `gh auth login` 后设置 `GITHUB_TOKEN`

## 说明

本仓库不含记忆、token 和会话数据；那些在私有仓库 `dsh-sync` 里。