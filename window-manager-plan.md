# Zones (Window Manager) for macOS — Plan

**Status:** Steps 1–6 are built, plus a visual custom-zone editor in Settings → Zones (drag to move, resize, draw; 16:9 and fill-rest presets), points-vs-pixels display info, and toggleable drag-to-zone window snapping (was in the "not in version 1" list). The app bundle builds. Step 7 and testing on hardware are next. See README.md.
**Date:** 2026-12-20

### Confirmed choices (section 13)

All recommended defaults are used: split center = two halves of the 16:9 zone, plus split screen as an extra; usable area by default with the full-height option; focused window left and next window behind it right; the Control + Option shortcut set; working name "Window Manager", bundle ID `com.windowmanager.app`.

## 1. Goal

Build a small native macOS app that controls window positions on a Samsung Odyssey G9 OLED. The app lives in the macOS menu bar. It has global shortcuts. It places windows in a centered 16:9 zone and in the left and right areas around that zone. It also splits the center zone in two equal parts.

Target setup:

- MacBook with an M5 chip (Apple Silicon, arm64).
- Samsung Odyssey G9 OLED: 5120 × 1440, 32:9.
- Current macOS on the MacBook. Target macOS 15 or later.

### Current test setup (no G9 yet)

The G9 is not connected right now. All tests use the MacBook screen only.

The MacBook M5 built-in display has a resolution of **2880 × 1864 pixels**. macOS reports screen and window sizes in **points**, not pixels. At the default 2× scale the screen is **1440 × 932 points**. The usable area is smaller by the menu bar and Dock (the app reads this from macOS). If the display resolution is changed in System Settings → Displays, the point size changes but the pixel resolution stays 2880 × 1864. The app uses points, so window positions are correct on the Retina screen.

The app does not hard-code any screen size. It reads the usable area of the screen that holds the target window and computes every zone from that size. So the app works the same on the MacBook screen and on the G9.

On the MacBook M5 screen (1440 × 932 points, less the menu bar and Dock):

- **Center 16:9** fills the full usable width of 1440 points at 810 points high and is centered vertically.
- **Center left** and **Center right** split that 16:9 zone into two equal halves.
- **Left** and **Right** remainders are disabled, because there is no room beside the 16:9 zone.
- **Split screen** uses two equal halves of the usable width at full height.

When the G9 is connected later, no code change is needed. The zone sizes then follow the G9's usable area from section 3. If the sizes must be changed for a display, change the formula in section 3.3 (`LayoutCalculator`), not the app flow. For your own zones, use **Settings → Zones**: draw, drag, and resize zones on a picture of the screen, or use the 16:9 and fill-rest presets. Each zone is stored as percentages of the usable area, so the same zone works on the MacBook and on the G9.

## 2. Main decisions

| Topic | Decision |
| --- | --- |
| App type | Native macOS menu bar app. No Dock icon. |
| Technology | Swift with AppKit for the app shell and SwiftUI for views. |
| Window control | macOS Accessibility API. The app needs Accessibility permission. |
| Shortcuts | Global shortcuts with Control + Option as the base keys. Editable in Settings. |
| Display handling | Use the screen that holds the target window. Do not hard-code the G9. |
| Size source | Use the screen's point size from macOS, not fixed pixels. |
| Layout area | Use the usable area by default. This area excludes the menu bar and Dock. |
| Split in the middle | Split the centered 16:9 zone into two equal halves. |
| Whole-screen split | Include it as an extra action. It covers the other meaning of "split in the middle". |
| Gaps | None by default. Zones touch each other. |
| Network | None. No telemetry and no cloud service. |

### Why the app needs Accessibility permission

macOS does not let a normal app move another app's windows. The Accessibility API does. The user must turn on the app in **System Settings → Privacy & Security → Accessibility**. Without this permission, shortcuts still register, but the app cannot move windows.

The app cannot use the App Sandbox if it controls other apps. It is a direct-download app, not a Mac App Store app.

## 3. Layout

### 3.1 Diagram at 5120 × 1440 usable area

This is the full G9 size with the menu bar and Dock hidden automatically.

