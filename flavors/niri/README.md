# niri flavor

[niri](https://github.com/niri-wm/niri), a scrollable-tiling Wayland compositor: windows sit
in columns on an endless strip that scrolls sideways, and workspaces are stacked vertically.
Everything comes from the Arch repos, except what comes from `apps/`: Stresser, blacksail,
drydock, PCSX2 and obs-vkcapture.

```shell
just build niri
just disk-image niri && just qcow2    # bootable.qcow2 for GNOME Boxes (UEFI, 3D acceleration on)
```

| Piece | What |
|---|---|
| Login | greetd + tuigreet on tty1 |
| Bar | waybar: workspaces, window title, clock, tray, volume, network, CPU speed (fastest core), CPU, memory, power profile, turbo, battery, notifications, power |
| Launcher, menus | fuzzel |
| Notifications | swaync (Mod+N opens its panel) |
| Volume/brightness pop-ups | swayosd |
| Lock, idle | swaylock, swayidle (lock after 20 min, screens off after 30) |
| Wallpaper | swaybg, Arch's `archwave.png`, also behind the overview |
| CPU turbo | Off at every boot (cooler and quieter, enough for browsing); the bar's button turns it on until the next boot |
| Terminal | alacritty, running fish (the login shell stays bash) |
| Bluetooth | blueman (tray icon and manager) |
| Apps | Firefox, Nautilus (with SMB shares), File Roller, Loupe, Drawing, Papers, Text Editor, Calculator, Mission Center, pavucontrol, virt-manager, VLC, Steam, Telegram, Code, OBS Studio with obs-vkcapture, Remmina, PCSX2, Stresser, blacksail, drydock |

The config is system-wide, in `files/` (copied by `03config.sh`). To try changes on a running
system, copy a file to your home and edit it there: niri reloads its config as soon as it's saved.

```shell
mkdir -p ~/.config/niri && cp /etc/niri/config.kdl ~/.config/niri/
```

## Keys

Mod is Super (the Windows key). Mod+F1 shows the important ones.

Binds with `/`, `=` and `[ ]` can't be pressed on a Swedish keyboard (niri matches the key, not
what Shift makes of it), so they have Swedish twins: Mod+F1, Mod+Plus, Mod+Å and Mod+¨.

| Keys | Does |
|---|---|
| Mod+Return | Terminal |
| Mod+Space | Launcher |
| Mod+E / Mod+B | Files / Firefox |
| Mod+Q | Close window |
| Mod+O or Mod+Tab | Overview of all workspaces (or the top-left corner) |
| Mod+←/→ or H/L | Focus column left/right |
| Mod+↑/↓ or K/J | Focus window up/down, then the workspace above/below |
| Mod+Ctrl + the same | Move the window/column |
| Mod+1…9, Mod+U/I | Workspaces |
| Mod+R | Column width: 1/3, 1/2, 2/3 |
| Mod+Minus / Mod+Plus | Column narrower / wider |
| Mod+F / Mod+Shift+F / Mod+M | Maximize column / fullscreen / maximize to the edges |
| Mod+Å / Mod+¨ | Pull the window into the next column, or push it out |
| Mod+Comma / Mod+Period | Pull the next window into this column / push the bottom one out |
| Mod+G | Quarter tiling (`niri-grid`): 2 windows side by side, 3 = left half + two quarters, 4 = quarters |
| Mod+W | Column as tabs |
| Mod+V | Float/tile the window |
| Mod+Alt+V | Clipboard history |
| Mod+N | Notifications |
| Print, Mod+Shift+S | Screenshot (saved and copied) |
| Super+Alt+L | Lock |
| Mod+Shift+E | Power menu |
