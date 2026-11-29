# Entry point for start-windows.bat. Two actions so the batch file stays ASCII and simple:
# GetMode prints direct or proxy (exit 2 and a message on stderr when .env is invalid);
# Start brings the stack up, verifies the public URL, saves it and opens the browser.
[CmdletBinding()]
param(
    [ValidateSet('GetMode', 'Start')][string]$Action = 'GetMode',
    [ValidateSet('direct', 'proxy')][string]$Mode = 'direct'
)
$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'crossdrop-windows.ps1')
$envFile = Join-Path $RepoRoot '.env'
$logDir = Join-Path $RepoRoot 'logs'
$publicUrlFile = Join-Path $RepoRoot 'PUBLIC_URL.txt'
$logFile = Join-Path $logDir 'startup.log'

function Write-StartupLog([string]$Line) {
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Add-Content -LiteralPath $logFile -Value ("{0} {1}" -f $stamp, $Line) -Encoding UTF8
}

function Write-Step([string]$Text) {
    Write-Host ("[CrossDrop] " + $Text)
}

if ($Action -eq 'GetMode') {
    try {
        Write-Output (Get-ConnectorMode -EnvFile $envFile)
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 2
    }
    exit 0
}

New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$fileArgs = Get-ComposeFileArgs -Mode $Mode
Write-Step ("connector mode: " + $Mode)
& docker compose @fileArgs --profile public up -d --build
if ($LASTEXITCODE -ne 0) { throw 'docker compose up failed' }

$previous = $null
if (Test-Path -LiteralPath $publicUrlFile) {
    $previous = (Get-Content -LiteralPath $publicUrlFile -Raw).Trim()
}
if ($previous) {
    if (Test-TunnelUrl -Url $previous) {
        Write-Step ("public URL is up: " + $previous)
        Write-StartupLog ("kept " + $previous + " (" + $Mode + ")")
        Start-Process $previous
        exit 0
    }
    Write-Step 'the saved public URL no longer answers; reconnecting the connector once'
    Write-StartupLog ("old URL unreachable: " + $previous)
    & docker compose @fileArgs --profile public restart cloudflared
    if ($LASTEXITCODE -ne 0) { throw 'docker compose restart cloudflared failed' }
}

$url = $null
$deadline = (Get-Date).AddSeconds(120)
while ((Get-Date) -lt $deadline) {
    $candidate = Find-TunnelUrl -ComposeFileArgs $fileArgs
    if ($candidate -and (Test-TunnelUrl -Url $candidate)) {
        $url = $candidate
        break
    }
    Start-Sleep -Seconds 3
}
if (-not $url) {
    Write-StartupLog 'no healthy public URL'
    throw 'No healthy public URL yet. Run: docker compose logs cloudflared'
}
Set-Content -LiteralPath $publicUrlFile -Value $url -Encoding ASCII
Write-StartupLog ("started " + $url + " (" + $Mode + ")")
Write-Step ("public URL: " + $url)
Start-Process $url