```text
0          1280        2560        3840        5120
+-----------+-----------+-----------+-----------+
|   Left    | Center L  | Center R  |   Right   |
| remainder |   half    |   half    | remainder |
| 1280×1440 | 1280×1440 | 1280×1440 | 1280×1440 |
+-----------+-----------+-----------+-----------+
            |<------ Center 16:9 ------>|
                2560×1440, x = 1280
```

### 3.2 Zone table at 5120 × 1440 usable area

Origin is the top-left of the usable area.

| Zone | X | Y | Width | Height | Used by |
| --- | ---: | ---: | ---: | ---: | --- |
| Left remainder | 0 | 0 | 1280 | 1440 | Focused window |
| Center left half | 1280 | 0 | 1280 | 1440 | Focused window, or left window in a split |
| Center right half | 2560 | 0 | 1280 | 1440 | Focused window, or right window in a split |
| Right remainder | 3840 | 0 | 1280 | 1440 | Focused window |
| Center 16:9 | 1280 | 0 | 2560 | 1440 | Focused window |
| Screen left half | 0 | 0 | 2560 | 1440 | Left window in a whole-screen split |
| Screen right half | 2560 | 0 | 2560 | 1440 | Right window in a whole-screen split |

### 3.3 Formula for any display

Let the usable area be width `W` and height `H`. Its top-left corner is `(0, 0)` for layout math.

1. If `H × 16 / 9 ≤ W`, a full-height 16:9 zone fits.
   - `centerW = H × 16 / 9`
   - `centerH = H`
   - `centerX = (W − centerW) / 2`
   - Each remainder is `(W − centerW) / 2` wide and `H` tall.
   - The two center halves are `centerW / 2` wide.
2. If `H × 16 / 9 > W`, the display is narrower than 16:9.
   - `centerW = W`
   - `centerH = W × 9 / 16`
   - The center zone is centered vertically.
   - The left and right remainder actions are disabled, because there is no space beside the center.
3. The whole-screen split always uses two equal halves of the usable width.
4. Round edges to whole points, then find each width from two edges. Keep the center within 1 point of exact 16:9.

Examples:

- G9 at 5120 × 1440: center is 2560 × 1440 at x = 1280. Each remainder is 1280 × 1440.
- G9 with a 40-point menu bar and no hidden Dock: usable height is 1400. Center is about 2489 × 1400. Each remainder is about 1316 × 1400.
- A 16:9 display: center fills the usable area. Remainders have zero width and are disabled.
- The MacBook M5 display (2880 × 1864 pixels = 1440 × 932 points): center is full width at 1440 × 810 and centered vertically. Remainders are disabled.

### 3.4 Menu bar and Dock setting

Default: respect the menu bar and Dock. This prevents windows from sitting under them. The center zone stays 16:9 and centered. On the G9, the remainder widths will be slightly different from 1280 when the bars are visible.

Optional setting: **Use full display height**. This ignores the menu bar and Dock. Windows can then sit under the menu bar or behind the Dock. It gives exact 1280 / 2560 / 1280 values on the G9 at 5120 × 1440.

To get exact values with the default setting, turn on auto-hide for the menu bar and Dock on the G9.

## 4. Features

### 4.1 Version 1

- Place the focused window in the centered 16:9 zone.
- Place the focused window in the left remainder.
- Place the focused window in the right remainder.
- Place the focused window in the center left half.
- Place the focused window in the center right half.
- Split the center zone between two windows.
- Split the whole usable screen between two windows.
- Undo the last layout.
- Custom zones in Settings → Zones: a visual editor to draw, drag, and resize zones on the screen picture, 16:9 and fill-rest presets, a name, and a shortcut. Each custom zone gets a button in the menu bar panel.
- Menu bar icon with a clickable layout panel.
- Global shortcuts for all actions.
- Shortcut editor and shortcut conflict warnings.
- Accessibility permission status and a button to open the permission setting.
- Launch at login toggle, off by default.
- A Settings window.
- Clear messages when an action cannot be done.

### 4.2 Not in version 1

- Saved layouts that reopen apps.
- Per-app rules.
- Moving windows between Spaces or Mission Control desktops.
- Leaving full-screen mode for the user.
- Gaps or padding between windows.
- Automatic changes to the menu bar or Dock settings.
- Overlay animation that shows the target zone.
- Per-display layout profiles.
- Sending a window to another display.

These can be added later.

## 5. Menu bar experience

