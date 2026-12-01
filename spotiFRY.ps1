# ============================================================
# spotiFRY
# Watches Spotify's window title. Normally it looks like:
#     Artist - Track Name
# If the title ever has NO " - " separator (just a single
# string, no artist/track split) and isn't on the ignore list,
# that's treated as an ad. What happens next depends on $adMode:
#
#   "mute-ad"    (default) Mute Spotify's audio (only Spotify,
#                like its slider in the Windows Volume Mixer)
#                while the ad plays, and unmute it as soon as a
#                song title comes back.
#   "close-open" Kill Spotify, relaunch it, and press Play.
# ============================================================

# ---- CONFIG ----
# What to do when an ad is detected: "mute-ad" or "close-open".
$adMode = "mute-ad"

# How often to check Spotify's title. Fractional values work too
# (e.g. 0.5 for twice a second). Going much below ~0.2-0.3 starts
# using noticeably more CPU for little practical benefit.
$checkIntervalSeconds = 0.5

# -- mute-ad settings --
# Wait this long after a song title reappears before unmuting,
# in case the last bit of the ad is still playing. 0 = instant.
$unmuteDelaySeconds = 0

# -- close-open settings --
# Pause between closing Spotify and opening it again.
$restartDelaySeconds = 2

# After relaunching Spotify, send the Play/Pause media key to
# resume playback automatically.
$sendPlayAfterRestart = $true

# How long to wait after launching Spotify before sending the
# play key, so the app has time to finish loading.
$playKeyDelaySeconds = 6

# -- general settings --
# If Spotify isn't running when the script starts, launch it
# automatically (without starting playback).
$launchOnStartupIfNotRunning = $true

# How long to wait after a startup launch before the main loop
# begins checking titles, so Spotify has time to open.
$startupLaunchWaitSeconds = 8

# When this script stops (Ctrl+C or the window is closed), also
# close Spotify. Spotify is always unmuted first either way.
$killSpotifyOnScriptExit = $true

# Fallback path, only used if we never manage to detect the real
# one from the running process. Usually not needed.
$fallbackSpotifyExePath = "$env:APPDATA\Spotify\Spotify.exe"

# Titles that should NEVER count as an ad, even though they have
# no " - " separator (e.g. Spotify's title while paused). Exact
# match, case-insensitive.
$ignoredTitles = @(
    "Spotify Free",
    "Spotify Premium",
    "Spotify"
)
# ---- END CONFIG ----

