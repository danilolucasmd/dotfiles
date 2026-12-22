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

Start-Process $link
Write-Host 'Keymaps are running and will start at login.'
Write-Host 'For super+L, run enable-super-l.ps1 once (asks for admin).'
