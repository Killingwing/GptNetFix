#requires -Version 5.1
$ErrorActionPreference = 'Continue'
$engineDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$engineScript = Join-Path $engineDir 'GptNetFix.ps1'
$stateDir = Join-Path $env:LOCALAPPDATA 'GptNetFix'
$log = Join-Path $stateDir 'install.log'
function Write-UninstallLog([string]$text) {
    try { [IO.File]::AppendAllText($log, ('[{0}] {1}{2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text, [Environment]::NewLine), [Text.UTF8Encoding]::new($false)) } catch {}
}
try {
    Write-UninstallLog 'UninstallTasks start.'
    Get-Process -Name 'GptNetFix' -ErrorAction SilentlyContinue | ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue } catch {} }
    if (Test-Path -LiteralPath $engineScript) {
        & powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File $engineScript -Action Disable | Out-Null
        Write-UninstallLog ('Disable exit=' + $LASTEXITCODE)
    } else {
        Get-Process -Name 'ProxyBridge_CLI','ProxyBridge' -ErrorAction SilentlyContinue | ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue } catch {} }
        $svc = Get-Service -Name 'ProxyBridgeSvc' -ErrorAction SilentlyContinue
        if ($svc -and $svc.Status -ne 'Stopped') { try { Stop-Service -Name 'ProxyBridgeSvc' -Force -ErrorAction SilentlyContinue } catch {} }
    }
    foreach ($tn in @('GptNetFixUI','gptNetFix','SkydiveGuard-Watch','SkydiveGuard-Launch')) {
        try {
            $t = Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue
            if ($t) { Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue; Write-UninstallLog ('Removed task ' + $tn) }
        } catch {}
    }
    # Clean any bundled dependency shortcut left on desktop/Start Menu.
    foreach ($lnk in @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'ProxyBridge.lnk'), (Join-Path $env:PUBLIC 'Desktop\ProxyBridge.lnk'))) {
        try { if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue } } catch {}
    }
    foreach ($dir in @((Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\ProxyBridge'), (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\ProxyBridge'))) {
        try { if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue } } catch {}
    }
    # Remove our clean-DNS block from the Windows hosts file and flush resolver cache.
    try {
        $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
        $raw = [IO.File]::ReadAllText($hostsPath)
        $clean = [regex]::Replace($raw, '(?s)\r?\n?# >>> SkydiveGuard clean DNS >>>.*?# <<< SkydiveGuard clean DNS <<<\r?\n?', '')
        if ($raw -ne $clean) {
            [IO.File]::WriteAllText($hostsPath, $clean, [Text.Encoding]::ASCII)
            & ipconfig.exe /flushdns | Out-Null
            Write-UninstallLog 'Removed clean DNS block from hosts.'
        }
    } catch { Write-UninstallLog ('hosts cleanup failed: ' + $_.Exception.Message) }
    # Remove the bundled ProxyBridge dependency (NSIS uninstaller, silent).
    $pbUninst = Join-Path $env:ProgramFiles 'ProxyBridge\uninst.exe'
    if (Test-Path -LiteralPath $pbUninst) {
        try {
            Write-UninstallLog 'Launching ProxyBridge uninstaller.'
            Start-Process -FilePath $pbUninst -ArgumentList '/S' -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue
            Write-UninstallLog 'ProxyBridge uninstaller returned.'
        } catch { Write-UninstallLog ('ProxyBridge uninstall failed: ' + $_.Exception.Message) }
    }
    Write-UninstallLog 'UninstallTasks complete.'
} catch {
    Write-UninstallLog ('UninstallTasks fatal: ' + $_.Exception.Message)
}
exit 0
