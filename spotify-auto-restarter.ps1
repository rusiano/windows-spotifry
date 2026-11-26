# ============================================================
# Spotify Auto-Restarter
# Watches Spotify's window title. Normally it looks like:
#     Artist - Track Name
# If the title ever has NO " - " separator (just a single
# string, no artist/track split), that's treated as the signal
# to kill and relaunch Spotify.
# ============================================================

# ---- CONFIG ----
# How often to check Spotify's title. Fractional values work too
# (e.g. 0.5 for twice a second). Going much below ~0.2-0.3 starts
# using noticeably more CPU for little practical benefit.
$checkIntervalSeconds = 0.5
$restartDelaySeconds = 2

# After relaunching Spotify, send the Play/Pause media key to
# resume playback automatically.
$sendPlayAfterRestart = $true

# How long to wait after launching Spotify before sending the
# play key, so the app has time to finish loading.
$playKeyDelaySeconds = 6

# If Spotify isn't running when the script starts, launch it
# automatically (without starting playback).
$launchOnStartupIfNotRunning = $true

# How long to wait after a startup launch before the main loop
# begins checking titles, so Spotify has time to open.
$startupLaunchWaitSeconds = 8

# When this script stops (Ctrl+C or the window is closed), also
# close Spotify.
$killSpotifyOnScriptExit = $true

# Fallback path, only used if we never manage to detect the real
# one from the running process. Usually not needed.
$fallbackSpotifyExePath = "$env:APPDATA\Spotify\Spotify.exe"

# Titles that should NEVER trigger a restart, even though they
# have no " - " separator. Exact match, case-insensitive.
$ignoredTitles = @(
    "Spotify Free",
    "Spotify Premium",
    "Spotify"
)
# ---- END CONFIG ----

# Lets us simulate the global "Play/Pause" media key
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class MediaKeySimulator {
    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
}
"@

function Send-PlayPauseKey {
    $VK_MEDIA_PLAY_PAUSE = 0xB3
    $KEYEVENTF_KEYUP = 0x0002
    [MediaKeySimulator]::keybd_event($VK_MEDIA_PLAY_PAUSE, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 100
    [MediaKeySimulator]::keybd_event($VK_MEDIA_PLAY_PAUSE, 0, $KEYEVENTF_KEYUP, [UIntPtr]::Zero)
}

function Stop-SpotifyProcesses {
    # taskkill /T kills the whole process tree (main window + all
    # helper/renderer processes) and tends to succeed in cases
    # where Stop-Process hits "Access is denied".
    $result = taskkill /F /IM Spotify.exe /T 2>&1
    $taskkillFailed = ($LASTEXITCODE -ne 0)

    if ($taskkillFailed) {
        Write-Host "$(Get-Date -Format T) - taskkill reported: $result" -ForegroundColor Yellow
        Write-Host "$(Get-Date -Format T) - Falling back to Stop-Process..." -ForegroundColor Yellow
        try {
            Get-Process -Name "Spotify" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction Stop
        } catch {
            Write-Host "$(Get-Date -Format T) - Stop-Process also failed: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "$(Get-Date -Format T) - Try running this script from an elevated (Administrator) PowerShell." -ForegroundColor Red
        }
    }

    # Give any remaining handles a moment to release
    Start-Sleep -Milliseconds 500
}

function Start-Spotify {
    param([string]$DetectedPath)

    # Microsoft Store installs live under WindowsApps, which is
    # locked down — you can't launch the exe directly. Instead,
    # find its AUMID (via Get-StartApps) and launch through that.
    if ($DetectedPath -and ($DetectedPath -match "WindowsApps")) {
        $app = Get-StartApps | Where-Object { $_.Name -like "*Spotify*" } | Select-Object -First 1
        if ($app) {
            Start-Process "shell:AppsFolder\$($app.AppID)"
            return $true
        }
        Write-Host "$(Get-Date -Format T) - Store version detected but couldn't find its AUMID via Get-StartApps." -ForegroundColor Red
        return $false
    }

    # Regular (non-Store) install: launch the exe directly.
    if ($DetectedPath -and (Test-Path $DetectedPath)) {
        Start-Process $DetectedPath
        return $true
    }

    return $false
}

Write-Host "Spotify Auto-Restarter running. Press Ctrl+C to stop.`n" -ForegroundColor Cyan

$lastTitle = $null
$spotifyExePath = $null

if ($killSpotifyOnScriptExit) {
    # Covers the window being closed via the X button. PowerShell
    # doesn't run 'finally' blocks or its Exiting event in that case,
    # so we ask Windows directly to notify us when the console is
    # closing (it gives us a few seconds), and run taskkill from C#.
    # Ctrl+C is left alone here; the 'finally' block below handles it.
    Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class ConsoleCloseHandler {
    private delegate bool HandlerRoutine(int ctrlType);
    [DllImport("kernel32.dll")]
    private static extern bool SetConsoleCtrlHandler(HandlerRoutine handler, bool add);
    private static HandlerRoutine _handler; // keeps the callback alive
    public static void Register() {
        if (_handler != null) return;
        _handler = OnCtrl;
        SetConsoleCtrlHandler(_handler, true);
    }
    private static bool OnCtrl(int ctrlType) {
        const int CTRL_CLOSE_EVENT = 2;
        if (ctrlType == CTRL_CLOSE_EVENT) {
            try {
                var psi = new ProcessStartInfo("taskkill", "/F /IM Spotify.exe /T");
                psi.CreateNoWindow = true;
                psi.UseShellExecute = false;
                using (var p = Process.Start(psi)) { p.WaitForExit(4000); }
            } catch { }
        }
        return false; // let Windows/PowerShell continue as normal
    }
}
"@
    [ConsoleCloseHandler]::Register()
}

if ($launchOnStartupIfNotRunning) {
    $alreadyRunning = Get-Process -Name "Spotify" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $alreadyRunning) {
        Write-Host "$(Get-Date -Format T) - Spotify isn't running. Launching it now (music will not auto-play)..." -ForegroundColor Cyan

        # Prefer the Store app if it's registered; otherwise fall
        # back to the regular install path.
        $app = Get-StartApps | Where-Object { $_.Name -like "*Spotify*" } | Select-Object -First 1
        if ($app) {
            Start-Process "shell:AppsFolder\$($app.AppID)"
            Write-Host "$(Get-Date -Format T) - Launched via Store app." -ForegroundColor Cyan
        } elseif (Test-Path $fallbackSpotifyExePath) {
            Start-Process $fallbackSpotifyExePath
            Write-Host "$(Get-Date -Format T) - Launched via: $fallbackSpotifyExePath" -ForegroundColor Cyan
        } else {
            Write-Host "$(Get-Date -Format T) - Could not find Spotify to launch automatically. Please start it manually." -ForegroundColor Red
        }

        Start-Sleep -Seconds $startupLaunchWaitSeconds
    }
}

