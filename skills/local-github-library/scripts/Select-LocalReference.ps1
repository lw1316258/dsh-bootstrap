[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [string[]]$Pattern,

    [string]$Root = 'C:\Users\ttkll\WorkBuddy\2026-11-26-10-27-24\linux',

    [string[]]$Include,

    [int]$MaxResults = 100,

    [switch]$Fixed
)

$ErrorActionPreference = 'Stop'
$rootFull = [System.IO.Path]::GetFullPath($Root)
$workBuddyRoot = [System.IO.Path]::GetFullPath('C:\Users\ttkll\WorkBuddy')

if (-not $rootFull.StartsWith($workBuddyRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to search outside the WorkBuddy root: $rootFull"
}
if (-not (Test-Path -LiteralPath $rootFull -PathType Container)) {
    throw "Local reference root not found: $rootFull"
}

$rg = Get-Command rg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $rg) {
    $rg = Get-Command rg -ErrorAction SilentlyContinue | Select-Object -First 1
}
if (-not $rg) {
    throw "ripgrep (rg) is required but was not found."
}

$rgArgs = @('--line-number', '--no-heading', '--color', 'never', '--max-columns', '240')
if ($Fixed) {
    $rgArgs += '--fixed-strings'
}
foreach ($patternValue in $Pattern) {
    $rgArgs += @('--regexp', $patternValue)
}
$expandedIncludes = @(
    foreach ($includeValue in $Include) {
        $includeValue -split ',' |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    }
)
foreach ($includeValue in $expandedIncludes) {
    if (-not [string]::IsNullOrWhiteSpace($includeValue)) {
        $rgArgs += @('--glob', $includeValue)
    }
}
$rgArgs += $rootFull

$matches = @(& $rg.Source @rgArgs 2>$null)
$matchCount = $matches.Count
if ($MaxResults -gt 0 -and $matches.Count -gt $MaxResults) {
    $matches = $matches | Select-Object -First $MaxResults
}

$gitDir = Join-Path $rootFull '.git'
$head = ''
$commit = ''
$origin = ''
if (Test-Path -LiteralPath (Join-Path $gitDir 'HEAD') -PathType Leaf) {
    $head = (Get-Content -Raw -LiteralPath (Join-Path $gitDir 'HEAD')).Trim()
    if ($head.StartsWith('ref: ')) {
        $ref = $head.Substring(5).Trim()
        $refPath = Join-Path $gitDir ($ref -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        if (Test-Path -LiteralPath $refPath -PathType Leaf) {
            $commit = (Get-Content -Raw -LiteralPath $refPath).Trim()
        }
    }
    else {
        $commit = $head
    }
}

$configPath = Join-Path $gitDir 'config'
if (Test-Path -LiteralPath $configPath -PathType Leaf) {
    $configText = Get-Content -Raw -LiteralPath $configPath
    $originMatch = [regex]::Match($configText, '(?m)^\s*url\s*=\s*(.+)$')
    if ($originMatch.Success) {
        $origin = $originMatch.Groups[1].Value.Trim()
    }
}

[pscustomobject]@{
    root = $rootFull
    origin = $origin
    head = $head
    commit = $commit
    patterns = $Pattern
    include = $Include
    fixedStrings = [bool]$Fixed
    totalMatches = $matchCount
    returnedMatches = $matches.Count
    matches = $matches
} | ConvertTo-Json -Depth 5