$validModes = @("mute-ad", "close-open")
if ($validModes -notcontains $adMode) {
    Write-Host "$(Get-Date -Format T) - Unknown `$adMode '$adMode'. Use one of: $($validModes -join ', ')." -ForegroundColor Red
    return
}

Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace spotiFRY {
    // Simulates the global "Play/Pause" media key.
    public static class MediaKeySimulator {
        [DllImport("user32.dll")]
        public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    }

    // ---- Per-app mute via the Windows Core Audio API ----
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumeratorCom { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int Item(int index, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2 {
        [PreserveSig] int _GetAudioSessionControl();
        [PreserveSig] int _GetSimpleAudioVolume();
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int index, out IAudioSessionControl2 session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2 {
        // IAudioSessionControl (unused slots, kept for vtable order)
        [PreserveSig] int _GetState();
        [PreserveSig] int _GetDisplayName();
        [PreserveSig] int _SetDisplayName();
        [PreserveSig] int _GetIconPath();
        [PreserveSig] int _SetIconPath();
        [PreserveSig] int _GetGroupingParam();
        [PreserveSig] int _SetGroupingParam();
        [PreserveSig] int _RegisterAudioSessionNotification();
        [PreserveSig] int _UnregisterAudioSessionNotification();
        // IAudioSessionControl2
        [PreserveSig] int _GetSessionIdentifier();
        [PreserveSig] int _GetSessionInstanceIdentifier();
        [PreserveSig] int GetProcessId(out uint pid);
    }

    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISimpleAudioVolume {
        [PreserveSig] int _SetMasterVolume();
        [PreserveSig] int _GetMasterVolume();
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid eventContext);
    }

    public static class SpotifyAudio {
        const int eRender = 0;
        const int DEVICE_STATE_ACTIVE = 1;
        const int CLSCTX_ALL = 23;

        static bool IsSpotify(uint pid) {
            if (pid == 0) return false;
            try {
                using (var p = Process.GetProcessById((int)pid)) {
                    return string.Equals(p.ProcessName, "Spotify", StringComparison.OrdinalIgnoreCase);
                }
            } catch { return false; }
        }

        // Mutes/unmutes every audio session owned by a Spotify.exe
        // process, on every active playback device. Returns how many
        // sessions were changed; 0 usually means Spotify hasn't
        // produced any sound yet.
        public static int SetMute(bool mute) {
            int changed = 0;
            try {
                var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom());
                IMMDeviceCollection devices;
                if (enumerator.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, out devices) != 0) return 0;
                int deviceCount;
                devices.GetCount(out deviceCount);
                for (int i = 0; i < deviceCount; i++) {
                    try {
                        IMMDevice device;
                        devices.Item(i, out device);
                        Guid iid = typeof(IAudioSessionManager2).GUID;
                        object o;
                        if (device.Activate(ref iid, CLSCTX_ALL, IntPtr.Zero, out o) != 0) continue;
                        IAudioSessionEnumerator sessions;
                        if (((IAudioSessionManager2)o).GetSessionEnumerator(out sessions) != 0) continue;
                        int sessionCount;
                        sessions.GetCount(out sessionCount);
                        for (int j = 0; j < sessionCount; j++) {
                            try {
                                IAudioSessionControl2 session;
                                sessions.GetSession(j, out session);
                                uint pid;
                                session.GetProcessId(out pid);
                                if (!IsSpotify(pid)) continue;
                                Guid ctx = Guid.Empty;
                                if (((ISimpleAudioVolume)session).SetMute(mute, ref ctx) == 0) changed++;
                            } catch { }
                        }
                    } catch { }
                }
            } catch { }
            return changed;
        }
    }

    // Runs when the console window is closed with the X button.
    // PowerShell doesn't run 'finally' blocks or its Exiting event
    // in that case, so we ask Windows directly to notify us (it
    // gives us a few seconds). Unmutes Spotify and optionally
    // closes it. Ctrl+C is left to the 'finally' block.
    public static class ConsoleCloseHandler {
        delegate bool HandlerRoutine(int ctrlType);
        [DllImport("kernel32.dll")]
        static extern bool SetConsoleCtrlHandler(HandlerRoutine handler, bool add);
        static HandlerRoutine _handler; // keeps the callback alive
        static bool _killSpotify;

        public static void Register(bool killSpotify) {
            _killSpotify = killSpotify;
            if (_handler != null) return;
            _handler = OnCtrl;
            SetConsoleCtrlHandler(_handler, true);
        }

        static bool OnCtrl(int ctrlType) {
            const int CTRL_CLOSE_EVENT = 2;
            if (ctrlType == CTRL_CLOSE_EVENT) {
                try { SpotifyAudio.SetMute(false); } catch { }
                if (_killSpotify) {
                    try {
                        var psi = new ProcessStartInfo("taskkill", "/F /IM Spotify.exe /T");
                        psi.CreateNoWindow = true;
                        psi.UseShellExecute = false;
                        using (var p = Process.Start(psi)) { p.WaitForExit(4000); }
                    } catch { }
                }
            }
            return false; // let Windows/PowerShell continue as normal
        }
    }
}
"@

