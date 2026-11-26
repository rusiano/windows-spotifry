# Windows Spotifry: Spotify Auto-Restarter (Windows)

A small tool that watches the Spotify app on your Windows PC. When it
detects that Spotify is no longer showing a normal song, it closes
Spotify and opens it again, then presses Play for you.

You don't need any programming knowledge to use it. Follow the steps
below in order and you'll be set up in about 5 minutes.

---

## What you need

- A Windows 10 or Windows 11 PC
- The Spotify **desktop app** (either from spotify.com or from the
  Microsoft Store; both work). The Spotify website in a browser
  does **not** work with this tool.

---

## Part 1: Download and put the files somewhere safe

1. Download this project. If you're on GitHub, click the green
   **Code** button, then click **Download ZIP**.
2. Open your **Downloads** folder and find the ZIP file.
3. **Right-click** the ZIP file and choose **Extract All...**, then
   click **Extract**.
   > ⚠️ Don't skip this. Double-clicking a ZIP only *looks* like it
   > opens a folder. The tool won't run from inside a ZIP.
4. Move the extracted folder somewhere it will stay permanently,
   for example your **Documents** folder.
   > Don't leave it in Downloads. If you delete or move the folder
   > later, your shortcut will stop working.

Inside the folder you should see a file called
**spotify-auto-restarter** (it may show as
`spotify-auto-restarter.ps1`).

---

## Part 2: Tell Windows the file is safe

Windows blocks files downloaded from the internet until you say
they're OK.

1. **Right-click** `spotify-auto-restarter` and choose
   **Properties**.
2. At the bottom of the **General** tab, look for a line that says
   *"This file came from another computer..."* with an
   **Unblock** checkbox.
3. Tick **Unblock**, then click **OK**.

If you don't see an Unblock checkbox, that's fine. The file is
already unblocked, so carry on.

---

## Part 3: Create a one-click shortcut (recommended)

This gives you a desktop icon to start the tool, which you can also
pin to your taskbar.

### Step A: Copy the file's location

1. In the folder, **right-click** `spotify-auto-restarter` and choose
   **Copy as path**.
   - On Windows 10, hold **Shift** while you right-click to see
     this option.
   - On Windows 11, if you don't see it, click **Show more
     options** first.

### Step B: Make the shortcut

1. Go to your **Desktop**. Right-click an empty area and choose
   **New**, then **Shortcut**.
2. In the box that says *"Type the location of the item"*, type
   this **exactly**, including the space at the end:

   ```
   powershell.exe -NoExit -ExecutionPolicy Bypass -File 
   ```

3. Then press **Ctrl + V** to paste the path you copied in Step A.
   The whole line should now look something like this:

   ```
   powershell.exe -NoExit -ExecutionPolicy Bypass -File "C:\Users\YourName\Documents\Spotify Auto-Restarter\spotify-auto-restarter.ps1"
   ```

   > ⚠️ Check that there's a **space** before the first `"`, and that
   > the path is wrapped in quote marks `" "`.

4. Click **Next**, type a name like `Spotify Auto-Restarter`, and
   click **Finish**.

### Step C (optional): Give it the Spotify-style icon

1. **Right-click** the new shortcut, choose **Properties**, then
   click **Change Icon...**
   (If Windows shows a warning message, click **OK**.)
2. Click **Browse...**, go to the tool's folder, and pick
   `spotify-auto-restarter.ico`.
   > If you can't see the `.ico` file, change the file-type drop-down
   > at the bottom-right of the window to **All Files**.
3. Click **OK**, then **OK** again.

### Step D (optional): Pin it to your taskbar

- **Right-click** the shortcut and choose **Pin to taskbar**.
  (On Windows 11, click **Show more options** first.)

---

## Part 4: Using it every day

### To start

- Double-click your shortcut (or click it on the taskbar).
- A **blue PowerShell window** opens and says
  *"Spotify Auto-Restarter running."*
- If Spotify isn't already open, the tool opens it for you. Then
  press Play in Spotify as usual.

### While it's running

- **Leave the blue window open.** You can **minimize** it (the `_`
  button at the top right) so it's out of the way.
- The window lists each song as it changes. That's normal, and it's
  how you know the tool is working.
- When the tool restarts Spotify, you'll see red and green messages.
  Spotify will close, reopen, and start playing again by itself after
  about 10 seconds. **Don't touch anything during those seconds.**

### To stop

Do either of these:

- Click inside the blue window and press **Ctrl + C**, **or**
- Close the blue window with the **X** button.

> ℹ️ **Stopping the tool also closes Spotify.** This is on purpose.
> If you'd rather keep Spotify open, see "Changing the settings"
> below.

---

## Troubleshooting

