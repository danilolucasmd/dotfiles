# Sets up this branch on a Windows machine. Safe to re-run, needs no admin.
$ErrorActionPreference = 'Stop'

$ahk = "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe", "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe"
if (-not ($ahk | Where-Object { Test-Path $_ })) {
    winget install --id AutoHotkey.AutoHotkey -e --source winget --silent --accept-package-agreements --accept-source-agreements
}
$exe = $ahk | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $exe) { throw 'AutoHotkey v2 was not found after installing it.' }

# Start at login, straight from this repo: an edit here is live after a reload.
$script = Join-Path $PSScriptRoot 'autohotkey\keymaps.ahk'
$link = Join-Path ([Environment]::GetFolderPath('Startup')) 'keymaps.lnk'
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$shortcut.TargetPath = $exe
$shortcut.Arguments = "`"$script`""
$shortcut.WorkingDirectory = Split-Path $script
$shortcut.Save()

# herdr reads its config from this repo too. Its state stays in %APPDATA%\herdr.
[Environment]::SetEnvironmentVariable('HERDR_CONFIG_PATH', (Join-Path $PSScriptRoot 'herdr\config.toml'), 'User')

# Taskbar: small, on the top edge, aligned left, no task view button.
$explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
$taskbar = @{ TaskbarLocation = 1; TaskbarSize = 1; TaskbarAl = 0; ShowTaskViewButton = 0 }
$changed = $false
foreach ($name in $taskbar.Keys) {
    if ((Get-ItemProperty "$explorer\Advanced").$name -ne $taskbar[$name]) {
        Set-ItemProperty "$explorer\Advanced" $name $taskbar[$name] -Type DWord
        $changed = $true
    }
}
# Explorer keeps the edge here too, in byte 12: 1 is top, 3 is bottom.
$rects = (Get-ItemProperty "$explorer\StuckRects3" -ErrorAction SilentlyContinue).Settings
if ($rects -and $rects[12] -ne 1) {
    $rects[12] = 1
    Set-ItemProperty "$explorer\StuckRects3" Settings $rects -Type Binary
    $changed = $true
}
# Windows starts Explorer again by itself.
if ($changed) { Stop-Process -Name explorer -Force }

# Windows Terminal opens in focus mode: no tabs, no title bar.
$terminal = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
if (Test-Path $terminal) {
    $old = [IO.File]::ReadAllText($terminal)
    if ($old -match '"launchMode"\s*:') {
        $new = $old -replace '("launchMode"\s*:\s*)"[^"]*"', '$1"focus"'
    } else {
        $new = ([regex]'\{').Replace($old, "{`n    `"launchMode`": `"focus`",", 1)
    }
    if ($new -ne $old) { [IO.File]::WriteAllText($terminal, $new) }
} else {
    Write-Host 'Open Windows Terminal once, then run this again to set its focus mode.'
}

Start-Process $link
Write-Host 'Keymaps are running and will start at login.'
Write-Host 'For super+L, run enable-super-l.ps1 once (asks for admin).'