function Send-PlayPauseKey {
    $VK_MEDIA_PLAY_PAUSE = 0xB3
    $KEYEVENTF_KEYUP = 0x0002
    [spotiFRY.MediaKeySimulator]::keybd_event($VK_MEDIA_PLAY_PAUSE, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 100
    [spotiFRY.MediaKeySimulator]::keybd_event($VK_MEDIA_PLAY_PAUSE, 0, $KEYEVENTF_KEYUP, [UIntPtr]::Zero)
}

function Set-SpotifyMute {
    param([bool]$Mute)
    return [spotiFRY.SpotifyAudio]::SetMute($Mute)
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

function Invoke-CloseOpen {
    param([string]$Title, [string]$DetectedPath)

    Write-Host "$(Get-Date -Format T) - Ad detected ('$Title'). Restarting Spotify..." -ForegroundColor Red

    Stop-SpotifyProcesses
    Start-Sleep -Seconds $restartDelaySeconds

    $pathToUse = $DetectedPath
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
        Write-Host "$(Get-Date -Format T) - Could not relaunch Spotify. Detected path was: '$DetectedPath'." -ForegroundColor Red
        Write-Host "$(Get-Date -Format T) - Try launching Spotify normally first so the script can learn its path." -ForegroundColor Red
    }

    Start-Sleep -Seconds 5
}

Write-Host "spotiFRY running in '$adMode' mode. Press Ctrl+C to stop.`n" -ForegroundColor Cyan

# Always registered: unmutes Spotify (and optionally closes it)
# when the window is closed with X.
[spotiFRY.ConsoleCloseHandler]::Register($killSpotifyOnScriptExit)

# In case a previous run was stopped while an ad was muted.
[void](Set-SpotifyMute $false)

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

$lastTitle = $null
$spotifyExePath = $null
$inAd = $false        # mute-ad: we think an ad is playing
$muteApplied = $false # mute-ad: we actually managed to mute a Spotify session
$isPaused = $false    # the user paused the music (song title -> paused title)

# mute-ad session stats, shown after every ad break.
$songCount = 0
$adCount = 0
$musicSeconds = 0.0
$adSeconds = 0.0
$lastSongTitle = $null  # so resuming the same song after a pause isn't counted again
$lastState = $null      # "song", "ad" or $null (paused/not running) at the previous check
$lastTick = Get-Date

function Write-SessionStats {
    $totalCount = $songCount + $adCount
    $countRatio = 0
    if ($totalCount -gt 0) { $countRatio = [math]::Round(100 * $adCount / $totalCount) }

    $totalSeconds = $musicSeconds + $adSeconds
    $timeRatio = 0
    if ($totalSeconds -gt 0) { $timeRatio = [math]::Round(100 * $adSeconds / $totalSeconds) }

    $musicMin = [math]::Round($musicSeconds / 60, 1)
    $adMin = [math]::Round($adSeconds / 60, 1)

    Write-Host "$(Get-Date -Format T) - Songs: $songCount / Ads: $adCount / Ratio: $countRatio% | Music: $musicMin min / Commercials: $adMin min / Ratio: $timeRatio%" -ForegroundColor Cyan
}

try {
    while ($true) {
        # Credit the time since the last check to whatever was playing
        # then (paused / Spotify closed counts as neither).
        $now = Get-Date
        $elapsed = ($now - $lastTick).TotalSeconds
        $lastTick = $now
        if ($lastState -eq "song") { $musicSeconds += $elapsed }
        elseif ($lastState -eq "ad") { $adSeconds += $elapsed }
        $currentState = $null
        $isNewSong = $false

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

            $isSong = $title -match " - "
            $isAd = (-not $isSong) -and ($ignoredTitles -notcontains $title)

            if ($title -ne $lastTitle) {
                # Songs in white, ads in dark grey, anything else (e.g. paused) default.
                if ($isSong) {
                    Write-Host "$(Get-Date -Format T) - $title" -ForegroundColor White
                } elseif ($isAd) {
                    Write-Host "$(Get-Date -Format T) - $title" -ForegroundColor DarkGray
                } else {
                    Write-Host "$(Get-Date -Format T) - $title"
                }

                # Paused = a song was playing and the title switched to
                # one of the ignored titles (Spotify shows "Spotify
                # Premium"/"Spotify Free" while paused). Requiring a song
                # just before avoids false alarms at startup.
                $wasSong = ($lastTitle -ne $null) -and ($lastTitle -match " - ")
                if ($wasSong -and (-not $isSong) -and (-not $isAd)) {
                    Write-Host "$(Get-Date -Format T) - Music paused." -ForegroundColor Yellow
                    $isPaused = $true
                } elseif ($isSong -and $isPaused) {
                    Write-Host "$(Get-Date -Format T) - Music resumed." -ForegroundColor Green
                    $isPaused = $false
                } elseif ($isAd) {
                    $isPaused = $false
                }

                # Count a song each time a new track starts (not when the
                # same one resumes), and an ad each time the ad title changes.
                # The song is added further down, after the stats line, so
                # the song that ends an ad break belongs to the next round.
                if ($isSong -and ($title -ne $lastSongTitle)) {
                    $isNewSong = $true
                    $lastSongTitle = $title
                } elseif ($isAd) {
                    $adCount++
                }

                $lastTitle = $title
            }

            if ($isSong) { $currentState = "song" }
            elseif ($isAd) { $currentState = "ad" }

            if ($adMode -eq "close-open") {
                if ($isAd) {
                    Invoke-CloseOpen -Title $title -DetectedPath $spotifyExePath
                    $lastTitle = $null
                }
            } else {
                # mute-ad. Ignored titles (e.g. paused) leave the mute
                # state unchanged.
                if ($isAd) {
                    if (-not $inAd) {
                        Write-Host "$(Get-Date -Format T) - Ad detected ('$title'). Muting Spotify..." -ForegroundColor Red
                        $inAd = $true
                        $muteApplied = $false
                    }
                    # Keep trying until it works: Spotify's audio session
                    # may not exist yet at the very start of the ad.
                    if (-not $muteApplied) {
                        if ((Set-SpotifyMute $true) -gt 0) {
                            $muteApplied = $true
                            Write-Host "$(Get-Date -Format T) - Spotify muted." -ForegroundColor Yellow
                        }
                    }
                } elseif ($isSong -and $inAd) {
                    if ($unmuteDelaySeconds -gt 0) { Start-Sleep -Seconds $unmuteDelaySeconds }
                    [void](Set-SpotifyMute $false)
                    Write-Host "$(Get-Date -Format T) - Song is back. Spotify unmuted." -ForegroundColor Green
                    $inAd = $false
                    $muteApplied = $false
                    Write-SessionStats
                }
            }

            if ($isNewSong) { $songCount++ }
        }

        $lastState = $currentState
        Start-Sleep -Seconds $checkIntervalSeconds
    }
} finally {
    [void](Set-SpotifyMute $false)
    if ($killSpotifyOnScriptExit) {
        Write-Host "`n$(Get-Date -Format T) - Script stopping, closing Spotify..." -ForegroundColor Cyan
        Stop-SpotifyProcesses
    } else {
        Write-Host "`n$(Get-Date -Format T) - Script stopping. Spotify left open." -ForegroundColor Cyan
    }
}
