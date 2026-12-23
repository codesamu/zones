# Zones

Menu bar app for macOS that places windows in zones. The zones are computed from the usable area of the screen that holds the target window. No screen size is hard-coded.

The plan is in [window-manager-plan.md](window-manager-plan.md).

## Build and run

```bash
./scripts/build.sh          # builds build/Zones.app (arm64, ad-hoc signed)
open "build/Zones.app"
```

The app has no Dock icon. It shows an icon in the menu bar.

To copy it to Applications:

```bash
cp -R "build/Zones.app" /Applications/
```

## App icon

The icon is `Resources/AppIcon.icns`. `scripts/build.sh` copies it into the app bundle.
To change it, edit `scripts/make-icon.swift` and rebuild the icon:

```bash
swift scripts/make-icon.swift /tmp/AppIcon.iconset
iconutil -c icns /tmp/AppIcon.iconset -o Resources/AppIcon.icns
```

## Tests

```bash
swift run LayoutTests       # 377 pure layout, custom zone, preset, zone set, shortcut, snap, typed ratio, display set, window setup, preset toggle and menu visibility checks, no XCTest needed
```

## First launch

1. The app asks for Accessibility permission. Click **Open System Settings**.
2. Turn on **Zones** in **System Settings → Privacy & Security → Accessibility**.
3. The menu bar panel shows **Accessibility on** when the permission is active.

Because the development build is ad-hoc signed, a rebuild may need the permission again. Remove the old entry and add the app again if windows do not move.

## Default shortcuts (Control + Option)

| Action | Shortcut |
| --- | --- |
| Center 16:9 | ⌃⌥C |
| Left remainder | ⌃⌥← |
| Right remainder | ⌃⌥→ |
| Center left half | ⌃⌥[ |
| Center right half | ⌃⌥] |
| Split center | ⌃⌥S |
| Split screen in half | ⌃⌥H |
| Full screen (whole display) | ⌃⌥F |
| Undo last layout | ⌃⌥Z |

All shortcuts can be changed in Settings.

## Snap windows to zones (toggle)

When snapping is on, drag a window with the mouse and let go over one of your custom zones. The window fills that zone. The pointer must be inside the zone, or the middle of the dropped window must be inside it. If neither is inside a zone, the window stays where you drop it. With no custom zones, snapping does nothing.

Snapping uses the same zones you set in **Settings → Zones**. Each zone is a fraction of the usable area, so it works on any display. Resizing a window is ignored; only moves snap. Undo (⌃⌥Z) restores the window before the snap.

Turn snapping on or off with **Snap windows to zones** in the menu bar panel or in **Settings → Layout**. It is on by default. Snapping needs Accessibility permission, like the shortcuts.

## Testing without the G9 (MacBook screen only)

The MacBook M5 built-in display is **2880 × 1864 pixels**. macOS positions windows in **points**, not pixels: at the default 2× scale the screen is **1440 × 932 points** (less the menu bar and Dock for the usable area). The app uses points, so positions are correct on the Retina screen. The popover and Settings → Layout show both the usable size in points and the display resolution in pixels.

The app works on the MacBook screen with the same code:

- Center 16:9 is full usable width (1440 points) at 810 points high and centered vertically.
- Center left and Center right split that 16:9 zone in two equal halves.
- Left and Right are disabled, because there is no room beside the center zone.
- Split screen uses two equal halves of the usable width (720 points each) at full height.

When the G9 is connected, the zones follow the G9's usable area automatically. To change the built-in zone formula for a display, edit `Sources/WindowManagerCore/Layout.swift` (`LayoutCalculator`). For your own zones, use Settings → Zones.

## Custom zones

Open **Settings → Zones**. The zone editor shows the usable area of the display as a picture.

Use the **Preview** picker above the picture to change its shape: **Connected** (the real display), **MacBook** (about 16:10), **16:9** (normal monitor), **21:9** (ultrawide), or **G9 32:9** (Samsung Odyssey G9 OLED). This shows how the same zones look on another display. Zones stay the same percentages, and presets use the preview size while a preview is picked.

- Click a zone to select it. Drag it to move it.
- Drag an edge or corner handle to resize it.
- Drag on empty space to draw a new zone.
- Edges snap only to the edges of other zones. A blue guide line shows the snap while you drag. Drawing a new zone snaps too.
- **Center H** and **Center V** center the selected zone left to right or top to bottom, one axis at a time.

The **Presets** under the picture add ready-made zones:

- **Center 16:9** adds one centered 16:9 zone.
- **Center 16:9 + fill rest** adds the centered 16:9 zone and zones for the rest: Left and Right on a wide screen, Top and Bottom on a tall screen.
- **4 columns** adds four equal full-height columns.

Select any zone and click **Fill rest of screen** to add zones for the empty space around it (left, right, top, bottom).

### Named presets (toggle layouts with one shortcut)

A preset is a named set of zones, for example **Center 16:9 + fill rest** or **4 columns**. Presets are stored in UserDefaults and stay across launches. Zones are saved as percentages, so a preset works on any display.

