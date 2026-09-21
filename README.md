# Windows Spotifry: Spotify Auto-Restarter (Windows) 

A small PowerShell tool that watches the Spotify desktop app's window
title and automatically restarts Spotify when it detects a specific
condition — originally built to auto-skip past problematic
tracks/ads by force-restarting the app.

Works with both the regular (non-Store) Spotify installer and the
Microsoft Store version.

## How it works

Spotify's window title normally looks like:

```
Artist Name - Track Name
```

This script polls that title. If the title ever appears **without**
a `-` separator (and isn't a known "safe" state like `Spotify Free`),
it's treated as the trigger: the script force-closes Spotify and
relaunches it, optionally sending the global Play/Pause media key
afterward to resume playback.

You can adapt the trigger condition to whatever pattern you actually
need — see the [Customizing](#customizing) section.

## Files

| File | Purpose |
|---|---|
| `spotify-auto-restarter.ps1` | The main script — run this to start monitoring. |
| `create-taskbar-shortcut.ps1` | One-time helper that creates a Desktop shortcut you can pin to your taskbar, so you can launch the monitor with one click. |

## Setup

1. Clone or download this repo somewhere permanent, e.g.
   `C:\Users\<you>\Scripts\`.
2. Open `spotify-auto-restarter.ps1` and review the `CONFIG` block at
   the top — adjust the trigger logic, polling interval, and other
   options to fit your needs.
3. Run it:
   ```powershell
   .\spotify-auto-restarter.ps1
   ```
   If Windows blocks the script with a "not digitally signed" error,
   run once (per PowerShell session, or persistently with
   `-Scope CurrentUser`):
   ```powershell
   Unblock-File .\spotify-auto-restarter.ps1
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   ```
5. (Optional) Run `create-taskbar-shortcut.ps1` once, after editing
   its `$scriptPath` (and optionally `$iconPath`) to match your
   setup, to get a pinnable taskbar launcher.

## Customizing

All tunable behavior lives in the `CONFIG` block at the top of
`spotify-auto-restarter.ps1`:

- `$checkIntervalSeconds` — how often to poll (fractional values OK).
- `$ignoredTitles` — titles that should never trigger a restart.
- `$sendPlayAfterRestart` / `$playKeyDelaySeconds` — auto-resume
  playback after restarting.
- `$launchOnStartupIfNotRunning` — launch Spotify on script start if
  it isn't already open.
- `$killSpotifyOnScriptExit` — close Spotify when you stop the
  script (Ctrl+C or closing the window).

The actual trigger condition (currently: "title has no dash") is in
the main loop and can be changed to match on specific track/artist
names, or any other pattern you need.

## Notes / limitations

- Relies on Spotify's window title reflecting the current
  track/state, which is not officially documented behavior and could
  change in a future Spotify update.
- Force-killing Spotify (`taskkill /F`) is a blunt instrument — it
  doesn't gracefully pause/save state first.
- Tested on Windows 10/11 with both the Microsoft Store and
  standalone installer versions of Spotify.

## License

MIT — do whatever you want with it.
