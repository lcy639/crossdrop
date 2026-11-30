# Shared helpers for the Windows launcher (start-windows.bat). ASCII only: Windows PowerShell 5.1
# reads a file without a BOM as ANSI, and error messages must not depend on the console code page.

function Read-DotEnvValue {
    param([string]$Path, [string]$Name)
    # Last assignment wins, as with dotenv. Lines split on LF and CRLF alike; values may be quoted.
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $found = $null
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $text = $line.Trim()
        if ($text.Length -eq 0 -or $text.StartsWith('#')) { continue }
        if ($text -notmatch '^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') { continue }
        if ($Matches[1] -ne $Name) { continue }
        $value = $Matches[2].Trim()
        $double = $value.Length -ge 2 -and $value.StartsWith('"') -and $value.EndsWith('"')
        $single = $value.Length -ge 2 -and $value.StartsWith("'") -and $value.EndsWith("'")
        if ($double -or $single) { $value = $value.Substring(1, $value.Length - 2) }
        $found = $value
    }
    return $found
}

function Assert-ProxyUrl {
    param([string]$Url)
    $uri = $null
    $absolute = [System.Uri]::TryCreate($Url.Trim(), [System.UriKind]::Absolute, [ref]$uri)
    $schemes = @('socks5', 'socks5h', 'http', 'https')
    if (-not $absolute -or $schemes -notcontains $uri.Scheme.ToLowerInvariant() -or [string]::IsNullOrEmpty($uri.Host)) {
        throw ("Invalid CROSSDROP_PROXY_URL in .env: '" + $Url + "'. Use socks5://, socks5h://, http:// or https:// with a host and port.")
    }
}

function Get-ConnectorMode {
    param([string]$EnvFile)
    # direct: the connector reaches Cloudflare itself. proxy: it goes through the proxy CROSSDROP_PROXY_URL names.
    # CROSSDROP_TUNNEL_MODE pins the choice; without it, a proxy URL means proxy, as before.
    $mode = Read-DotEnvValue -Path $EnvFile -Name 'CROSSDROP_TUNNEL_MODE'
    $url = Read-DotEnvValue -Path $EnvFile -Name 'CROSSDROP_PROXY_URL'
    $hasUrl = $null -ne $url -and $url.Trim().Length -gt 0
    if ($null -ne $mode -and $mode.Trim().Length -gt 0) {
        $mode = $mode.Trim().ToLowerInvariant()
        if ($mode -eq 'direct') { return 'direct' }
        if ($mode -ne 'proxy') {
            throw ("Invalid CROSSDROP_TUNNEL_MODE in .env: '" + $mode + "'. Use direct or proxy.")
        }
        if (-not $hasUrl) {
            throw 'Invalid CROSSDROP_TUNNEL_MODE in .env: proxy needs CROSSDROP_PROXY_URL.'
        }
        Assert-ProxyUrl -Url $url
        return 'proxy'
    }
    if (-not $hasUrl) { return 'direct' }
    Assert-ProxyUrl -Url $url
    return 'proxy'
}

function Get-ComposeFileArgs {
    param([string]$Mode)
    if ($Mode -eq 'direct') { return @() }
    if ($Mode -eq 'proxy') { return @('-f', 'compose.yaml', '-f', 'compose.proxy.yaml') }
    throw ("Unknown connector mode: " + $Mode)
}

function Find-TunnelUrl {
    param([string[]]$ComposeFileArgs)
    # The last quick-tunnel address in the connector's log is the current one; an earlier address may be stale.
    $lines = & docker compose @ComposeFileArgs --profile public logs --no-color --tail 200 cloudflared 2>$null
    $text = ($lines -join "`n")
    $matches = [regex]::Matches($text, 'https://[a-z0-9-]+\.trycloudflare\.com')
    if ($matches.Count -eq 0) { return $null }
    return $matches[$matches.Count - 1].Value
}

function Test-TunnelUrl {
    param([string]$Url)
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri ($Url.TrimEnd('/') + '/healthz') -TimeoutSec 5
        return $response.StatusCode -eq 200
    } catch {
        return $false
    }
}