The app has one status item in the macOS menu bar. It has no Dock icon.

- **Icon:** a template SF Symbol such as `rectangle.split.3x1`. It adapts to light and dark menu bars.
- **Click:** opens a popover under the icon.
- **Header:** name of the active display and its usable size in points.
- **Layout diagram:** shows the four columns and labels. The center 16:9 zone spans the two center columns.
- **Clickable actions:** Center 16:9, Left, Right, Center left, Center right, Split center, Split screen, Undo.
- **Shortcut hints:** each action shows its current shortcut.
- **Footer:** Accessibility status, Settings, and Quit.
- **When an action is unavailable:** the button is disabled or shows a short message at the top of the popover.

### Target window when the menu is used

Clicking the menu bar icon can make this app the front app. The app must not then target its own window.

The app keeps track of the last front app that is not this app. When the user clicks the menu icon, the action applies to the window that was focused in that app. The app also keeps this target when the popover is open. If the window was closed or minimized in the meantime, the app shows "No focused window found" and does nothing.

When a shortcut is used, the target is the focused window of the current front app. If this app is frontmost, for example while Settings is open, the target is the last other app's focused window.

### Settings window

- Shortcuts: change a shortcut, reset to defaults.
- Zones: visual editor (drag to move, resize handles, drag empty space to draw a zone), presets (Center 16:9, Center 16:9 + fill rest), Fill rest of screen button, zone list, name, shortcut, clash warnings.
- Layout: respect menu bar and Dock, or use full display height. Shows the current display's usable size in points and its resolution in pixels.
- General: launch at login.
- About: version, permission status, and a short help text.

## 6. Shortcuts

### 6.1 Default shortcuts

| Action | Shortcut | Window(s) |
| --- | --- | --- |
| Center 16:9 | Control + Option + C | Focused window |
| Left remainder | Control + Option + Left Arrow | Focused window |
| Right remainder | Control + Option + Right Arrow | Focused window |
| Center left half | Control + Option + [ | Focused window |
| Center right half | Control + Option + ] | Focused window |
| Split center | Control + Option + S | Focused window and next window behind it |
| Split screen in half | Control + Option + H | Focused window and next window behind it |
| Undo last layout | Control + Option + Z | Last moved window or windows |

Why this set:

- Control + Option is used by many window tools and avoids common app shortcuts.
- The left and right arrows match the side of the screen.
- The brackets match the left and right halves of the center zone.
- S means split. C means center. H means halves. Z means undo.
- The user can change every shortcut in Settings.

### 6.2 Shortcut rules

- Register global shortcuts with the Carbon hotkey API behind a small helper. This does not need Input Monitoring. Accessibility is still needed to move windows.
- When the user records a new shortcut, check for a clash with another shortcut in this app.
- Warn about known macOS system shortcuts and common app shortcuts. Do not block the user from choosing a shortcut that this app cannot detect.
- Each shortcut stores its key code and modifier keys.
- Shortcuts work when another app is frontmost and when this app is frontmost.

### 6.3 Two-window split rule

This rule applies to **Split center** and **Split screen in half**.

1. The focused window goes to the left target zone.
2. The next eligible window behind it on the same display goes to the right target zone.
3. If no second window exists, only the focused window is placed in the left target zone. The app shows: "No second window found. Focus another window and use Center right (Control + Option + ])."
4. The per-window half actions always work on their own. They are the fallback when the second window cannot be found.

An eligible window is:

- A normal window of another app.
- On the same display.
- Not minimized, not full-screen, and not a system window.
- Not a window of this app.

The app finds window order from the on-screen window list, using each window's owner process and bounds. It does not read window titles or screen contents. It then matches the second window to its Accessibility window by app and frame.

The focused window goes left, and the second window goes right. The second window is moved without bringing it to the front.

## 7. Window move rules

### 7.1 Selecting a window

- Get the target app from the shortcut or from the last other front app.
- Ask the Accessibility API for that app's focused window.
- If there is no focused window, try the app's main window.
- Accept only a normal, on-screen window that is not minimized and not full-screen.
- If the window is full-screen, show: "Exit full screen first." Do not try to exit full-screen mode.
- If the target app has no usable window, do nothing and show a short message.

### 7.2 Applying a frame

