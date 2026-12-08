[CmdletBinding()]
param(
    [string]$Root = 'C:\Users\ttkll\WorkBuddy\2026-11-26-10-27-24\linux',
    [switch]$DryRun,
    [switch]$StatusOnly,
    [int]$ChangedFileLimit = 100
)

$ErrorActionPreference = 'Stop'
$rootFull = [System.IO.Path]::GetFullPath($Root)
$workBuddyRoot = [System.IO.Path]::GetFullPath('C:\Users\ttkll\WorkBuddy')

if (-not $rootFull.StartsWith($workBuddyRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to sync outside the WorkBuddy root: $rootFull"
}

$gitCandidates = @(
    'D:\Users\ttkll\AppData\Local\Programs\WorkBuddy\resources\vendor\PortableGit\cmd\git.exe',
    'C:\Users\ttkll\AppData\Local\Programs\WorkBuddy\resources\vendor\PortableGit\cmd\git.exe',
    'C:\Program Files\Git\cmd\git.exe',
    'C:\Program Files\Git\bin\git.exe'
)

$git = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $git) {
    foreach ($candidate in $gitCandidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $git = Get-Item -LiteralPath $candidate
            break
        }
    }
}
if (-not $git) {
    throw "Git executable not found. Checked PATH and WorkBuddy PortableGit."
}

$gitCommand = if ($git.PSObject.Properties.Name -contains 'Source') {
    $git.Source
}
else {
    $git.FullName
}
$safeDirectory = "safe.directory=$($rootFull.Replace('\', '/'))"
$ignoreFile = Join-Path $PSScriptRoot 'gitignore-empty'
if (-not (Test-Path -LiteralPath $ignoreFile -PathType Leaf)) {
    throw "Git ignore helper not found: $ignoreFile"
}
$excludeFile = "core.excludesFile=$($ignoreFile.Replace('\', '/'))"

function Invoke-Git {
    param([Parameter(Mandatory)][string[]]$Arguments)

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $gitCommand -c $safeDirectory -c $excludeFile @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorAction
    }
    if ($exitCode -ne 0) {
        throw "git $($Arguments -join ' ') failed: $($output -join [Environment]::NewLine)"
    }
    $output
}

if (-not (Test-Path -LiteralPath (Join-Path $rootFull '.git') -PathType Container)) {
    if ($StatusOnly) {
        [pscustomobject]@{
            root = $rootFull
            exists = $false
            status = 'missing'
            git = $gitCommand
        } | ConvertTo-Json -Depth 4
        return
    }

    $parent = Split-Path -Parent $rootFull
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    $cloneOutput = & $gitCommand -c $excludeFile clone --filter=blob:none --depth=1 --single-branch --branch master `
        'https://github.com/torvalds/linux.git' $rootFull 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git clone failed: $($cloneOutput -join [Environment]::NewLine)"
    }

    $commit = (Invoke-Git -Arguments @('-C', $rootFull, 'rev-parse', 'HEAD') | Select-Object -Last 1).Trim()
    [pscustomobject]@{
        root = $rootFull
        exists = $true
        status = 'cloned'
        oldCommit = $null
        newCommit = $commit
        changedFilesCount = 0
        changedFiles = @()
        git = $gitCommand
    } | ConvertTo-Json -Depth 5
    return
}

$branch = (Invoke-Git -Arguments @('-C', $rootFull, 'rev-parse', '--abbrev-ref', 'HEAD') | Select-Object -Last 1).Trim()
$oldCommit = (Invoke-Git -Arguments @('-C', $rootFull, 'rev-parse', 'HEAD') | Select-Object -Last 1).Trim()
$origin = (Invoke-Git -Arguments @('-C', $rootFull, 'config', '--get', 'remote.origin.url') | Select-Object -Last 1).Trim()
$dirtyLines = @(Invoke-Git -Arguments @('-C', $rootFull, 'status', '--porcelain'))

if ($branch -eq 'HEAD') {
    throw "Repository is on a detached HEAD; refusing to update it automatically."
}

if ($StatusOnly) {
    [pscustomobject]@{
        root = $rootFull
        exists = $true
        status = if ($dirtyLines.Count -gt 0) { 'dirty' } else { 'ready' }
        branch = $branch
        commit = $oldCommit
        origin = $origin
        dirtyCount = $dirtyLines.Count
        dirtyFiles = @($dirtyLines | Select-Object -First $ChangedFileLimit)
        git = $gitCommand
    } | ConvertTo-Json -Depth 5
    return
}

if ($dirtyLines.Count -gt 0) {
    throw "Local repository has $($dirtyLines.Count) uncommitted change(s). Refusing to sync over user work."
}

Invoke-Git -Arguments @('-C', $rootFull, 'fetch', '--depth=1', '--prune', 'origin', $branch) | Out-Null
$remoteRef = "origin/$branch"
$targetCommit = (Invoke-Git -Arguments @('-C', $rootFull, 'rev-parse', $remoteRef) | Select-Object -Last 1).Trim()

if ($targetCommit -eq $oldCommit) {
    [pscustomobject]@{
        root = $rootFull
        exists = $true
        status = 'up-to-date'
        branch = $branch
        commit = $oldCommit
        origin = $origin
        updated = $false
        git = $gitCommand
    } | ConvertTo-Json -Depth 5
    return
}

$changedFiles = @(Invoke-Git -Arguments @('-C', $rootFull, 'diff', '--name-only', "$oldCommit..$targetCommit"))

if ($DryRun) {
    [pscustomobject]@{
        root = $rootFull
        exists = $true
        status = 'update-available'
        branch = $branch
        origin = $origin
        oldCommit = $oldCommit
        availableCommit = $targetCommit
        changedFilesCount = $changedFiles.Count
        changedFiles = @($changedFiles | Select-Object -First $ChangedFileLimit)
        truncated = $changedFiles.Count -gt $ChangedFileLimit
        updated = $false
        git = $gitCommand
    } | ConvertTo-Json -Depth 6
    return
}

& $gitCommand -c $safeDirectory -C $rootFull merge-base --is-ancestor $oldCommit $targetCommit 2>$null
if ($LASTEXITCODE -ne 0) {
    throw "Local branch cannot be fast-forwarded to $targetCommit. Review the repository before updating."
}

Invoke-Git -Arguments @('-C', $rootFull, 'merge', '--ff-only', $remoteRef) | Out-Null
$newCommit = (Invoke-Git -Arguments @('-C', $rootFull, 'rev-parse', 'HEAD') | Select-Object -Last 1).Trim()

[pscustomobject]@{
    root = $rootFull
    exists = $true
    status = 'updated'
    branch = $branch
    origin = $origin
    oldCommit = $oldCommit
    newCommit = $newCommit
    changedFilesCount = $changedFiles.Count
    changedFiles = @($changedFiles | Select-Object -First $ChangedFileLimit)
    truncated = $changedFiles.Count -gt $ChangedFileLimit
    updated = $true
    git = $gitCommand
} | ConvertTo-Json -Depth 6
