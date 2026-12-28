# Wallpaper Alive Cycler

Changes your [Wallpaper Alive](https://store.steampowered.com/app/2003310/) wallpaper while you aren't looking. When a fullscreen or maximized window covers a display, that display switches to another of your Steam Workshop wallpapers, so a new one is waiting when you come back.

This is an unofficial add-on, not made by the Wallpaper Alive developers.

- Each display changes separately, and two displays don't show the same wallpaper.
- The rotation follows your Workshop subscriptions, including new and removed ones.
- Shuffles without repeats until a display has shown everything.
- Fills the screen without stretching, and keeps every wallpaper muted.
- **Ctrl+Alt+F7** turns the cycling on and off.
- Restarts Wallpaper Alive if it crashes.
- Can use specially framed versions on a vertical monitor.

## Set up

You need Windows and Wallpaper Alive from Steam. It was made on Windows 10 with Wallpaper Alive 1.1.

1. Subscribe to at least three wallpapers in the Workshop. Open Wallpaper Alive and set one on each display.
2. On this page, choose **Code > Download ZIP** and extract it to a folder you'll keep.
3. Double-click `Start.vbs`. Nothing opens; it runs in the background.
4. Maximize a window for a second, then minimize it. The wallpaper should have changed.

**Start with Windows:** press Win+R, enter `shell:startup`, and put a shortcut to `Start.vbs` in the folder that opens.

**Stop:** double-click `Stop.cmd`.

**Remove:** run `Stop.cmd`, then delete the folder and the startup shortcut.

## Settings

They are at the top of `cycler.ps1`. Run `Stop.cmd` and then `Start.vbs` after a change.

| Setting | Default | What it does |
| --- | --- | --- |
| `$App` | empty | Wallpaper Alive's folder, if it isn't found by itself |
| `$Fit` | `cover` | Fill + Preserve Ratio |
| `$Shuffle` | `$true` | `$false` goes through them in a fixed order |
| `$Mute` | `$true` | `$false` leaves the volume alone |
| `$HoldSec` | `0.25` | Seconds a display must be covered before it changes |

## Vertical monitors

A vertical monitor shows only the middle of a wide wallpaper. `make-vertical.py` makes 1080x1920 copies framed around the subject, and the cycler uses them on vertical displays. It needs [Python 3](https://www.python.org/).

1. In `centers.json`, add the wallpaper's Workshop ID and where its subject sits from left (0) to right (100). The ID is the number at the end of its Workshop link. Some are already filled in; ones you aren't subscribed to are ignored.
2. Run `python make-vertical.py`, or `python make-vertical.py --cpu` without an NVIDIA graphics card.

To redo one, delete its file from the `vertical` folder and run it again.

## If something isn't working

- Run this in the folder to see what it finds. It changes nothing:

  ```
  powershell -ExecutionPolicy Bypass -File cycler.ps1 -Check
  ```

- `cycler.log` lists every change and error.
- **A wallpaper stays blank:** it may be an HEVC (H.265) video, which Wallpaper Alive 1.1 can't play. Convert it to H.264 and save it as `converted\<Workshop ID>.mp4`; the cycler will use that copy.
- **A removed wallpaper still shows up:** Steam sometimes keeps listing it. Find its `publishedfileid` and `time_subscribed` in `userdata\<your number>\ugc\2003310_subscriptions.vdf` in your Steam folder, and add a line `publishedfileid:time_subscribed` to a file named `skip.txt` next to `cycler.ps1`.

`cycler.ps1` edits Wallpaper Alive's own config file. The first run saves the original as `config-backup.json`.

Wallpapers aren't included here, since they belong to their creators.