- Use global screen coordinates with the top-left as origin, as the Accessibility API does. Convert from the screen's Cocoa frame once.
- Support displays with negative origins. Do not assume the G9 starts at (0, 0).
- For the first attempt, set the window size, then set its position.
- Read the frame back. If the app clamped it, try once more with position first, then size.
- If the app still clamps the frame, keep the frame the app accepted and show a warning when the window is much smaller or larger than the target zone.
- Do not force a window that is smaller than its own minimum size.
- Do not change the window's Space, full-screen state, or front-to-back order.
- Run Accessibility calls off the main thread, so the menu and shortcuts do not freeze.
- Show a brief busy state in the popover while an action runs.

### 7.3 Undo

- Before a layout changes a window, save that window's old frame.
- One action can move one or two windows. Store both old frames as one undo step.
- **Undo last layout** restores the old frame or frames.
- Keep the last 10 undo steps in memory.
- If a window was closed before undo, skip it and restore the other window.
- Undo history is not saved across app launches.

## 8. App structure

| Part | Job |
| --- | --- |
| App shell | `NSStatusItem`, popover, app delegate, menu bar-only mode, Settings window. |
| Menu bar panel | SwiftUI view with the layout diagram, action buttons, shortcut hints, and messages. |
| Focus tracker | Remembers the last other front app and its window before the popover opens. |
| Screen geometry | Finds the correct screen and its usable area. Converts to Accessibility coordinates. |
| Layout calculator | Pure math. Turns a screen size and a zone name into a rectangle. No window access. |
| Accessibility service | Checks permission, reads the focused window, applies a frame, reads it back, and reports the result. |
| Window order | Finds the next eligible window for a two-window split. |
| Layout controller | Runs each action: choose target, choose screen, calculate frames, move windows, save undo. |
| Hotkey manager | Registers global shortcuts, detects clashes, records new shortcuts. |
| Settings store | Saves shortcuts, custom zones, the full-height option, and launch-at-login in UserDefaults. |
| Login item | Registers or removes the app as a login item. |

Main flow for one action:

```text
Shortcut or menu button
  → choose target window or windows
  → choose the window's screen
  → get usable area
  → calculate frame or frames
  → apply through Accessibility
  → verify the new frames
  → save undo step, or show an error
```

## 9. Permissions, signing, and privacy

### Accessibility

- On first launch, show a short explanation before opening the permission prompt.
- Show the permission state in the menu bar panel.
- Add a button that opens **System Settings → Privacy & Security → Accessibility**.
- Check the permission again when the app becomes active and before each action.
- If permission is removed while the app runs, show the permission message and do not crash.

### Signing

- Sign with a stable identity. A stable signature helps macOS keep the Accessibility permission across app updates.
- During development, a rebuilt app with a changed signature may need permission again. Plan for this.
- For personal use, run the app from Xcode or copy a signed build to Applications.
- If the app is shared with other people, use Developer ID signing and notarization. It cannot go on the Mac App Store while it uses the App Sandbox-free Accessibility approach.

### Privacy

- No Screen Recording permission. The app does not read screen contents.
- No Input Monitoring permission. Global shortcuts use the Carbon hotkey API.
- No network access, accounts, analytics, or crash uploads in version 1.
- Only window position and size are read and changed. Settings stay on the Mac.

## 10. Build plan

### Step 0 — Confirm choices

Confirm the open choices in section 13 before writing code. They change the layout table, the shortcut list, and the menu.

### Step 1 — App skeleton and permission flow

- Create the macOS app project for Apple Silicon.
- Set the app to menu bar-only mode (no Dock icon).
- Add the status item and an empty popover.
- Add Accessibility permission check, prompt, and status.
- Add a Settings window shell.
- Done when: the app launches with a menu bar icon, no Dock icon, and shows the correct permission state.

### Step 2 — Layout math

- Implement the usable-area and zone calculations as a pure module.
- Add unit tests for the G9 at 5120 × 1440, a G9 with a visible menu bar, a 16:9 screen, a 16:10 screen, and odd sizes.
- Check that zones never overlap, stay inside the usable area, and keep 16:9 within 1 point.
- Done when: all layout tests pass and no AppKit window code is needed for the tests.

### Step 3 — Move one focused window