| What you see | What to do |
|---|---|
| The blue window flashes and disappears immediately | Your shortcut was typed slightly wrong. Right-click it, choose **Properties**, and compare the **Target** box against Step B. The most common mistake is a missing space or missing quote marks. |
| Red text saying the script *"is not digitally signed"* or *"running scripts is disabled"* | Repeat **Part 2** (Unblock), and make sure you're starting it from the shortcut, not by double-clicking the `.ps1` file directly. |
| Double-clicking `spotify-auto-restarter.ps1` opens it in Notepad | That's normal Windows behavior. Use the shortcut from Part 3 instead. Or, right-click the file and choose **Run with PowerShell**. |
| Spotify keeps restarting over and over, non-stop | Close the blue window to stop it. Then see **"Spotify keeps restarting when paused"** below. |
| It says *"Access is denied"* or *"Try running this script from an elevated (Administrator) PowerShell"* | Right-click your shortcut and choose **Run as administrator**. |
| It says *"Could not find Spotify"* or *"Could not relaunch Spotify"* | Open Spotify yourself first, then start the tool. It learns where Spotify is installed from the running app. |
| Spotify reopens but doesn't start playing | Your PC was probably slow to load Spotify. Just press Play. You can also give it more time in the settings (`$playKeyDelaySeconds`). |
| After a restart, a YouTube video or other app started playing instead of Spotify | The tool presses your keyboard's Play/Pause button, and Windows sends that to whichever app is playing media. Pause or close other media apps while using this tool. |
| Nothing happens and no song names appear in the blue window | Make sure Spotify's window is open or minimized to the taskbar, not closed to the system tray (the small icons by the clock). |

### Spotify keeps restarting when paused

When Spotify is paused, its window title changes to something like
*"Spotify Premium"*. The tool knows to ignore the English versions.
If your Spotify is in another language, or Spotify changed its
wording, the tool may not recognise it.

To fix it:

1. Look at the blue window. Just before the red *"Restarting
   Spotify..."* line, it shows the exact title it saw, in quotes.
   Write it down exactly.
2. Follow **"Changing the settings"** below, and add that title to
   the `$ignoredTitles` list.

---

## Changing the settings

All settings are at the very top of the script, between the lines
`# ---- CONFIG ----` and `# ---- END CONFIG ----`.

1. **Stop the tool first** if it's running.
2. Right-click `spotify-auto-restarter`, choose **Open with**, then
   **Notepad**.
3. Change **only** the value after the `=` sign. Leave everything
   else as it is.
   - `$true` means **on**, `$false` means **off**. Keep the `$`.
   - Numbers are in seconds.
4. Save with **Ctrl + S**, close Notepad, and start the tool again.

| Setting | What it does | Default |
|---|---|---|
| `$checkIntervalSeconds` | How often it checks Spotify, in seconds. Lower numbers react faster but use a little more of your computer's power. | `0.5` |
| `$sendPlayAfterRestart` | Press Play automatically after restarting Spotify. | `$true` |
| `$playKeyDelaySeconds` | How long to wait for Spotify to load before pressing Play. Raise this if playback doesn't resume on a slower PC. | `6` |
| `$launchOnStartupIfNotRunning` | Open Spotify when you start the tool, if it isn't open already. | `$true` |
| `$killSpotifyOnScriptExit` | Close Spotify when you stop the tool. Set to `$false` to keep Spotify open. | `$true` |
| `$ignoredTitles` | Window titles that should **never** cause a restart. | `"Spotify Free"`, `"Spotify Premium"`, `"Spotify"` |

**Adding a title to `$ignoredTitles`:** put it in quote marks and
add a comma after the line above it. For example:

```powershell
$ignoredTitles = @(
    "Spotify Free",
    "Spotify Premium",
    "Spotify",
    "Your Title Here"
)
```

> ⚠️ Every entry except the last one needs a comma at the end. The
> last one has no comma.

**If you break something**, download a fresh copy of the script and
start again. Your settings are the only thing you'd lose.

---

## How it works (for the curious)

Spotify's window title normally shows `Artist Name - Track Name`.
The tool checks that title twice a second. If the title ever
appears **without** a ` - ` in it, and it isn't one of the ignored
titles, the tool treats that as the signal. It force-closes
Spotify, reopens it, and presses the Play/Pause media key.

## Good to know

- This depends on how Spotify names its window, which Spotify
  doesn't officially promise to keep the same. A future Spotify
  update could stop it from working.
- Spotify is closed forcefully, the same as ending it in Task
  Manager. This is harmless, but Spotify doesn't get a chance to
  save anything first.
- Tested on Windows 10 and 11, with both the Microsoft Store and
  regular versions of Spotify.

## For technical users

You can run it straight from a PowerShell prompt:

```powershell
powershell -ExecutionPolicy Bypass -File .\spotify-auto-restarter.ps1
```

The trigger condition (title has no ` - `) is in the main loop and
can be changed to match any pattern you want.

## License

MIT. Do whatever you want with it.
