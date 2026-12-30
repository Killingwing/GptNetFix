#requires -Version 5.1
param(
    [ValidateSet('Enable','Disable','Status')]
    [string]$Action = 'Status'
)
$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$stateDir = Join-Path $env:LOCALAPPDATA 'GptNetFix'
$logFile = Join-Path $stateDir 'gptnetfix.log'
$tunStateFile = Join-Path $stateDir 'tun.state'
$proxyLayerStateFile = Join-Path $stateDir 'proxy_layers.state.json'
$profilePath = Join-Path $scriptDir 'GptNetFix.pbprofile'
$cliPath = Join-Path $env:ProgramFiles 'ProxyBridge\ProxyBridge_CLI.exe'
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$hostsBackup = Join-Path $stateDir 'hosts.before-gptnetfix.bak'
$hostsStartMarker = '# >>> SkydiveGuard clean DNS >>>'
$hostsEndMarker = '# <<< SkydiveGuard clean DNS <<<'
New-Item -ItemType Directory -Force -Path $stateDir | Out-Null


function Write-Log {
    param([string]$Message)
    try {
        if ((Test-Path -LiteralPath $logFile) -and ((Get-Item -LiteralPath $logFile).Length -gt 1048576)) {
            Move-Item -LiteralPath $logFile -Destination ($logFile + '.old') -Force -ErrorAction SilentlyContinue
        }
        $line = ('[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $PID, $Message)
        [IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
    } catch {}
}


function Get-ClashControllerPipes {
    # Clash Verge may run its core as sidecar or as the Windows service. Their
    # external-controller-pipe names differ, and config.yaml can be stale for a
    # few seconds after the service takes over. Enumerate live pipes and probe
    # every candidate instead of hard-coding the sidecar name.
    $names = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($p in [IO.Directory]::GetFiles('\\.\pipe\')) {
            if ($p -match 'verge-mihomo') {
                $i = $p.LastIndexOf('\')
                if ($i -ge 0) { $names.Add($p.Substring($i + 1)) }
            }
        }
    } catch {}
    $cfgPath = Join-Path $env:APPDATA 'io.github.clash-verge-rev.clash-verge-rev\config.yaml'
    if (Test-Path -LiteralPath $cfgPath) {
        try {
            $pipeLine = Get-Content -LiteralPath $cfgPath -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*external-controller-pipe:' } | Select-Object -First 1
            if ($pipeLine) {
                $full = ($pipeLine -replace '^\s*external-controller-pipe:\s*', '').Trim().Trim('"').Trim("'")
                $i = $full.LastIndexOf('\')
                if ($i -ge 0) { $names.Add($full.Substring($i + 1)) }
            }
        } catch {}
    }
    return @($names | Select-Object -Unique)
}

function Get-ClashSecret {
    $cfgPath = Join-Path $env:APPDATA 'io.github.clash-verge-rev.clash-verge-rev\config.yaml'
    if (Test-Path -LiteralPath $cfgPath) {
        try {
            $line = Get-Content -LiteralPath $cfgPath -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*secret:' } | Select-Object -First 1
            if ($line) { return (($line -replace '^\s*secret:\s*', '').Trim()).Trim('"').Trim("'") }
        } catch {}
    }
    return ''
}

function Invoke-ClashApi {
    param([string]$Method = 'GET', [string]$Path = '/configs', [string]$JsonBody = $null)
    $secret = Get-ClashSecret
    foreach ($name in @(Get-ClashControllerPipes)) {
        $pipe = $null
        try {
            $pipe = [System.IO.Pipes.NamedPipeClientStream]::new('.', $name, [System.IO.Pipes.PipeDirection]::InOut)
            $pipe.Connect(500)
            $bodyBytes = [byte[]]@()
            if ($JsonBody) { $bodyBytes = [Text.Encoding]::UTF8.GetBytes($JsonBody) }
            $req = "$Method $Path HTTP/1.1`r`nHost: localhost`r`n"
            if ($secret) { $req += "Authorization: Bearer $secret`r`n" }
            if ($JsonBody) { $req += "Content-Type: application/json`r`n" }
            if ($bodyBytes.Length -gt 0) { $req += "Content-Length: $($bodyBytes.Length)`r`n" }
            $req += "Connection: close`r`n`r`n"
            $hb = [Text.Encoding]::ASCII.GetBytes($req)
            $pipe.Write($hb, 0, $hb.Length)
            if ($bodyBytes.Length -gt 0) { $pipe.Write($bodyBytes, 0, $bodyBytes.Length) }
            $pipe.Flush()
            $ms = [IO.MemoryStream]::new()
            $buf = New-Object byte[] 65536
            while (($n = $pipe.Read($buf, 0, $buf.Length)) -gt 0) { $ms.Write($buf, 0, $n) }
            $all = $ms.ToArray()
            if ($all.Length -eq 0) { continue }
            $hdrEnd = -1
            for ($i = 0; $i -le $all.Length - 4; $i++) {
                if ($all[$i] -eq 13 -and $all[$i + 1] -eq 10 -and $all[$i + 2] -eq 13 -and $all[$i + 3] -eq 10) { $hdrEnd = $i; break }
            }
            if ($hdrEnd -lt 0) { continue }
            $head = [Text.Encoding]::ASCII.GetString($all, 0, $hdrEnd)
            if ($head -notmatch '^HTTP/\d\.\d\s+(\d{3})') { continue }
            $status = [int]$matches[1]
            $blen = $all.Length - $hdrEnd - 4
            $body = New-Object byte[] $blen
            [Array]::Copy($all, $hdrEnd + 4, $body, 0, $blen)
            if ($head -match '(?i)Transfer-Encoding:\s*chunked') {
                $out = [IO.MemoryStream]::new()
                $pos = 0
                while ($true) {
                    $nl = -1
                    for ($j = $pos; $j -le $body.Length - 2; $j++) {
                        if ($body[$j] -eq 13 -and $body[$j + 1] -eq 10) { $nl = $j; break }
                    }
                    if ($nl -lt 0) { break }
                    $hex = [Text.Encoding]::ASCII.GetString($body, $pos, $nl - $pos).Trim()
                    $len = [Convert]::ToInt32($hex, 16)
                    if ($len -le 0) { break }
                    $start = $nl + 2
                    if ($start + $len -gt $body.Length) { break }
                    $out.Write($body, $start, $len)
                    $pos = $start + $len + 2
                }
                $body = $out.ToArray()
                $out.Dispose()
            }
            return [pscustomobject]@{ Status = $status; Body = [Text.Encoding]::UTF8.GetString($body); Pipe = $name }
        } catch {
        } finally {
            if ($pipe) { $pipe.Dispose() }
        }
    }
    return $null
}

function Get-ClashConfig {
    $r = Invoke-ClashApi -Method 'GET' -Path '/configs'
    if ($r -and $r.Status -eq 200 -and $r.Body) {
        try { return ($r.Body | ConvertFrom-Json) } catch {}
    }
    return $null
}

function Set-ClashTun {
    param([bool]$Enable)
    $json = if ($Enable) { '{"tun":{"enable":true}}' } else { '{"tun":{"enable":false}}' }
    $r = Invoke-ClashApi -Method 'PATCH' -Path '/configs' -JsonBody $json
    if (-not $r -or ($r.Status -notin @(200, 204))) { return $false }
    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Milliseconds 250
        $c = Get-ClashConfig
        if ($c -and $c.tun -and ([bool]$c.tun.enable -eq $Enable)) { return $true }
    }
    return $false
}

function Set-ClashRuleMode {
    # 用户要求：只使用规则模式，绝不替用户开启 TUN。
    $r = Invoke-ClashApi -Method 'PATCH' -Path '/configs' -JsonBody '{"mode":"rule"}'
    if (-not $r -or ($r.Status -notin @(200, 204))) { return $false }
    for ($i = 0; $i -lt 24; $i++) {
        $c = Get-ClashConfig
        if ($c -and ([string]$c.mode -eq 'rule')) { return $true }
        Start-Sleep -Milliseconds 200
    }
    return $false
}


function Ensure-CleanDns {
    # 本机 ISP DNS 会把 ChatGPT 域名污染成 Meta/Facebook 的 IP。
    # 通过已开启的 Clash 代理查 Cloudflare DoH，把真实 IPv4 写入 hosts 的独立区块。
    $domains = @('chatgpt.com', 'ab.chatgpt.com', 'ws.chatgpt.com', 'api.openai.com', 'realtime.chatgpt.com')
    try {
        $existingHosts = [IO.File]::ReadAllText($hostsPath)
        $m = [regex]::Match($existingHosts, '(?s)# >>> SkydiveGuard clean DNS >>>.*?# <<< SkydiveGuard clean DNS <<<')
        if ($m.Success) {
            $allPresent = $true
            foreach ($d in $domains) {
                if ($m.Value -notmatch ('(?m)^\d{1,3}(\.\d{1,3}){3}\s+' + [regex]::Escape($d) + '\s*$')) { $allPresent = $false; break }
            }
            if ($allPresent) { return $true }
        }
    } catch {}
    $fallback = @{
        'chatgpt.com'          = @('104.18.32.47', '172.64.155.209')
        'ab.chatgpt.com'       = @('104.18.32.47', '172.64.155.209')
        'ws.chatgpt.com'       = @('104.18.39.21', '172.64.148.235')
        'api.openai.com'       = @('162.159.140.245', '172.66.0.243')
        'realtime.chatgpt.com' = @('104.18.36.169', '172.64.151.87')
    }
    $entries = @()
    foreach ($d in $domains) {
        $ips = @()
        try {
            $uri = 'https://cloudflare-dns.com/dns-query?name=' + $d + '&type=A'
            $raw = & curl.exe -sS --max-time 8 --proxy 'http://127.0.0.1:7897' -H 'accept: application/dns-json' $uri 2>$null
            if ($LASTEXITCODE -eq 0 -and $raw) {
                $j = $raw | ConvertFrom-Json
                $ips = @($j.Answer | Where-Object { $_.type -eq 1 } | ForEach-Object { $_.data } | Where-Object { $_ -match '^\d{1,3}(\.\d{1,3}){3}$' } | Select-Object -Unique)
            }
        } catch {}
        if ($ips.Count -eq 0) {
            $ips = @($fallback[$d])
            Write-Log ('DoH lookup unavailable for ' + $d + '; using built-in clean IPs.')
        }
        foreach ($ip in $ips) { $entries += ($ip + "`t" + $d) }
        Write-Log ('Clean DNS ' + $d + ' -> ' + ($ips -join ', '))
    }
    if ($entries.Count -eq 0) { Write-Log 'Ensure-CleanDns: no addresses obtained.'; return $false }
    try {
        $rawHosts = [IO.File]::ReadAllText($hostsPath)
        if (-not (Test-Path -LiteralPath $hostsBackup)) { Copy-Item -LiteralPath $hostsPath -Destination $hostsBackup -Force }
        $pattern = '(?s)\r?\n?# >>> SkydiveGuard clean DNS >>>.*?# <<< SkydiveGuard clean DNS <<<\r?\n?'
        $base = [regex]::Replace($rawHosts, $pattern, '')
        if (-not $base.EndsWith("`n")) { $base += "`r`n" }
        $block = $hostsStartMarker + "`r`n" + ($entries -join "`r`n") + "`r`n" + $hostsEndMarker + "`r`n"
        $newHosts = $base + $block
        if ($rawHosts -ne $newHosts) {
            [IO.File]::WriteAllText($hostsPath, $newHosts, [Text.Encoding]::ASCII)
            & ipconfig.exe /flushdns | Out-Null
            Write-Log 'Updated hosts with clean ChatGPT addresses and flushed DNS cache.'
        }
        return $true
    } catch {
        Write-Log ('Ensure-CleanDns failed: ' + $_.Exception.Message)
        return $false
    }
}


function Ensure-SystemProxy {
    try {
        $inet = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        $p = Get-ItemProperty -Path $inet
        $changed = $false
        if ([int]$p.ProxyEnable -ne 1) { Set-ItemProperty -Path $inet -Name ProxyEnable -Value 1 -Type DWord; $changed = $true }
        if ($p.ProxyServer -ne '127.0.0.1:7897') { Set-ItemProperty -Path $inet -Name ProxyServer -Value '127.0.0.1:7897'; $changed = $true }
        if ($changed) {
            if (-not ('GptNetFix.WinInet' -as [type])) {
                Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; namespace GptNetFix { public static class WinInet { [DllImport("wininet.dll", SetLastError=true)] public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpBuffer, int dwBufferLength); public static void Refresh(){ InternetSetOption(IntPtr.Zero, 39, IntPtr.Zero, 0); InternetSetOption(IntPtr.Zero, 37, IntPtr.Zero, 0); } } }'
            }
            [GptNetFix.WinInet]::Refresh()
            Write-Log 'Re-enabled system proxy 127.0.0.1:7897 and refreshed WinINet settings.'
        }
        return $true
    } catch {
        Write-Log ('Ensure-SystemProxy failed: ' + $_.Exception.Message)
        return $false
    }
}

function Set-WindowsSystemProxy {
    param([bool]$Enable)
    try {
        $inet = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        $p = Get-ItemProperty -Path $inet
        $target = if ($Enable) { 1 } else { 0 }
        $changed = $false
        if ([int]$p.ProxyEnable -ne $target) {
            Set-ItemProperty -Path $inet -Name ProxyEnable -Value $target -Type DWord
            $changed = $true
        }
        if (-not ('GptNetFix.WinInet' -as [type])) {
            Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; namespace GptNetFix { public static class WinInet { [DllImport("wininet.dll", SetLastError=true)] public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpBuffer, int dwBufferLength); public static void Refresh(){ InternetSetOption(IntPtr.Zero, 39, IntPtr.Zero, 0); InternetSetOption(IntPtr.Zero, 37, IntPtr.Zero, 0); } } }'
        }
        [GptNetFix.WinInet]::Refresh()
        Write-Log ('Windows system proxy ProxyEnable=' + $target + ' (changed=' + $changed + '), WinINet refreshed.')
        return $true
    } catch {
        Write-Log ('Set-WindowsSystemProxy failed: ' + $_.Exception.Message)
        return $false
    }
}


function Get-OurEngineProcesses {
    @(Get-CimInstance Win32_Process -Filter "Name='ProxyBridge_CLI.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -like '*GptNetFix.pbprofile*' })
}

function Test-EngineEnabled {
    $procs = @(Get-OurEngineProcesses)
    if ($procs.Count -eq 0) { return $false }
    $ids = @($procs | ForEach-Object { [int]$_.ProcessId })
    $tcp = @(Get-NetTCPConnection -State Listen -LocalPort 34010 -ErrorAction SilentlyContinue | Where-Object { $ids -contains [int]$_.OwningProcess })
    if ($tcp.Count -eq 0) { return $false }
    $udp = @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -eq 34011 -and ($ids -contains [int]$_.OwningProcess) })
    return ($udp.Count -gt 0)
}