- Read the focused window through Accessibility.
- Apply the center 16:9 frame, then each other single-window zone.
- Read frames back and handle clamping, full-screen, minimized, and missing windows.
- Add the undo stack and **Undo last layout**.
- Done when: every single-window zone works on a test app on the G9, and undo restores the old frame.

### Step 4 — Menu bar panel

- Build the popover with the diagram, zone buttons, shortcut hints, and error messages.
- Add the focus tracker so menu clicks target the last other app's window.
- Add the full-height setting.
- Done when: all actions work from the menu without moving this app's own window.

### Step 5 — Shortcuts

- Register the default global shortcuts.
- Add the shortcut recorder, clash checks, and reset to defaults.
- Done when: every action works from another app and from the menu bar panel, and a shortcut can be changed and saved.

### Step 6 — Two-window split

- Find the next eligible window on the same display.
- Place both windows for **Split center** and **Split screen in half**.
- Handle the no-second-window case, partially blocked windows, and undo for two windows.
- Done when: two windows of two different apps can be split in the center and across the full screen. Also test two windows from the same app.

### Step 7 — Settings, polish, and packaging

- Add launch at login.
- Add the About and Help text.
- Add the app icon and menu bar icon.
- Sign the app, copy it to Applications, and test after a quit and relaunch.
- Done when: the app works after relaunch, keeps shortcuts, and still has Accessibility permission.

### Suggested order for one working day

Do Steps 1–5 first. That gives a useful app with all single-window zones and shortcuts. Do Step 6 next. Do Step 7 when the core behavior is stable.

## 11. Test plan

### Layout unit tests

- G9, 5120 × 1440 usable area: exact table values from section 3.2.
- G9 with a menu bar and Dock: center is 16:9 within 1 point, centered, both side remainders equal.
- 16:9 screen, such as 1920 × 1080: center fills the screen, remainders have zero width.
- MacBook M5 screen: 2880 × 1864 pixels = 1440 × 932 points at 2×. Center is 1440 × 810 and centered vertically.
- Custom zones: the same fractions of the usable area give correct frames on the G9, the MacBook M5 screen, and a display with a negative origin. Values outside 0–100% are clamped.
- Odd width: no one-point gaps or overlaps after rounding.
- Negative screen origin: conversion to Accessibility coordinates keeps the same relative layout.

### Manual tests on the real G9

- Set the menu bar and Dock to auto-hide. Confirm the full 5120 × 1440 usable area and exact zone values.
- Turn auto-hide off. Confirm the center stays 16:9 and windows are not covered by the menu bar or Dock.
- Run every single-window action from a shortcut with Safari, TextEdit, Terminal, and Notes.
- Focus App A, click the menu bar icon, and use a zone. Confirm App A's window moves, not this app's window.
- Split the center with two apps. Move the second window without bringing it to the front.
- Split two windows of the same app.
- Try a full-screen window. Confirm the message and that the app leaves the window alone.
- Try a window with a large minimum size. Confirm the app reports the clamp.
- Try a minimized window, an app with no open window, and a closed second window.
- Use a window on the MacBook screen while the G9 is connected. Confirm it uses the MacBook screen and no remainder actions are available.
- Undo after a single-window move and after a two-window split.
- Quit, relaunch, and check shortcuts, launch at login, and permission.
- Remove Accessibility permission. Confirm the status updates and the app does not crash.
- Sleep and wake the display, then change resolution and change back.
- Test with Stage Manager on and off. Record any cases that do not work.

### Checks not needed for version 1

- No automated UI tests for the menu bar panel.
- No network or load tests.
- No App Store review checks.

## 12. Risks and fixes

| Risk | Fix |
| --- | --- |
| User has not granted Accessibility permission | Show clear status, a help button, and a message on each action. Never crash. |
| Clicking the menu bar icon changes the front app | Use the focus tracker and remember the last other app's window. |
| An app refuses a size or enforces a minimum size | Read the frame back, retry once, then report the accepted frame. |
| Window is full-screen or minimized | Detect it and show a short message. Do not force a change. |
| Stage Manager or Spaces change window order or position | Mark these cases as unsupported in version 1 and show a message when detection is clear. |
| Second-window matching fails for some apps | Keep the per-window half actions as the always-working path. The one-shot split can show a message. |
| Rebuilds reset Accessibility permission | Use stable signing. Document that permission may be needed again during development. |
| Menu bar height, Dock size, or display scaling changes the numbers | Compute every layout from the current usable area. Do not hard-code 5120 × 1440. |
| Accessibility calls make the UI freeze | Run them off the main thread and show a busy state. |
| Multi-display negative coordinates cause wrong placement | Convert coordinates in one place and test a screen placed left of or above the main display. |

