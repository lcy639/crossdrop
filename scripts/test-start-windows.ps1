# Checks the connector-mode reader against the .env shapes a user can have: no file, no key, an
# empty value, an unquoted value, double- and single-quoted values, LF and CRLF, and an invalid
# scheme. Run: powershell -ExecutionPolicy Bypass -File scripts/test-start-windows.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'crossdrop-windows.ps1')
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("crossdrop-mode-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$script:failures = 0

function Check([string]$Name, [scriptblock]$Body) {
    try {
        & $Body
        Write-Host ("PASS " + $Name)
    } catch {
        $script:failures++
        Write-Host ("FAIL " + $Name + ": " + $_.Exception.Message)
    }
}

function New-EnvFile([string]$Text, [switch]$Crlf) {
    $path = Join-Path $root ([guid]::NewGuid().ToString('N') + '.env')
    if ($Crlf) { $Text = $Text.Replace("`n", "`r`n") }
    [System.IO.File]::WriteAllText($path, $Text)
    return $path
}

function Expect-Mode([string]$Path, [string]$Expected) {
    $mode = Get-ConnectorMode -EnvFile $Path
    if ($mode -ne $Expected) { throw ("expected " + $Expected + ", got " + $mode) }
}

Check 'no .env file is direct' { Expect-Mode (Join-Path $root 'missing.env') 'direct' }
Check 'key absent is direct' { Expect-Mode (New-EnvFile "ROOM_TTL_HOURS=24`n") 'direct' }
Check 'empty value is direct' { Expect-Mode (New-EnvFile "CROSSDROP_PROXY_URL=`n") 'direct' }
Check 'unquoted socks5 with LF is proxy' { Expect-Mode (New-EnvFile "CROSSDROP_PROXY_URL=socks5://127.0.0.1:1080`n") 'proxy' }
Check 'double-quoted http with CRLF is proxy' { Expect-Mode (New-EnvFile 'CROSSDROP_PROXY_URL="http://host.docker.internal:3128"' -Crlf) 'proxy' }
Check 'single-quoted https with CRLF is proxy' { Expect-Mode (New-EnvFile "CROSSDROP_PROXY_URL='https://10.0.0.2:8443'" -Crlf) 'proxy' }
Check 'an invalid scheme is an error' {
    $path = New-EnvFile "CROSSDROP_PROXY_URL=ftp://10.0.0.2:21`n"
    try {
        Get-ConnectorMode -EnvFile $path | Out-Null
        throw 'no error was raised'
    } catch {
        if ($_.Exception.Message -notmatch 'Invalid CROSSDROP_PROXY_URL') { throw }
    }
}
Check 'a pinned direct mode wins over a proxy URL' {
    Expect-Mode (New-EnvFile "CROSSDROP_TUNNEL_MODE=direct`nCROSSDROP_PROXY_URL=socks5://127.0.0.1:1080`n") 'direct'
}
Check 'a pinned proxy mode with a URL is proxy' {
    Expect-Mode (New-EnvFile "CROSSDROP_TUNNEL_MODE=proxy`nCROSSDROP_PROXY_URL=socks5://127.0.0.1:1080`n") 'proxy'
}
Check 'the pinned mode is case-insensitive' {
    Expect-Mode (New-EnvFile "CROSSDROP_TUNNEL_MODE=Proxy`nCROSSDROP_PROXY_URL=http://10.0.0.2:3128`n") 'proxy'
}
Check 'an unknown mode is an error' {
    $path = New-EnvFile "CROSSDROP_TUNNEL_MODE=auto`n"
    try {
        Get-ConnectorMode -EnvFile $path | Out-Null
        throw 'no error was raised'
    } catch {
        if ($_.Exception.Message -notmatch 'Invalid CROSSDROP_TUNNEL_MODE') { throw }
    }
}
Check 'proxy mode without a URL is an error' {
    $path = New-EnvFile "CROSSDROP_TUNNEL_MODE=proxy`n"
    try {
        Get-ConnectorMode -EnvFile $path | Out-Null
        throw 'no error was raised'
    } catch {
        if ($_.Exception.Message -notmatch 'proxy needs CROSSDROP_PROXY_URL') { throw }
    }
}
Check 'proxy mode with an invalid URL is an error' {
    $path = New-EnvFile "CROSSDROP_TUNNEL_MODE=proxy`nCROSSDROP_PROXY_URL=127.0.0.1:1080`n"
    try {
        Get-ConnectorMode -EnvFile $path | Out-Null
        throw 'no error was raised'
    } catch {
        if ($_.Exception.Message -notmatch 'Invalid CROSSDROP_PROXY_URL') { throw }
    }
}

Remove-Item -LiteralPath $root -Recurse -Force
if ($script:failures -gt 0) {
    Write-Host ($script:failures.ToString() + ' mode test(s) failed')
    exit 1
}
Write-Host 'all connector mode tests passed'
