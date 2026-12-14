# Mango Tabs

A [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) plugin for [mango](https://github.com/mangowm/mango): a bar widget that lists the windows on the active tag as tabs, and a DMS styled Alt+Tab switcher.

![Tabs in the bar](screenshots/tabs.png)

![Monocle layout with the tabs widget](screenshots/monocle.png)

Tabs follow mango's own client order, the same order `focusdir left/right` walks in the monocle layout, so it can replace mango's built-in monocle tab bar (`monocle_tab_mode=0`).

## Features

- Window icon per tab, title on the focused tab (configurable)
- Click to focus, middle click to close, scroll to cycle focus
- Drag a tab to reorder windows (uses `exchange_stack_client`, the same client order mango uses in monocle)
- Colors and fonts follow the DMS theme
- Width and color transitions use the DMS animation timing and respect reduce motion
- Optional: show only while the active tag uses the monocle layout

## Alt+Tab switcher

![Alt+Tab switcher with previews](screenshots/switcher.png)

A daemon in the same plugin shows a window switcher in most recently used order. Bind it in `~/.config/mango/config.conf`:

```ini
bind=ALT,Tab,spawn,dms ipc call mangoSwitcher next
bind=ALT+SHIFT,Tab,spawn,dms ipc call mangoSwitcher prev
```

Each window gets a thumbnail once it has stayed focused and visible for about a second. The plugin captures one frame of the output inside DMS and crops it, so no extra process or file is involved, and thumbnails are kept in memory only. Windows that were never focused, or that sit on a hidden tag, show their icon until they get one.

Release Alt or press Enter to switch, Esc to cancel.

A quick Alt+Tab can release Alt before the switcher gets keyboard focus, so the switcher also runs a small watcher that reads the Alt key state from evdev and exits as soon as Alt is up. It only looks at the Alt keys and needs your user in the `input` group. Without that, use Enter to switch.

The watcher is `alt-release-watch.py` by default. For a faster start, build the C version once and the plugin picks it up:

```sh
cc -O2 -o alt-release-watch alt-release-watch.c
``` Arrow keys and mouse clicks work too. Other IPC calls: `commit`, `cancel`.

## Requirements

- DankMaterialShell with mango support (`MangoService`)
- mango compositor

## Install

```sh
git clone https://github.com/Fadhil-Sabar/dms-mango-tabs ~/.config/DankMaterialShell/plugins/mangoTabs
```

Then enable **Mango Tabs** in DMS Settings → Plugins and add it to a bar section.

To use it instead of mango's tab bar, set this in `~/.config/mango/config.conf`:

```ini
monocle_tab_mode=0
```

## Settings

| Setting | Default | Description |
| --- | --- | --- |
| Window titles | Focused window only | Show titles on the focused tab, all tabs, or none |
| Max title width | 240 px | Longer titles are elided |
| Only in monocle layout | Off | Hide the widget when the active tag uses another layout |
| Include floating windows | Off | List floating windows too |
| Middle click closes window | On | |
| Scroll to cycle focus | On | |
| Alt+Tab switcher scope | All windows | All windows, current monitor, or current tag |
| Alt+Tab window previews | On | Snapshot thumbnails in the switcher |
| Animations | On | Also disabled when DMS reduce motion is on |

## License

MIT
