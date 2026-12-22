# Frees Win+L so super+L can focus the window to the right.
#
# Windows handles Win+L before any program can see it. The only way to get the
# key back is the DisableLockWorkstation policy, which also turns off every
# other way to lock. So this registers a task, "dotfiles-lock", that lifts the
# policy, locks, and puts it back; super+Escape runs it.
#
# The task runs elevated because the policy key is admin-only. It calls only
# Windows' own programs, never a script from this repo: a file that anything
# could edit must not run as admin.
#
# Undo with: enable-super-l.ps1 -Undo
param([switch]$Undo)
$ErrorActionPreference = 'Stop'

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Undo) { $arguments += ' -Undo' }
    $run = Start-Process powershell.exe -Verb RunAs -ArgumentList $arguments -Wait -PassThru
    if ($run.ExitCode -ne 0) { throw "Setup failed with exit code $($run.ExitCode)." }
    return
}

$task = 'dotfiles-lock'
$key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System'
$sys = "$env:SystemRoot\System32"

if ($Undo) {
    & "$sys\reg.exe" add $key /v DisableLockWorkstation /t REG_DWORD /d 0 /f | Out-Null
    if ($LASTEXITCODE -ne 0) { exit 1 }
    if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $task -Confirm:$false
    }
    exit 0
}

# conhost --headless keeps the console windows from flashing up. The ping is a
# two second wait: locking is asynchronous, and restoring the policy too soon
# would cancel it.
$actions = @(
    "reg.exe add $key /v DisableLockWorkstation /t REG_DWORD /d 0 /f"
    'rundll32.exe user32.dll,LockWorkStation'
    'ping.exe -n 3 127.0.0.1'
    "reg.exe add $key /v DisableLockWorkstation /t REG_DWORD /d 1 /f"
) | ForEach-Object { New-ScheduledTaskAction -Execute "$sys\conhost.exe" -Argument "--headless $sys\$_" }
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$as = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $task -Action $actions -Principal $as -Settings $settings -Force | Out-Null

# Last, so a failure above never leaves the machine unable to lock.
& "$sys\reg.exe" add $key /v DisableLockWorkstation /t REG_DWORD /d 1 /f | Out-Null
exit $LASTEXITCODE
