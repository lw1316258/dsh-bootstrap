# 把 dshsync 安装到 PATH（~/.local-bin）
$bin = Join-Path $env:USERPROFILE '.local-bin'
New-Item -ItemType Directory -Path $bin -Force | Out-Null
$target = Join-Path $bin 'dshsync.cmd'
$body = @'
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.dsh-sync\sync.ps1" %*
'@
[System.IO.File]::WriteAllText($target, $body, (New-Object System.Text.ASCIIEncoding))
Write-Host "已安装: $target"
Write-Host "在任意终端运行: dshsync status"
