#requires -Version 5.1
$ErrorActionPreference = 'Continue'
$engineDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$appDir = Split-Path -Parent $engineDir
$exePath = Join-Path $appDir 'GptNetFix.exe'
$engineScript = Join-Path $engineDir 'GptNetFix.ps1'
$stateDir = Join-Path $env:LOCALAPPDATA 'GptNetFix'
New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
$log = Join-Path $stateDir 'install.log'
function Write-InstallLog([string]$text) {
    try { [IO.File]::AppendAllText($log, ('[{0}] {1}{2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text, [Environment]::NewLine), [Text.UTF8Encoding]::new($false)) } catch {}
}

try {
    Write-InstallLog ('InstallTasks start: appDir=' + $appDir)
    # Retire old development tasks and stop any previous engine. No logon/boot watcher remains.
    foreach ($tn in @('gptNetFix','SkydiveGuard-Watch','SkydiveGuard-Launch')) {
        try {
            $old = Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue
            if ($old) { Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue; Write-InstallLog ('Removed old task ' + $tn) }
        } catch {}
    }
    # The bundled ProxyBridge installer adds its own desktop/Start Menu shortcut.
    # GptNetFix should expose exactly one optional desktop icon and one Start Menu entry.
    $pbShortcutDirs = @(
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\ProxyBridge'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\ProxyBridge')
    )
    $pbShortcutFiles = @(
        (Join-Path ([Environment]::GetFolderPath('Desktop')) 'ProxyBridge.lnk'),
        (Join-Path $env:PUBLIC 'Desktop\ProxyBridge.lnk')
    )
    foreach ($dir in $pbShortcutDirs) {
        if (Test-Path -LiteralPath $dir) {
            try {
                $lnk = Join-Path $dir 'ProxyBridge.lnk'
                if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue }
                if (-not (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue }
                Write-InstallLog ('Removed bundled dependency shortcut folder ' + $dir)
            } catch { Write-InstallLog ('Shortcut folder cleanup failed: ' + $_.Exception.Message) }
        }
    }
    foreach ($lnk in $pbShortcutFiles) {
        if (Test-Path -LiteralPath $lnk) {
            try { Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue; Write-InstallLog ('Removed bundled dependency shortcut ' + $lnk) } catch {}
        }
    }
    if (Test-Path -LiteralPath $engineScript) {
        & powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File $engineScript -Action Disable | Out-Null
        Write-InstallLog ('Disable exit=' + $LASTEXITCODE)
    }

    # On-demand UI elevation task. No triggers: nothing runs at startup or in background.
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $action = New-ScheduledTaskAction -Execute $exePath
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName 'GptNetFixUI' -Action $action -Principal $principal -Settings $settings -Description 'GptNetFix: on-demand elevated UI. No triggers, no background process.' -Force | Out-Null
    Write-InstallLog 'Registered GptNetFixUI (0 triggers, highest privileges, on-demand only).'

    # Bundled dependency stays manual/on-demand only. The CLI engine needs no service or tray process.
    $svc = Get-Service -Name 'ProxyBridgeSvc' -ErrorAction SilentlyContinue
    if ($svc) {
        try { Set-Service -Name 'ProxyBridgeSvc' -StartupType Manual -ErrorAction Stop; Write-InstallLog 'ProxyBridgeSvc StartType=Manual' } catch { Write-InstallLog ('Set-Service failed: ' + $_.Exception.Message) }
    }
    # Remove the legacy ProxyBridge GUI auto-start value, if present.
    try { Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'ProxyBridge' -ErrorAction SilentlyContinue } catch {}
    Write-InstallLog 'InstallTasks complete.'
} catch {
    Write-InstallLog ('InstallTasks fatal: ' + $_.Exception.Message)
}
exit 0
