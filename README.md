<p align="center">
  <img src="docs/icon.png" width="84" alt="">
</p>
<h1 align="center">Today</h1>
<p align="center"><strong>Clarity without distraction.</strong></p>
<p align="center"><a href="https://github.com/anthonyche/today-mac/releases/latest">Download for Mac</a> · <a href="#build-on-your-mac">Build from source</a> · <a href="README.zh-CN.md">简体中文</a></p>

I wanted a place to plan my day without scheduling every hour of it.

> Press <kbd>⌥ Space</kbd><br>
> ☐ Call Jo · 2pm<br>
> ☐ Finish the draft

<p align="center">
  <img src="docs/demo.gif" alt="Adding an untimed task, moving it up, checking it off, then carrying field notes and a next step into tomorrow." width="640">
</p>

## Pick up where you left off

Drag the task you want to start with to the top. If the call interrupts your writing, select the task and press **⌘R** to leave yourself a line.

> **Finish the draft**<br>
> ↳ Start with the photos from the north trail.

Save with **⌘Return**. Press **⌘→** to move it to tomorrow. The note comes with it, right under the title, so you know where to start.

Check the task off and it appears in **Last 7 days**. When it's time to write a weekly update, copy the list as Markdown or save it as a file.

For anything left over, you can bring it forward, tuck it into **Later**, or leave it on its original day. You can also turn on automatic carryover in Preferences.

## Getting started

Download the [latest release](https://github.com/anthonyche/today-mac/releases/latest), unzip it, and drag **Today.app** to Applications. Open it once. Look for the sunrise in your menu bar. The app runs on macOS 13 or later, on Apple silicon and Intel.

Press **⌥ Space** from any app. Type `Call Jo 2pm` and hit **Return**. Add `Finish the draft` the same way. Press **Esc** to get back to work.

The download is ad-hoc signed and hasn't been notarized by Apple. macOS may block it. You can [build locally](#build-on-your-mac) with Apple's Command Line Tools.

Press **⌘,** to open Preferences. **Open at Login** starts Today when you sign in. If macOS needs your approval, use **Login Items…** to finish setup. **Show in Dock** adds the app icon to the Dock and the app switcher. Both options start off. The sunrise and your shortcut work either way.

Updating? Quit the running copy from the sunrise menu before replacing the app. Your Markdown files live separately.

## A few examples

| Type | What happens |
| --- | --- |
| `Walk to the library` | Adds a task to the day you're looking at. |
| `Call Jo tomorrow 3pm` | Puts it on tomorrow's list with a 15:00 label. |
| `Send the proof next Friday` | Uses the next occurrence of Friday. |
| `读完第三章 明天 10:00` | Adds it to tomorrow at 10:00. |
| `Try a new route later` | Files it in Later, without a date. |
| `\Call Jo tomorrow` | Keeps the words exactly as typed after the backslash. |

Leave a space before a trailing date or time. You can use `YYYY-MM-DD`, `today`, `tomorrow`, `next Friday` (or another weekday), `今天`, `明天`, `后天`, `later` or `以后`. A time is a label. It won't ring or reserve a calendar slot.

## Keyboard

| Shortcut | Action |
| --- | --- |
| **⌥ Space** | Show or hide Today from any app. Change this in Preferences if another app uses it. |
| **⌘N** · **Return** | Start a task · add it |
| **↑ ↓** · **Space** | Select a row · check or reopen |
| **⌘↑ ↓** | Reorder the selection |
| **⌘R** · **⌘E** · **⌘Return** | Leave a note · edit · save |
| **⌘→** · **⌘←** · **⌘L** | Next day · today · Later |
| **← →** | Browse days when a row is selected |
| **⌘⌫** · **⌘Z** | Delete · undo a list change |
| **⌘F** · **⌘,** | Search titles, notes and dates · preferences |
| **Esc** | Back or hide |

Double-click a row to edit. The row menu has the same actions. Drag between rows or onto the day or Later heading.

## Your files

Today works offline. Tasks live in `~/Library/Application Support/Today/` as plain UTF-8 Markdown. Right-click the sunrise and choose **Open Markdown folder**. Each day has a file like `2026-05-11.md`. Undated tasks go in `Later.md`.

```
# 2026-05-11

- [ ] Finish the field notes
  > Start with the photos from the north trail.
- [x] Book train tickets
- [ ] @14:30 Review the print proof
```

Use `- [-]` for a dismissed task. Notes start with two spaces and `> `. These are task files, so keep other notes in separate documents. If you edit them elsewhere, reopen the panel or choose **Reload**. Today checks for conflicting edits before saving. A temporary journal helps finish interrupted moves.

The app has no network client, accounts or analytics. Preferences stay in macOS defaults. Anyone with read access to the files can read the tasks. To back up your lists, copy the folder.

## Build on your Mac

With Apple's Command Line Tools and Swift 5.9 or newer installed, run this from the repository root.

```sh
make install
```

This builds a universal app and opens it from your user Applications folder. If there's already a copy there, quit the app and replace it manually with the one in `dist/`.

- `make app` builds the app and a ZIP in `dist/`.
- `make test` runs the storage and planning checks without Xcode.
- `make demo` renders the GIF with a sample notebook using the same SwiftUI panel. Run it in a Mac desktop session.

[MIT license](LICENSE)
