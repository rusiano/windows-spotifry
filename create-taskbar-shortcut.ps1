# ============================================================
# Creates a shortcut to launch spotiFRY.ps1
# Run this once. Afterward, right-click the resulting shortcut
# on your Desktop and choose "Pin to taskbar" (or drag it onto
# the taskbar if that option isn't in the menu on your Windows
# version).
# ============================================================

# ---- CONFIG: set this to the actual full path of your script ----
$scriptPath = "C:\Users\mruss\Scripts\Spotify Auto-Restarter\spotiFRY.ps1"
# -------------------------------------------------------------

if (-not (Test-Path $scriptPath)) {
    Write-Host "ERROR: Could not find script at: $scriptPath" -ForegroundColor Red
    Write-Host "Edit `$scriptPath at the top of this file to the correct location." -ForegroundColor Red
    return
}

$shortcutPath = "$env:USERPROFILE\Desktop\spotiFRY.lnk"
$powershellPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$iconPath = Join-Path (Split-Path $scriptPath) "spotiFRY.ico"

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $powershellPath
$shortcut.Arguments = "-NoExit -ExecutionPolicy Bypass -File `"$scriptPath`""
$shortcut.WorkingDirectory = Split-Path $scriptPath
if (Test-Path $iconPath) {
    $shortcut.IconLocation = "$iconPath,0"
} else {
    $shortcut.IconLocation = "$powershellPath,0"
}
$shortcut.Description = "spotiFRY"
$shortcut.Save()

Write-Host "Shortcut created at: $shortcutPath" -ForegroundColor Green
Write-Host "Right-click it and choose 'Pin to taskbar' (or drag it onto the taskbar)." -ForegroundColor Green