## 13. Choices to confirm before coding

Recommended defaults are listed first. These can be changed tomorrow.

1. **What does "split in the middle" mean?**
   - Recommended: split the centered 16:9 zone into two 1280 × 1440 halves.
   - Included as an extra: split the whole screen into two 2560 × 1440 halves.
   - Confirm that both are wanted.

2. **Should windows avoid the menu bar and Dock?**
   - Recommended: yes, use the usable area by default. Add an optional "Use full display height" setting.
   - For exact 1280 / 2560 / 1280 on the G9, turn on auto-hide for the menu bar and Dock, or use the full-height setting.

3. **How should a two-window split choose the second window?**
   - Recommended: the focused window goes left. The next window behind it on the same display goes right.
   - Fallback: per-window half actions. Focus window 1 and press Center left. Focus window 2 and press Center right.

4. **Are the default shortcuts acceptable?**
   - Recommended: the Control + Option set in section 6.1.
   - All shortcuts will be editable in Settings.

5. **App name and bundle ID**
   - Working name in this plan: "Window Manager".
   - Pick a final app name and bundle ID before packaging.

## 14. To-do (2026-12-20; items 1, 2, 3 and 10 done 2026-12-23)

Done (2026-12-23):

1. **Customise hotkeys** — every shortcut is editable in Settings (actions, custom zones, window setups), with clash checks against all three and common macOS shortcut warnings. **DONE.**
2. **Custom ratios in the zone UI config** — the zone editor has **Exact size** fields that accept percents (`25%`) or fractions (`1/3`, `0.5`) for X/Y/W/H, and a ratio field (`16:9`, `21:9`, `1/3`) that shapes the zone on the current preview display. Pure parsing and shape math in `WindowManagerCore/ZoneInput.swift`, with tests. **DONE.**
3. **Multiple monitors with different zones for each** — **Zones for** in Settings → Zones picks Default or a display by name. Each display set is stored in `displayProfiles`; the zone set is chosen from the display that holds the target window (shortcuts, menu, snapping) or the pointer (snapping). Pure lookup in `WindowManagerCore/DisplayZones.swift`, with tests. **DONE.**
10. **Window config shortcuts** — **Settings → Setups** defines named window setups with their own shortcut: each row is an app (name + bundle ID) and a built-in or custom zone. Pressing the shortcut moves a window of each app into its zone; apps that are not open are opened first. Each setup also gets a button in the menu bar panel. Pure model in `WindowManagerCore/WindowSetup.swift`, with tests. **DONE.**

Follow-up (2026-12-23, after user feedback): **named presets** are the way to switch zone layouts. **Settings → Presets** saves the zones shown for a display as a named preset with an optional shortcut and a **Show in menu** checkbox. Pressing a preset's shortcut toggles it on the display that holds the focused window; pressing it again returns to the previous preset, so one key toggles between two layouts (for example **Center 16:9 + fill rest** and **4 columns** on a 32:9 screen). Snapping, the menu panel and zone shortcuts use that display's active preset. A **4 columns** add-zone preset is included. **Show in menu** checkboxes on built-in actions, custom zones, presets and window setups hide their buttons from the menu bar panel while their shortcuts still work. Pure toggle and resolution logic in `WindowManagerCore/ZoneSet.swift` (`PresetZones`), with tests (377 checks).

Not started:

4. **SaaS-style promo video** — short, clean product video with captions.
5. **Clean GitHub page** — tidy README, screenshots, icon, feature list, install steps.
6. **Website** — one landing page: what it does, demo video, download, privacy note.
7. **GitHub release file** — `.zip` or `.dmg` of `Zones.app` attached to a tagged release.
8. **Easy install** — one download, drag to Applications; sign and notarise so Gatekeeper allows it; no repeated Accessibility grant.
9. **Advertising** — plan for launch posts, directories, short clips.
