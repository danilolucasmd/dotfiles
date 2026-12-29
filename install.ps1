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

# herdr, from its own installer. It reads its config from this repo; its state stays in %APPDATA%\herdr.
if (-not (Get-Command herdr -ErrorAction SilentlyContinue) -and -not (Test-Path "$HOME\.herdr\packages\standalone\releases\*\herdr.exe")) {
    powershell -NoProfile -ExecutionPolicy Bypass -Command 'irm https://herdr.dev/install.ps1 | iex'
    if ($LASTEXITCODE) { throw 'The herdr installer failed.' }
}
[Environment]::SetEnvironmentVariable('HERDR_CONFIG_PATH', (Join-Path $PSScriptRoot 'herdr\config.toml'), 'User')

# nvim: the tools its config runs, Neovim itself, and the config folder.
function Add-UserPath($dir) {
    $path = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($path -split ';') -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', $path.TrimEnd(';') + ";$dir", 'User')
    }
}
$packages = 'BurntSushi.ripgrep.MSVC', 'sharkdp.fd', 'tree-sitter.tree-sitter-cli', 'MartinStorsjo.LLVM-MinGW.UCRT',
    'OpenJS.NodeJS', 'LuaLS.lua-language-server', 'JohnnyMorganz.StyLua', 'mvdan.shfmt', 'BiomeJS.Biome'
foreach ($id in $packages) {
    if (-not (Test-Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\${id}_*")) {
        winget install --id $id -e --source winget --scope user --silent --accept-package-agreements --accept-source-agreements
    }
}
# The winget package is an installer that needs admin, so use the release zip.
$nvimVersion = 'v0.13.0'
$nvimHash = '9d740f043722c2c400d36d8ca3fd2e56b8b4438c2dc52e4070111a91194537b8'
$programs = "$env:LOCALAPPDATA\Programs"
if (-not (Test-Path "$programs\nvim-win64\bin\nvim.exe")) {
    $zip = "$env:TEMP\nvim-win64.zip"
    [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest "https://github.com/neovim/neovim/releases/download/$nvimVersion/nvim-win64.zip" -OutFile $zip -UseBasicParsing
    if ((Get-FileHash $zip).Hash -ne $nvimHash) { throw 'The Neovim download does not match its hash.' }
    Expand-Archive $zip $programs -Force
    Remove-Item $zip
}
Add-UserPath "$programs\nvim-win64\bin"
Add-UserPath "$env:APPDATA\npm"
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not (Test-Path "$env:APPDATA\npm\vtsls.cmd") -or -not (Test-Path "$env:APPDATA\npm\tailwindcss-language-server.cmd")) {
    npm.cmd install -g --prefix "$env:APPDATA\npm" '@vtsls/language-server' '@tailwindcss/language-server'
}
$config = "$env:LOCALAPPDATA\nvim"
if (-not (Test-Path $config)) {
    [void](New-Item -ItemType Junction -Path $config -Target (Join-Path $PSScriptRoot 'nvim'))
} elseif ((Get-Item $config).Target -ne (Join-Path $PSScriptRoot 'nvim')) {
    Write-Host "$config already exists and was left alone. Move it away and run this again to use the one here."
}

# Taskbar: small, on the top edge, aligned left, no task view button, windows from every desktop.
$explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
$taskbar = @{ TaskbarLocation = 1; TaskbarSize = 1; TaskbarAl = 0; ShowTaskViewButton = 0; VirtualDesktopTaskbarFilter = 0 }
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
# While an admin window has focus the keymaps get no keys, and the built-in
# Win+number would open a taskbar app on some other workspace.
if ((Get-ItemProperty "$explorer\Advanced").DisabledHotkeys -ne '1234567890') {
    Set-ItemProperty "$explorer\Advanced" DisabledHotkeys '1234567890' -Type String
    $changed = $true
}
# Windows starts Explorer again by itself.
if ($changed) { Stop-Process -Name explorer -Force }

# JetBrainsMono Nerd Font, for this user only. Its winget package needs admin.
$fontVersion = 'v3.5.1'
$fontHash = '04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf'
$fonts = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
if (-not (Test-Path "$fonts\JetBrainsMonoNerdFont-Regular.ttf")) {
    $archive = "$env:TEMP\JetBrainsMono.tar.xz"
    $unpacked = "$env:TEMP\JetBrainsMonoNerdFont"
    [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest "https://github.com/ryanoasis/nerd-fonts/releases/download/$fontVersion/JetBrainsMono.tar.xz" -OutFile $archive -UseBasicParsing
    if ((Get-FileHash $archive).Hash -ne $fontHash) { throw 'The font download does not match its hash.' }
    [void](New-Item -ItemType Directory -Force $unpacked, $fonts)
    & "$env:WINDIR\System32\tar.exe" -xf $archive -C $unpacked
    if ($LASTEXITCODE) { throw 'The font archive could not be unpacked.' }
    $gdi = Add-Type -Name Gdi -Namespace Fonts -PassThru -MemberDefinition '[DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResource(string path);'
    $registry = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
    if (-not (Test-Path $registry)) { [void](New-Item $registry) }
    foreach ($font in Get-ChildItem $unpacked -Filter 'JetBrainsMonoNerdFont-*.ttf') {
        Copy-Item $font.FullName $fonts -Force
        Set-ItemProperty $registry "$($font.BaseName) (TrueType)" "$fonts\$($font.Name)"
        [void]$gdi::AddFontResource("$fonts\$($font.Name)")
    }
    Remove-Item $archive, $unpacked -Recurse
}

# Windows Terminal: focus mode (no tabs, no title bar), font and background.
$terminal = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
if (Test-Path $terminal) {
    $old = [IO.File]::ReadAllText($terminal)
    if ($old -match '"launchMode"\s*:') {
        $new = $old -replace '("launchMode"\s*:\s*)"[^"]*"', '$1"focus"'
    } else {
        $new = ([regex]'\{').Replace($old, "{`n    `"launchMode`": `"focus`",", 1)
    }
    $defaults = [ordered]@{ font = '{ "face": "JetBrainsMono Nerd Font", "size": 9 }'; background = '"#2C292F"' }
    foreach ($key in $defaults.Keys) {
        if ($new -match "`"defaults`"\s*:\s*\{(?:[^{}]|\{[^{}]*\})*`"$key`"\s*:") { continue }
        $entry = "`"$key`": $($defaults[$key])"
        if ($new -match '"defaults"\s*:\s*\{\s*\}') {
            $new = $new -replace '("defaults"\s*:\s*\{)\s*\}', "`$1 $entry }"
        } else {
            $new = $new -replace '("defaults"\s*:\s*\{)', "`$1 $entry,"
        }
    }
    if ($new -ne $old) { [IO.File]::WriteAllText($terminal, $new) }
} else {
    Write-Host 'Open Windows Terminal once, then run this again to set it up.'
}

Start-Process $link
Write-Host 'Keymaps are running and will start at login.'
Write-Host 'For super+L, run enable-super-l.ps1 once (asks for admin).'
