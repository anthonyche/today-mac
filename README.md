<p align="center">
  <img src="docs/icon.png" width="84" alt="">
</p>
<h1 align="center">Today</h1>
<p align="center"><strong>Clarity without distraction.</strong></p>
<p align="center"><a href="https://github.com/anthonyche/today-mac/releases/latest">Download for Mac</a> · <a href="#build-on-your-mac">Build from source</a> · <a href="README.zh-CN.md">简体中文</a></p>

I wanted a place to plan my day without scheduling every hour of it.

As a researcher, I often know when a paper is due. I rarely know what I'll be doing at 2 pm next Tuesday.

So I made **Today**, a quiet little Mac app for deciding what matters today, keeping sight of deadlines and remembering where to pick up tomorrow.

Free and open source. Your lists live in plain Markdown on your Mac.

<p align="center">
  <img src="docs/demo.gif" alt="Enter a paper deadline in AoE, finish an experiment, and leave a note about Figure 3. The next morning, the same deadline is one day closer." width="640">
</p>

*One paper, two mornings. The demo uses a sample notebook in New York.*

## Move the work. Keep the deadline.

Press **⌥ Space**, type `Submit paper due Jan 10 23:59 AoE` and press **Return**. In New York, the flag shows **Jan 11 · 06:59** and the days left. Move the paper to tomorrow and the deadline stays put.

Give a subtask its own date with `Revise Figure 3 due next Friday`. Leave the other steps undated. The flag turns amber with three days left and red when overdue. Fold the steps or **Later** and the nearest approaching or overdue deadline still shows. Checking off an item hides its flag.

