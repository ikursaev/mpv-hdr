# mpv-hdr-helper

A small mpv script that detects HDR content and gives you a one-click toggle for Windows HDR. Optionally auto-enables on HDR content load and auto-disables when mpv closes.

Built around [HDRTray](https://github.com/res2k/HDRTray)'s `HDRCmd.exe` for the actual Windows HDR API calls, and [uosc](https://github.com/tomasklaen/uosc) for the in-player button.

## Why this exists

mpv on Windows can't reliably trigger Windows HDR mode on its own anymore. The `target-colorspace-hint=yes` option that used to flip the display into HDR mode via DXGI swapchain colorspace requests stopped working with Nvidia driver 565.90+ and similar AMD driver changes. The mpv devs closed the issue ([mpv#15163](https://github.com/mpv-player/mpv/issues/15163)) as "not planned" — HDR auto-switching needs to happen through Windows HDR system APIs, not the video pipeline.

This script fills that gap by shelling out to HDRCmd, which talks directly to the Windows display configuration API the way Settings → Display → HDR does.

## Features

- **HDR detection** — observes `video-params/primaries` and reacts when a BT.2020 file loads
- **OSD notification** — optional "HDR content detected" message on file load
- **uosc button** — clickable pill in the uosc toolbar that toggles Windows HDR and reflects current state
- **Auto-enable** — optionally turn Windows HDR on automatically when HDR content starts playing
- **Auto-disable on close** — optionally turn Windows HDR off when mpv exits, so your desktop stays in SDR
- **State syncing** — queries actual Windows HDR state via HDRCmd rather than tracking it internally, so external toggles (Win+Alt+B, manual changes in Settings) don't desync the button

## Requirements

- Windows 10 or 11
- [mpv](https://mpv.io/) (any recent build)
- [uosc](https://github.com/tomasklaen/uosc) installed (the button UI depends on it)
- An HDR-capable display
- HDRCmd.exe from [HDRTray](https://github.com/res2k/HDRTray/releases) (instructions below)

## Installation

### 1. Get HDRCmd

Download the latest [HDRTray release](https://github.com/res2k/HDRTray/releases) and extract `HDRCmd.exe`.

Verify it works from PowerShell:

```powershell
& "C:\path\to\HDRCmd.exe" status
```

Should print your current HDR status. `HDRCmd.exe on` and `HDRCmd.exe off` should toggle Windows HDR.

### 2. Place the files

Copy the repository contents into your mpv config directory (`%APPDATA%\mpv` on Windows):

```
%APPDATA%\mpv\
├── scripts\
│   ├── hdr-helper.lua          ← from this repo
│   └── HDRCmd.exe              ← from HDRTray release
└── script-opts\
    └── hdr-helper.conf         ← from this repo
```

The script auto-resolves `HDRCmd.exe` from the same folder it lives in. If you prefer to put HDRCmd elsewhere, set `hdrcmd_path` in `hdr-helper.conf`.

### 3. Add the uosc button

Edit `%APPDATA%\mpv\script-opts\uosc.conf` and add `button:hdr_indicator` to the `controls=` line. Example:

```
controls=menu,gap,subtitles,<has_many_audio>audio,gap,space,speed,space,prev,items,next,gap,button:hdr_indicator,gap,fullscreen
```

Place it wherever you'd like the button to appear in the toolbar.

### 4. Verify

Launch mpv with an HDR file. You should see:

- An OSD notification on load (if `show_notification=yes`)
- An "HDR" pill in the uosc toolbar reflecting current Windows HDR state
- Clicking the pill toggles Windows HDR (display briefly flashes)

Press `i` for stats — the **Display** section should show `Primaries: bt.2020`, `Transfer: pq` when HDR is on.

## Configuration

All options live in `%APPDATA%\mpv\script-opts\hdr-helper.conf`:

```ini
# Path to HDRCmd.exe. Leave empty to auto-resolve from the scripts folder.
hdrcmd_path=

# Show an OSD notification when HDR content is detected (manual mode only).
show_notification=yes

# Notification text and duration in seconds.
notification_text=HDR content detected — click HDR button to enable Windows HDR
notification_duration=4

# Automatically enable Windows HDR when HDR content starts playing.
# When enabled, the OSD notification is suppressed (the screen flash is the notification).
auto_enable_on_hdr=yes

# Automatically disable Windows HDR when mpv closes.
auto_disable_on_close=yes
```

### Behavior matrix

| `auto_enable_on_hdr` | `auto_disable_on_close` | What happens |
|---|---|---|
| no | no | Manual only. Click pill to toggle. |
| no | yes | Manual on, auto off when closing mpv. |
| yes | no | Auto on for HDR content. Doesn't disable on close. |
| yes | yes | Fully automatic. On for HDR, off on close. |

The button works in all modes — you can always override manually.

## How it works

1. The script observes mpv's `video-params/primaries` property
2. When primaries is `bt.2020`, it knows the file is HDR
3. State is queried from Windows via `HDRCmd.exe status --mode=exitcode`
4. Toggles fire `HDRCmd.exe on` / `HDRCmd.exe off`
5. The uosc button is populated via `script-message-to uosc set-button`

HDRCmd is a thin wrapper around the Windows Display Configuration API — the same one Settings → Display → HDR uses. No driver hooking, no special permissions, no DXGI manipulation.

## Troubleshooting

Run mpv from a terminal to see script output:

```powershell
& "C:\path\to\mpv.com" --terminal --msg-level=hdr_helper=v "C:\path\to\hdr-file.mkv"
```

Note: `mpv.com` (not `mpv.exe`) is the console-attached version that shows terminal output. Both ship with standard mpv installs.

### Common issues

- **`Can't load unknown script: ...HDRCmd.exe`** — cosmetic warning, mpv's auto-loader trying to load the .exe as a script. Harmless. To silence, move HDRCmd into a subfolder (`scripts\hdr-helper\HDRCmd.exe`) and update the script's path resolution accordingly.
- **`Subprocess failed: init`** — HDRCmd path wrong. Check `hdr-helper.conf`'s `hdrcmd_path` or verify HDRCmd is next to the script.
- **`Invalid command line arguments: --report=exitcode`** — you have an old version of the script. Use `--mode=exitcode` (correct flag for HDRCmd 0.5+).
- **Pill doesn't appear** — uosc isn't running or `controls=` line is missing `button:hdr_indicator`.
- **Click does nothing** — check terminal for HDRCmd subprocess errors. Test `HDRCmd.exe on` manually in PowerShell to confirm it works.
- **Notification shows but auto-enable doesn't fire** — `auto_enable_on_hdr=no` in your conf, or HDR was already on when the file loaded.

## Limitations

- **Windows only.** HDRCmd is Windows-specific. The script could be adapted for macOS/Linux with equivalent tools, but isn't.
- **Doesn't survive mpv crashes.** If mpv crashes with HDR on, the auto-disable on close won't fire. Toggle manually via Win+Alt+B or Settings.
- **No mid-playback HDR state polling.** If you toggle Windows HDR externally (Win+Alt+B, Settings) while a file is open, the pill won't update until the next file load. Acceptable trade-off vs. continuous polling.
- **Doesn't bypass Dolby Vision limitations.** mpv can't play DV enhancement layers — the script only knows about HDR10 detection via BT.2020 primaries. DV files fall back to the HDR10 base layer (which is what plays).

## Why not use `target-colorspace-hint=yes`?

You can leave it in `mpv.conf` — it's harmless. On Nvidia drivers post-565.90 and recent AMD drivers it's effectively a no-op for triggering Windows HDR mode, but it doesn't conflict with this script. See [mpv#15163](https://github.com/mpv-player/mpv/issues/15163) and [mpv#15919](https://github.com/mpv-player/mpv/issues/15919) for context.

## Why not just leave Windows HDR on globally?

You can — many do. The trade-off on OLED is that the desktop runs in SDR-in-HDR mapping mode 24/7, which has subtle gamma/black-level issues, and the panel doesn't get the relative "rest" of SDR mode. For QD-OLED owners who care about burn-in mitigation and accurate SDR rendering, auto-toggling per-app is preferred. If global HDR works for you, you don't need this script.

## Related tools

- **[AutoActions](https://github.com/Codectory/AutoActions)** — does this at the OS level for any application, not just mpv. Includes per-app HDR toggling, refresh rate switching, and more. Recommended if you want this behavior across games, video editors, etc.
- **[HDRTray](https://github.com/res2k/HDRTray)** — the project HDRCmd ships with. Provides a system tray icon for manual HDR toggling and bundles HDRCmd.
- **[Special K](https://special-k.info/)** — game-focused; can inject HDR into SDR-only games and handle Windows HDR toggling per-game.

## Credits

- [HDRTray](https://github.com/res2k/HDRTray) by res2k — provides HDRCmd.exe
- [uosc](https://github.com/tomasklaen/uosc) by tomasklaen — the player UI this integrates with
- [mpv](https://mpv.io/) — the player

## License

MIT