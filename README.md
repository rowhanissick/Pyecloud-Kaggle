# PyeCloud-Kaggle

Run the HeavenOS (PyeCloud) desktop inside a Kaggle notebook.

Kaggle has no Docker and no public ports. So this folder uses:

| Part | What it does |
|---|---|
| `Xvfb` | A virtual screen (default 1600x900) |
| `XFCE` | The desktop, like HeavenOS |
| `Plank` | The bottom dock |
| `x11vnc` + `noVNC` | The screen in your browser |
| Cloudflare quick tunnel | A temporary public `https://….trycloudflare.com` link |

The app policy is the same as HeavenOS: the dock and desktop icons hold only
approved apps (Chrome, Terminal, Files). No `.exe`, `.deb`, `.AppImage` or
`.apk` runner is installed, so external apps and package installs do not start.

## Steps

1. Open Kaggle, create a **Notebook**.
2. In **Settings**:
   - **Internet: On** (needed for apt, Chrome and the tunnel).
   - **Accelerator: None** (the desktop runs on CPU; a GPU does not speed up the screen).
3. Upload this repo as a **private dataset**, or clone it in a cell (see below).
4. Run the cells of `pyecloud_kaggle.ipynb` from top to bottom.

For the clone cell, add a Kaggle secret named `GITHUB_TOKEN` (Add-ons → Secrets)
with a token that can read this private repo.

## Use it from a terminal cell

```bash
cd /kaggle/working/PyeCloud-Kaggle
bash scripts/setup_desktop.sh     # once per session, takes a few minutes
bash scripts/start_desktop.sh     # prints the public URL and the VNC password
```

Then open the printed `https://<random>.trycloudflare.com/vnc.html` and type the
password (default `pyecloud`).

```bash
bash scripts/stop_desktop.sh      # stop everything when you are done
```

## Settings you can change

| Variable | Default | Meaning |
|---|---|---|
| `PYECLOUD_VNC_PASSWORD` | `pyecloud` | Password for the browser VNC page |
| `PYECLOUD_SCREEN` | `1600x900x24` | Virtual screen size and colour depth |

## Limits (important)

- **The session is temporary.** The link dies when the Kaggle session ends.
- **Kaggle's idle stop is 20 minutes.** Keep the tab open and use the desktop, or
  Kaggle stops the session and the tunnel with it.
- **No GPU rendering.** Xvfb has no GPU, so 3D and video playback are slow. This
  is fine for the desktop, files, and the browser.
- **20 GB disk** under `/kaggle/working`. Keep big files in that folder only.
- **Anyone with the tunnel link can reach the login page.** It asks for the VNC
  password. Change the password if you share the link.
- **The public link is plain quick-tunnel.** Do not log in to private accounts
  through it unless you trust the session.

## Files

```text
PyeCloud-Kaggle/
├── pyecloud_kaggle.ipynb     Notebook: setup, start, screenshot, stop
├── scripts/
│   ├── setup_desktop.sh      Install packages, wallpaper, dock, app policy
│   ├── start_desktop.sh      Start the desktop and print the public URL
│   └── stop_desktop.sh       Stop the desktop and the tunnel
└── assets/lotus.png          HeavenOS wallpaper
```
