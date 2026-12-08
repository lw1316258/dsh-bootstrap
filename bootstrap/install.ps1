$ErrorActionPreference = 'Stop'
$zip = Join-Path $env:TEMP 'dsh-boot.zip'
$tmp = Join-Path $env:TEMP 'dsh-boot-extract'
$dst = Join-Path $env:USERPROFILE '.dsh-sync'

Write-Host '[1/4] downloading bootstrap bundle...'
Invoke-WebRequest -Uri 'https://github.com/lw1316258/dsh-bootstrap/archive/refs/heads/master.zip' -OutFile $zip -UseBasicParsing

Write-Host '[2/4] extracting...'
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force

Write-Host '[3/4] installing to' $dst
if (Test-Path $dst) {
    $bak = "$dst.bak-$(Get-Date -Format yyyyMMddHHmmss)"
    Rename-Item -Path $dst -NewName $bak
    Write-Host '    previous folder kept at' $bak
}
Move-Item -Path (Join-Path $tmp 'dsh-bootstrap-master') -Destination $dst

Write-Host '[4/4] running setup...'
& (Join-Path $dst 'bootstrap\setup-desktop.ps1')

Write-Host ''
Write-Host 'DONE. Please send the output above to DSH.'
