[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Endpoint,

    [ValidateSet('GET', 'HEAD')]
    [string]$Method = 'GET',

    [int]$MaxItems = 20
)

$ErrorActionPreference = 'Stop'
$apiRoot = 'https://api.github.com/'

if ($Endpoint -match '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
    throw "Endpoint must be relative to $apiRoot"
}

$uri = [System.Uri]::new($apiRoot + $Endpoint.TrimStart('/'))
$headers = @{
    Accept = 'application/vnd.github+json'
    'User-Agent' = 'Codex-GitHub-Research/1.0'
    'X-GitHub-Api-Version' = '2022-11-28'
}

$token = $env:GITHUB_TOKEN
if ([string]::IsNullOrWhiteSpace($token)) {
    $token = $env:GH_TOKEN
}
if (-not [string]::IsNullOrWhiteSpace($token)) {
    $headers.Authorization = "Bearer $token"
}

try {
    $response = Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -TimeoutSec 45
} catch {
    # 受限环境（沙箱进程、无 schannel 凭据）下 .NET 的 TLS 栈不可用时，
    # 回退到已登录的 gh CLI；语义一致，都是 GitHub REST。
    $gh = Get-Command gh -ErrorAction SilentlyContinue
    if (-not $gh -or $Method -ne 'GET') { throw }
    $relative = $Endpoint.TrimStart('/')
    $ghArgs = @('api', '-H', 'Accept: application/vnd.github+json', '-H', 'X-GitHub-Api-Version: 2022-11-28', $relative)
    $raw = & $gh.Source @ghArgs 2>$null
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($raw)) {
        throw "GitHub REST 请求失败（Invoke-RestMethod 与 gh 均不可用）: $($_.Exception.Message)"
    }
    $response = $raw | ConvertFrom-Json
}

if ($response -is [System.Collections.IEnumerable] -and $response -isnot [string]) {
    $items = @($response)
    if ($items.Count -gt $MaxItems) {
        $response = $items | Select-Object -First $MaxItems
    }
}

$response | ConvertTo-Json -Depth 20
