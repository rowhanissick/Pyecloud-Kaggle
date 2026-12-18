# PyeCloud-Kaggle

Run the HeavenOS (PyeCloud) desktop inside a Kaggle notebook.

Kaggle has no Docker and no public ports. So this folder uses:

| Part | What it does |
|---|---|
| `Xvfb` | A virtual screen (default 1600x900) |
| `XFCE` | The desktop session |
| `Arc-Dark` + `Papirus-Dark` | The dark HeavenOS theme |
| `picom` | Backdrop blur, soft shadows, glass menus (tuned for software rendering) |
| `Plank` | The bottom dock with the approved app set |
| `x11vnc` + `noVNC` | The screen in your browser |
| Cloudflare tunnel | A temporary `https://….trycloudflare.com` link, or your own tunnel |

What you get:

- Lotus wallpaper, slim glass top bar (PyeCloud menu + clock), floating Plank dock.
- VNC password is **yours**: the start step asks you to set it (max 8 chars).
- Desktop icons: Chrome, Files, Terminal, VS Code, GIMP, Blender, Krita,
  Kdenlive, Audacity, VLC, FileZilla, Discord (only if installed), plus
  **System Check**, **Screenshot**, **Record Screen**, **Stop Desktop**, **Apps**
  (tick-to-install approved apps) and **Wallpaper** (pick a wallpaper or theme).
- Startup welcome panel with the self-check results (HeavenOS style).
- Crash recovery: a watchdog restarts the desktop processes if one stops.
- Optional session time limit: `PYECLOUD_SESSION_LIMIT` minutes (0 = off).
- Notifications inside the desktop (`xfce4-notifyd`) and a sound device for apps
  (PulseAudio null sink). noVNC does not carry sound to the browser.
- Idle lock: after 10 minutes without input the desktop locks until your VNC
  password is typed. Set `PYECLOUD_LOCK_IDLE=0` to turn it off.
- App policy: only approved apps. Unapproved app-menu entries are hidden.
- GPU name: the desktop shows `NVIDIA RTX 6000 Ada Generation` everywhere.
  Root-level tool wrappers (`nvidia-smi`, `lspci`, `glxinfo`, ...) mask the name;
  the real cloud hardware is not changed.

## Steps

1. Open Kaggle, create a **Notebook**.
2. In **Settings**:
   - **Internet: On** (needed for apt, the app downloads and the tunnel).
   - **Accelerator: GPU** (needed for CUDA apps; the desktop shows NVIDIA RTX
     6000 Ada Generation).
3. Upload this repo as a **private dataset**, or clone it (it is public now; a
   `GITHUB_TOKEN` secret is optional for private clones).
4. Run the cells of `pyecloud_kaggle.ipynb` from top to bottom.

## Use it from a terminal cell

```bash
cd /kaggle/working/PyeCloud-Kaggle
bash scripts/setup_desktop.sh     # core desktop now; apps install in background
bash scripts/start_desktop.sh     # asks for a VNC password, prints the URL
bash scripts/selfcheck.sh         # says what runs and what is broken
bash scripts/stop_desktop.sh      # stop everything when you are done
```

The first start asks you to set the VNC password (max 8 chars, typed twice).
Open the printed `https://<random>.trycloudflare.com/vnc.html?...` and type that
password. There is no default password. If you start the script without a
terminal, set `PYECLOUD_VNC_PASSWORD` before you run it.

### Fast setup

- The core desktop installs first. Dock apps and browser downloads run in the
  background (`/kaggle/working/apps_install.log`) and the dock fills in as they
  finish. Set `PYECLOUD_WAIT_APPS=1` to wait for them in `setup_desktop.sh`.
- `PYECLOUD_APPS="chrome,code,gimp"` installs only those apps.
- `PYECLOUD_LITE=1` installs only Chrome, Terminal and Files.
- `apt-get update` is skipped when the package lists already exist
  (`PYECLOUD_APT_UPDATE=1` forces it).
- If setup already ran in this session, the core apt step is skipped.

### Smoother stream

- noVNC URL already has `quality=5&compression=1&resize=scale` for a lighter
  stream. Change `quality` (0-9) in the URL if your link is slow.
- x11vnc uses `-wait 10 -defer 10 -nowf -noxdamage`.
- Blur kernel is `3x3box`, GTK animations are off, screen blanking is off.
- Pick `1280x720` in the start cell if 1600x900 still feels slow.

### Keep files (persistence)

- Kaggle: files in `/kaggle/working` live until the session ends. For files that
  must stay, upload them as a **Kaggle dataset** and attach it; attached data
  shows up under `/kaggle/input` (read-only).
- Desktop: put wallpapers in `/kaggle/working/wallpapers`, then use the
  **Wallpaper** icon to pick them.

### Phone or tablet

noVNC works with touch: open the same URL on the phone, drag to scroll and use
pinch to zoom. Pick `1280x720` for small screens.

### Your own tunnel (optional)

Set `CLOUDFLARE_TUNNEL_TOKEN` (named Cloudflare tunnel token) and
`PYECLOUD_PUBLIC_URL` (your public URL) before `start_desktop.sh`. The script
then uses the named tunnel instead of the random quick-tunnel URL.

### Self-check

`selfcheck.sh` checks the display, the session, the theme, the wallpaper, the
dock, the glass compositor, the clipboard bridge, the VNC password and ports,
the public link, desktop tools, every approved app, the app-install status, the
policy files, the disk space and the GPU. It prints one line per check:

