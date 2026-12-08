# 台式机初始化：把 DSH 配置成和本机一致，并接入共享上下文
#
# 用法（在台式机上，管理员 PowerShell）：
#   1) DSH 已安装并至少启动过一次
#   2) 把整个 dsh-sync 目录拷到 C:\Users\<你的用户名>\.dsh-sync
#   3) 运行本脚本
#
# 脚本只做"接线"，不替你装 DSH 本体和插件（那两个走图形界面更稳）。

param(
    [string]$SyncDir = (Join-Path $env:USERPROFILE '.dsh-sync'),
    [string]$DshHome = (Join-Path $env:USERPROFILE '.dsh')
)

$ErrorActionPreference = 'Continue'
function Step($m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Ok($m) { Write-Host "   OK  $m" -ForegroundColor Green }
function Warn($m) { Write-Host "   !   $m" -ForegroundColor Yellow }

if (-not (Test-Path $SyncDir)) { Write-Host "找不到同步目录: $SyncDir" -ForegroundColor Red; exit 1 }
if (-not (Test-Path $DshHome)) { Write-Host "找不到 DSH_HOME: $DshHome（先启动一次 DSH）" -ForegroundColor Red; exit 1 }

Step '0. 恢复 profile 配置（MCP 条目）'
$srcPatch = Join-Path $SyncDir 'profile\cordis.patch.yml'
if (Test-Path $srcPatch) {
    $dstPatch = Join-Path $DshHome 'profiles\desktop\cordis.patch.yml'
    New-Item -ItemType Directory -Path (Split-Path $dstPatch -Parent) -Force | Out-Null
    $existing = if (Test-Path $dstPatch) { [System.IO.File]::ReadAllText($dstPatch, [Text.Encoding]::UTF8) } else { '' }
    if ($existing -notmatch 'mcp_servers\.github') {
        if (Test-Path $dstPatch) { Copy-Item $dstPatch "$dstPatch.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force }
        Copy-Item $srcPatch $dstPatch -Force
        Ok '已恢复 cordis.patch.yml（含 github / memory / fetch）'
    } else { Ok '目标已有 MCP 配置，保留原样' }
} else { Warn '仓库里没有 profile 备份' }

Step '0b. 下载二进制依赖'
$fb = Join-Path $SyncDir 'bin-scripts\fetch-binaries.ps1'
if (Test-Path $fb) { & $fb -DshHome $DshHome } else { Warn '缺少 bin-scripts\fetch-binaries.ps1' }

Step '1. 技能目录联接'
$skillsSrc = Join-Path $SyncDir 'skills'
$skillsDst = Join-Path $DshHome 'skills'
New-Item -ItemType Directory -Path $skillsDst -Force | Out-Null
foreach ($name in (Get-ChildItem $skillsSrc -Directory | Select-Object -ExpandProperty Name)) {
    $d = Join-Path $skillsDst $name
    if (Test-Path $d) {
        $item = Get-Item $d -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { Ok "$name 已是联接，跳过"; continue }
        $bak = "$d.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Move-Item $d $bak
        Warn "$name 已备份为 $(Split-Path $bak -Leaf)"
    }
    cmd /c mklink /J "$d" "$(Join-Path $skillsSrc $name)" | Out-Null
    if ($LASTEXITCODE -eq 0) { Ok "$name -> $skillsSrc\$name" } else { Warn "$name 联接失败，可手动复制" }
}

Step '2. 记忆 MCP 指向共享文件'
$mem = Join-Path $SyncDir 'memory\memory.jsonl'
$patch = Join-Path $DshHome 'profiles\desktop\cordis.patch.yml'
if (Test-Path $patch) {
    Copy-Item $patch "$patch.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force
    $text = [System.IO.File]::ReadAllText($patch, [Text.Encoding]::UTF8)
    $new = [regex]::Replace($text, "MEMORY_FILE_PATH: '[^']*'", "MEMORY_FILE_PATH: '$mem'")
    if ($new -ne $text) {
        [System.IO.File]::WriteAllText($patch, $new, (New-Object Text.UTF8Encoding($false)))
        Ok "已改 MEMORY_FILE_PATH -> $mem"
    } else {
        Warn "没找到 MEMORY_FILE_PATH，请手动把 memory 条目的 env 改成: $mem"
    }
} else {
    Warn "没有 $patch：DSH 还没生成 profile，启动一次后再跑"
}

Step '3. 工作流库指向共享目录'
$bin = Join-Path $env:USERPROFILE '.local-bin'
New-Item -ItemType Directory -Path $bin -Force | Out-Null
$wfCmd = Join-Path $bin 'wf.cmd'
$wfBody = @"
@echo off
set WF_LIB=$SyncDir\workflows
node "$SyncDir\workflows\bin\wf.js" %*
"@
[System.IO.File]::WriteAllText($wfCmd, $wfBody, (New-Object System.Text.ASCIIEncoding))
Ok "wf 已指向 $SyncDir\workflows"

Step '4. 同步命令'
& (Join-Path $SyncDir 'bootstrap\install-command.ps1')

Step '5. git 与凭据'
git config --global http.sslBackend openssl 2>$null
Ok 'git http.sslBackend=openssl'
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Warn '未安装 GitHub CLI：gh auth login 后才能 pull/push' }
elseif (-not (gh auth status 2>&1 | Select-String 'Logged in')) { Warn 'gh 未登录：运行 gh auth login' }
else { Ok 'gh 已登录' }
if (-not $env:GITHUB_TOKEN) { Warn '未设置 GITHUB_TOKEN：GitHub MCP 会不可用' } else { Ok 'GITHUB_TOKEN 已存在' }

Step '6. 仍需手动完成'
Write-Host @"
   1) 设置 → 插件 → 添加插件，分别选择：
        $SyncDir\plugins\dsh-computer-use
        $SyncDir\plugins\dsh-device-bridge
   2) 工作区用相同路径：
        D:\Users\z桌面\ttkll\Documents\deepseek-harness\default-workspace
      （路径不同会导致会话目录对不上）
   3) 重启 DSH，在会话里问“查一下记忆里的 sourcing-policy”验证
"@ -ForegroundColor White
