# ============================================================
# Creates a shortcut to launch spotify-auto-restarter.ps1
# Run this once. Afterward, right-click the resulting shortcut
# on your Desktop and choose "Pin to taskbar" (or drag it onto
# the taskbar if that option isn't in the menu on your Windows
# version).
# ============================================================

# ---- CONFIG: set this to the actual full path of your script ----
$scriptPath = "C:\Users\...\spotify-auto-restarter.ps1"
# -------------------------------------------------------------

if (-not (Test-Path $scriptPath)) {
    Write-Host "ERROR: Could not find script at: $scriptPath" -ForegroundColor Red
    Write-Host "Edit `$scriptPath at the top of this file to the correct location." -ForegroundColor Red
    return
}

$shortcutPath = "$env:USERPROFILE\Desktop\Spotify Auto-Restarter.lnk"
$powershellPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $powershellPath
$shortcut.Arguments = "-NoExit -ExecutionPolicy Bypass -File `"$scriptPath`""
$shortcut.WorkingDirectory = Split-Path $scriptPath
$shortcut.IconLocation = "$powershellPath,0"
$shortcut.Description = "Spotify Auto-Restarter"
$shortcut.Save()

Write-Host "Shortcut created at: $shortcutPath" -ForegroundColor Green
Write-Host "Right-click it and choose 'Pin to taskbar' (or drag it onto the taskbar)." -ForegroundColor Green
