# Using Today

[Today for Mac](../README.md) · [简体中文](GUIDE.zh-CN.md)

## Getting started

Download the ZIP from the [latest release](https://github.com/anthonyche/today-mac/releases/latest), unzip it, and drag **Today.app** to Applications. Open it once. Look for the sunrise in your menu bar. The app runs on macOS 13 or later, on Apple silicon and Intel.

Press **⌥ Space** from any app. Type `Call Jo 2pm` and hit **Return**. Add `Finish the draft` the same way. Press **Esc** to get back to work.

The download is ad-hoc signed and hasn't been notarized by Apple. macOS may block it. You can [build locally](#build-on-your-mac) with Apple's Command Line Tools.

Press **⌘,** to open Preferences. **Open at Login** starts Today when you sign in. If macOS needs your approval, use **Login Items…** to finish setup. **Show in Dock** adds the app icon to the Dock and the app switcher. Both options start off. The sunrise and your shortcut work either way.

Updating? Quit the running copy from the sunrise menu before replacing the app. Your Markdown files live separately.

## A few examples

| Type | What happens |
| --- | --- |
| `Walk to the library` | Adds an untimed task to the page you’re viewing. |
| `Call Jo on Friday` | Puts the call on Friday’s list. |
| `Send the draft due Friday` | Keeps the draft on this page with a Friday deadline. |
| `Revise tomorrow by Fri at noon` | Plans work for tomorrow with a Friday 12:00 cutoff. |
| `Call Jo Fri at 3 p.m. UK time` | Converts the appointment to your time zone and offers to add it to Calendar. |
| `Review in 2 weeks` | Plans the review 14 days from today. |
| `Submit due in 3 days` | Sets a deadline three calendar days from today. |
| `Send slides by EOD` | Due at the end of today, with no Calendar event. |
| `Send slides Friday by 5pm` | Sets the same cutoff as `Send slides by 5pm Friday`. |
| `提交论文 下周五下午三点半截止` | Due at 15:30 on Friday of next week. |
| `Try a new route later` | Files it in Later. |
| `\Publish by Friday` | Keeps the words after the backslash as a literal title. |

## How Today reads a line

Use the same deadline phrases on tasks and subtasks. In `Call Jo tomorrow 3pm UK time due Friday 23:59 AoE`, the call and the deadline have separate clocks. Only the call can create a Calendar event, and only after you confirm.

- **Weekdays.** `due Friday`, `due this Friday` and `by Fri` use the first Friday on or after today. `next Friday` always looks strictly ahead. On a Friday that means seven days later. For a plan without a time, write `on Friday`. This keeps titles like `Black Friday` intact.
- **Dates.** Try `tomorrow`, `tmrw`, `day after tomorrow`, `in a week`, `Jan 10th`, `10 Jan 2027` or `2027-01-10`. A month and day without a year use the next occurrence, including today.
- **Local time.** `Call 12/22 1:30pm` means December 22 at 13:30 in your Mac’s time zone. Add `(New York Time)` to convert from Eastern time. If Today doesn’t recognize a zone like `(Example Time)`, it keeps the label in the title and shows the local time it will use. Press Return to save. Calendar still asks for confirmation.
- **Clocks.** Use `noon`, `3pm`, `3:30 p.m.` or `15:30`. For appointments, put `UK time`, `ET`, `PT`, `UTC`, `北京时间` or a name such as `Asia/Tokyo` next to the clock. Relative dates use the specified time zone. Deadlines support local time and AoE.
- **Uncertain dates.** Today doesn’t assign a time to “afternoon” or pick a day for “next week”. Use a date alone or specify a time. Start a task with a backslash to keep the wording as written.

Swift rules and the system time zone database handle parsing on your Mac. No language model or network connection is involved.

[Date phrases](../Sources/TodayCore/DatePhrase.swift) · [Clocks](../Sources/TodayCore/TimeHints.swift) · [Deadlines](../Sources/TodayCore/Deadline.swift) · [Meeting links](../Sources/TodayCore/Meeting.swift)

## Deadlines

Press **⌥ Space**, type `Submit paper due Jan 10 23:59 AoE` and press **Return**. In New York, the flag shows **Jan 11 · 06:59** and the days left. Move the paper to tomorrow and the deadline stays put.

Give a subtask its own date with `Check references due next Friday`. Leave the other steps undated. The flag turns amber with three days left and red when overdue. Fold the steps or **Later** and the nearest approaching or overdue deadline still shows. Checking off an item hides its flag.

- Use **… → Set deadline…** on any task or subtask. Click the flag to edit or remove it.
- Put the deadline last. In `Write the abstract tomorrow due Jan 10`, tomorrow is the day you plan to work on it. Jan 10 is the day it’s due. A deadline leaves **Now** and **Matrix** priorities alone.
- Deadlines use local time unless you specify [Anywhere on Earth (AoE)](https://www.ieee802.org/16/aoe.html), a fixed UTC−12 offset. Today keeps the original AoE date and time and shows the equivalent on your Mac. The countdown uses local calendar days.
- In New York, `due Jan 10 AoE` includes the full day and expires at 07:00 on Jan 11. An explicit `due Jan 10 23:59 AoE` expires one minute earlier. In July, 23:59 AoE is 07:59 the following morning.
- For a scheduled task, type `Call Jo Jan 10 23:59 AoE`. Today converts the time and offers to add it to Calendar. You can also write `AoE time` or `(AoE)`.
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

If a call interrupts your work, select the task and press **⌘R** to leave yourself a line.

> **Finish the slides**<br>
> ↳ Slide 6 — add the demo link.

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

Today works offline. Tasks live in `~/Library/Application Support/Today/` as plain UTF-8 Markdown. Right-click the sunrise and choose **Open Markdown folder**. Each day has a file like `2026-12-19.md`. Undated tasks go in `Later.md`.

```
# 2026-12-19

- [ ] Submit paper
  <!-- today: due=2027-01-10T23:59@AoE -->
  > Page 4 — check the last citation.
  - [x] Rerun the baseline
    <!-- today: due=2026-12-19 -->
  - [ ] Check references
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

[MIT license](../LICENSE)