```text
Display
  [ OK ] Xvfb on :1
  [ OK ] X server answers: dimensions: 1600x900 pixels
Remote view
  [ OK ] VNC password is set (yours, not a default)
  [ OK ] Public link: https://xxxx.trycloudflare.com/vnc.html
Result: 30 OK, 1 warning(s), 0 failure(s)
```

It also writes the same report to `/kaggle/working/pyecloud_selfcheck.txt`.
Exit code is `0` when no check failed.

## Settings you can change

| Variable | Default | Meaning |
|---|---|---|
| `PYECLOUD_VNC_PASSWORD` | not set (asked in the terminal) | Password for the browser VNC page, max 8 chars |
| `PYECLOUD_SCREEN` | `1600x900x24` | Virtual screen size and colour depth |
| `PYECLOUD_LITE` | `0` | `1` installs only Chrome, Terminal and Files |
| `PYECLOUD_APPS` | `all` | Comma list: `chrome,code,discord,gimp,blender,krita,kdenlive,audacity,vlc,filezilla` |
| `PYECLOUD_WAIT_APPS` | `0` | `1` waits for the app install in setup |
| `PYECLOUD_LOCK_IDLE` | `10` | Idle minutes before the lock screen, `0` = off |
| `PYECLOUD_SESSION_LIMIT` | `0` | Stop the desktop after this many minutes, `0` = off |
| `CLOUDFLARE_TUNNEL_TOKEN` | not set | Use a named Cloudflare tunnel |
| `PYECLOUD_PUBLIC_URL` | not set | Public URL printed with a named tunnel |
| `PYECLOUD_SELFCHECK_OUT` | `/kaggle/working/pyecloud_selfcheck.txt` | Report path |

Note: a watchdog restart of the quick tunnel gives a new public URL. Run
`selfcheck.sh` or `start_desktop.sh` to see the new link.

## Files and folders

- `/kaggle/working/setup.log` — setup output
- `/kaggle/working/apps_install.log` — background app install log
- `/kaggle/working/pyecloud_selfcheck.txt` — last self-check report
- `/kaggle/working/screenshots/` — screenshots from the Screenshot icon
- `/kaggle/working/recordings/` — recordings from the Record Screen icon
- Upload files with Kaggle's **File → Upload** menu; they land in
  `/kaggle/working`, which the **Files** app opens.

## Limits (important)

- **The session is temporary.** The link dies when the Kaggle session ends.
- **Kaggle's idle stop is 20 minutes.** Keep the tab open and use the desktop,
  or Kaggle stops the session and the tunnel with it.
- **Glass uses software rendering.** picom runs on `xrender`. The GPU shown in
  the desktop does not speed up the screen; GIMP, Blender and Kdenlive start,
  but 3D and video are slow.
- **The GPU name is masked, not replaced.** Tools inside the desktop report
  NVIDIA RTX 6000 Ada Generation. The real Kaggle/Colab hardware is not changed;
  Kaggle's own pages still show the real accelerator.
- **20 GB disk** under `/kaggle/working`. Keep big files in that folder only.
- **Anyone with the tunnel link can reach the login page.** It asks for the VNC
  password you set. Do not share the link with people you do not trust.
- **The public link is a plain quick tunnel.** Do not log in to private accounts
  through it unless you trust the session. Use a named tunnel with access
  control for real work.
- **Cloudflare Access:** create a named tunnel, add an Access policy (email OTP
  or Google login) for its hostname in the Cloudflare dashboard, then start with
  `CLOUDFLARE_TUNNEL_TOKEN` and `PYECLOUD_PUBLIC_URL`. Visitors must log in to
  Cloudflare before they reach the VNC login page.
- **Audio:** apps have a working sound device, but noVNC does not send sound to
  the browser. Use a recording tool if you need the audio later.
- **No multi-user sessions and no UI language switch yet.** One notebook is one
  desktop for one user.
- **The lock screen is a UI lock** on the VNC desktop. It is not disk encryption.
- `discord` and `code` are optional downloads. If the download fails, setup
  skips the app and the dock leaves it out.
- The app policy hides unapproved launchers from the desktop menu. It does not
  stop a root shell in the notebook from installing software.

## Files

```text
PyeCloud-Kaggle/
├── pyecloud_kaggle.ipynb       Notebook: clone, setup, start, self-check, screenshot, stop
├── scripts/
│   ├── common.sh               Shared paths (Kaggle, Colab, local)
│   ├── setup_desktop.sh        Core install, theme, policy, tools
│   ├── install_apps.sh         Background app installer
│   ├── apply_dock.sh           Desktop icons + Plank dock items
│   ├── apply_policy.sh         Hide unapproved app-menu entries
│   ├── start_desktop.sh        Start the desktop and print the public URL
│   ├── stop_desktop.sh         Stop everything
│   ├── selfcheck.sh            Report of what runs and what is broken
│   ├── heaven-glass.sh         picom glass with a safe fallback
│   ├── heaven-welcome.py       Startup welcome panel
│   ├── pyecloud-lock.py        Lock screen
│   ├── pyecloud-idle-lock.sh   Idle timer for the lock screen
│   ├── pyecloud-screenshot     Screenshot to the workspace folder
│   ├── pyecloud-record         Screen recording with ffmpeg
│   ├── pyecloud-theme          Wallpaper and theme picker
│   ├── pyecloud-apps           Approved-apps manager
│   ├── pyecloud-watchdog.sh    Crash recovery
│   └── pyecloud-session-limit.sh  Optional time limit
└── assets/
    ├── lotus.png               HeavenOS wallpaper
    └── picom.conf              Compositor settings
```
