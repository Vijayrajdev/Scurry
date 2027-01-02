# Changelog

## 3.0.0 (2 January 2027)

Scurry now looks after your whole desk: the mouse, the keyboard and the monitor.

**New: Displays.** Control your external monitors from the new Displays page, the menu bar panel or your mouse.
- **Brightness, contrast and volume** for each monitor, or brightness for all of them at once. If a monitor can't be controlled, Scurry darkens its picture instead.
- **Follow the MacBook.** When the MacBook's screen adapts to the room, your monitors do too. Move a monitor's slider if it isn't quite right, and Scurry learns from it.
- **Schedule** changes by time, or at sunrise and sunset. Scurry doesn't use your location.
- **Presets** for the levels you use often.
- **Tune** a monitor by eye, to match its brightness, white and contrast more closely with the MacBook.
- **Mouse and keyboard.** Hold a mouse button and turn the wheel to change the brightness, or choose display actions for your buttons. You can also let the Mac's brightness and volume keys control your monitors.
- **Precise steps.** Choose how much one turn of the wheel or one key press changes the volume, brightness or contrast: 1%, 2%, 5% or 10%. The − and + buttons on the Displays page move a level by exactly 1%.
- **Percentages.** A small bar shows the new level as you change it, including the volume of the Mac's own speakers and headphones when you change it with your mouse.
- **Inputs and resolution.** Switch a monitor's input, resolution and refresh rate. If a new resolution doesn't look right, it goes back by itself after 15 seconds.
- **Blackout** covers one display while you use another.
- **Face light** turns a display into a soft light for video calls.
- **Brightness for an app.** Choose it on the Apps page. Your usual level returns when you leave the app.
- **After sleep or reconnecting**, your levels come back. Scurry can put your displays back where they were too.
- **Check** finds common problems, such as a low refresh rate.
- **A way back.** Press ⌃⌥⌘0 from anywhere if a screen is ever too dark to see. **Restore original** gives a monitor back the settings it had before Scurry.

**New: Keyboard.** Make any keyboard feel at home on your Mac. Scurry never sees what you type.
- **Swap Alt and the Windows key**, so Command sits beside the space bar.
- **F1 to F12 as on a MacBook**: brightness, Mission Control, Spotlight, playback and volume.
- **Change nearly any key.** Click it in the picture and choose what it does. Each keyboard keeps its own layout, and the MacBook's own keyboard stays as it is unless you choose it.
- **Test keys** shows what your Mac gets when you press a key.
- **Safe to try.** After a risky change, the keys go back by themselves after 10 seconds unless you keep it. **Put every key back** undoes everything.
- **Shortcuts.** Give a key or a combination anything Scurry can do, everywhere or in one app. **Add window shortcuts** sets up a whole set at once.
- **Scurry key.** Hold one key, such as Caps Lock, and the others get a second job. H, J, K and L are arrow keys, and a guide shows the rest.
- **Hold ⌘Q to quit**, so a slip can't close your work.
- **Home and End** can move to the start and end of the line, as in Windows.

**New look**
- **A new logo:** a mouse in two halves, parted by an S.
- **Your desk, in 3D,** on the Home page. Click the monitor, the keyboard or the mouse to change it.
- **Light and dark.** Scurry follows your Mac, and purple melts into magenta or white into pink.
- **Liquid Glass** for buttons, menus and the bars, on macOS 26 and later.
- **A glass level bar** for brightness and volume, and a simpler menu bar panel.
- **A name badge** you can swing and turn over on the Author page.

**Changed**
- Pages are grouped under Home, Mouse, Keyboard, Displays and Apps. General, Privacy, Support and Author are at the bottom of the window, beside a switch that pauses Scurry.
- Text size, the menu bar icon, updates, your saved settings and Remove Scurry's data are now on the General page.
- ⌘1 to ⌘9 open the main pages.
- The setup guide also helps with your keyboard and your monitor.
- Scroll bars no longer show, so every page starts in the same place.

## 2.6.0 (1 January 2027)

**New**
- **Gesture guide.** Hold a mouse button still for a moment to see what each direction and the wheel do. Let go to cancel. You can turn it off under **More options** on the Buttons page.
- **Find your feel.** Compare two scrolling samples at a time, and Scurry works out the settings you like. It's on the Scrolling page.
- **Larger text.** Choose a text size on the Home page, for the window and the menu bar panel.
- **Smaller window.** The window can now be much smaller, and its pages rearrange to fit.
- **Keyboard:** ⌘1 to ⌘8 open the pages.

**Improved**
- Text on magenta is easier to read, and Scurry follows macOS's Increase Contrast setting.
- VoiceOver reads slider values in plain words, and names the gestures on the mouse picture.
- macOS now tells Scurry when a mouse is connected or unplugged, so Scurry no longer checks every 2 seconds.