function Stop-AllEngines {
    foreach ($p in @(Get-Process -Name 'ProxyBridge_CLI','ProxyBridge' -ErrorAction SilentlyContinue)) {
        try {
            Write-Log ('Stopping ' + $p.ProcessName + ' PID=' + $p.Id)
            Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
        } catch {}
    }
    $svc = Get-Service -Name 'ProxyBridgeSvc' -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -ne 'Stopped') {
        try { Stop-Service -Name 'ProxyBridgeSvc' -Force -ErrorAction SilentlyContinue; Write-Log 'ProxyBridgeSvc stopped.' } catch {}
    }
    for ($i = 0; $i -lt 24; $i++) {
        $left = @(Get-NetTCPConnection -State Listen -LocalPort 34010 -ErrorAction SilentlyContinue)
        if ($left.Count -eq 0) { break }
        Start-Sleep -Milliseconds 250
    }
}

function Start-ProxyEngine {
    if (-not (Test-Path -LiteralPath $cliPath)) { Write-Log ('ProxyBridge CLI missing: ' + $cliPath); return $false }
    if (-not (Test-Path -LiteralPath $profilePath)) { Write-Log ('Profile missing: ' + $profilePath); return $false }
    if (Test-EngineEnabled) { Write-Log 'Forwarding engine is already active.'; return $true }
    Stop-AllEngines
    try {
        $cliArgs = @('--profile', ('"' + $profilePath + '"'), '--verbose', '0')
        $proc = Start-Process -FilePath $cliPath -ArgumentList $cliArgs -WindowStyle Hidden -PassThru
        Write-Log ('Started hidden ProxyBridge CLI PID=' + $proc.Id)
        $deadline = (Get-Date).AddSeconds(15)
        do {
            Start-Sleep -Milliseconds 300
            if (Test-EngineEnabled) { Write-Log 'Forwarding engine ready: TCP 34010 + UDP 34011 active.'; return $true }
        } while ((Get-Date) -lt $deadline)
        Write-Log 'Engine did not become ready within 15s.'
        return $false
    } catch {
        Write-Log ('Start-ProxyEngine error: ' + $_.Exception.Message)
        return $false
    }
}