- Use **… → Set deadline…** on any task or subtask. Click the flag to edit or remove it.
- Put the deadline last. In `Write the abstract tomorrow due Jan 10`, tomorrow is the day you plan to work on it. Jan 10 is the day it’s due. A deadline leaves **Now** and **Matrix** priorities alone.
- Dates use local time unless you specify [Anywhere on Earth (AoE)](https://www.ieee802.org/16/aoe.html), a fixed UTC−12 offset. Today keeps the original AoE date and time and shows the equivalent on your Mac. The countdown uses local calendar days.
- A date alone includes the whole day in the chosen zone. Add a time for an exact cutoff. A deadline by itself never requests Calendar access or sends a notification.

## Keep your list in sight

Press **⌥ Space** to open Today. Switch to your draft or inbox and the list stays in view. Press **⌥ Space** again to put it away, even while you're working in another app. For a quick peek that closes when you switch apps, turn off **Keep Open** in Preferences.

Drag an edge or a corner to resize the panel around the center of your screen. Today remembers the size and fits it to the display under your pointer when you open it. Press **⌘0** to return to the original size.

## What needs your attention?

Today opens in **List**. Type a task and press Return. You can decide when it matters later.

When a quick reply and a long draft are competing for your attention, press **⌘2**. **Matrix** shows the same day in four quadrants. The reply might be urgent. The draft might be important. Drag each one where it belongs, or choose **Priority** from the row menu. New tasks wait in **Unsorted**.

Select one of today's tasks and press **⌘K** to mark it **Now**. Press **⌘1** to return to the list with that task at the top. Choosing another moves the pin.

Check off a task and it stays crossed out for a moment before moving to **Done**, newest first. Fold the section down to a count, or click a checkmark to reopen a task in its quadrant. Subtasks stay with their parent.

## Pick up where you left off

If a call interrupts your writing, select the task and press **⌘R** to leave yourself a line.

> **Submit paper**<br>
> ↳ Check the outlier in Figure 3.

Save with **⌘Return**. Press **⌘→** to move it to tomorrow. The note comes with it, right under the title, so you know where to start.

Check the task off and it appears in **Last 7 days**. When it's time to write a weekly update, copy the list as Markdown or save it as a file.

For anything left over, you can bring it forward, tuck it into **Later**, or leave it on its original day. You can also turn on automatic carryover in Preferences.

## A few steps, tucked away

Select a task and press **⌘Return** or click **+** on its row. Type a subtask, press **Return**, and keep going. **Esc** closes the input. Click **1/3** to fold the list or open it again. Double-click a step to rename it.

Click the trash icon beside any task or subtask to delete it. Use **Undo** at the bottom or press **⌘Z** to restore it. Restoring a task brings back its notes and subtasks.

Steps travel with their task. You decide when the whole task is done.

A subtask like `Call Jo at 3 pm UK time` shows the local time as you type. Press **Return** to save and review the Calendar option. Already wrote it down? Expand the parent and click the time beside the step, or use **Add to Calendar…** in its menu. This also works on steps saved in older versions.

A time without a date uses the parent’s day. Include a date for a step in **Later**, for example `Call Jo tomorrow at 3 pm UK time`. A subtask can land on a different local date without moving the parent.

## Join from the list

Paste a Zoom, Microsoft Teams or Google Meet invitation link right into a task or subtask.

`Call Jo 3pm UK time https://zoom.us/j/000000000`

Save it and the long URL becomes **Join ↗**. Click it to open the meeting on your Mac. You can skip the time entirely. A link in a task note works too. Each subtask keeps its own link.

For a timed call, check **Include Zoom link** to put the full link in the Calendar event’s URL field. The box starts unchecked for each event. If there are several links, choose one in the order you pasted them.

Today recognizes common direct HTTPS meeting links locally. It keeps the complete URL, including any embedded passcode, in your Markdown. Recognized meeting links are left out of **Last 7 days**. Other URLs remain part of the text.

## When the time matters

Type `Call Jo tomorrow UK time 3pm`. On a Mac in New York, the preview might show **15:00 London → 10:00 New York**. Today accounts for the date, including the weeks when only one country has changed its clocks. A call just after midnight in London can land on the previous day's list in New York.

After saving a timed task, choose **Not now** to keep it on your list, or choose a duration and **Add to Calendar**. You can also open the task menu later.

Today asks for Calendar access only when you confirm. It requests write-only access on macOS 14 and newer. macOS 13 uses the older Calendar permission. Today never reads existing events. Your default calendar receives the title, time and any meeting link you explicitly include. It may sync with your calendar account. Note text and other checklist items stay local. This creates a separate event. Changes or undo in Today leave that event alone.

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
| `Submit paper due Jan 10` | Keeps the task on this page and counts down to the next Jan 10. |
| `提交论文 1月10日截止` | Sets the same date using Chinese text. |
| `Send the proof next Friday` | Uses the next occurrence of Friday. |
| `读完第三章 明天 10:00` | Adds it to tomorrow at 10:00. |
| `Try a new route later` | Files it in Later, without a date. |
| `\Call Jo tomorrow` | Keeps the words exactly as typed after the backslash. |

Leave a space before a trailing date or time. You can use `YYYY-MM-DD`, `today`, `tomorrow`, `next Friday` (or another weekday), `今天`, `明天`, `后天`, `later` or `以后`. Use `3pm`, `3:30 pm` or `15:30`. With no zone, times are local. For another zone, put `UK time`, `ET`, `PT`, `UTC`, `北京时间` or an IANA name such as `Asia/Tokyo` next to the time. Relative dates refer to that zone. Today saves the converted local day and time in Markdown. If a clock change makes a time ambiguous, enter it in UTC.

## Keyboard

| Shortcut | Action |
| --- | --- |
| **⌥ Space** | Show or hide Today from any app. Change this in Preferences if another app uses it. |
| **⌘+** · **⌘−** · **⌘0** | Enlarge the panel · shrink it · reset its size |
| **⌘1** · **⌘2** | List · Matrix |
| **⌘K** | Set or clear Now on a selected task for today |
| **⌘N** · **Return** | Start a task · add it |
| **↑ ↓** · **Space** | Select a row · check or reopen |
| **⌘Return** on a selected row | Add a subtask |
| **⌘↑ ↓** | Reorder the selection |
| **⌘R** · **⌘E** · **⌘Return** | Leave a note · edit · save |
| **⌘→** · **⌘←** · **⌘L** | Next day · today · Later |
| **← →** | Browse days when a row is selected |
| **⌘⌫** · **⌘Z** | Delete · undo a list change |
| **⌘F** · **⌘,** | Search tasks, subtasks, notes and dates · preferences |
| **Esc** | Back or hide |

Double-click a row to edit. The row menu has the same actions. Drag between rows, or drop a task anywhere in Later, even when folded. Drag it back to the day when you’re ready.

## Your files

Today works offline. Tasks live in `~/Library/Application Support/Today/` as plain UTF-8 Markdown. Right-click the sunrise and choose **Open Markdown folder**. Each day has a file like `2026-05-11.md`. Undated tasks go in `Later.md`.

```
# 2026-12-19

- [ ] Submit paper
  <!-- today: due=2027-01-10T23:59@AoE -->
  > Check the outlier in Figure 3.
  - [x] Rerun the baseline
    <!-- today: due=2026-12-19 -->
  - [ ] Revise Figure 3
    <!-- today: due=2026-12-22 -->
  - [ ] Upload the final PDF
```

Indent subtasks by two spaces. Use `- [-]` for a dismissed task. Notes start with two spaces and `> `. These are task files, so keep other notes in separate documents. If you edit them elsewhere, reopen the panel or choose **Reload**. Today checks for conflicting edits before saving. A temporary journal helps finish interrupted moves.

Today 0.5 reads existing lists without a migration. Deadlines, priorities, Now and completion order are Markdown comments. These comments stay out of weekly exports. Versions before 0.5 cannot read files with `due=` comments. Back up your folder before downgrading.

The app has no network client, accounts or analytics. Preferences stay in macOS defaults. Anyone with read access to the files can read the tasks. To back up your lists, copy the folder.

## Build on your Mac

With Apple's Command Line Tools and Swift 5.9 or newer installed, run this from the repository root.

```sh
make install
```

This builds a universal app and opens it from your user Applications folder. If there's already a copy there, quit the app and replace it manually with the one in `dist/`.

- `make app` builds the app and a ZIP in `dist/`.
- `make test` checks the notebook, deadlines, AoE conversion, priority changes, completion order, undo, time zones, subtasks, meeting links and Calendar consent with an in-memory calendar.
- `make demo` renders the GIF with a sample notebook using the same SwiftUI panel. Run it in a Mac desktop session.

[MIT license](LICENSE)