try {
    while ($true) {
        $proc = Get-Process -Name "Spotify" -ErrorAction SilentlyContinue |
                Where-Object { $_.MainWindowTitle -ne "" } |
                Select-Object -First 1

        if ($proc) {
            $title = $proc.MainWindowTitle

            # Remember the real exe path while Spotify is running, so we
            # know exactly where to relaunch it from later.
            if ($proc.Path) {
                $spotifyExePath = $proc.Path
            }

            if ($title -ne $lastTitle) {
                Write-Host "$(Get-Date -Format T) - $title"
                $lastTitle = $title
            }

            # Trigger condition: title has no " - " separator at all,
            # and isn't on the ignore list
            if (($title -notmatch " - ") -and ($ignoredTitles -notcontains $title)) {
                Write-Host "$(Get-Date -Format T) - No dash in title ('$title'). Restarting Spotify..." -ForegroundColor Red

                Stop-SpotifyProcesses
                Start-Sleep -Seconds $restartDelaySeconds

                $pathToUse = $spotifyExePath
                if (-not $pathToUse -or (-not (Test-Path $pathToUse) -and $pathToUse -notmatch "WindowsApps")) {
                    $pathToUse = $fallbackSpotifyExePath
                }

                if (Start-Spotify -DetectedPath $pathToUse) {
                    Write-Host "$(Get-Date -Format T) - Spotify relaunched." -ForegroundColor Green

                    if ($sendPlayAfterRestart) {
                        Write-Host "$(Get-Date -Format T) - Waiting $playKeyDelaySeconds s before sending Play..." -ForegroundColor Green
                        Start-Sleep -Seconds $playKeyDelaySeconds
                        Send-PlayPauseKey
                        Write-Host "$(Get-Date -Format T) - Sent Play/Pause key." -ForegroundColor Green
                    }
                } else {
                    Write-Host "$(Get-Date -Format T) - Could not relaunch Spotify. Detected path was: '$spotifyExePath'." -ForegroundColor Red
                    Write-Host "$(Get-Date -Format T) - Try launching Spotify normally first so the script can learn its path." -ForegroundColor Red
                }

                Start-Sleep -Seconds 5
                $lastTitle = $null
            }
        }

        Start-Sleep -Seconds $checkIntervalSeconds
    }
} finally {
    if ($killSpotifyOnScriptExit) {
        Write-Host "`n$(Get-Date -Format T) - Script stopping, closing Spotify..." -ForegroundColor Cyan
        Stop-SpotifyProcesses
    }
}
