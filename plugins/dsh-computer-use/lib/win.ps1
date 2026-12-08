# Windows 桌面控制辅助脚本
# 由 dsh-computer-use 插件通过 powershell.exe 调用，输出一行 JSON。
param(
    [Parameter(Mandatory = $true)][string]$Action,
    [int]$X = -1,
    [int]$Y = -1,
    [int]$X2 = -1,
    [int]$Y2 = -1,
    [string]$Button = 'left',
    [switch]$Double,
    [int]$Amount = 0,
    [string]$Text = '',
    [string]$Keys = '',
    [string]$Title = '',
    [string]$Path = '',
    [string]$Region = ''
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$OutputEncoding = [Console]::OutputEncoding
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

if (-not ('CUScreen' -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class CUScreen {
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, int data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    public delegate bool EnumProc(IntPtr h, IntPtr p);
    public const uint LEFTDOWN = 0x0002, LEFTUP = 0x0004, RIGHTDOWN = 0x0008, RIGHTUP = 0x0010, MIDDLEDOWN = 0x0020, MIDDLEUP = 0x0040, WHEEL = 0x0800;
}
"@
}

function Emit($obj) {
    $obj | ConvertTo-Json -Compress -Depth 4
}

try {
    switch ($Action) {
        'screen_size' {
            Emit @{ width = [CUScreen]::GetSystemMetrics(0); height = [CUScreen]::GetSystemMetrics(1) }
        }
        'screenshot' {
            $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $rx = $bounds.X; $ry = $bounds.Y; $rw = $bounds.Width; $rh = $bounds.Height
            if ($Region) {
                $p = $Region -split ','
                if ($p.Count -eq 4) {
                    $rx = [int]$p[0]; $ry = [int]$p[1]; $rw = [int]$p[2]; $rh = [int]$p[3]
                    if ($rw -le 0 -or $rh -le 0) { throw 'region width/height must be positive' }
                } else { throw 'region must be x,y,w,h' }
            }
            $bmp = New-Object System.Drawing.Bitmap $rw, $rh
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.CopyFromScreen($rx, $ry, 0, 0, $bmp.Size)
            $g.Dispose()
            if (-not $Path) {
                $Path = Join-Path $env:TEMP ("cu-{0}.png" -f [guid]::NewGuid().ToString('N').Substring(0, 8))
            }
            $dir = Split-Path -Parent $Path
            if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
            $bmp.Dispose()
            Emit @{ path = $Path; width = $rw; height = $rh; x = $rx; y = $ry }
        }
        'move' {
            if ($X -lt 0 -or $Y -lt 0) { throw 'x and y are required' }
            [void][CUScreen]::SetCursorPos($X, $Y)
            Emit @{ ok = $true; x = $X; y = $Y }
        }
        'click' {
            if ($X -ge 0 -and $Y -ge 0) { [void][CUScreen]::SetCursorPos($X, $Y); Start-Sleep -Milliseconds 40 }
            $down = [CUScreen]::LEFTDOWN; $up = [CUScreen]::LEFTUP
            if ($Button -eq 'right') { $down = [CUScreen]::RIGHTDOWN; $up = [CUScreen]::RIGHTUP }
            elseif ($Button -eq 'middle') { $down = [CUScreen]::MIDDLEDOWN; $up = [CUScreen]::MIDDLEUP }
            $times = if ($Double) { 2 } else { 1 }
            for ($i = 0; $i -lt $times; $i++) {
                [CUScreen]::mouse_event($down, 0, 0, 0, [UIntPtr]::Zero)
                [CUScreen]::mouse_event($up, 0, 0, 0, [UIntPtr]::Zero)
                if ($Double) { Start-Sleep -Milliseconds 80 }
            }
            Emit @{ ok = $true; button = $Button; double = [bool]$Double }
        }
        'drag' {
            if ($X -lt 0 -or $Y -lt 0 -or $X2 -lt 0 -or $Y2 -lt 0) { throw 'x, y, x2, y2 are required' }
            [void][CUScreen]::SetCursorPos($X, $Y); Start-Sleep -Milliseconds 60
            [CUScreen]::mouse_event([CUScreen]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
            $steps = 12
            for ($i = 1; $i -le $steps; $i++) {
                $nx = [int]($X + ($X2 - $X) * $i / $steps)
                $ny = [int]($Y + ($Y2 - $Y) * $i / $steps)
                [void][CUScreen]::SetCursorPos($nx, $ny)
                Start-Sleep -Milliseconds 15
            }
            [CUScreen]::mouse_event([CUScreen]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
            Emit @{ ok = $true; from = @($X, $Y); to = @($X2, $Y2) }
        }
        'scroll' {
            if ($Amount -eq 0) { throw 'amount is required (positive = up)' }
            [CUScreen]::mouse_event([CUScreen]::WHEEL, 0, 0, ($Amount * 120), [UIntPtr]::Zero)
            Emit @{ ok = $true; amount = $Amount }
        }
        'type' {
            if (-not $Text) { throw 'text is required' }
            [System.Windows.Forms.SendKeys]::SendWait($Text)
            Emit @{ ok = $true; length = $Text.Length }
        }
        'key' {
            if (-not $Keys) { throw 'keys is required, e.g. ^s or {ENTER}' }
            [System.Windows.Forms.SendKeys]::SendWait($Keys)
            Emit @{ ok = $true; keys = $Keys }
        }
        'windows' {
            $list = New-Object System.Collections.ArrayList
            $cb = [CUScreen+EnumProc]{
                param($h, $p)
                if ([CUScreen]::IsWindowVisible($h)) {
                    $len = [CUScreen]::GetWindowTextLength($h)
                    if ($len -gt 0) {
                        $sb = New-Object System.Text.StringBuilder ($len + 1)
                        [void][CUScreen]::GetWindowText($h, $sb, $sb.Capacity)
                        $procId = 0
                        [void][CUScreen]::GetWindowThreadProcessId($h, [ref]$procId)
                        $title = $sb.ToString()
                        if ($title.Trim()) {
                            [void]$list.Add(@{ hwnd = $h.ToInt64(); title = $title; pid = $procId })
                        }
                    }
                }
                return $true
            }
            [void][CUScreen]::EnumWindows($cb, [IntPtr]::Zero)
            Emit @{ count = $list.Count; windows = @($list | Select-Object -First 60) }
        }
        'focus' {
            if (-not $Title) { throw 'title is required' }
            $target = $null
            $cb = [CUScreen+EnumProc]{
                param($h, $p)
                if ([CUScreen]::IsWindowVisible($h)) {
                    $len = [CUScreen]::GetWindowTextLength($h)
                    if ($len -gt 0) {
                        $sb = New-Object System.Text.StringBuilder ($len + 1)
                        [void][CUScreen]::GetWindowText($h, $sb, $sb.Capacity)
                        if ($sb.ToString() -like "*$Title*") { $script:target = $h; return $false }
                    }
                }
                return $true
            }
            [void][CUScreen]::EnumWindows($cb, [IntPtr]::Zero)
            if (-not $target) { Emit @{ ok = $false; error = "no visible window matching '$Title'" }; exit 0 }
            [void][CUScreen]::ShowWindow($target, 9)
            [void][CUScreen]::SetForegroundWindow($target)
            Emit @{ ok = $true; hwnd = $target.ToInt64() }
        }
        default { throw "unknown action: $Action" }
    }
} catch {
    Emit @{ ok = $false; error = $_.Exception.Message }
    exit 1
}
