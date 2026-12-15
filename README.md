# PyeCloud-Kaggle

Run the HeavenOS (PyeCloud) desktop inside a Kaggle notebook.

Kaggle has no Docker and no public ports. So this folder uses:

| Part | What it does |
|---|---|
| `Xvfb` | A virtual screen (default 1600x900) |
| `XFCE` | The desktop session |
| `Arc-Dark` + `Papirus-Dark` | The dark HeavenOS theme |
| `picom` | Real backdrop blur, soft shadows, glass menus |
| `Plank` | The bottom dock with the full app set |
| `x11vnc` + `noVNC` | The screen in your browser |
| Cloudflare quick tunnel | A temporary public `https://….trycloudflare.com` link |

What you get:

- Lotus wallpaper on the desktop.
- A slim glass top bar (PyeCloud menu + clock).
- A floating Plank dock with Chrome, Files, Terminal, VS Code, GIMP, Blender,
  Krita, Kdenlive, Audacity, VLC, FileZilla and Discord. Apps that could not be
  installed on this session are left out, not shown as broken icons.
- The HeavenOS app policy: only approved apps, no `.exe` / `.deb` / `.AppImage`
  runner and no package installer.

## Steps

1. Open Kaggle, create a **Notebook**.
2. In **Settings**:
   - **Internet: On** (needed for apt, the app downloads and the tunnel).
   - **Accelerator: GPU** — NVIDIA RTX 6000 Ada Generation (test build).
3. Upload this repo as a **private dataset**, or clone it with a token (see below).
4. Run the cells of `pyecloud_kaggle.ipynb` from top to bottom.

For the clone cell, add a Kaggle secret named `GITHUB_TOKEN` (Add-ons → Secrets)
with a token that can read this private repo.

## Use it from a terminal cell

```bash
cd /kaggle/working/PyeCloud-Kaggle
bash scripts/setup_desktop.sh     # once per session, a few minutes
bash scripts/start_desktop.sh     # asks for a VNC password, prints the public URL
bash scripts/selfcheck.sh         # says what runs and what is broken
bash scripts/stop_desktop.sh      # stop everything when you are done
```

The first time, `start_desktop.sh` asks you to set the VNC password (max 8
chars). Open the printed `https://<random>.trycloudflare.com/vnc.html` and type
that password. There is no default password. If you start the script without a
terminal, set `PYECLOUD_VNC_PASSWORD` before you run it.

### Self-check

`selfcheck.sh` checks the display, the session, the theme, the wallpaper, the
dock, the glass compositor, the VNC ports, the public link, every approved app,
the policy files, the disk and the GPU. It prints one line per check:

```text
Display
  [ OK ] Xvfb on :1
  [ OK ] X server answers: dimensions: 1600x900 pixels
Theme and wallpaper
  [ OK ] GTK theme: Arc-Dark
  [WARN] Wallpaper property is 'unset'. Run start_desktop.sh again.
Remote view
  [ OK ] Public link: https://xxxx.trycloudflare.com/vnc.html
Result: 21 OK, 1 warning(s), 0 failure(s)
```

It also writes the same report to `/kaggle/working/pyecloud_selfcheck.txt`.
Exit code is `0` when no check failed.

## Settings you can change

| Variable | Default | Meaning |
|---|---|---|
| `PYECLOUD_VNC_PASSWORD` | not set (asked in the terminal) | Password for the browser VNC page, max 8 chars |
| `PYECLOUD_SCREEN` | `1600x900x24` | Virtual screen size and colour depth |
| `PYECLOUD_LITE` | `0` | `1` installs only Chrome, Terminal and Files |
| `PYECLOUD_SELFCHECK_OUT` | `/kaggle/working/pyecloud_selfcheck.txt` | Report path |

## Limits (important)

- **The session is temporary.** The link dies when the Kaggle session ends.
- **Kaggle's idle stop is 20 minutes.** Keep the tab open and use the desktop, or
  Kaggle stops the session and the tunnel with it.
- **Glass uses software rendering.** picom runs on `xrender`. The NVIDIA RTX 6000
  Ada Generation GPU does not speed up the screen in this test build; GIMP,
  Blender and Kdenlive start, but 3D and video are slow.
- **20 GB disk** under `/kaggle/working`. Keep big files in that folder only.
- **Anyone with the tunnel link can reach the login page.** It asks for the VNC
  password you set at start. Do not share the link with people you do not trust.
- **The public link is a plain quick tunnel.** Do not log in to private accounts
  through it unless you trust the session.
- `discord` and `code` are optional downloads. If the download fails, setup
  skips the app and the dock leaves it out.

## Files

```text
PyeCloud-Kaggle/
├── pyecloud_kaggle.ipynb       Notebook: setup, start, self-check, screenshot, stop
├── scripts/
│   ├── setup_desktop.sh        Packages, theme, wallpaper, dock, app policy
│   ├── start_desktop.sh        Start the desktop and print the public URL
│   ├── heaven-glass.sh         picom glass with a safe fallback
│   ├── selfcheck.sh            Report of what runs and what is broken
│   └── stop_desktop.sh         Stop the desktop and the tunnel
└── assets/
    ├── lotus.png               HeavenOS wallpaper
    └── picom.conf              Compositor settings from HeavenOS
```
