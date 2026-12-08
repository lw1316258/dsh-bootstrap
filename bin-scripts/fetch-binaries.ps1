# 下载二进制依赖：github-mcp-server、Android platform-tools、scrcpy
# 只从官方来源下载；已存在则跳过。
param(
    [string]$DshHome = (Join-Path $env:USERPROFILE '.dsh')
)

$ErrorActionPreference = 'Continue'
function Step($m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Ok($m) { Write-Host "   OK  $m" -ForegroundColor Green }
function Warn($m) { Write-Host "   !   $m" -ForegroundColor Yellow }

$tmp = Join-Path $env:TEMP "dsh-bin-$(Get-Random)"

function Invoke-Download([string]$url, [string]$out) {
    $dir = Split-Path $out -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    node -e "fetch(process.argv[1]).then(r=>{if(!r.ok)throw new Error('HTTP '+r.status);return r.arrayBuffer()}).then(b=>require('fs').writeFileSync(process.argv[2],Buffer.from(b))).catch(e=>{console.error(e.message);process.exit(1)})" $url $out
    return ($LASTEXITCODE -eq 0)
}

Step '1. github-mcp-server'
$gdir = Join-Path $DshHome 'mcp\github'
$gexe = Join-Path $gdir 'github-mcp-server.exe'
if (Test-Path $gexe) {
    Ok "已存在: $gexe"
} else {
    New-Item -ItemType Directory -Path $gdir -Force | Out-Null
    $zip = Join-Path $tmp 'ghmcp.zip'
    gh release download --repo github/github-mcp-server --pattern 'github-mcp-server_Windows_x86_64.zip' --dir $tmp --clobber 2>$null
    if (Test-Path $zip) {
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'ghmcp') -Force
        $exe = Get-ChildItem -LiteralPath (Join-Path $tmp 'ghmcp') -Recurse -Filter 'github-mcp-server.exe' | Select-Object -First 1
        if ($exe) { Copy-Item $exe.FullName $gexe -Force; Ok "已安装: $gexe" } else { Warn '压缩包里没找到 exe' }
    } else { Warn '下载失败：需要已登录的 gh CLI' }
}

Step '2. Android platform-tools（手机控制用，可选）'
$adir = Join-Path $DshHome 'devices\platform-tools'
if (Test-Path (Join-Path $adir 'adb.exe')) {
    Ok '已存在'
} else {
    $zip = Join-Path $tmp 'platform-tools.zip'
    if (Invoke-Download 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' $zip) {
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $DshHome 'devices') -Force
        Ok "已安装: $adir"
    } else { Warn '下载失败，跳过' }
}

Step '3. scrcpy（手机投屏用，可选）'
$sdir = Join-Path $DshHome 'devices\scrcpy'
if (Test-Path (Join-Path $sdir 'scrcpy.exe')) {
    Ok '已存在'
} else {
    $zip = Join-Path $tmp 'scrcpy.zip'
    gh release download --repo genymobile/scrcpy --pattern 'scrcpy-win64-*.zip' --dir $tmp --clobber 2>$null
    if (Test-Path $zip) {
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'scr') -Force
        $exe = Get-ChildItem -LiteralPath (Join-Path $tmp 'scr') -Recurse -Filter 'scrcpy.exe' | Select-Object -First 1
        if ($exe) {
            New-Item -ItemType Directory -Path $sdir -Force | Out-Null
            Copy-Item $exe.DirectoryName\* $sdir -Recurse -Force
            Ok "已安装: $sdir"
        } else { Warn '压缩包里没找到 scrcpy.exe' }
    } else { Warn '下载失败' }
}

Step '4. server-memory（记忆 MCP 依赖）'
$memPkg = Join-Path $env:APPDATA 'npm\node_modules\@modelcontextprotocol\server-memory'
$memPkg2 = Join-Path (Split-Path (Get-Command node -ErrorAction SilentlyContinue).Source -Parent) 'node_modules\@modelcontextprotocol\server-memory'
if ((Test-Path $memPkg) -or (Test-Path $memPkg2)) {
    Ok '已安装'
} else {
    npm install --global '@modelcontextprotocol/server-memory@2026.7.4' 2>&1 | Select-Object -Last 2
    Ok '安装命令已执行'
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n完成。" -ForegroundColor Green