**Changed**
- If you hold a button that has gestures until the guide appears, letting go no longer counts as a click.

**Fixed**
- The setup guide said Scurry never goes online. It now says that Scurry never sends anything about you.

## 2.5.1 (1 January 2027)

**Fixed**
- The wheel no longer gets stuck changing the volume, or doing whatever else you chose, if a mouse is unplugged or the Mac goes to sleep while you hold a button.
- Back and Forward no longer change the text size in Microsoft Word. They do nothing there now.

## 2.5.0 (1 January 2027)

**New**
- **Scurry tells you about new versions.** The menu bar icon gets a small dot, and a button takes you to the download. You can turn this off on the Support page.
- **The version you have** is shown at the bottom of the window, in the menu bar panel and on the Support page.
- **Install with Homebrew:** `brew install --cask vijayrajdev/scurry/scurry`.

**Changed**
- Scurry now goes online for one thing: once a day it asks GitHub for the newest version number. It sends nothing about you.

## 2.4.0 (1 January 2027)

**New**
- **Settings for each mouse.** Give a mouse its own pointer speed, buttons and scrolling on the Pointer page.
- **Pointer acceleration** can be turned off, so the same hand movement always moves the pointer the same distance.
- **Sideways scrolling** can have its own speed, glide and direction.
- **More ways to snap windows.** Restore the previous size, snap to two thirds or sixths, move to the previous display, leave space around windows, and see an outline of where a window will land.
- **Snap to a half again** for two thirds, and again for one third. You can turn this off under **More options** on the Buttons page.
- **Open a file, folder or website, or type text**, with a button or in a macro.
- **Macros** can be reordered and tested as you make them.
- **Export, import and reset your settings**, or go back to an earlier version, on the Support page. Before an import, Scurry shows what it changes and what its buttons can do.

**Improved**
- A glide stops when the pointer moves to another window, or when you press or let go of ⇧, ⌃, ⌥ or ⌘.
- Scurry no longer smooths scrolling a second time in remote desktops, virtual machines and games. You can change this on the Apps page.
- Scurry tells you if another mouse app is running.
- Choose Apple Shortcuts from a list. If a Shortcut, app or file can't be opened, Scurry says why.
- Buttons that open an app still work after the app is moved or renamed.
- Moving a window to another display keeps its share of the screen.

## 2.3.0 (1 January 2027)

**New**
- **The pointer stays still while you drag a gesture**, and ends where it started. You can turn this off under **More options** on the Buttons page.
- **Scrolling follows the pointer.** A window in the background scrolls with its own app's settings, and an app that Scurry is off in keeps its wheel and buttons when you point at it.
- **Snap the window under the pointer** instead of the one in front, if you turn it on under **More options**.
- **Keys with your buttons.** Hold ⇧, ⌃, ⌥ or ⌘ to give each button another set of actions.
- **Keys with the wheel.** Choose a key to zoom, scroll fast, scroll precisely or scroll sideways on the Scrolling page.

## 2.2.0 (1 January 2027)

**New**
- **Hold and scroll.** Hold a mouse button and turn the wheel to change the volume, zoom or switch tabs.
- **Volume and zoom follow your drag.** Keep dragging to keep going, and drag back to reverse.
- **Two buttons together**, and tilting the wheel, can have actions of their own.
- **Sensitivity.** Choose how far to drag, how long to hold and how fast to double-click, and try it safely on the Buttons page.
- **23 more actions**, including zoom, next and previous tab, close window, previous app, emoji and turning the display off.

## 2.1.0 (1 January 2027)

**New**
- A short setup guide the first time you open Scurry. You can see it again from the Support page.
- **Remove Scurry's data**, on the Support page, clears everything Scurry has saved before you delete the app.

## 2.0.1 (1 January 2027)

**Fixed**
- Mission Control, App Exposé, Spaces, Show desktop, Spotlight and the screenshot actions follow the shortcuts you've set in macOS.
- If one of those shortcuts is turned off, Scurry says so. Mission Control opens without its shortcut.

## 2.0.0 (1 January 2027)

**New**
- No approval needed, and Scurry no longer uses the internet.
- Open source, under the MIT licence.
- Turn Scurry off in one app, or give back a single button with **Use the button normally**.
- **Screenshot toolbar** is an action of its own.

**Fixed**
- Shortcuts press the right keys on keyboards that aren't US English.
- Back and Forward no longer change indentation in VS Code and similar editors.
- **Screenshot of an area** lets you select an area, instead of opening the toolbar.
- A long macro no longer holds up your other buttons.

## 1.3.1 (31 December 2026)

- A simpler Approval page and clearer messages.

## 1.3.0 (31 December 2026)

- Approval by one-click links.

## 1.2.3 (31 December 2026)

- The first public release: smooth scrolling, gestures, window snapping, macros, pointer speed and settings for each app.