- In **Settings → Zones**, build the zones you want (use **Add zones** and **Fill rest of screen**), then press **Save as preset…** under the picture. The current zones shown for the selected **Zones for** display are saved.
- In **Settings → Presets**, each preset has a name, a shortcut (click it, then press the keys; **×** removes the shortcut), and a **Show in menu** checkbox. **Save current zones as preset…** also creates presets from the zones shown for the display chosen in **Zones from**.
- Pick a preset from the **Preset** picker in **Settings → Zones** to switch that display to it. Pick **None (custom zones)** to go back to the display's own zones.

Press a preset's shortcut to switch the display that holds the focused window to that preset. Press the same shortcut again to switch back to the previous preset. So with two presets A and B, one key toggles between them. Snapping and the menu use that display's active preset. Other displays keep their own zones.

For example, on a 32:9 screen:

1. Build **Center 16:9 + fill rest** and save it as a preset with shortcut ⌃⌥1.
2. Build **4 columns** and save it as a preset with shortcut ⌃⌥2.
3. Activate one of them, then press ⌃⌥1 again to toggle between the two layouts.

Presets saved before this change have no shortcut and appear in the menu; add a shortcut in **Settings → Presets**.

Each zone has a name (shown on its button in the menu bar panel), a shortcut (click it, then press the new keys), and its X/Y/Width/Height shown in percent. Zones are stored as percentages, so the same zone works on the MacBook screen and on the G9. Each custom zone appears in the popover under **Custom zones** and gets a global shortcut. Clashes with other shortcuts show a warning. Custom zones are saved across launches.

### Exact percentages and ratios

Select a zone and use the **Exact size** fields in the sidebar. Type X/Y/Width/Height as a percent (`25%`) or a fraction (`1/3`, `0.5`), then press **Apply size**. Type an exact shape ratio (`16:9`, `21:9`, `4:3`, `1/3`) and press **Apply ratio**; the zone keeps its top-left corner and gets that shape on the current preview display.

### Zones for each display

Use **Zones for** above the zone picture to pick **Default (all displays)** or one connected display by name. Zones for a display apply only on that display; displays without their own set use the default zones. **Remove display zones** deletes that display's set so it uses the default again. The menu bar panel shows the zones for the display that holds the target window.

### Window setups (shortcuts for named app layouts)

Open **Settings → Setups** and press **Add setup**. Give it a name and a shortcut. Add one row per app window: app name, bundle ID (you can use **Add running app**), and the zone it should fill (any built-in zone or custom zone). When you press the setup shortcut, Zones moves a window of each listed app into its zone on the display that holds the focused window. If the app is not open, Zones opens it first. Each setup appears in the menu bar panel under **Window setups**.

## MacBook + ultrawide, and closed MacBook

Every zone is stored as a fraction of the usable area. When an action runs, the app finds the screen that holds the target window and computes the zone for that screen's usable area. Nothing is tied to the MacBook screen size.

- **Both displays on:** each window goes to its own screen. A window on the MacBook uses the MacBook usable area; a window on the ultrawide uses the ultrawide usable area. Drag the window to the other display first, then press the shortcut.
- **MacBook closed (clamshell):** macOS reports only the ultrawide as an active screen. All windows are on it, so every action and custom zone uses the ultrawide's usable area. Left and Right remainders exist there, because the ultrawide is wider than 16:9.
- **Fractions, not millimetres:** a saved zone keeps its percentage of the usable area. For example, a zone 50% wide is 720 points wide on the MacBook and 2560 points wide on a 5120-point ultrawide. Its shape follows the display aspect ratio, so use the **Center 16:9** preset if you want a true 16:9 shape on each display.
- **Full screen (⌃⌥F):** fills the whole display frame of the window's screen, under the menu bar and Dock. It does not use macOS full-screen spaces.

## Settings

- **Shortcuts**: record new shortcuts for every built-in action (and see clashes with zones, presets and setups), warnings for clashes and common macOS shortcuts, a **Show in menu** checkbox per action, reset to defaults.
- **Zones**: visual zone editor (drag to move, resize, and draw), exact percentage/fraction fields and shape ratio field, per-display zone sets (Default plus each display by name), display preview shapes (Connected, MacBook, 16:9, 21:9, G9 32:9), add-zone presets (16:9, fill rest, 4 columns), a **Preset** picker with **Save as preset…**, zone list, shortcut recorder, **Show in menu** checkbox, and clash warnings.
- **Presets**: named zone presets with their own shortcut (toggle), **Show in menu** checkbox and delete button; save the zones shown for a display as a new preset.
- **Setups**: named window setups with their own shortcut, **Show in menu** checkbox and clash warnings; each row picks an app by name/bundle ID and a built-in or custom zone. Missing apps open first.
- **Layout**: current display usable size in points and resolution in pixels; respect the menu bar and Dock (default), or use the full display height; toggle for snapping windows to zones (on by default).
- **General**: launch at login (off by default).
- **About**: version, permission status, short help.