function Restart-DesktopApps {
    # 只重启 ChatGPT/Skydive 让它们继承新的用户级代理环境。Windows 系统代理和
    # Clash 都不动：Chrome/微信等其它软件继续走原有系统代理和规则。
    # Skydive 只关闭旧实例，不自动重新打开（避免消耗试用额度）。
    try {
        $chat = @(Get-Process -Name 'ChatGPT' -ErrorAction SilentlyContinue)
        $sky = @(Get-Process -Name 'Skydive' -ErrorAction SilentlyContinue)
        if ($chat.Count -eq 0 -and $sky.Count -eq 0) {
            Write-Log 'No running ChatGPT/Skydive process needed restart.'
            return $true
        }
        if ($sky.Count -gt 0) {
            foreach ($p in $sky) { try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch {} }
            Write-Log 'Closed old Skydive instance; it will NOT be reopened automatically.'
        }
        if ($chat.Count -eq 0) {
            Write-Log 'ChatGPT was not running; Skydive closed without reopening ChatGPT.'
            return $true
        }
        foreach ($p in $chat) { try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch {} }
        Start-Sleep -Milliseconds 1800
        $pkg = Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
        if (-not $pkg) { Write-Log 'Restart warning: OpenAI.Codex package not found.'; return $false }
        $aumid = $pkg.PackageFamilyName + '!App'
        # 通过 Explorer 的 shell:AppsFolder 重新激活 ChatGPT，使其读取刚写入的用户级
        # HTTP(S)_PROXY 环境；Skydive 作为子进程自动继承。直接 Start-Process 提权进程
        # 访问 WindowsApps 里的 exe 会被拒绝访问。
        $explorer = Join-Path $env:SystemRoot 'explorer.exe'
        Start-Process -FilePath $explorer -ArgumentList ('shell:AppsFolder\' + $aumid)
        Write-Log 'Restarted ChatGPT via Explorer shell activation so it inherits user proxy environment; Windows system proxy untouched; Skydive is never auto-opened.'
        return $true
    } catch {
        Write-Log ('Restart-DesktopApps warning: ' + $_.Exception.Message)
        return $false
    }
}

function Set-ProxyEnvironment {
    # Skydive 是高完整性 (uiAccess) 进程，可能不经过 WinDivert 按进程重定向，也不读
    # ~/.codex/.env。为它设置用户级 HTTP(S)_PROXY / ALL_PROXY / NO_PROXY，并设置
    # WinHTTP 系统代理到同一 Clash HTTP 入口。Windows 系统代理(ProxyEnable)保持开启。
    $envKey = 'HKCU:\Environment'
    $names = @('HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY')
    $proxyUrl = 'http://127.0.0.1:7897'
    $noProxy = 'localhost,127.0.0.1,::1'
    $bypass = 'localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>'
    if (-not (Test-Path -LiteralPath $proxyLayerStateFile)) {
        $props = Get-ItemProperty -Path $envKey -ErrorAction SilentlyContinue
        $original = @{}
        foreach ($n in $names) {
            $exists = $props -and (@($props.PSObject.Properties.Name) -contains $n)
            $original[$n] = if ($exists) { [string]$props.$n } else { $null }
        }
        $winhttpText = (& netsh.exe winhttp show proxy 2>&1 | Out-String)
        # 只把带实际 Proxy Server(s) 字段的输出视为“已有代理”；直连提示可能随系统语言变化。
        $winhttpHasProxy = [bool]($winhttpText -match '(?im)^\s*(Proxy Server\(s\)|代理服务器)\s*[:：]')
        $snapshot = [pscustomobject]@{
            takenAt = (Get-Date).ToString('o')
            userEnv = $original
            winhttpWasDirect = (-not $winhttpHasProxy)
            winhttpWasAlreadyLocal = [bool]($winhttpText -match '127\.0\.0\.1:7897')
        }
        $snapshot | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $proxyLayerStateFile -Encoding UTF8
    }
    foreach ($n in @('HTTP_PROXY','HTTPS_PROXY','ALL_PROXY')) {
        Set-ItemProperty -Path $envKey -Name $n -Value $proxyUrl -Type String
        Set-Item -Path ('Env:' + $n) -Value $proxyUrl
    }
    Set-ItemProperty -Path $envKey -Name 'NO_PROXY' -Value $noProxy -Type String
    Set-Item -Path 'Env:NO_PROXY' -Value $noProxy
    # Notify Explorer and other top-level windows so newly launched children inherit the new block.
    if (-not ('GptNetFix.EnvBroadcast' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace GptNetFix {
    public static class EnvBroadcast {
        [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
        public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
    }
}
'@
    }
    $result = [UIntPtr]::Zero
    [void][GptNetFix.EnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 3000, [ref]$result)
    $snapNow = Get-Content -LiteralPath $proxyLayerStateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($snapNow.winhttpWasDirect -or $snapNow.winhttpWasAlreadyLocal) {
        $netshOut = (& netsh.exe winhttp set proxy ("proxy-server=127.0.0.1:7897") ("bypass-list=$bypass") 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) { Write-Log ('WinHTTP proxy set warning (exit ' + $LASTEXITCODE + '): ' + $netshOut.Trim()) }
    } else {
        Write-Log 'WinHTTP had a custom non-local proxy; left it unchanged and using user environment layer only.'
    }
    Write-Log 'Set user HTTP_PROXY/HTTPS_PROXY/ALL_PROXY/NO_PROXY to 127.0.0.1:7897; broadcast WM_SETTINGCHANGE.'
}

function Restore-ProxyEnvironment {
    if (-not (Test-Path -LiteralPath $proxyLayerStateFile)) {
        Write-Log 'No saved proxy environment backup; leave HKCU Environment and WinHTTP unchanged.'
        return
    }
    try {
        $snap = Get-Content -LiteralPath $proxyLayerStateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $envKey = 'HKCU:\Environment'
        foreach ($n in @('HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY')) {
            $exists = @($snap.userEnv.PSObject.Properties.Name) -contains $n
            $val = if ($exists) { [string]$snap.userEnv.$n } else { $null }
            if ($exists -and $null -ne $val -and $val.Length -gt 0) {
                Set-ItemProperty -Path $envKey -Name $n -Value $val -Type String
            } else {
                Remove-ItemProperty -Path $envKey -Name $n -ErrorAction SilentlyContinue
            }
            Remove-Item -Path ('Env:' + $n) -ErrorAction SilentlyContinue
        }
        if (-not ('GptNetFix.EnvBroadcast' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace GptNetFix {
    public static class EnvBroadcast {
        [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
        public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
    }
}
'@
        }
        $result = [UIntPtr]::Zero
        [void][GptNetFix.EnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 3000, [ref]$result)
        if ($snap.winhttpWasDirect -and -not $snap.winhttpWasAlreadyLocal) {
            $resetOut = (& netsh.exe winhttp reset proxy 2>&1 | Out-String)
            if ($LASTEXITCODE -ne 0) { Write-Log ('WinHTTP reset warning: ' + $resetOut.Trim()) }
            else { Write-Log 'WinHTTP proxy restored to Direct access.' }
        } else {
            Write-Log 'WinHTTP was already using local proxy or a custom setting; left unchanged.'
        }
        Remove-Item -LiteralPath $proxyLayerStateFile -Force -ErrorAction SilentlyContinue
        Write-Log 'Restored HKCU Environment proxy variables from saved snapshot.'
    } catch {
        Write-Log ('Restore proxy environment warning: ' + $_.Exception.Message)
    }
}

function Invoke-Enable {
    Write-Log 'Enable requested.'
    try {
        $mh = Get-Process -Name 'verge-mihomo' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $mh) { Write-Log 'Enable failed: Clash core (verge-mihomo) is not running.'; return 3 }
        $cfg = Get-ClashConfig
        if (-not $cfg) { Write-Log 'Enable failed: Clash controller pipe did not respond.'; return 4 }
        $port = @(Get-NetTCPConnection -State Listen -LocalPort 7897 -ErrorAction SilentlyContinue)
        if ($port.Count -eq 0) { Write-Log 'Enable failed: Clash mixed-port 7897 is not listening.'; return 4 }
        # 不改 Clash 模式、节点、TUN，也不改 Windows 系统代理。
        # 其他软件继续正常走 Clash Verge 的规则+系统代理。只给 ChatGPT/Skydive
        # 增加用户级代理环境 + WinHTTP，并让 ProxyBridge 接管能捕获的 TCP/UDP。
        $cfg2 = Get-ClashConfig
        if (-not $cfg2 -or [string]$cfg2.mode -ne 'rule' -or -not $cfg2.tun -or [bool]$cfg2.tun.enable) {
            Write-Log 'Enable failed: Clash must already be in rule mode with TUN off. GptNetFix will not modify Clash or system proxy settings.'
            return 5
        }
        $inet = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        $proxyWasOn = if ([int](Get-ItemProperty -Path $inet -ErrorAction SilentlyContinue).ProxyEnable -eq 1) { '1' } else { '0' }
        Write-Log ('Network snapshot: Clash mode=rule; TUN=false; Windows ProxyEnable=' + $proxyWasOn + ' (will not be changed).')
        [void](Ensure-CleanDns)
        Set-ProxyEnvironment
        Stop-AllEngines
        if (-not (Start-ProxyEngine)) {
            Write-Log 'Enable failed: ProxyBridge four-rule engine did not start.'
            Restore-ProxyEnvironment
            return 6
        }
        # 再核对一次最终状态，防止用户或其它程序同时修改。
        $final = Get-ClashConfig
        $proxyNow = [int](Get-ItemProperty -Path $inet -ErrorAction SilentlyContinue).ProxyEnable
        if (-not $final -or [string]$final.mode -ne 'rule' -or -not $final.tun -or [bool]$final.tun.enable -or -not (Test-EngineEnabled)) {
            Write-Log 'Enable failed: final state verification failed.'
            Stop-AllEngines
            Restore-ProxyEnvironment
            return 6
        }
        [IO.File]::WriteAllText($tunStateFile, ('engine=1;preserveProxy=1;proxyWasOn=' + $proxyWasOn), [Text.Encoding]::ASCII)
        Write-Log ('GptNetFix enabled: Clash mode=rule; TUN=false; Windows system proxy untouched (ProxyEnable=' + $proxyNow + '); four-process ProxyBridge engine PID=' + ((Get-OurEngineProcesses | Select-Object -First 1).ProcessId) + '; user HTTP(S)_PROXY + WinHTTP configured; clean DNS ready. No tray icon.')
        [void](Restart-DesktopApps)
        return 0
    } catch {
        Write-Log ('Enable fatal: ' + $_.Exception.Message)
        return 99
    }
}

function Invoke-Disable {
    Write-Log 'Disable requested.'
    try {
        Stop-AllEngines
        Restore-ProxyEnvironment
        Remove-Item -LiteralPath $tunStateFile -Force -ErrorAction SilentlyContinue
        Write-Log 'GptNetFix disabled: forwarding engine stopped; HKCU Environment/WinHTTP restored; Windows system proxy and Clash were never modified; no tray icon, no resident process.'
        return 0
    } catch {
        Write-Log ('Disable fatal: ' + $_.Exception.Message)
        return 99
    }
}

switch ($Action) {
    'Enable'  { $code = Invoke-Enable;  exit $code }
    'Disable' { $code = Invoke-Disable; exit $code }
    'Status'  {
        $active = ((Test-Path -LiteralPath $tunStateFile) -and (Test-EngineEnabled))
        if ($active) { Write-Output 'Enabled'; exit 0 } else { Write-Output 'Disabled'; exit 1 }
    }
}
