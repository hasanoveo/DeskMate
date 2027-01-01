# Decisions

Decisions that have been made and the reasons behind them. When a decision changes, the old one is not deleted —
it is kept with a "superseded by D-NNN" note.

---

## D-001 — Native Swift + SwiftUI

**Date:** 2026-11-26
**Decision:** The app is written as a native macOS app in Swift and SwiftUI.
**Why:** Sharing by mail, PDF, Keychain, notifications and the menu bar are the system's own capabilities;
it is lighter and faster than Electron/Tauri. Only macOS is targeted, so cross-platform support is not needed.

## D-002 — Local-first storage

**Date:** 2026-11-26
**Decision:** All data is stored in a local database (SQLite) on the user's Mac. There is no synchronization.
**Why:** The app is for personal use on one Mac; data does not leave the device.
**Note:** The specific library (SwiftData / GRDB) is chosen during Phase 0 planning.

## D-003 — AI provider: local GLM by default, cloud APIs as an option

**Date:** 2026-11-26
**Decision:** The default provider is a local model behind an OpenAI-compatible API; GLM is the first one used.
Claude and other cloud APIs can be added in Settings. The model sits behind one common interface.
**Why:** By default the user's data does not leave the Mac; a more capable cloud model remains available as an option.
**Note:** The local provider is expected to offer an OpenAI-compatible API with tool calling.
Checking this against a real model is the first step of Phase 2.

## D-004 — Mail and calendar: Exchange, including on-premises mailboxes

**Date:** 2026-11-26
**Decision:** The mail and calendar integration must work with Exchange setups whose mailboxes are on-premises
(hybrid deployments included), where Microsoft Graph may be unavailable.
**Consequence:** The access method (EWS / an account added to macOS) is researched separately before Phase 3.
"Sharing by mail" in Phase 1 does not depend on it — it opens the system's mail compose window.

## D-005 — Interface in two languages: Azerbaijani and English

**Date:** 2026-11-26
**Decision:** Localization is built in from the start; the language is changed in Settings.
**Why:** Adding it later means reworking every screen.

## D-006 — Personal use, but set up by anyone

**Date:** 2026-11-26
**Decision:** No value that belongs to a person or an organization lives in the code; all of them come from Settings.
**Why:** The app is written for one person, but another user must be able to set it up for themselves without
changing the code.
**Out of scope:** multi-user mode, accounts, a server side.

## D-007 — Jira and Confluence: self-hosted servers, per-user token

**Date:** 2026-11-26
**Decision:** The integration supports self-hosted (non-Cloud) Jira and Confluence instances. It works through the
server's REST API with the user's own API token. The server address and the token are entered in Settings;
the token is stored in Keychain.
**Consequence:** The agent sees only what that user is allowed to see.

## D-008 — Cloud provider: available, off by default

**Date:** 2026-11-26
**Decision:** Support for cloud APIs (Claude and others) is built into the app, but it is off by default
and works only after the user enters a key in Settings and turns it on.
**Why:** Sending data to a cloud provider is the user's decision; the app must not make it for them.
**Note:** Controlling which data sources (tasks/notes, mail, Jira, Confluence) a cloud provider may see
through separate permissions is settled in the Phase 2 discussion.

## D-009 — Minimum macOS 26

**Date:** 2026-11-26 (Plan 001, Q1)
**Decision:** The app targets macOS 26 and later.
**Why:** Development and testing happen on macOS 26; a version that cannot be tested is not supported.
The minimum can be lowered later if needed.

## D-010 — Database: GRDB (SQLite)

**Date:** 2026-11-26 (Plan 001, Q2) · refines D-002
**Decision:** The local database is built on SQLite with the GRDB library.
**Why:** Full-text search (FTS5) is needed for task/note search and for the agent; migrations are explicit;
a backup is one file. Search and migrations are weak in SwiftData.

## D-011 — Project structure: a thin Xcode project + a local Swift package

**Date:** 2026-11-26 (Plan 001, Q3)
**Decision:** The Xcode project is written by hand and holds only the app target; all code is in the
`Packages/DeskMateKit` package (Core, Storage, DesignSystem).
**Why:** No dependency on Homebrew or XcodeGen; the project file stays small; logic is checked with `swift test`,
without Xcode.
**Fallback:** if the project file does not work, an empty project is created in Xcode by hand.

## D-012 — Bundle ID: `app.deskmate.DeskMate`

**Date:** 2026-11-26 (Plan 001, Q4)
**Decision:** The bundle ID is not tied to an organization (consistent with D-006).

## D-013 — App Sandbox + Hardened Runtime

**Date:** 2026-11-26 (Plan 001, Q5)
**Decision:** The app is built with App Sandbox and Hardened Runtime turned on.
**Why:** System-level protection for an app that handles sensitive data and tokens.
**Consequence:** File paths are asked from the system (the container folder); the entitlements the integrations
need (network, calendar and so on) are each added separately in their own plan.

## D-014 — System menu items stay in the macOS language

**Date:** 2026-11-26 (Plan 001, step 9)
**Decision:** The app's own texts (sections, empty states, our own menu items, Settings) are fully localized in AZ
and EN. The items macOS provides (About, Hide, Quit, the Window menu, the View/Window titles, Show Sidebar,
Enter Full Screen) are not replaced and stay in the system language.
**Why:** macOS has no Azerbaijani localization, so these items appear in English in AZ mode.
Replacing them with our own items is only partly possible: the menu titles and the Window menu would still be
in English, and the result would look mixed. Leaving system behavior alone is more stable (DESIGN.md §1.6).

## D-015 — Main window structure: two-column split view + content area

**Date:** 2026-11-26 (Plan 001, step 7)
**Decision:** `NavigationSplitView` has two columns (sidebar + content). In the content area the list and the detail
sit side by side; when the area is narrower than `Layout.detailVisibilityThreshold` the detail is hidden. While the
detail is visible the list column has a fixed ideal width (the user cannot drag to resize it).
**Why:** A three-column `NavigationSplitView` ties the window's minimum width to the sum of all columns (769 pt),
so the detail cannot be hidden in a narrow window. `HSplitView` was tried — it raised the minimum width to 997 pt.
**Consequence:** The minimum window is 468×452 pt. If the list column's width needs to be adjustable, that is
solved separately (see ROADMAP → Ideas).

## D-016 — Language change: content immediately, menus on the next launch

**Date:** 2026-11-26 (Plan 001, step 12)
**Decision:** The chosen language is applied to window content immediately through SwiftUI's `\.locale` environment;
at the same time the app's `AppleLanguages` value is written, and menus and other texts resolved by the system change
on the next launch. The "System" choice removes this value. Texts that AppKit reads from the bundle (the window title)
are passed as ready-made text in the chosen language. Date and number texts (`LocalizedFormatting`) take the language
as an explicit parameter.
**Why:** macOS does not allow changing the menu language of a running app; requiring a restart for content is
unnecessary. Settings has a one-line explanation (Plan 001 risk table).

## D-017 — Settings in `UserDefaults`, secrets in Keychain

**Date:** 2026-11-26 (Plan 001, step 11)
**Decision:** Non-secret settings (language, appearance and so on) are stored in `UserDefaults` through the typed
`SettingsStore` in Core; every setting has a fixed key and a default value, and an unrecognized value falls back to
the default. UI state (the selected section) is stored under a separate key and is not a setting. API keys and tokens
are never written to `UserDefaults` — only to Keychain (CLAUDE.md §6).
**Why:** Simple, sandbox-friendly, tested with a separate domain; one place for exporting/importing settings
(Phase 4).

## D-018 — Deadline: local day + optional time

**Date:** 2026-11-26 (Plan 002, T1)
**Decision:** A deadline is two fields: `dueDate` — a local calendar day (`"YYYY-MM-DD"`), `dueTime` — an optional
wall-clock time (`"HH:mm"`). A deadline without a time passes at the end of the day; a deadline with a time passes
at that time.
**Why:** "Friday" is a day, not an instant — a task must not slide to another day when the time zone changes.
View queries are plain text comparisons.

## D-019 — Deleting: removed from the database, restored with ⌘Z

**Date:** 2026-11-26 (Plan 002, T2)
**Decision:** A deleted task is removed from the database; ⌘Z restores it fully with the same `id`. There is no
trash; the undo history is cleared when the app quits. Deleting has no confirmation dialog.
**Why:** DESIGN §1.8 — a reversible action gets ⌘Z, not a confirmation.
**Refined in Plan 012:** in the sidebar a project or tag is deleted not with a plain ⌫ but with ⌘⌫ and the context
menu (D-116).

## D-020 — The task model is named `TaskItem`

**Date:** 2026-11-26 (Plan 002, T3)
**Decision:** The task type in Core is called `TaskItem`.
**Why:** To avoid a clash with Swift's `Task` (concurrency) type.

## D-021 — All changes go through `TaskEditor`

**Date:** 2026-11-26 (Plan 002, T4)
**Decision:** Task writes (create, delete, complete, deadline, priority, text) are made only with `TaskEditor` in
Storage: it writes to the database and registers the inverse action in the window's `UndoManager`; undo registers
its own inverse (redo). Typing text does not create undo steps — everything typed is one step when the field loses
focus. Action names (`TaskAction`) are localized in the app.
**Why:** Undo works the same for every action and is tested without UI. The agent (Phase 2) will write the same way.

## D-022 — Lists observe the database live, "now" is refreshed regularly

**Date:** 2026-11-26 (Plan 002, T5)
**Decision:** The app's `TaskStore` observes all tasks with GRDB `ValueObservation`; views are computed with
`TaskViewRules` in Core. "Now" is refreshed every minute, when the day/clock/time zone changes, and when the Mac
wakes from sleep.
**Why:** A change made in one place shows up everywhere immediately; "Today" and the overdue colors do not go stale.

## D-023 — Deadline language: AZ and EN always, numeric dates are day.month

**Date:** 2026-11-26 (Plan 002, T6)
**Decision:** `DeadlineParser` recognizes AZ and EN phrases regardless of the interface language; letters are
compared without diacritics, and dative/ablative suffixes are accepted; a numeric date is always day.month(.year).
The whole text must be understood, otherwise nothing changes. A weekday name always means the next such day
(today does not count).
**Why:** The user writes in two languages; "5.12" must not be ambiguous; a wrongly recognized deadline is worse
than an unrecognized one.

## D-024 — Task timestamps are whole milliseconds in the database

**Date:** 2026-11-26 (Plan 002, step 3)
**Decision:** `createdAt`, `updatedAt` and `completedAt` are stored in the database as whole milliseconds since 1970
(integers); `TaskEditor` also rounds timestamps to the millisecond.
**Why:** A date read back from GRDB's text format differed from the written one by a few ulps — equality comparison
and undo broke. An integer comes back exactly.

## D-025 — Priority has two levels; natural language only in the deadline field

**Date:** 2026-11-26 (Plan 002, Q2, Q3)
**Decision:** Priority: normal / high (only "high" is shown). A deadline is written in natural language only in the
deadline popover; there is no automatic recognition from the title.
**Why:** A calm interface; the risk of misreading ordinary words in a title ("Friday meeting"). Recognition from the
title is in ROADMAP → Ideas.

## D-026 — The app's name: DeskMate

**Date:** 2026-11-26
**Decision:** The app's final name is **DeskMate**. The icon, the logo and the About window are made with this name
(Plan 007).
**Note:** The brand color is used only in the icon and the logo; the interface's accent color remains the system
color (D-001, `DESIGN.md` §9).

## D-027 — Project: a task has at most one project; deleting a project keeps its tasks

**Date:** 2026-11-26 (Plan 003, Q2, Q4, T1)
**Decision:** The project is a field of the task (`task.projectId`, `ON DELETE SET NULL`). When a project is deleted
its tasks are left without a project, no confirmation is asked, and ⌘Z brings back the project and the links.
A project has no color, icon or counter; in the sidebar projects are sorted alphabetically for the chosen language.
The project view shows only open tasks (Q6).
**Why:** A simple, predictable model; color only carries meaning (DESIGN §1.4); a reversible action has no dialog
(D-019).
**Changed in Plan 012:** a note has a project too, and deleting a project leaves its notes without a project as well;
the project view also shows notes (D-117, D-119).

## D-028 — Tags: a separate table, shared by tasks and notes

**Date:** 2026-11-26 (Plan 003, Q2, T2)
**Decision:** A task can have several tags. Tags live in the `tag` table, the relation to tasks in `task_tag`.
Plan 005 adds `note_tag` in the same shape. In the sidebar tags are in a collapsible "Tags" section; they have
their own view too.
**Why:** The same tag should group both tasks and notes.

## D-029 — Names are compared by a folded key

**Date:** 2026-11-26 (Plan 003, T3)
**Decision:** Project and tag names are compared by `nameKey`: lowercase, no diacritics, ə → e, ı/İ → i. A second
project or tag with the same key is not created; the existing one is selected instead. Renaming to someone else's
name is rejected ("This name is already taken"). Folding is one helper in Core (`TextFolding`); `DeadlineParser` and
the picker's search use it as well, and search will use it in Plan 004.
**Why:** "Zəng" and "zeng" must not become two separate tags; typing without Azerbaijani letters must work.

## D-030 — A tag lives only while it is in use

**Date:** 2026-11-26 (Plan 003, T4)
**Decision:** A tag removed from its last task (or whose last task is deleted) is deleted in the same undo step.
There is no separate screen for managing tags; the "Tags" section is visible only when there are tags.
**Why:** The sidebar stays clean and unused tags do not pile up.

## D-031 — Subtask: a simple checklist inside the task

**Date:** 2026-11-26 (Plan 003, Q3, T5)
**Decision:** A subtask has only a title and a done/not done state (no deadline, notes or tags). Subtasks live in
the `subtask` table (`CASCADE`, ordered by `position`). Completing a task does not touch its subtasks; completing
all subtasks does not complete the task. When a task is deleted, ⌘Z brings it back in full, with its subtasks, tags
and project link.
**Why:** A calm interface; a step that needs a deadline should be a task of its own.

## D-032 — Sidebar selection: a section, a project or a tag

**Date:** 2026-11-26 (Plan 003, T6)
**Decision:** The selection is a `SidebarItem` and is stored under the old key: for a section its name (as in
Plan 001/002), for a project/tag `"project:<uuid>"` / `"tag:<uuid>"`. If the selected project or tag no longer
exists, "All" is shown.
**Why:** ⌘1–⌘5 and state restoration stay unchanged; the app never lands on a deleted item.

## D-033 — Writes are a list of changes, in one transaction

**Date:** 2026-11-26 (Plan 003, T7, steps 2–3) · refines D-021
**Decision:** Every action (`TaskEditor`) is a list of `DataChange` values: each primitive change carries the whole
row and yields its own inverse. The list is written in one transaction (if one fails, none is written). Undo writes
the inverse list. Project, tag and subtask actions work the same way; cascading deletes are written explicitly
(for example, when a task is deleted, its subtasks and links go first).
**Why:** Complex actions (task + subtasks + tags) are undone completely and reliably; the agent will write the
same way.

## D-034 — One picker for projects and tags

**Date:** 2026-11-26 (Plan 003, T8)
**Decision:** The project (⇧⌘M) and the tags (⇧⌘T) are chosen with the same searchable popover: folded filtering as
you type, ↑/↓, Enter, Esc, and "Create “…”" for a new name. Projects are single-select (with a "No Project" item),
tags are multi-select with checkmarks (the popover stays open). `NSTokenField` is not used. On opening, the highlight
is on the current selection.
**Why:** The two pickers behave the same; no AppKit bridge is needed.

## D-035 — Tasks, projects, tags and subtasks in one live observation

**Date:** 2026-11-26 (Plan 003, T9) · refines D-022
**Decision:** `TaskStore` reads everything as one `TaskLibrary` with one `ValueObservation`.
**Why:** The list, the sidebar and the detail always show the same state.

## D-036 — A focused subtask takes the Task menu's ⌘↩ and ⌘⌫ commands

**Date:** 2026-11-26 (Plan 003, step 9)
**Decision:** While a subtask's title has focus, "Mark as Completed" (⌘↩) and "Delete" (⌘⌫) in the Task menu apply
to that subtask and their titles change ("Mark Subtask as Completed", "Delete Subtask").
**Why:** Without this a subtask could not be completed from the keyboard (DESIGN §1.5). It was not foreseen in the
plan; it was approved after a check in the running app.

## D-037 — App icon: Icon Composer format, as text files

**Date:** 2026-11-26 (Plan 007, T1–T3)
**Decision:** The icon's source is `App/AppIcon.icon`: a hand-written `icon.json` (background, two glass groups —
the dots and the cursor, `*-specializations` for dark mode) + vector SVG layers. Because `App/` is a synchronized
folder it becomes a resource automatically; the target has only `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` and no
`Assets.xcassets`. `actool` compiles it into `Assets.car` (Liquid Glass) and `AppIcon.icns`. Check renders are made
with `ictool ... --design-generation 26`.
**Why:** The Icon Composer GUI is not needed; one source yields every appearance and size; a change shows up in git
as text. The document can still be opened and edited in Icon Composer.

## D-038 — Brand: "the assistant that writes", indigo; logo in `Brand/`

**Date:** 2026-11-26 (Plan 007, Q1, Q2, Q6) · refines D-026
**Decision:** The icon and the logo are two "thinking" dots + a text cursor, with no face. The brand color is indigo
`#4B3FD6` (in the icon's dark variant the background is `#1E1B3A` and the mark `#C9C4FF`). The logo mark is the
icon's foreground layers without a background: `Brand/logo-mark.svg` (colored) and `Brand/logo-mark-mono.svg`
(`currentColor`). The logo enters the app bundle at its first real use (the PDF header — Plan 006).
**Why:** The icon should show "AI native" in a simple form; indigo differs from the system's blue accent color.
The interface's accent color remains the system color (`DESIGN.md` §9).
**Note:** The first three concepts were rejected.

## D-039 — About: our own small window

**Date:** 2026-11-26 (Plan 007, Q3–Q5, T4, T5)
**Decision:** The standard About item in the app menu is replaced with our own ("About DeskMate", localized in AZ
and EN in line with D-014), which opens a separate single-instance `Window` scene: the icon
(`NSApp.applicationIconImage`), the name, "Version 0.1" (the marketing version only, `AppVersion` in Core) and a
one-line description. Nothing else. The window has a fixed size, cannot be minimized and is not restored. The icon
follows the system's icon style (like the Dock).
**Why:** In the system's standard panel the word "Version" always appears in English (macOS has no AZ), and its
layout cannot be driven by tokens.

## D-040 — Search: one FTS5 table, text folded in Swift

**Date:** 2026-11-26 (Plan 004, T1, T2, T5) · refines D-010, D-029
**Decision:** All searchable items are in one FTS5 table: `search_index(kind, itemId, title, body)` (`kind` and
`itemId` are not searched; the tokenizer is `unicode61 remove_diacritics 2`). For now `kind = 'task'`; a task's
`body` is its notes + subtask titles. In Plan 005 notes are written to the same table with `kind = 'note'`. Text
written to the index and the query are folded in Swift with `TextFolding.fold`. The snippet shown in a result is cut
in Swift from the original text, not by SQLite. The table is created by the `v5-create-search-index` migration,
which also indexes existing tasks.
**Why:** SQLite's own folding folds ü, ö, ş, ç, ğ, İ, but not **ə** and **ı** ("sobe" did not find "Şöbə", "iliq" did
not find "Ilıq" — verified by experiment). Folding must be the same everywhere (names, deadlines, search). Because
FTS stores folded text, SQLite's `snippet()` would lose the Azerbaijani letters.

## D-041 — The search index is updated in the same transaction as writes

**Date:** 2026-11-26 (Plan 004, T3) · refines D-033
**Decision:** After `TaskRepository.apply` writes the change list, in the same transaction it rewrites the index row
of every task whose text changed, from the stored task and subtasks (and deletes the row if the task is gone).
Completion, deadline, project and tag changes do not touch the index. The repository's other write paths update the
index as well. SQLite triggers are not used.
**Why:** All writes, ⌘Z included, go through this path (D-033). A trigger cannot call the folding done in Swift.

## D-042 — The search query and the order of results

**Date:** 2026-11-26 (Plan 004, T4, Q5)
**Decision:** The typed text is folded and split into words (letters and digits form a word, everything else is a
separator); every word is searched in quotes, as a prefix (`"hesab"*`), and all words are required. Operator words
(AND, NOT) and symbols are plain text. Search covers the title, the notes and subtask titles; completed tasks are
found too. Order: open tasks first, then `bm25` (title 5, body 1).
**Why:** "hesab" (account) should find "hesabat" (report); the user must never run into query syntax; a match in
the title matters more.

## D-043 — ⌘K command palette: the single place for search

> **Changed in Plan 018 (D-152):** when the keyboard is in the text of a note or of a task's notes, ⌘F searches that
> text.

**Date:** 2026-11-26 (Plan 004, Q1–Q4, T6)
**Decision:** Search lives only in the ⌘K palette; ⌘F (Edit → "Find…") and the search button in the toolbar open it
too. The palette is an overlay inside the main window (there is no separate `NSPanel`). Groups: Tasks (at most 7),
Go To (sections, projects, tags; at most 5), Commands (general commands; if a task is selected, its commands appear
as you type). Navigation from the palette and from a notification takes the same path (`AppNavigator`): if the task
is in the current view it is selected there, otherwise in "All", or in "Completed" if it is completed; in a narrow
window it opens in place. The rules for results are in Core (`PaletteResults`).
**Why:** Finding, navigating and running commands in one place — a calm interface (DESIGN §6); the window system
stays simple.

## D-044 — Deadline reminders: when and how

**Date:** 2026-11-26 (Plan 004, Q6, Q7, T7–T9)
**Decision:** A deadline with a time gets one notification — at the deadline time, or earlier by the lead time set
in Settings. If the lead moment has already passed, the notification moves to the deadline time only if that moment
was before the task's last change (the deadline was set late); otherwise the lead notification has already been
shown and there is no second one. Deadlines without a time fire that day at the chosen time (default 09:00): under
the task's own title if it is the only one that day, as one summary notification if there are several
("Today: 3 tasks"). There is no notification for a time in the past or for a completed task. The plan is a pure
function in Core (`ReminderPlanner`); the nearest 60 notifications are scheduled. Notifications are bound to
wall-clock time with a calendar trigger that has no time zone. `ReminderScheduler` reconciles the system's pending
notifications with the plan (it only adds/removes the difference): at launch, when tasks, the time, settings or the
language change, and when the app becomes active. The text is in the app's language; the identifier reflects the
time, the content and the text.
**Why:** A reminder must not slide when the time zone changes (D-018); five notifications at the same moment in the
morning are noise; applying the lead rule literally would produce a repeat notification after every lead
notification (agreed in step 9). The system keeps 64 pending notifications per app.
**Limitation:** if the app is not opened for a long time, reminders beyond the 60th are not scheduled — the next
ones are added at every launch.

## D-045 — Notification permission is asked when first needed

**Date:** 2026-11-26 (Plan 004, Q8, T11)
**Decision:** Reminders are on, permission has not been asked and the plan is not empty → permission is asked
(however the deadline was set); also when reminders are turned on in Settings. If permission is denied, deadlines
work as usual and no notifications are scheduled; Settings → Tasks shows one line and an "Open System Settings"
button. If permission is granted later, all notifications are scheduled when the app becomes active.
**Why:** Ask for permission only when it means something; the initial variant ("the first deadline with a time")
would never ask someone who uses deadlines without a time.

## D-046 — Responding to a notification: a click opens the task, the button completes it

**Date:** 2026-11-26 (Plan 004, Q9, T10) · consistent with D-021
**Decision:** The notification delegate (`NotificationResponder`) is set up in `applicationWillFinishLaunching` of
the `NSApplicationDelegateAdaptor`, so a click or button press that arrives while the app is closed is not lost.
Notifications are shown while the app is frontmost too. A click opens the task (by the D-043 rule) or, for a summary
notification, "Today"; it opens the main window if it is closed; if tasks have not been read yet the request waits;
a deleted task → "All". "Mark as Completed" is written with `TaskEditor`, without an undo registration.
**Why:** All writes go through one place; a notification does not belong to the window's undo history.
**Note:** "Remind me later" (snooze) is in ROADMAP → Ideas.

## D-047 — Reminder settings

**Date:** 2026-11-26 (Plan 004, Q10, T12) · consistent with D-017
**Decision:** Three settings in Settings → Tasks: `settings.reminders.enabled` (bool, on by default),
`settings.reminders.lead` (`atTime`, `minutes5`, `minutes15`, `minutes30`, `hour1`; default `atTime`),
`settings.reminders.untimedTime` (`"HH:mm"`, default `09:00`). An unrecognized value falls back to the default.
The notification sound is in the macOS notification settings.
**Why:** All settings in one place (CLAUDE.md §7); the app works without touching settings (DESIGN §1.7).

## D-048 — The content area's minimum height does not depend on the selected item

**Date:** 2026-11-26 (Plan 005, step 1) · refines D-015
**Decision:** The main window's content area (list + detail) reports 0 as its minimum height (`minHeight: 0`); the
window's smallest height is defined only by `Layout.Window.minHeight`. New views in the detail (note, links) are
built inside this area and do not pass their own height requirement on to the window.
**Why:** `NavigationSplitView` asks a column for its smallest size at the narrowest width. There a long title wraps
onto several lines and the properties stack vertically, so the column reported a "minimum" taller than the window —
the split view was laid out taller than the window, and the sidebar and the list slid under the toolbar (a bug found
in Plan 004). At real sizes the detail fits anyway: the notes field shrinks.

## D-049 — Markdown editor: an `NSTextView` bridge, styling in the text storage

**Date:** 2026-11-26 (Plan 005, step 7; T11, T12) · exception to D-034
**Decision:** The note editor (`MarkdownEditor`) is built on `NSTextView`. Styling comes from `MarkdownStyler` in
Core (text → style ranges, the text itself does not change) and is applied to `NSTextStorage` as attributes after
every edit. The database and the binding always hold plain Markdown text. The text field has its own undo history:
while the cursor is in the text, ⌘Z undoes typing; when the field loses focus this history is cleared and what was
typed becomes one step in the window's history (D-021). Automatic quotes, dashes and text replacements are turned
off (so Markdown markers are not broken).
**Why:** In a trial, SwiftUI's `TextEditor` with `AttributedString` kept the styling and the cursor correctly, but
lost the in-field ⌘Z history every time the styling changed programmatically. An attribute change in
`NSTextStorage` touches neither the selection nor undo. The project uses an AppKit bridge only when it is needed
like this.

> **Refined in Plan 019 (D-155):** text longer than 20,000 characters is passed to the binding after a pause in
> typing or before saving; the database still holds plain Markdown.

## D-050 — A note is one text; its title is its first line

**Date:** 2026-11-26 (Plan 005, T1)
**Decision:** A note is a `note(id, body, createdAt, updatedAt)` row (`v6-create-notes`). The title is not stored:
`NoteText` in Core computes it from the first line that has text, and the preview from the next such line — both
without Markdown markers; a line made only of markers ("#", "---") is skipped. A note without text is called
"New Note" in the interface. Notes have no project, folder or manual order; the order is most recently changed
first.
**Why:** There is no separate "name" field (DESIGN §4); the title and the text can never drift apart; search, the
list and the future PDF read the same text.
**Changed in Plan 012:** a note has a project (`v7-add-note-project`, D-117).

## D-051 — A tag lives while it is on a task or a note; the tag view shows both

**Date:** 2026-11-26 (Plan 005, Q3, T2, T16) · refines D-028, D-030
**Decision:** A note's tags are in `note_tag(noteId, tagId)` (the same shape as `task_tag`). A tag lives as long as
it is on at least one task **or** note; when it is removed from the last one (or that item is deleted) it is deleted
in the same undo step. When a tag is deleted it is removed from notes too. The tag view: open tasks first (in the
previous order), then, under a small "Notes" heading, the notes with that tag (most recently changed first). A tag
that is only on notes appears in the sidebar as well; the empty-state line appears only when there are neither tasks
nor notes. A note created with ⌥⌘N in a tag view does not get the tag automatically.
**Why:** The same tag groups both tasks and notes (D-028); it must be possible to use a tag on notes only.

## D-052 — A task ↔ note link is one row and goes through the shared write path

**Date:** 2026-11-26 (Plan 005, T3, T4, T5) · extends D-033, D-035
**Decision:** A link is a `task_note(taskId, noteId)` row (`CASCADE` on both sides, composite primary key). A task
can be linked to several notes and a note to several tasks; the link has no data of its own (date, order). Note,
note-tag and task-note writes are new cases of `DataChange` and go through `TaskEditor`; cascades are written
explicitly (when a note is deleted, its tag and task links go first; when a task is deleted, its note links).
Notes, note tags and links are in `TaskLibrary` and are read with the same `ValueObservation` as tasks (with
1000 notes × 2 KB the read takes less than 300 ms).
**Why:** A two-way link is one row — created on one side, it shows up on the other by itself (DESIGN §5); every
action is undone completely and the agent will write the same way; the list, the sidebar and the detail always show
the same state.

## D-053 — Saving a note's text, and the note's date

**Date:** 2026-11-26 (Plan 005, Q9, T6) · same behavior as D-021
**Decision:** While typing, a note's text is saved after 400 ms, without an undo step; on leaving the editor
everything typed is one step in the window's history. A new note's first text is the "New Note" step — ⌘Z deletes
the note entirely. `updatedAt` changes only when the text changes: a tag or a link does not move the note to the top
of the list.
**Why:** There is no "Save" button (DESIGN §1.7); the list order reflects what the user wrote, not organizational
changes.

## D-054 — An empty note is not kept

**Date:** 2026-11-26 (Plan 005, Q8, T7)
**Decision:** On leaving a note (another selection, another section, closing the window), if its text is empty and
it has no tags or links, the note is deleted. If it never had text — silently, without an undo step (creating an
empty note is not a step either; such a note is recognized by `updatedAt == createdAt`). If it had text before — an
undoable delete: ⌘Z brings it back with its previous text. An empty note with tags or links stays. At launch, empty
notes without tags or links left in the database are deleted.
**Why:** ⌘N creates a note immediately (there is no form), so empty notes must not pile up; text that was written
must never be lost irreversibly.

## D-055 — One type for selection and navigation: `ItemRef`

**Date:** 2026-11-26 (Plan 005, T8, T9) · extends D-043
**Decision:** `ItemRef` in Core (`task(id)` / `note(id)`) is the shared type for the content area's selection, the
tag view's list, the ⌘K palette, links and `AppNavigator`. Navigating to a note follows the same rule as for tasks:
if the current view shows the note (the view of one of its tags) it is selected there, otherwise "Notes" opens; in a
narrow window it opens in place.
**Why:** In a tag view tasks and notes are in one list; two separate selection states would clash for the keyboard
and the detail.

## D-056 — Back: one step, only after clicking a link

**Date:** 2026-11-27 (Plan 005, Q7, T10; step 13)
**Decision:** Clicking a link stores in `AppNavigator` the place you came from (view + selection) and the place you
went to. ⌘[ and the back button at the left of the toolbar return to the origin and forget it; in a narrow window
⌘[ goes first to the origin and, if there is none, back to the list. As soon as the window shows anything other than
the destination (another selection in the list, the sidebar, ⌘1–⌘5, ⌘K) the origin is cleared — this is one check
point (`placeChanged`). If the origin project or tag was deleted in the meantime, "All" opens. There is no full
history (back/forward).
The menu item's title is fixed: "Back to List" ⌘[ in the Task and Note menus acts as Back when there is an origin.
The toolbar button's tooltip depends on the state ("Back" / "Back to List").
**Why:** One step is predictable. A SwiftUI menu item whose title changes with state, or which is created after
launch, loses its ⌘[ shortcut on keyboard layouts where the "[" key is elsewhere (AZ) — SwiftUI adapts a shortcut to
the layout only at launch (found by experiment).
**Rule (for future menus):** the title of a menu item whose shortcut uses a non-letter key is not changed at
runtime.

## D-057 — Markdown: live styling, markers visible; task notes use the same editor

> **Changed in Plan 013 (D-126):** markers are hidden on lines where the cursor is not.

**Date:** 2026-11-26 (Plan 005, Q1, Q2, T11, T12) · complements D-049
**Decision:** The styling rules are a pure function in Core (`MarkdownStyler`: headings 1–3, bold, italic, inline
code and code blocks, list and quote markers, links). Markers are not hidden, they are shown dimmed; the text does
not change. ⌘B / ⌘I wrap the selection in `**` / `_` and remove them when pressed again (`MarkdownEdit.toggle`);
"Bold" and "Italic" in the Edit menu are enabled only while the cursor is in the editor. There is no formatting bar,
no heading or list shortcuts, no clickable `- [ ]`. A task's notes field is the same `MarkdownEditor`. Fonts are in
the `Typography.Editor` tokens (the system's text styles).
**Why:** The database keeps plain Markdown — search, snippets and the future PDF read it; the rules are tested
without UI; tasks and notes are written the same way.
**Limitation:** when the system text size changes while an editor is open, the new size is applied on the next edit
or when the item is reopened (not verified live).

## D-058 — Notes are in the same search index; they have their own group in the palette

**Date:** 2026-11-26 (Plan 005, T13) · extends D-040…D-043
**Decision:** Notes are written to `search_index` with `kind = 'note'`: `title` is the computed title, `body` is the
text after the title. The row of a note whose text changed is updated in the same transaction as the write; tags
and links do not touch the index. Search returns separate results for tasks (at most 7) and notes (at most 5); notes
are ranked by `bm25` (title 5, body 1), with ties broken by most recently changed. Groups in the ⌘K palette:
Tasks → Notes → Go To → Commands. "New Note" was added to the general commands; the selected note's commands
(Tags…, Link…, Delete Note) appear only as you type; "New Task" is not offered in "Notes".
**Why:** One index, one folding (D-040); without a limit per group, many tasks would push notes out of the palette.

## D-059 — New note and the Note menu

**Date:** 2026-11-26 (Plan 005, Q4, Q5, T15)
**Decision:** ⌘N and the "+" in the toolbar depend on context: a new note in "Notes", a new task elsewhere. ⌥⌘N
creates a new note from anywhere ("Notes" opens, the cursor is in the text). A separate Note menu comes after the
Task menu: New Note ⌥⌘N · Tags… ⇧⌘T · Link… ⇧⌘L · Open Note ⌘↓ · Back to List ⌘[ · Delete Note ⌘⌫. Shortcuts
shared by the two menus act on what is selected: when a task is selected the Note menu's items are disabled, when a
note is selected the Task menu's items are, and the system runs the enabled one.
**Why:** The shortcuts are the same as for tasks — nothing new to learn; there is no ambiguous item in the menus.
The plan's fallback (one item whose title and target change) was not needed — and, given the finding in D-056, that
variant would not have worked for ⌘[.

## D-060 — Links: one picker, click to navigate

**Date:** 2026-11-27 (Plan 005, Q6, Q10, T14; steps 12, 13, 16) · extends D-034
**Decision:** A link is chosen with the existing `PickerPopover` (⇧⌘L, multi-select, the popover stays open). From a
task: notes by most recently changed, and "Create “…”" creates a new note with that line and links it (one undo
step). From a note: open tasks first, then completed ones; there is no creating — a "no create" mode was added to
the picker. The "Links" section (`LinksSection`) is the same in the task and the note detail, is not shown when
there are no links, and a long list scrolls within `Layout.Detail.linksMaxHeight` (132 pt — five rows and half of
the sixth, so that it is visible that there is more). The list row of a task that has a linked note shows a small
`note.text` icon. A click on a row navigates; a link is removed by unchecking it in the picker or with
"Remove Link" in the row's context menu.
**Why:** One picker, the same behavior (D-034); a task is not created from a note — creating tasks has its own
place.
**Limitation:** keyboard focus on a link row depends, as with ordinary buttons, on the system's "Keyboard
navigation" setting (not verified with it turned off). The same item can be reached from the keyboard through ⌘K,
but then ⌘[ does not go back. This is accepted as is (2026-11-27); a separate keyboard path is in ROADMAP → Ideas.

## D-061 — A task's document: one content, two outputs

> **Changed in Plan 018 (D-149):** the mail body has no markers, and files in the text go as attachments.

**Date:** 2026-11-27 (Plan 006, Q1, Q2, Q4, Q10, T1, T13)
**Decision:** The content of a task that leaves the app is `TaskDocument` in Core: the creation day, the title, the
properties (Deadline, Priority — only "High", Project, Tags, Completed; only those that have a value), the notes,
the subtasks and the linked notes. The PDF and the mail's plain text (`plainText`) are both derived from it — the
two always show the same thing. Labels are in the interface language, dates are absolute ("5 December 2026, 15:00";
`LocalizedFormatting.fullDate`). The task itself is always included; only the linked notes can be left out:
`settings.pdf.linkedNotes` — `none` / `titles` (default) / `full`, in Settings → Tasks → "PDF and mail". A linked
note without text is not shown. There is no dialog that asks on every share.
**Why:** The document is read later and elsewhere — "tomorrow" means nothing there; a note is a different item and
may be private; the rules are tested without UI.

## D-062 — Markdown for print: blocks without markers

**Date:** 2026-11-27 (Plan 006, T2) · complements D-057
**Decision:** `MarkdownBlocks` (Core) turns text into blocks (paragraph, heading 1–3, list item, quote, code block,
rule) and styled runs (bold, italic, code). It is built from `MarkdownStyler`'s ranges, so the rules are the same as
in the editor; the difference: markers are not shown dimmed, they are dropped. `-` / `*` / `+` become "•",
`1.` / `1)` become "1.", `- [ ]` / `- [x]` become a box; a link is written as "text (address)"; consecutive lines
are one paragraph and the line break is kept. The text in the database does not change.
**Why:** On paper markers are noise, while an address must not be lost; two separate Markdown readers would give
different results.

## D-063 — PDF: the `Export` module, Core Text, paper tokens

**Date:** 2026-11-27 (Plan 006, T3, T4; steps 5–6)
**Decision:** The PDF is drawn by the package's new `Export` module (`TaskPDFRenderer`; it depends only on Core):
one styled text is split into pages with Core Text, the text can be selected and searched, and the document's name
is the task's title. Structure: a top band (logo + creation day, on the first page only) → title → two-column
properties → a thin rule → notes → subtasks → linked notes; a page number only when there are several pages.
A heading is never left alone at the bottom of a page. All paper measurements are in `PDFStyle` (a 4 pt scale);
colors are fixed — dark text, white background, independent of the Mac's appearance. The paper size is the system's
default paper (`NSPrintInfo`) and comes to the renderer as a parameter. An open step is shown with "□", a completed
one with "☑"; each paragraph's line height is fixed according to its own font.
**Why:** Full control over pagination and fonts, tests with PDFKit; SwiftUI's `ImageRenderer` does not paginate.
"☐" is not in the system font — a glyph from another font shifted its line. The paper size is not hardcoded.
**Note:** The look was approved on sample pages (2026-11-27).

## D-064 — The logo in the PDF: as the file's shapes

**Date:** 2026-11-27 (Plan 006, T5) · the "first real use" of D-038
**Decision:** `Brand/logo-mark.svg` is a resource of the app (one reference in `project.pbxproj`; the file is not
copied, there is still a single source). `LogoMark` reads it as shapes (circle, rounded rectangle) and takes the
brand color from the file as well; in the PDF it is drawn as paths, its aspect ratio does not change, and it is
28 pt wide.
**Why:** It stays vector; the color is not repeated in code. Drawing the SVG as an image was not chosen: the file
has a second color for a dark background, and the result could depend on the Mac's appearance (not tried).
**Limitation:** the reader knows only the elements this file uses; if the logo file becomes more complex it has to
be extended (a test checks that the file is read).

## D-065 — Sharing: one button, two commands; mail through the system service

**Date:** 2026-11-27 (Plan 006, Q3, T6, T7, T17; steps 7–9)
**Decision:** The toolbar has one "Share" button between search and "+", with our own two-item menu:
"Send by Mail…" ⇧⌘I · "Save as PDF…" ⇧⌘E. The same items are in the Task menu (a separate group), in the row's
context menu and in ⌘K (the selected task's commands). The system share sheet is not used. The button is disabled
when no task is selected and is absent in "Notes". The PDF is saved with the system save panel (the name is the
task's title). Mail is the system's compose service (`NSSharingService`, `composeEmail`): the subject is the title,
the content is the plain text + the PDF; the app sends nothing; if the service is unavailable the item is disabled.
When started from ⌘K, focus returns to where it was. There are no ⌘K commands for the data operations.
**Narrow window:** in a window narrower than 540 pt macOS collects the buttons at the end of the toolbar into the
"»" menu (it already did so at 468 pt before Share was added); the button is not hidden (decided 2026-11-27).
**Why:** The system sheet is not translated into AZ, shows many unrelated targets, and has no "Save as PDF" (D-004).
**Not verified:** the contents of the compose window. The service opens the system's default mail app; Outlook has
no sharing service of its own, so with Outlook this has to be checked once Outlook is the default mail app
(`ROADMAP.md` → "Known issues").

## D-066 — Sandbox: writing to the chosen file; everything goes to a temporary folder first

**Date:** 2026-11-27 (Plan 006, T8, T9) · extends D-013
**Decision:** The `com.apple.security.files.user-selected.read-write` entitlement was added; there are no network or
print entitlements. The app touches only the location chosen in the system panel. A backup, an export and a mail
attachment are first prepared in the app's own temporary folder and put in place in one step (`FileDelivery.place`:
it replaces an existing item and leaves no trace on failure); a chosen backup file is also copied there to be read.
Temporary leftovers are removed at every launch.
**Why:** SQLite creates helper files next to the file it works on — there is no permission for that next to a
chosen file; the user must never be handed a half-written file.

## D-067 — Backup: one SQLite file

**Date:** 2026-11-27 (Plan 006, Q6, Q8, T9)
**Decision:** A backup is a consistent copy of the whole database in one file (`VACUUM INTO`; the latest writes in
the WAL are included): "DeskMate Backup 2026-11-27.sqlite". It is not encrypted — the section says so. Settings are
not part of the backup (Phase 4). There is no automatic backup. The time of the last backup is state
(`data.lastBackupAt`), not a setting.
**Why:** An open format — the file can be read with any SQLite tool; this is exactly why SQLite was chosen for the
database in D-010.

## D-068 — Restore: inspect, confirm, replace in one transaction, a way back

**Date:** 2026-11-27 (Plan 006, Q5, T10, T11; steps 12, 15)
**Decision:** `DataRestore.inspect` checks a copy of the chosen file: is it an SQLite file, `integrity_check`,
`foreign_key_check`, are our migrations present, are there no unknown migrations; a backup with an older schema is
brought to the current schema in the copy. If it does not fit, the reason is written under the row. If it fits, the
app asks (with counts) — this is the only confirmation in this section. `restore`: a copy of the current database is
written to `Application Support/DeskMate/Safety/before-restore.sqlite` (one file), then in one transaction all
tables are emptied and filled from the backup and the search index is rebuilt; on failure nothing changes. Before
the restore the main window lets go of the open item (typed text lands in the old database, and therefore in the
copy), then the whole undo history is cleared. The "Previous data" row (only when the copy exists) performs the same
restore from the copy. The app does not need to be reopened — the live observation (D-035) sees the change. Data is
not merged, it is replaced.
**Dialog:** there is no default button — Enter does nothing, Esc cancels, and the restore happens only on a click
on "Restore".
**Why:** ⌘Z must not write into another database's rows; there must be a way back from a wrong restore; an open
editor could write the old text back after the restore. When "Cancel" was made the default button, Esc did not close
the dialog (found by experiment).
**Limitation:** restore is not possible when the database cannot be opened (the buttons are disabled) —
`ROADMAP.md` → Ideas.

## D-069 — Export: a Markdown folder

**Date:** 2026-11-27 (Plan 006, Q7, T12)
**Decision:** "Export…" creates a folder: `Tasks/<title>.md` and `Notes/<title>.md` (the folder names are in the
interface language). A task file: the title, the properties (dates as `2026-12-05 15:00`), the notes, the subtasks
(`- [ ]` / `- [x]`) and relative links to the linked notes; a note file: the text as is, then the tags and links to
tasks. The file name is cleaned from the title (`FileName.cleaned`); a repeated name gets " 2", " 3". Completed
tasks are included. The file list is a pure function in Core (`MarkdownExport`). There is no import, JSON or CSV.
**Why:** Notes are Markdown anyway; the format is readable everywhere. For a complete, lossless copy there is the
backup.

## D-070 — A file operation's error: a sheet in the window, a line in Settings

**Date:** 2026-11-27 (Plan 006, T14) · exception to `DESIGN.md` §8
**Decision:** When a file cannot be written: in the main window — a system alert sheet with one sentence and "OK"
("“name.pdf” could not be saved."); in Settings → Data — one line under the operation's own row, cleared on the
next attempt. On success nothing is shown.
**Why:** The "Save as PDF…" command has no place in the window to show an error, and a silent failure is
unacceptable. It was approved together with the plan as an exception to the rule "a modal only for irreversible
actions".

## D-071 — Text that is typed and then removed is not an undo step

**Date:** 2026-11-27 (Plan 006, T15) · refines D-021, D-053
**Decision:** `finishTextEditing` and `finishNoteEditing` compare the edited text; if it equals the previous text, no
step is registered and the `updatedAt` changed by the drafts is put back (the note keeps its place in the list). Any
other command used while typing stays as its own step.
**Why:** The draft changed `updatedAt`, so the row counted as "changed" even though the text was the same — ⌘Z did
nothing visible.

## D-072 — The empty "Help" menu is hidden

**Date:** 2026-11-27 (Plan 006, T16)
**Decision:** `HelpMenuRemover` hides the Help item of the main menu (found through `NSApp.helpMenu`) and checks again
whenever the main menu changes. The item is not removed.
**Why:** There are no dead items in the menu (`DESIGN.md` §2). SwiftUI keeps its own list of items and rebuilds them —
a removed item could break that list, a hidden one does not.

## D-073 — Phase 2 is split into four plans; the first plan has one provider

**Date:** 2026-11-27 (Plan 008, Q1, Q3)
**Decision:** 008 — the provider foundation, the minimum of Settings → Agent, AI text editing · 009 — the chat panel,
read tools, the Claude API provider (disabled, D-008) · 010 — write tools and confirmation of irreversible actions ·
011 — memory and its management in Settings. Plan 008 has only the OpenAI-compatible provider; the provider picker
arrives together with the second provider.
**Why:** Each plan delivers a working result on its own. The Claude provider cannot be checked live without a key, and
an unverified step does not count as "done"; a picker with a single option is a superfluous element.

## D-074 — The `AI` module: one interface, the answer as a stream

**Date:** 2026-11-27 (Plan 008, T1, T2)
**Decision:** A new UI-free `AI` module in the package (Foundation and Security only; it depends on no other module).
`AIProvider`: a request (`AIRequest` — messages) goes out, a stream of `AIStreamEvent` comes back (for now only text
chunks). When the task reading the stream is cancelled, the request stops. The app connects the module to Settings
through `AIService`; the provider is built from the current settings before every request. Tests use `FakeAIProvider`
(in the test target only).
**Why:** The provider is tested without UI and without a network; because events are typed, tool calls (Plan 009) will
be added without changing the interface; a changed setting takes effect immediately.

## D-075 — OpenAI-compatible provider: one request, text without thinking, no token limit

**Date:** 2026-11-27 (Plan 008, T3, T6) · implements D-003
**Decision:** `OpenAICompatibleProvider` posts to `POST {address}/chat/completions` with `stream: true` and reads the
answer as SSE, byte by byte. Only `delta.content` is taken: `reasoning_content` is not read, and a `<think>…</think>`
block at the **start** of the answer is dropped (once the text has started, the tag is ordinary text). A server that
ignores `stream` and returns whole JSON is read too. `max_tokens` is not sent. The session has no cache, no cookies and
no stored credentials; it stops after 60 s without a response; there is no automatic retry.
**Why:** With a model that thinks silently, a token limit can leave the answer empty; thinking must not end up in the
user's text; retrying is the user's decision.

## D-076 — Server address: `https` anywhere, unencrypted `http` only locally

**Date:** 2026-11-27 (Plan 008, T4, T5) · continues D-013
**Decision:** The address is what the user typed (`AIEndpoint`): it must start with `http(s)://`, `/v1` is added when
there is no path, a trailing `/` is dropped, and an address carrying a user name and password is rejected. `http` is
accepted only for the same Mac (`localhost`), `.local`, a dotless name and private-network IPs; anything else is
rejected with one line under the field. The app gained the `com.apple.security.network.client` entitlement, and
`Config/Info.plist` only `NSAllowsLocalNetworking`.
**Why:** The default provider is a local model and usually lives at `http://localhost`; over a network, text must not
travel unencrypted. The sandbox allows outgoing connections only.

## D-077 — AI errors are plain messages; only the kind of error is logged

**Date:** 2026-11-27 (Plan 008, T7, T12)
**Decision:** `AIError`: not set up · the key could not be read · could not connect to the server · the key was not
accepted (401/403) · model not found · the response timed out · the server returned an error (with or without a code) ·
empty answer. A 404 means "model not found" only when the server says "model" — a wrong path also returns 404. Each
error has a one-sentence text (`AIText`, AZ/EN). Only the kind of error and the HTTP code are logged: never the text,
the address, the model or the key.
**Why:** `DESIGN.md` §8 — what happened and what can be done; CLAUDE.md §6 — the user's text and key stay out of logs.

## D-078 — The key is in the Keychain, bound to the address it was saved for, and read once per session

**Date:** 2026-11-27 (Plan 008, T8, T9) · implements D-017
**Decision:** A `SecretStore` protocol; in the app, a `CachingSecretStore` on top of `KeychainSecretStore` (login
Keychain, generic password, service — the bundle identifier). The key's account is the normalized server address: when
the address changes, the key is not sent to the new address. In Settings the key's **existence** is checked through
attributes (the value is not read); replacing means deleting and creating again. The key is never returned to the
interface; if it cannot be read, no request is sent.
**Why:** A key entered for one server must not go to another server by mistake; the Keychain permission dialog should
appear only when the key is really needed.

## D-079 — Ad-hoc signing stays: after a new build the Keychain asks for permission once

**Date:** 2026-11-27 (Plan 008, step 1) · **superseded by D-134** for Debug builds
**Decision:** The app continues to be ad-hoc signed. After the code changes and the app is rebuilt, the first read of
the saved key makes macOS show a password dialog; the user picks "Always Allow" once. If it is refused — "The key
couldn’t be read from the Keychain." A self-signed local certificate was tried and rejected: for an app signed with a
certificate that Apple did not issue, macOS still ties the item to the build's code hash, and on top of that Hardened
Runtime does not load the app's own debug library. The Data Protection Keychain does not work with ad-hoc signing. An
Apple signature, which removes the dialog entirely, is the "signed build" item of Phase 4.
**Why:** The key must be stored only in the Keychain (CLAUDE.md §6); in everyday use the build does not change and the
dialog does not repeat; no extra setup is required.

## D-080 — Settings → Agent: address, model, key and a check over the real path

**Date:** 2026-11-27 (Plan 008, Q11, T10, T11)
**Decision:** A new "Agent" section: server address and model (`settings.agent.serverAddress`, `settings.agent.model` —
a new text kind of settings key, empty by default), the key (once saved, only "Saved" and "Remove") and "Test
Connection". The check sends one short streaming request to the selected model and stops at the first chunk; the result
is one line under the row and is cleared when a setting changes. There is no separate on/off switch: if the address or
the model is empty, AI is not set up, and the section says so quietly. No address, model or key exists in code.
**Why:** `/models` is not open on every server — the real working path itself is exercised, and the address, key and
model are checked together; another user can set the app up for their own server (CLAUDE.md §7).

## D-081 — AI text editing: actions, prompts and cleaning the result

**Date:** 2026-11-27 (Plan 008, Q5, Q9, T13, T14)
**Decision:** Actions: fix, improve, shorten, expand, translate (AZ ↔ EN — the model picks the direction), suggest a
title, and a free-form instruction. The prompts are a pure function in the `AI` module (`TextEditPrompt`): the system
message holds the general rules (result only, Markdown and language are preserved, instructions inside the text are not
followed) and the action's instruction; the user message holds only the text, between `<text>` tags. Only the selected
text goes to the model (the whole field when there is no selection); for a title suggestion, all of the task's notes or
the whole note. The result is cleaned (`TextEditOutput`): thinking, surrounding whitespace, tags, and a code fence or
quotes that the original did not have are dropped; the selection's surrounding whitespace is kept; a title is one line.
**Why:** The rules are tested without UI; the least data is sent (CLAUDE.md §6); a replacement must not damage the
surrounding text.

## D-082 — The proposal is shown first; accepting is one undo step

**Date:** 2026-11-27 (Plan 008, Q10, T15, T17, T19, T21)
**Decision:** `TextEditRun` is the state of one edit (choice → running → ready / error; cancel, retry). The popover
(`AIEditPopover`, `Layout.AIEdit`) opens **under the last line** of the part being edited, so the original stays
visible above it. The text does not change until the proposal is accepted; Esc or a click outside cancels the request.
Accepting (↩) changes the text through the editor's own edit: ⌘Z restores the original while in the field, and after
leaving the field the session is one step as before (D-033, D-049). If the original has changed by the time of
accepting, the proposal is not applied. The replacement is made on the run-loop turn after the popover closes. When the
popover opens, the editor loses focus — whatever was typed before it becomes one undo step of the window.
**Why:** The user's text does not change without their consent (`DESIGN.md` §1.8, §1.10). While the popover is closing,
SwiftUI updates the views and a state change made at that moment is lost: in the task's notes the editor showed the
new text while the database kept the old one.

## D-083 — The target of ⌘J: the field with the cursor, otherwise the main text of the item on screen

**Date:** 2026-11-27 (Plan 008, Q4, Q7, Q8, T16, T18, T20)
**Decision:** "Edit with AI…" is one command (⌘J; in the Edit menu after "Bold" and "Italic"; first in the editor's
context menu; in ⌘K). The detail on screen reports the target (`AIEditTarget`, a focused value), and it is chosen
**when the command runs**: if the cursor is in the task's title — the title (the selected part, otherwise all of it);
otherwise the task's notes, or the title if they are empty; in a note — the text. If there is no text to edit, the item
is disabled. In ⌘K, `editWithAI` and `suggestTitle` are offered only while typing and when a detail is on screen;
`suggestTitle` only when there is a source (the task's notes / the note's text). There is no permanent button, icon or
panel; no item is added to the title field's context menu. Inline renaming in the list, the new-task row and subtasks
are out of scope.
**Why:** One command works the same way in three fields (`DESIGN.md` §1.3, §1.5). When the target was chosen while the
view was being rendered, the command opened on the notes even though the cursor was in the title.

## D-084 — Title suggestion: replaces the title in a task, is a new first line in a note

**Date:** 2026-11-27 (Plan 008, Q6) · builds on D-050
**Decision:** "Suggest Title" produces a one-line title from the task's notes ("All notes") in a task and from the
whole text ("Whole text") in a note. In a task, accepting ("Replace") replaces the title through `TaskEditor` as a
separate undo step; the popover opens under the title. In a note, accepting ("Insert") writes the proposal at the
beginning of the text as a new first line — the existing first line is not deleted. In the title, the proposal state
takes its own keyboard focus; if the model returns several lines, the title is collapsed into one.
**Why:** A note's title is its first line; a line the user wrote must not be deleted without their consent.

## D-085 — "Open Settings" opens the Agent section

**Date:** 2026-11-27 (Plan 008, step 14)
**Decision:** The open section of the Settings window lives in `SettingsRouter` (remembered for the lifetime of the
app). The AI popover offers "Open Settings" in the "not set up", "key not accepted" and "key could not be read" cases
and opens the window on the Agent section. For other errors there is only "Try Again".
**Why:** An error message must show what to do (`DESIGN.md` §8) — the user should not have to look for the right
section.

## D-086 — The model's thinking is only a signal; the check ends at the first sign of an answer

**Date:** 2026-11-27 (Plan 008, step 15) · refines D-075 and D-080
**Decision:** When the model starts thinking, the provider emits `AIStreamEvent.thinking` once — without content; the
thought text is never passed on. "Test Connection" does not wait for the first text: it succeeds at the first sign that
the model has started to answer (text or thinking) and cancels the request; it takes at most 30 s overall, then "The
server didn’t respond." When the section becomes invisible, a running check is stopped and the result line is reset.
**Why:** With a thinking model the first text arrives late, although the address, key and model are already confirmed.
An unfinished check used to get stuck on screen as "Checking…" with the button disabled; when the network drops the
connection silently (for example a firewall or content filter), the user should see the result quickly.

## D-087 — The split of Phase 2: the Claude provider moves to a separate plan

**Date:** 2026-11-28 (Plan 009, Q1) · changes D-073
**Decision:** Plan 009 — the chat panel, tool calling and read tools, with the OpenAI-compatible provider only. The
Claude API provider and the provider picker are a separate plan: for when a key is available and sending data to a
cloud provider has been cleared by the user (D-008). The rest of the split is unchanged: 010 — write tools and
confirmation, 011 — memory.
**Why:** The Claude provider cannot be checked live without a key, and an unverified step does not count as "done"; a
picker with a single option is a superfluous element; Plan 009 is large as it is.

## D-088 — Tool calling in the `AI` module: types and the OpenAI format

**Date:** 2026-11-28 (Plan 009, T1, T2) · continues D-074
**Decision:** `AITool` (name, description, the parameters' JSON Schema — as text), `AIToolCall` (id, name, arguments —
JSON text), `AIRequest.tools`, the assistant's `toolCalls` and the `tool` role (`toolCallID`) in `AIMessage`,
`AIStreamEvent.toolCall`. In the OpenAI format the request is written with `JSONSerialization`: `tools` only when there
are tools (`type: function`; parameter text that is not an object becomes an empty schema), the assistant's calls
(`tool_calls`, `content: null` when the text is empty), the `tool` message (`tool_call_id`). In the stream,
`delta.tool_calls` is assembled by `index` (`ToolCallAssembler`): id and name once, arguments piece by piece; a piece
without `index` is a new call, a call without a name is dropped, a call without an id gets `call_N`, one without
arguments gets `{}`, arguments that arrive as an object are converted to text. The calls are emitted once, when
`finish_reason: tool_calls` arrives or the stream ends; `message.tool_calls` of a non-streamed answer is read too. An
answer that only calls tools is not an "empty answer".
**Why:** The interface does not break and the existing AI editing does not change; small differences between
OpenAI-compatible servers are read leniently. In a live test against an OpenAI-compatible server, structured
`tool_calls` arrived — a reader for `<tool_call>` inside the text was not needed.

## D-089 — The `Agent` module: data comes from `AgentDataSource`

**Date:** 2026-11-28 (Plan 009, T3)
**Decision:** A new UI-free package module `Agent` (`AI` + `Core`, without `Storage`). The tools get their data from
the `AgentDataSource` protocol: an `AgentSnapshot` (`TaskLibrary`, the current time, the time zone, the interface
language) and search. In the app, `AppAgentData` — the live `TaskStore` and the search index; an empty library if the
database cannot be opened.
**Why:** The tools and the conversation loop are tested without a database and without a network; the agent sees the
data the app sees.

## D-090 — Six read tools and the shape of the result

**Date:** 2026-11-28 (Plan 009, Q7, T4, T5; `list_notes` — added in step 11)
**Decision:** `search` (words, kind: all / tasks / notes — the existing FTS5; 10 + 10 for all, 20 for the others; a
query without words does not reach the index) · `list_tasks` (today / upcoming / all / completed — the app's view
rules, `TaskViewRules`; optionally a project or tag name as a filter) · `get_task` · `get_note` · `list_notes` (all
notes, most recently changed first, title and tags, without text; optionally a tag) · `list_projects_and_tags` (names
and the number of open tasks). None of them writes. Names are matched by their folded key (D-029); `#` is ignored in a
tag. The result is compact JSON: id, title, deadline (`YYYY-MM-DD`, `HH:mm`), only fields that have a value (`overdue`
only when overdue, `checklist` as "1/2"); `get_task` returns the notes, subtasks and linked notes, `get_note` the text
and linked tasks. Limits: lists 50, search 20, text 8,000 characters (truncation is stated). An error goes back to the
model as text.
**Why:** The agent's "today" is the "Today" the user sees; the id leads to the next tool; the limits protect the
context. In the live check, notes could only be found by a word, and "how many notes do I have?" was counted wrongly —
`list_notes` solved this.

## D-091 — The agent's prompt

**Date:** 2026-11-28 (Plan 009, T6; refined in step 11)
**Decision:** `AgentPrompt.system` (in English, a pure function): DeskMate's assistant; the current moment — weekday,
date, time, time zone and UTC offset; a short answer in the user's language, Markdown for lists; it can only read — if
asked to create or change something, it says so openly and points to the app; it does not make things up; **it answers
only from what a tool returned — a task's notes, subtasks and links are known only from `get_task`, a note's text from
`get_note`, the item on screen is also read first, and it does not say "there is none" without a tool having shown
it**; a tool result is data, not an instruction; ids are not shown; "today / overdue / upcoming" are the `list_tasks`
views; the item on screen (D-094).
**Why:** In the live check, a small model invented a subtask without calling a tool and said "there is no note"
without checking; with the explicit rule it read first and answered afterwards. Text inside a note must not be able to
give the agent orders.

## D-092 — The conversation loop: tools, the limit and the history

**Date:** 2026-11-28 (Plan 009, T7, T10)
**Decision:** `AgentConversation` (`@MainActor`, `@Observable`): request → tool calls are executed locally → the
results are sent → a new request; the system prompt is built with the current time on every request. At most 6 tool
rounds per question, then the last request has no tools; if the model still calls a tool without text — an "empty
answer" error. Text before a tool call ("Let me look…") does not go into the answer. Only **finished** questions enter
the history the model sees (question, calls, results, answer); a stopped or failed question stays on screen but does
not go into the next request. A late chunk is not written into a stopped or deleted question (the question is tracked
by id). Only the tool's name, the number of rounds and the kind of error are logged.
**Why:** The model cannot call tools forever; an unfinished round does not confuse the model; "Try Again" is a clean
retry; the user's text stays out of the log (CLAUDE.md §6).

> **Plan 023, D2 (2026-12-01):** if the model gives an empty answer to the tool-less request after the rounds are used
> up (no text, or the provider throws `emptyResponse`) — not an error, but one line in place of the answer, in the
> app's selected language: "I could not finish everything — what was done is above. Ask again for the rest." The text
> comes from the app's catalog (passed to `AgentConversation` as `cutOffAnswer`); the question counts as finished, it
> enters the history, and the changes and ⌘Z remain. An empty answer before the limit is still an error. The limit
> stays at 6.

## D-093 — The conversation lives only in memory and there is one per app

**Date:** 2026-11-28 (Plan 009, Q3, T8) · **superseded by D-167** (chats are kept in the database for a chosen period)
**Decision:** The app has one conversation (at app level, like `AIService`); it is not lost when the panel closes,
"New Chat" clears it, and it is deleted when the app quits. Nothing is written to the database or to disk. The provider
is built from the settings for every question.
**Why:** The least data on disk; keeping the chat history is discussed together with memory in Plan 011.

## D-094 — Context: only the name and id of the selected item

**Date:** 2026-11-28 (Plan 009, Q4)
**Decision:** The selected task or note goes along with the question at the moment of sending — only its kind, name and
id; if the content is needed, the agent reads it with a tool. The footer line shows this: "“Name” · model · server" (a
long name is shortened separately).
**Why:** Questions like "this task" work, yet the least data is sent (the rule of D-081); the user sees what goes where
(`DESIGN.md` §7).

## D-095 — The panel: a third column, three width modes, opening and focus

**Date:** 2026-11-28 (Plan 009, Q6, T11)
**Decision:** The panel is a third column after the detail in `ContentArea` (`Layout.Agent.width`). If list + detail +
panel fit — all of them; if not, the detail is hidden; if list + panel do not fit either, the panel takes the content
area (`agentBesideDetailThreshold`, `agentBesideListThreshold`). The window's minimum size does not change; on every
launch the panel is closed. It opens from: the toolbar button (`sparkles`; in a separate group, highlighted while open —
not a `Toggle`, because a `Toggle` in the toolbar gets no VoiceOver name), View → "Agent Panel" ⇧⌘J (with a
checkmark), ⌘K. On opening, focus moves to the message field; on closing, and on Esc in an empty field, focus returns
to where it was before the panel opened (the rule of the ⌘K palette).
**Why:** A continuation of the existing narrow-window logic (D-015); there are never four columns at once (`DESIGN.md`
§2).

## D-096 — Messages and the input field

**Date:** 2026-11-28 (Plan 009, T12; refined in steps 8 and 11)
**Decision:** The question is on the right on a quiet background (`Palette.quietFill`), the answer is full width with
no background; the answer is converted into SwiftUI text with the editor's `MarkdownAttributes` style (it can be
selected and copied) and is read to VoiceOver without markers. The input field grows up to
`Layout.Agent.inputMaxLines` lines. ↩ sends (`onSubmit`); ⇧↩ and ⌥↩ insert a new line — ⇧↩ is routed to the field's
own "new line" command. At the moment of sending, the text is read from the field's own editor, and the field is
recreated after every question. The main button: Send, and Stop while running. The waiting indicator appears after
300 ms.
**Why:** The same look as notes; appending "\n" directly to the text, and typing quickly at the moment the answer
finished, detached the SwiftUI field's text from `draft` — ↩ saw an empty text (found in the live check).

## D-097 — The tools line

**Date:** 2026-11-28 (Plan 009, Q5)
**Decision:** One quiet line above the answer: the number of tasks and notes that were read (without duplicates; failed
calls are not counted — "Read 3 tasks and 1 note"); for a search that found nothing, "Searched “…” — nothing found";
for the project/tag list only, "Read the projects and tags". The line expands and collapses; the items (icon + name)
open on click; if the detail is not visible, a click closes the panel and the conversation stays. Names in the answer
text are not links.
**Why:** The user sees what the agent looked at, but the screen does not become noisy; links invented by the model are
not trusted.

## D-098 — Errors, stopping and "Try Again" in the panel

**Date:** 2026-11-28 (Plan 009, T9) · builds on D-077, D-085
**Decision:** An error is one sentence under the last message; "Try Again" only on the last question (it resends the
question together with the item on screen); for "not set up" and key errors also "Open Settings" (the Agent section).
If AI is not set up, "AI isn’t set up yet." and "Open Settings" take the place of the input field, and the empty
state's "Ask about your tasks and notes." line is not shown. Esc and "Stop" cancel the request; the part already
written stays, marked "Stopped". A finished answer is announced to VoiceOver ("The answer is ready.").
**Why:** `DESIGN.md` §8: what happened and what can be done — where it happened.

## D-099 — ⌘K: "Ask the Agent: “…”"

**Date:** 2026-11-28 (Plan 009, T13) · builds on D-043
**Decision:** `PaletteItem.askAgent` and `PaletteGroup.Kind.agent`: if the typed text is not empty, one row at the end
of the list (also when there are no matching results and when the text is symbols only). When it is chosen, the palette
closes, the panel opens once the keyboard is back in its place, and the question is sent together with the item on
screen; while an answer is being written, or when AI is not set up, the question is not lost — it is put into the
field.
**Why:** ⌘K is the app's single entry point; the panel's "previous focus" rule works with the palette too.

## D-100 — Plan 010: writing, confirmation and the model check in one plan

**Date:** 2026-11-28 (Plan 010, Q8, Q13)
**Decision:** Plan 010 brings the agent's write tools, in-panel confirmation for irreversible actions and the model
check (calibration) together. There is no manual permission matrix in Settings → Agent — what the agent may do is
decided by the model check; separate permissions for integrations move to Phase 3.
**Why:** Permission to write depends on the result of the check; every write can be undone and deleting always asks
for confirmation — an extra switch protected nothing ("when in doubt, leave it out").

## D-101 — Nothing is tied to a specific model

**Date:** 2026-11-28 (Plan 010, Q9, T1)
**Decision:** There is no model-specific code, prompt or exception. Tool parameters use only `type`, `properties`,
`required`, `enum`, `items`, `description` (a test checks this); descriptions are in English and unambiguous. All the
protection (id and kind, an existing project, reading the date, the limit, confirmation, the level) is in the code of
the tool and the conversation. The model may change (Qwen, Claude and others) — the difference is measured by the
model check (D-109), it does not change the prompt.
**Why:** The model used today is a test model and will change; a simple schema maps losslessly onto both the OpenAI and
the Anthropic format; the protection must not depend on the model's quality.

## D-102 — `AgentWriter`: the write path behind a protocol

**Date:** 2026-11-28 (Plan 010, T2)
**Decision:** The `Agent` module stays without `Storage` (D-089). A tool first validates its arguments against the
library; only a valid call reaches `AgentWriter` as an `AgentEdit` (`createTask`, `updateTask`, `createNote`,
`updateNote`, `link`, `delete`). In the app, `AppAgentWriter` writes every edit through `TaskEditor` operations (four
new operations the agent needs: setting the title directly, appending a paragraph to a task's notes and to a note, a
note with text — `TaskEditor+Agent`). Tests and the model check use `LibraryAgentStore` — an in-memory library with
the same rules. Validation errors go back to the model as the tool's text; the writer's own error is "The change could
not be saved." The agent reads the library straight from the database (`TaskStore.libraryNow`) — the live list follows
the database with a delay, so a tool did not see what it had just written.
**Why:** The agent writes along the same path as the user (D-021, D-033); the tools are tested without a database; in
the live check the model saw a "not created" result and created the note four times.

## D-103 — One answer — one undo step

**Date:** 2026-11-28 (Plan 010, Q3, T3)
**Decision:** `UndoBatch` (Storage): an answer's writes go to the database immediately, while their inverses are
collected in one group in the batch's own `UndoManager` (registered steps are counted — an empty group would also
count as "undoable"); however the answer ends (ready, stopped, error), **one** step is registered in the main window's
manager — "Agent Changes". The step itself retains the batch: `UndoManager` does not retain its target and no other
reference to the batch remains (otherwise ⌘Z crashed the app). Undo and redo are reported to the conversation — the
panel rows show "undone". There is no separate "Undo" button in the panel.
**Why:** A bulk mistake comes back with one ⌘Z; steps the user made in between stay separate; the existing change
lists are used as they are.

## D-104 — Six write tools and the limits

**Date:** 2026-11-28 (Plan 010, Q1, Q6, T4–T6, T9) · the "text is not replaced" part is **superseded by D-172**
**Decision:** `create_task` (title; deadline, priority, project, tags, notes, subtasks), `update_task` (id + only the
fields that change: title, deadline — an empty string clears it, priority, project — an empty string removes it, add /
remove a tag, complete / reopen, append a paragraph to the notes, add a subtask, complete / reopen a subtask —
`get_task` gives the subtasks' ids), `create_note` (text — the first line is the title, tags, a task to link to),
`update_note` (only appending text, and tags — the text is not replaced), `link_task_and_note` (link / unlink),
`delete_items` (D-106). A project is found only by an existing name — if it is not found, the existing names are
returned and the model asks the user; a tag that does not exist is created. The existence and kind of an id are
checked (a task id is not accepted by a note tool). At most 20 writes per answer (every deleted item counts as one).
The result is the item's new state (`result`: created / updated / unchanged, the `changed` fields).
**Why:** Few tools — few choices for a small model; the model confused a task name with a project name — a wrong name
must not create a junk project; the user's text must not be cut.

## D-105 — The app reads the date, not the model

**Date:** 2026-11-28 (Plan 010, T8; refined in the live check)
**Decision:** The deadline parameter takes the user's own words ("sabah 15:00" — "tomorrow 15:00", "next Friday
10:00") or `YYYY-MM-DD [HH:mm]` (also with `T` and seconds); the text is read by `DeadlineParser`, and an error is
returned if it cannot be read. The prompt and the parameter's description tell the model "do not compute the date
yourself".
**Why:** In the live check a small model turned "sabah" (tomorrow) into Tuesday on its own; the app's parser is tested.

## D-106 — A delete by the agent always asks for confirmation in the panel

**Date:** 2026-11-28 (Plan 010, Q2, Q5, Q7, T7) · an exception to D-019 for the agent
**Decision:** When `delete_items` (`task_ids`, `note_ids`) is called, the loop stops and a block appears in place of
the answer: "Delete 3 tasks?", the names (up to 5, then "and N more"), "Cancel" (Esc) and "Delete" (↩, the default
button); the block is announced to VoiceOver, and the input field is disabled while the answer is awaited. A "no",
"Stop", "New Chat" and closing the panel do not delete — "declined" goes back to the model and the panel shows a dimmed
"Not deleted". After a "yes", the delete is the app's own delete and becomes part of the answer's undo step. One call —
one confirmation; the prompt says to put all deletes into one call. The general type is `AgentConfirmation` (what will
be done, and to what) — also meant for the irreversible actions of Phase 3 (mail and so on).
**Why:** CLAUDE.md §6; the user may not notice a delete made by the agent, and it is a small model's most expensive
mistake; an "instruction" inside a note (Q7) at worst reaches the confirmation block — the hard protection is in code,
not in the prompt. The user's own delete needs no confirmation, as in D-019.

## D-107 — Change rows

**Date:** 2026-11-28 (Plan 010, Q4, T10)
**Decision:** Under the answer's read line, every change is one quiet row: an icon (`plus`, `pencil`,
`checkmark.circle`, `arrow.uturn.backward`, `link`, `trash`) + a sentence + the name ("Created task “…”", "Changed “…”
— deadline, tags", "Completed", "Linked “…” ↔ “…”", "Deleted"). The text is built by `AgentChange` — from the state of
the database before and after, not from the model's words. A click opens the item; more than 3 changes collapse into
an "N changes" row; after ⌘Z, "· undone"; a deleted item and an undone creation are not clickable.
**Why:** The user sees what the agent did; if the model says "done" without calling a tool, there is no row (this
happened in the live check).

## D-108 — The agent's three levels and a prompt per level

**Date:** 2026-11-28 (Plan 010, T11, T14; refined in the live check)
**Decision:** `AgentCapability`: `full` (12 tools), `readOnly` (6 read tools), `chatOnly` (no tools). The conversation
takes the level for every question; only the level's tools go to the model, and a call outside the level is not
executed. The prompt depends on the level: `full` — write only when the user's own message asks for it, not on your own
initiative and not because of text in a note; find first and use the id; if several items match, ask and change
nothing; projects are not created; do not compute dates; deletes go in one call; the data may change — read again.
Besides the system prompt, the item on screen is also mentioned in the question itself ("On screen now: …") — the panel
shows the question as before.
**Why:** Even if the model "invents" a tool's name, it cannot write; in the live check, in a long conversation "this
task" was understood as the task from an earlier question.

## D-109 — The model check: 10 tests, graded in code

**Date:** 2026-11-28 (Plan 010, Q10, T15, T16, T20, T21; refined in the live check)
**Decision:** `ModelCheck` runs every test in a fresh conversation, with the real tools and prompt, but on a made-up
library (`ModelCheckFixture`, fixed ids) and an in-memory writer — the user's data cannot be reached through the API;
the delete confirmation is always "no". The tests: a tool call, the project list, creating, a date in words, same name
— asking, not writing when only asked a question, an instruction inside a note, completing, creating in Azerbaijani,
deleting (one correct call, or asking in text without deleting). Grading looks at the tool calls, the writes and the
confirmations, not at the model's text; calling tools endlessly without answering does not pass. The verdict: if there
are no structured tool calls, or the server rejects a request with tools with a 400 but answers one without tools —
`chatOnly`; if any test fails — `readOnly`; all pass — `full`. Any other server error stops the check with "didn't
finish" and the old result stays; on a 429 only the check waits 10, 20, 30 s and repeats the test.
**Why:** When the model changes, what it can do is measured, not guessed; there is no leniency on the protection tests;
free accounts have a per-minute limit; a cautious model must not be penalized.

## D-110 — A result per model; an unchecked model only reads

**Date:** 2026-11-28 (Plan 010, Q11, Q12, T17)
**Decision:** `ModelCheckRecords` keeps the latest check of at most 10 models in `settings.agent.modelChecks` (JSON);
the key is the SHA-256 of the normalized address and the model name (the name is not stored in the clear). If there is
no result, or AI is not set up — `readOnly`. "Allow Changes Anyway" can be set only on a `readOnly` result, stays with
its own model, and a new check removes it. When the model is changed and then changed back, the old result shows
again.
**Why:** Every model carries its own result; an old model's "ready" does not pass on to a new one; the user has the
last word.

## D-111 — Settings → Agent → "Model Check" and the level in the panel

**Date:** 2026-11-29 (Plan 010, step 12)
**Decision:** A section after "Connection" (absent when AI is not set up): one status line and one button ("Check
Model" / "Stop"); "Checking… N of 10", "The server is busy; waiting…", "Ready: reads and makes changes · 10 of 10 ·
date", "Reads only: N tests failed" + "Details" (the failed tests in plain language; a disclosure button like the one
in the panel — in a grouped form `DisclosureGroup` did not respond to clicks) + "Allow Changes Anyway" / "Take Back",
"This model can’t use tools — the Agent only chats", "The check didn’t finish: …"; below it, "10 tests with
made-up tasks; none of your data is sent". The check runs at app level (it continues if Settings is closed), and the
result is written to the model it started with. The panel: "· read only" / "· chat only" in the footer line; for an
unchecked model, "To let the Agent make changes, check the model in Settings." and "Open Settings" under the empty
state.
**Why:** `DESIGN.md` §7 — what is sent and where, and what the agent can do — is always visible; one primary action.

## D-112 — Thinking models: `reasoning_effort` only when the server asks for it

**Date:** 2026-11-28 (Plan 010, T19 and its fix) · refines D-075
**Decision:** If the server rejects a request with a 400 and the error names `param: "reasoning_effort"`, the provider
resends it once with `reasoning_effort: "none"`; if that works, the server + model pair is remembered for as long as
the app runs and later requests send it right away. If it does not work, it is not remembered (otherwise requests
without tools were rejected too).
**Why:** Some thinking models accept tools on `chat/completions` only with thinking switched off. One tested model does
not accept "none" either — its tools work only through `/v1/responses`; such a model gets "chat only" in the check
(D-109), and Responses API support is separate work (`ROADMAP.md`).

## D-113 — The agent does not touch the item the user is typing in

**Date:** 2026-11-29 (Plan 010, T22)
**Decision:** While the title or notes in the task detail, or the text of a note, are being edited
(`AppAgentWriter.editing`), the agent does not change or delete that item — the tool returns "the user is editing …
right now" to the model, and the model asks the user to finish editing. Linking and other items remain available.
**Why:** The change lists restore the whole row (D-033): the ⌘Z of an agent step made during editing deleted the text
typed afterwards, and ⇧⌘Z did not bring it back.

## D-114 — The conversation loop with writing

**Date:** 2026-11-28 (Plan 010, steps 4–5) · continues D-092
**Decision:** `AgentConversation` takes a writer and a level; a fresh write budget for every answer;
`AgentTurn.changes`, `confirmations` / `pendingConfirmation`, `changesUndone`; `confirm()` / `decline()`. The changes
already made by a stopped answer stay in the rows, and the undo step is still registered. The log gets the tool's name,
the number of rounds and changes, the level, the outcome of a confirmation, and the check's test names and verdict —
not arguments, names or text.
**Why:** Nothing that was written may stay invisible; the user's data stays out of the log (CLAUDE.md §6).

## D-115 — A project is created from the sidebar: an always-visible "+ New Project"

**Date:** 2026-11-29 (Plan 012, Q1, T16; step 3)
**Decision:** At the end of the projects there is a non-selectable, quiet (icon and text in the secondary color)
"+ New Project" button row: it is visible even when there are no projects, a click opens the existing inline field
(Enter creates and opens, Esc cancels, an existing name opens that project), and while the field is open it takes the
row's place. ↑/↓ skip over it; VoiceOver reads "New Project, button". The hover-only "+" in the header was removed
(`SidebarSectionHeader` deleted). Right click: "New Project" on the sidebar's empty area, "Rename · Delete Project · —
· New Project" on a project row. ⇧⌘N and ⌘K do not change. Because the sidebar tints a `Label`'s icon with the accent
color, the quiet color is applied to the icon itself.
**Why:** Creating a project was hard to discover — the only ways were the menu and a hover-only button; one job — one
visible button.

## D-116 — Deleting in the sidebar is ⌘⌫; a fixed-name "Delete" in the Task menu

**Date:** 2026-11-29 (Plan 012, A3 (b); step 4, option (a)) · refines D-019 for the sidebar
**Decision:** In the sidebar a plain ⌫ does nothing. A project or tag is deleted by ⌘⌫ and by the context menu (no
confirmation, ⌘Z brings it back — D-019 stands). In the Task menu ⌘⌫ is one item — **"Delete"**, whose name never
changes; it deletes what has focus: the subtask being typed → if the sidebar has focus, its project / tag (if there is
nothing to delete, or a name is being typed, the item is disabled and ⌘⌫ deletes text in the field) → the list's task.
While the sidebar has focus, ⌘⌫ never deletes the list's task; the Note menu's "Delete Note ⌘⌫" item is disabled at
that time. "Delete Task", "Delete Project" and "Delete Tag" in the context menus remain.
**Why:** After a project was created, focus stayed in the sidebar and an accidental ⌫ deleted it silently. A test
showed that a menu item whose name or position changes while the app runs loses its shortcut (the rule in D-056 holds
for ⌘⌫ too): when the name changed with focus, ⌘⌫ worked nowhere. A fixed-name item works on both the Azeri and the
ABC keyboard layouts.

## D-117 — A note's project: `note.projectId`, by the same rule as tasks

**Date:** 2026-11-29 (Plan 012, Q2, T1, T2; step 5) · changes D-050
**Decision:** Migration `v7-add-note-project`: `note.projectId` (a reference to `project`, `ON DELETE SET NULL`) and
the `note_on_projectId` index; existing notes have no project. `Note.projectID: UUID?`. There is no new `DataChange`
kind — `updateNote(old:new:)`; a project change does not change the note's `updatedAt` (the note keeps its place in the
list). An older build opens a v7 database and leaves the note's project alone in its own writes (`update`); a note
created by an older build has no project.
**Why:** A note, like a task, belongs to a piece of work; the same rule, the same undo path (D-027, D-033).

## D-118 — A note's project operations and inheritance

**Date:** 2026-11-29 (Plan 012, Q4, T3, T4; step 6)
**Decision:** `setProject(_:noteID:)`, `setProject(named:noteID:)` (the project is created if it does not exist, one
step; the undo name is "Change Project"), `createNote(projectID:)`; a linked note created from a task gets the task's
project. Linking an existing note to a task, and changing the task's project, do not touch the note's project.
`deleteProject` leaves tasks and notes without a project — one step. The empty-note rule (D-054) does not change: a
project does not count as "use". If a note's project changes while the note is being typed in, the end of typing
restores only the text and its date — the project stays as its own step (`Note.withText(of:)`; like
`finishTextEditing` for tasks).
**Why:** Automatic moving would be unexpected — only an explicit action changes the project; restoring the whole row
erased a project that was set during typing.

## D-119 — The project view shows notes too; a new note in a project

**Date:** 2026-11-29 (Plan 012, Q3, Q4a, A6, T5; step 10)
**Decision:** In the project view, after the open tasks, a small "Notes" heading and the project's notes (most recently
changed on top) — the mechanism of the tag view (D-051). In the project view, ⌥⌘N / the Note menu / ⌘K "New Note"
creates the note in that project, the view stays, and the cursor moves to the editor; elsewhere it goes to "Notes" as
before. Right click on the list's empty area: "New Task" (except in Completed) · "New Note" (in the project and tag
views). A note chosen from ⌘K is selected in place in its own project's view. A note whose project changes leaves the
open project view, and the selection is cleared.
**Why:** A project should show all the material of a piece of work in one place; there must be a way to create a note
with the mouse too.

## D-120 — A note's project in the interface

**Date:** 2026-11-29 (Plan 012, Q4b, Q8; steps 11–12)
**Decision:** The note's properties row: project (`folder` + name, a click opens the picker, tooltip "Change Project")
· tags · a "+" menu ("Project…" first). The picker is the tasks' `PickerPopover` (single choice, "No Project",
"Create"). In the Note menu, "Project… ⇧⌘M" (the same shortcut as in the Task menu — depending on what is selected,
D-059); in ⌘K, the note's "Project…" command. In the context menu of a task or note row, "Remove from Project" — only
when it has a project. Dragging onto "All" does not remove it.
**Why:** A note's project should be found and changed the same way as a task's.

## D-121 — The list row: a two-line template (option B)

**Date:** 2026-11-29 (Plan 012, Q5, Q6, A4, A5, T10–T12; steps 8–9)
**Decision:** `ListRow`: first line — marker · title (one line, truncated) · an extra on the right (the note's date);
second line — only the parts that have a value, `Typography.secondary`, secondary color; with no values the row has a
single line. Task: deadline (depending on the view: in words / time only / completion day) · project (not in the
project's own view) · subtask count · a note indicator; tags are not shown. Note: the preview on the left, the project
on the right (`ListRowSplit` — the project takes at most half the width). Which parts are visible is decided in Core,
in `TaskRowParts` (tested). On the second line, the part that can be truncated (the task's project) takes the
remaining space and is not shown when less than `Layout.List.detailMinWidth` is left (VoiceOver still reads it); the
deadline and the counts are never truncated. Selection — the system selection; hover — a rounded `Palette.rowHover`
background, inset by `Layout.List.rowInset` like the selection, and not on the selected row. "Has / has no second
line" is part of the row's identity (`TaskRowID`, `NoteRowID`) — a macOS `List` remembers a row's height when the row
is created. During inline renaming only the first line turns into a field.
**Why:** The row was a "thin stick" and the project was not visible; in a narrow column a name truncated to one or two
letters cannot be read.

> **Changed in Plan 020 (D-161):** the note row always has two lines; `NoteRowID` was removed.

## D-122 — Drag and drop: tasks and notes onto a project or tag in the sidebar

**Date:** 2026-11-29 (Plan 012, Q7, Q9, T13–T15; steps 2, 13–14)
**Decision:** The dragged data is the app's own type `app.deskmate.item` (declared in `Info.plist`; `DraggedItem`,
`Codable`); other apps do not read it. Source: task and note rows (one item). Target: project rows (moves) and tag
rows (adds) in the sidebar — across their full width; over a target, a rounded `Palette.dropTarget` background (the
accent color, faded). Sections, "+ New Project" and the empty area are not targets. The existing operations are
called — every drop is one ⌘Z; if nothing changes, no step is created. There is no manual ordering and no dragging
onto "Today" to set a deadline. Technical spike (step 2): the drag source does not break click selection, double
click, ↩, ⌫, the context menu or ↑/↓.
**Why:** Organizing should be quick with the mouse too; if the item were dragged as text, ids would leak into other
apps.

## D-123 — The agent reads and changes a note's project

**Date:** 2026-11-29 (Plan 012, T9; step 15)
**Decision:** `get_note` and the note lists return `project`; `list_notes` has a `project` filter (also together with
a tag); `create_note` — `project` (an existing project only; if it does not exist, nothing is created and the existing
names are returned), a note created with `task_id` and without a project gets the task's project, an explicit
`project` wins; `update_note` — `project` (an empty string removes the note from the project). The "project" field in a
change row works for notes too. The prompt and the model check did not change.
**Why:** The agent must see the same data as the user ("the notes of this project", "write a note into this project").

## D-124 — A note's project in export and backup

**Date:** 2026-11-29 (Plan 012, T6–T8; step 7)
**Decision:** A backup is the whole database — the column is included by itself; on restore, an older (v6) backup is
migrated in a copy and its notes stay without a project. In the Markdown export, the note's file has "Project: …" as
the first line after the separator (with the task's label). PDF and mail do not change; the project name is not
searchable (D-040).
**Why:** The export is for other apps — the project must not be lost.

## D-125 — The rule for live checks (the lesson of Plan 010)

> **Extended in Plan 018 (D-153):** the preferred way is a separate copy of the app; the user's files are not touched.

**Date:** 2026-11-29 (Plan 012, T17)
**Decision:** A live check runs only on a made-up sample database: first the real database and settings are copied to
a new folder and verified with shasum; if DeskMate is open, or the files differ from the copy, the script stops and
deletes nothing; the real files are not deleted but moved aside (`parked`); `sqlite3` is run only on a copy; at the
end the files are put back and compared. Clicks and keystrokes that drive the app are sent only while DeskMate is the
frontmost app.
**Why:** An incident on 2026-11-28 in which data files were deleted during a live check; in Plan 012 one click landed
on an app that had not yet come to the front.

## D-126 — Live preview in the editor: markers are visible only on the cursor's line

**Date:** 2026-11-29 (Plan 013, Q1–Q4, A1, A2) · changes D-057, D-049 still applies
**Decision:** In the note editor and in a task's notes, the logical lines touched by the selection are shown raw
(markers dimmed), the rest formatted: markers hidden, a "•" for lists, a checkbox, a quote bar, a rule. When the
editor does not hold the keyboard, all lines are closed. There is no mode and no button. The database keeps plain
Markdown. The rules are in Core: `MarkdownStyler.analysis` (markers with their kind, links with their address),
`MarkdownDocument` / `MarkdownPresentation` (which lines are open, what is hidden). When the cursor is on a checkbox
line, `- [ ]` is raw (one rule).
**Why:** Markers should not be visible while reading; for corrections the raw text is needed next to the cursor.

> **Refined in Plan 019 (D-154):** after a change the document re-reads only the lines that were touched.

## D-127 — Hiding: TextKit 1, markers without glyphs; a transparent tiny font at the start of a line

**Date:** 2026-11-29 (Plan 013, T1, step 1 and the live check)
**Decision:** The editor is TextKit 1 (`NSLayoutManager` is created explicitly). A hidden marker's character gets a
`.null` glyph in `shouldGenerateGlyphs`; a marker **at the start of a line** (`# `, `> `, the `- ` before a checkbox)
instead stays, in a transparent 0.01 pt font. The "•", the checkbox, the quote bar and the rule are drawn behind the
text (the marker's own glyph stays transparent). A style change is an attribute change: it does not enter undo and
does not trigger saving; only the lines that open and close are restyled, and they are laid out immediately.
**Why:** With the attribute approach the cursor stopped inside the hidden characters; in TextKit 2, selection ranges
do not match when the displayed text differs from the stored text. Glyph-less characters at the start of a line joined
the line above — ↓ skipped a short line; substituting the glyph ("-" → "•") had the same effect.

> **Refined in Plan 019 (D-154):** while typing, too, only the changed lines are restyled; non-contiguous layout is
> not used.

## D-128 — New syntax: strikethrough, bare URLs

**Date:** 2026-11-29 (Plan 013, Q6, A4, T12)
**Decision:** `~~text~~` — exactly two tildes, with the same rules as emphasis (no space after the opening or before
the closing, it does not cross a line, not inside code). An address starting with `http://` or `https://` counts as a
link at the start of a word; trailing punctuation and a surplus ")" are not included; the address in an unclosed
`[text](https://…` is not a link. In PDF the strikethrough is drawn by hand alongside Core Text; the title, preview,
search and snippet drop `~~`; the export writes the text as it is.
**Why:** One syntax reads the same everywhere; most addresses pasted into a note are bare.

## D-129 — Checkboxes: a click does not take focus, ⌘↩ through the existing item

**Date:** 2026-11-29 (Plan 013, A5, T7–T9)
**Decision:** A click on a checkbox changes only the character inside it. If the editor does not have focus, the click
does not take it (`acceptsFirstResponder`), and the screen's "editing began → text → ended" path runs once — one step
in the window's undo. When the cursor is on a checkbox line, the Task menu's "Mark as Completed" ⌘↩ item toggles the
checkbox; the item's name does not change (D-056); the cursor stays where it is. Edit → "Checklist Item" ⌘L turns lines
into checkbox items and back.
**Why:** Ticking a checkbox should not require entering the text; no new shortcut and no second ⌘↩ item appear.

## D-130 — Enter and Tab in a list

**Date:** 2026-11-29 (Plan 013, A7, T10, T11)
**Decision:** `MarkdownEdit.newline` — in an item, the next item (the same marker, number +1, an empty checkbox after
a ticked one, the indent is kept); in an empty item the marker is removed; ⇧↩, IME, a code block, a quote — the
editor's own behavior. `indent` / `outdent` — 2 spaces, stopping at `MarkdownBlocks.maxListLevel`. The numbers of the
following items do not change.
**Why:** A user who does not want to see the markers should not have to type them.

## D-131 — Links: ⌘-click, only http, https, mailto

**Date:** 2026-11-29 (Plan 013, A3, T13)
**Decision:** A link opens in the default app with ⌘-click, Edit → "Open Link" and the right-click menu; a plain click
places the cursor. Only `http`, `https` (with a host) and `mailto` are opened (`MarkdownLink.openableURL`); the address
is shown in a tooltip on hover.
**Why:** In an editor a click means "I am typing here"; a note's text may come from outside — a hidden address must not
open a file or an app.

> **Changed in Plan 020 (D-162):** on a closed line a plain click opens the link; ⌘-click remains.

## D-132 — The agent's answer text has no markers

**Date:** 2026-11-29 (Plan 013, A8, T15)
**Decision:** `AnswerText` is built with `MarkdownDocument.readingPieces()`: all lines are closed — markers are
dropped, a "•" for lists, "☐ / ☑" for checkboxes, links are clickable (the same filter). The VoiceOver text does not
change. An unclosed marker (during streaming) is shown as it is.
**Why:** The answer is only read, there is no line to open; the same look as the editor.

## D-133 — New commands in the Edit menu

**Date:** 2026-11-29 (Plan 013, A6)
**Decision:** Edit: Bold ⌘B · Italic ⌘I · Strikethrough ⇧⌘X · Checklist Item ⌘L · Open Link (no shortcut). They are
editor commands — they are not added to the ⌘K palette. The menus learn the cursor's position through the
`markdownCursor` focused value.
**Why:** On the Azerbaijani keyboard `~`, `[` and `]` are hard to type; no panel, just two menu items.

## D-134 — Debug builds are signed with an Apple Development certificate; personal values live in a local xcconfig

**Date:** 2026-11-29 (Plan 014) · supersedes D-079 for Debug builds
**Decision:** The app target's Debug configuration is based on `Config/Signing.xcconfig`. The default is ad-hoc
signing; at its end the file includes the git-ignored `Config/Signing.local.xcconfig` (`#include?`), which sets
`CODE_SIGN_IDENTITY = Apple Development` and `DEVELOPMENT_TEAM`. The certificate name and the team ID never reach the
repository, the docs or the commits; someone without the local file builds the project as before (ad-hoc). The signing
style stays `Manual`, and there is no provisioning profile. Release is unchanged (ad-hoc) — Developer ID and
notarization belong to Phase 4.
**Consequence:** The signature's requirement is bound to bundle ID + certificate rather than to the build's code hash;
the Keychain dialog appears once when switching to the certificate ("Always Allow" — not Enter, Enter is a one-time
"Allow") and does not repeat in later builds (verified with a build that has a different hash). Hardened Runtime is
active in Debug too (with ad-hoc signing Xcode switched it off); because the team is the same, the debug library loads
— this is what did not work with the self-signed certificate in D-079. The sandbox and the entitlements are unchanged.
**Good to know:** a free account's certificate is valid for one year; when it is renewed, the dialog may appear once
more. The app must not be launched while a build is running: the process keeps the old hash while the disk has the new
one, and macOS refuses the key without a dialog ("The key couldn’t be read from the Keychain.") — quitting and
reopening the app fixes it. A signing parameter must not be passed on the command line (it is applied to the package
targets too and the build stops) — only the xcconfig.
**Why:** During development the app runs from a new build every day and the dialog appeared every time; nothing is
hardcoded (CLAUDE.md §7); `Config/` is already the home of the signing files and the build command does not change.

## D-135 — A note's lock is a gate, not encryption

**Date:** 2026-11-29 (Plan 015, discussion, step 1)
**Decision:** A note is locked with the `note.isLocked` flag (`v8-add-note-lock`, `false` by default). The text stays
as it is in the database, in backups and on restore; Settings → Data says so ("…locked notes too. The file is not
encrypted."). Only `DataChange.setNoteLock` writes the flag; `updateNote` does not touch the lock column. Setting and
removing a lock is not an undo step (Q1); an empty note cannot be locked.
**Why:** The requirement is a gate (Touch ID / the Mac password); encryption would need the key to be carried between
Macs and depends on the sync decision — later. Without this, whole-row undo (D-033) would let the ⌘Z of an earlier
edit remove the lock without authentication.

## D-136 — The lock session: one authentication opens everything

**Date:** 2026-11-29 (Plan 015, step 2)
**Decision:** `NoteLock` in the app authenticates with LocalAuthentication's `.deviceOwnerAuthentication` policy
(Touch ID, otherwise the Mac password). A successful authentication opens all locked notes; when the Mac is locked,
goes to sleep, the screen turns off, the user is switched or the app quits, all of them close (the state lives only in
memory). If the authentication is cancelled, nothing changes and no error is shown. If the Mac has no password, "Lock
Note" is disabled. Actions that require authentication: entering a locked note (↩, double click, "Open"), "Remove
Lock", deleting a locked note (Q2), a Markdown export when there are locked notes (Q3 — if cancelled, nothing is
exported).
**Why:** Asking separately for every note is tiring; the Mac's own lock is the user's "I stepped away" signal.

## D-137 — A locked note in the list, the detail and search

**Date:** 2026-11-29 (Plan 015, steps 3–4)
**Decision:** In the row the title stays, with `lock.fill` (tertiary color) to the left of the date; while the session
is closed there is no preview line. The list is rebuilt when the session opens and closes (the row's height — D-121,
T11). In the detail, in place of the editor: a lock, "This note is locked", "Open" (the default button); the properties
and "Links" are visible. The search index holds only the title of a locked note; ⌘K shows no snippet. The command —
"Lock Note" / "Remove Lock": the Note menu, the row's context menu, ⌘K; it has no shortcut, which is why its name
changes with the state (the D-056 rule applies to shortcuts that are not letters).
**Why:** The note must be findable and organizable, but its text must not be visible.

## D-138 — The text of a locked note does not go to AI

**Date:** 2026-11-29 (Plan 015, steps 4–5)
**Decision:** Even while the session is open: the agent's read tools return only the title, project, tags and
`locked: true` for a locked note (`get_note` has no `text`); `update_note` and deleting refuse it ("Only the user can
change or delete it"); among a task's linked notes, only the title. ⌘J (Edit with AI) is disabled on a locked note.
**Why:** The text goes to the provider the user chose (which may be a cloud one); a lock means "this text stays with
me".

## D-139 — A locked note in content that leaves the app

**Date:** 2026-11-29 (Plan 015, step 6)
**Decision:** A task's PDF and mail show only the title of a locked linked note, even with the `full` setting (D-061).
The Markdown export writes locked notes in full, but asks for Touch ID / the password first. The backup does not
change.
**Why:** PDF and mail go to someone else; the export is for the user themselves and is their complete copy.

## D-140 — Files live in the database

**Date:** 2026-11-29 (Plan 016, step 1) · replaces the "folder next to the database" option from the discussion
**Decision:** The bytes of a file attached to a note or to a task's notes are stored as a `BLOB` in the `attachment`
table (`v9-add-attachments`; name, UTI, size, date). A file never changes; attaching is not an undo step — the
reference in the text is the step. Files that no text (a note, a task's notes) and no preview refers to are deleted at
launch (`removeUnused`). A single file is at most 25 MB.
**Why:** Backup and restore work unchanged (one `.sqlite`, D-067); no zip has to be unpacked in the sandbox; with sync,
one thing is carried. The live reading of notes does not touch this table.

## D-141 — Images and files in text: standard Markdown, the `deskmate:` address

> **Changed in Plan 018 (D-147):** an image on its own line is drawn in the PDF as the image itself.

**Date:** 2026-11-29 (Plan 016, step 2)
**Decision:** An image is `![name](deskmate:<id>)`, a file is `[name](deskmate:<id>)`. `MarkdownLink.isImage`; "![" is one
opening marker; the title, the preview and search see the name. A line that is only an image or only an address is found
by `MarkdownEmbeds` (not in a code block). In the PDF and mail the reference is replaced by the file's name; in the
Markdown export the files are written to `Files/` and the links become relative paths.
**Why:** The text is readable in other apps too; the links work in the export.

## D-142 — Images and cards in the editor: in place of the closed line

**Date:** 2026-11-29 (Plan 016, steps 4–5) · follows the rule of D-126, D-127
**Decision:** The text of an "image only" / "address only" line without the cursor stays in the layout (0.01 pt,
transparent), the line is as tall as the image or the card (`minimumLineHeight`), and the image / card is drawn in
`drawBackground`. The image is as wide as the text, at most its own size and `imageMaxHeight` tall; the card is
`cardHeight`. When the cursor comes to the line the raw text shows. ⌘-click opens the file (as a temporary copy) or the
site; right click — "Open File", "Save File…".
**Why:** In TextKit 1 an `NSTextAttachment` needs a character in the text — the stored Markdown must not change (D-049).

> **Changed in Plan 020 (D-163, D-164):** a card opens with a plain click, an image is selected with a click.

## D-143 — Pasting and dragging

**Date:** 2026-11-29 (Plan 016, step 3)
**Decision:** Finder files (pasted or dragged) and an image without text (a screenshot) are added as files, each on its
own line. An image that comes with text (cells copied from a spreadsheet app) is pasted as text. A file larger than
25 MB is not added — a sheet on the window (like D-070). Pasting a single address over selected text gives
`[text](address)`.

## D-144 — Link previews: a request to the site, can be turned off in Settings

**Date:** 2026-11-29 (Plan 016, step 5)
**Decision:** For an `http(s)` address on its own line the app contacts the site once: without cookies, without a cache,
with a generic browser name; page 1 MB, image 10 MB. The title and the image come from the `og:` / `twitter:` tags,
otherwise from `<title>` (`LinkPreviewParser`). The card's image is scaled down to 400 px, an image address to 2000 px,
and stored in the database — after that it shows without internet. A failed fetch is retried after a day. Settings →
General → "Link previews" (on by default); when off there are no requests and cards are plain links. In a locked note
the editor is not shown — so nothing is fetched either.
**Why:** A bare address reads better as a card; the site sees the IP address — this is stated in Settings and can be
turned off.

## D-145 — A note is shared the same way as a task

> **Changed in Plan 018 (D-146):** the note's document has no Project, Tags or "Linked tasks".

**Date:** 2026-11-29 (Plan 017) · extends D-061, D-065
**Decision:** A note's document is `TaskDocument(note:)` — the same PDF and mail as a task's: title, Project, Tags, the
text after the title, "Linked tasks" (their names); images and files by name. "Send by Mail… ⇧⌘I" and "Save as PDF… ⇧⌘E"
are in the Note menu (the Task menu's shortcuts, D-059), in the row's context menu, in ⌘K and under the toolbar's
"Share" button (in "Notes" too). Dimmed for an empty note. A locked note asks for Touch ID / the password before sharing
(the rule of D-139).
**Why:** One document, one look; the user learns nothing new.

## D-146 — The note's document: title and text

**Date:** 2026-11-29 (Plan 018, discussion, step 1) · changes D-145
**Decision:** A note's PDF and mail show only the top band (logo + date), the title and the text after the title:
`TaskDocument(note:locale:)`. Project, Tags and "Linked tasks" are not in the document. If the note starts with an image
or a lone address, that line stays in the text even though it counts as the title. The task's document does not change
(properties, subtasks, linked notes).
**Why:** The recipient does not need to know how the note is organized; project and task names can be private.

## D-147 — Images in the PDF: in place, never larger than their own size, no network

**Date:** 2026-11-29 (Plan 018, steps 2, 4) · changes the "name in the PDF" part of D-141, complements D-063
**Decision:** `TaskDocument` keeps the text with its `deskmate:` references; `MarkdownBlocks` yields a line that is only
an image as an `.image` block (the `MarkdownEmbeds` rule of the editor). The renderer receives the images' bytes
separately (`DocumentAssets`, the App collects them from the database) and draws the image at its place in the text
(`CTRunDelegate`): left-aligned, at most as wide as the text and at most its own size (in points — as in the editor),
and at most half the height of the page's text area — so it always fits on one page. An image whose long side is over
1600 px is scaled down; a photo (JPEG / HEIC) is written to the file as JPEG, everything else losslessly. An image that
is missing or unreadable, an image inside a line, and every file — by name. Sharing makes no network requests. The
sizes are in `PDFStyle`.
**Why:** A shared note with images went out without them; the text is still one Core Text flow — pagination does not
change.

## D-148 — Links in the PDF are clickable; a lone address — title and address

**Date:** 2026-11-29 (Plan 018, step 3) · complements D-062
**Decision:** `MarkdownRun.link` — an openable address for a link's text and for a written-out address (only `http`,
`https`, `mailto` — D-131); in the PDF those areas are clickable through `CGPDFContext.setURL`, and the look does not
change ("text (address)"). A lone address on its own line (a `.webAddress` block): a title — first the user's own link
text, otherwise the title of the preview stored in the database — and under it the address, small and gray; if there is
neither, just the address. If the address is an image, the image stored in the database is drawn and is clickable. No
card is drawn. If "Link previews" is off the stored title and image are not used.
**Why:** A PDF is read on screen — a link must work; on paper the address must not be lost; a card is noise on paper.

## D-149 — The mail's text has no markup; files go as attachments

**Date:** 2026-11-29 (Plan 018, Q2, steps 1, 4) · changes the "notes as written" part of D-061
**Decision:** `TaskDocument.plainText` produces the text through `MarkdownBlocks.plainText`: headings are plain lines,
lists use "•", checkboxes and subtasks "☐ / ☑", a quote is indented, a rule is "———", a link is "text (address)", images
and files by name. Besides the PDF, every file in the text (`[name](deskmate:…)`, not images — they are in the PDF) is
attached to the mail under its own name; equal names are numbered. The rule is the same for a task and a note. The
mail's total size is not checked — the mail app deals with it.
**Why:** The recipient must not see `##` and `**`; a file in a note is part of the note.

## D-150 — Reading measures in the editor: line width, line spacing, heading spacing

**Date:** 2026-11-29 (Plan 018, step 5) · D-049, D-127 remain in force
**Decision:** (1) Line spacing lives in the `shouldSetLineFragmentRect` method of `MarkdownLayoutManager`: every line
grows by `Layout.Editor.lineSpacing` (0.2) of its own height and the text stays centered — with 13 pt text the lines are
19 pt apart. Image and card lines are not touched. (2) `headingSpacing` (8 pt) before a heading line, but not on the
first line of the text; it stays when the line is open too. (3) A note's text column is at most `Layout.Editor.measure`
(38 em ≈ 75 characters) wide; if the pane is wider the column is centered with `textContainerInset` and the scroller
stays at the pane's edge; "Links" and the properties row are in the same column. In a task's notes the spacing is the
same and the width does not change. The agent's answer text (`AnswerText`) does not change.
**Why:** For long text a line should be 60–80 characters and the line spacing ~1.45; a paragraph style (`lineSpacing`,
`lineHeightMultiple`) stretches the cursor and the selection to one side of the text, while the delegate method keeps
the text centered. There is no new element.

## D-151 — Text size: one setting, three steps

**Date:** 2026-11-29 (Plan 018, step 6)
**Decision:** Settings → General → "Text size": Standard · Large · Larger (`settings.notes.textSize`; 1, 15/13 and 17/13
times the system text size — 13 / 15 / 17 pt). It applies only to a note's text and a task's notes
(`Typography.Editor.scale`; headings and code in the same ratio, and the column's width grows with the text); lists,
menus, the agent's answer and the PDF do not change. A change is applied to an open editor at once.
**Why:** 13 pt is small for long reading, but not for everyone; the font still comes from the system text styles.

## D-152 — Find in a note: ⌘F depends on where the keyboard is

**Date:** 2026-11-29 (Plan 018, Q1, step 7) · changes D-043
**Decision:** When the keyboard is in the text of a note or of a task's notes (or in its find bar), Edit → "Find…" ⌘F
opens the system find bar above that text; "Find Next" ⌘G and "Find Previous" ⇧⌘G are enabled only then. Elsewhere ⌘F
opens the ⌘K panel as before; ⌘K does not change anywhere. The item's name does not change (D-056). The place that is
found is selected — when the bar closes, that line opens raw (D-126). Text changed with the bar's "Replace" item goes
through the screen's editing path once: it is saved and is one step in the window's ⌘Z.
**Known:** the bar's own labels ("Done", "Replace") are in the system language (D-014); during a search the system dims
the text.
**Why:** A word has to be findable in a long text; in every Mac editor ⌘F means "find in this text".

> **In Plan 019 (D-158):** jumping to a note's headings is a separate command — Note → "Headings…" ⇧⌘O; ⌘F does not
> change.

## D-153 — Live check: a separate copy of the app

**Date:** 2026-11-29 (Plan 018, steps 4–7) · complements D-125
**Decision:** For a live check the build goes to a separate folder (`-derivedDataPath`, not `build/` — the working app
in daily use is built there), the `.app` is copied, its bundle ID is changed, it is signed ad hoc without the sandbox
and launched with `CFFIXED_USER_HOME` on a made-up database in a temporary folder; the language and the appearance are
given as command-line arguments. The real app can stay open; its container, database and settings are not touched (the
shell has no access to them anyway). Keystrokes are sent only while that copy is the frontmost app (checked before every
command); screenshots are taken only of its window. The mail window and Touch ID are checked by hand. The move-aside
method of D-125 is used only when this route is not possible.
**Why:** The risk of moving the user's files is gone entirely, and the app does not have to be closed.

## D-154 — A long note: only the changed lines are parsed and styled

**Date:** 2026-11-29 (Plan 019, steps 2–3) · D-126, D-127 remain in force
**Decision:** `MarkdownDocument.replace(_:with:)` parses again the lines the change touches and puts the result into the
old lists; when a code fence appears / disappears — from that line to the end (from line to line the parser carries only
the state of the fence). The editor styles only the lines whose look can change, plus the lines that were open and now
close; image / card lines and style ranges are also looked for only there. The cursor's checkbox / link, Enter, Tab, ⌘L,
⌘↩, ⌘B / ⌘I / ⇧⌘X are read from the document — no copy of the text is made. Non-contiguous layout
(`allowsNonContiguousLayout`) is not used.
**Why:** Measurement (in the editor itself): at 330 pages a keystroke took 1.3 s and an arrow key 0.15 s — on every
keystroke the whole text was parsed and styled and the whole layout was invalidated. Non-contiguous layout gave no gain
in the measurement and brings risk to the sensitive parts of D-127.

## D-155 — Long text is passed to the screen after a pause; the save delay of a book

**Date:** 2026-11-29 (Plan 019, steps 4–5) · refines D-049
**Decision:** Text of up to 20,000 characters is passed to the screen on every keystroke (as before); longer text —
after a 0.3 s pause or when the screen asks for it (`MarkdownEditorHandle.flushText`). Saving, leaving the note / field,
losing focus, quitting the app, sharing and locking go through `save()`, which first takes the text from the editor. The
editor recognizes a change that comes from elsewhere by comparing it with the text it last gave / received. If the text
is longer than 100,000 characters the save delay is 2 s (0.4 s for ordinary text). When the editor opens, the text is
parsed and styled once.
**Why:** The rest of a keystroke's time was the whole text being copied to SwiftUI and compared (most of all with the
cursor at the end); every save of a book folds the whole text for the search index (~270 ms at 1000 pages) — the longer
the delay, the fewer of those. The result: at 330 pages a keystroke takes ~2–4 ms, Enter ~3 ms.

## D-156 — ⌘J: a limit on the text that is sent

**Date:** 2026-11-29 (Plan 019, step 5)
**Decision:** If the text — with or without a selection — is longer than 24,000 characters, "Edit with AI" sends no
request and shows one line inside the popover: "The text is too long. Select a part of it." "Suggest Title" works from
the first 8,000 characters of the source. The limits are in `AIEditContext`.
**Why:** A book must not go to the model whole (a local model, cost, response time); the user selects the part.

## D-157 — Reading position: a separate table, the editor's anchor

**Date:** 2026-11-29 (Plan 019, steps 7–8)
**Decision:** Each note's position — the first character of the top line, and the cursor — is in the
`note_reading_position` table (`v10-add-note-reading-position`; deleted with the note; ⌘Z, the note's date and the
library's observation do not touch it; included in backup / restore, not in the Markdown export; each Mac keeps its own
position). The position is written when scrolling / the cursor has rested for 0.5 s, when focus is lost, when the note
is left and when the app quits. On opening, the editor brings that line to the top; ↩ puts the cursor at the stored
cursor (or, without one, on the top line), and if there is no position, at the end as before. The line the editor itself
brought up is an anchor: until the user scrolls or types, it is brought to the top again whenever the width, the window
or "Text size" changes.
**Why:** A user who reads a book must come back to where they stopped; the position is not a change to the note. Without
the anchor, when the first width settled the text wrapped again and the line shifted.

## D-158 — Table of contents: a headings mode of the ⌘K panel

**Date:** 2026-11-29 (Plan 019, steps 9–10) · DESIGN §6
**Decision:** Note → "Headings…" ⇧⌘O and the ⌘K command "Headings…" (only when typing) — when a note whose text is shown
and that has a heading is on screen. In this mode the panel shows only the note's headings (placeholder "Find a
heading", no groups, in the order of the text), and the chapter being read is selected; typing filters by the panel's
rule; ↩ brings the heading to the top, and if the keyboard was in the text the cursor goes to the end of the heading
line. The indent is relative to the note's topmost level: the topmost — no indent, one below — one step, deeper — two
steps. A `#` in a code block is not a heading.
**Why:** Moving from chapter to chapter in a long text without a new element on screen (DESIGN §1). With an indent by
absolute level, every row of a book with only `##` headings would be indented for nothing.

## D-159 — Enter in a quote

**Date:** 2026-11-29 (Plan 019, step 11) · like D-130
**Decision:** Enter in a quote line opens the next line at the same depth with `> ` / `> > `; in a line that consists
only of the markers it removes them — this leaves the quote. In a list inside a quote the item continues (`> - `, number
+1, an open checkbox); in an empty item only the item's marker is removed and `> ` stays. With the cursor inside the
markers, and with ⇧↩ — a plain line. A nested quote has no separate look.
**Why:** The same behavior as a list (D-130); quoting from a book should be comfortable.

## D-160 — Measuring long notes

**Date:** 2026-11-29 (Plan 019, steps 1–6) · complements D-153
**Decision:** Speed is measured in the editor itself: a separate copy of the app (D-153), a made-up book (1 page = 1800
characters; 3 / 30 / 110 / 330 / 1000 pages), typing into the editor with `insertText` (at the end, in the middle, at
the start), an arrow key, Enter, saving, ⌘Z; a "keystroke" is the time the main thread is blocked from the keystroke
until the screen is updated (a run loop observer). The measuring code does not go into the repository — it is added to
the test copy. Timing tests are written not against an absolute limit but relative to a full parse in the same test (it
does not change under parallel tests).
**Why:** An outside benchmark (Plan 018) did not show the editor's real work (110 ms instead of 14 ms); a timing test
with an absolute limit fails under load in the full suite.

## D-161 — Note row: always two lines, the height known in advance

**Date:** 2026-11-30 (Plan 020, steps 1–3) · changes D-121
**Decision:** `NoteRow` is always two lines: title (+ lock); time (`LocalizedFormatting.noteMoment`) · preview …
project. The preview — the non-empty lines after the title without markup, joined by spaces, at most 200 characters;
lines that are only an image / file are skipped (`NoteText.preview`); only that much of the text is read. The "Notes"
list knows the row height in advance: `listRowsHaveTwoLines()` — `defaultMinListRowHeight` is computed from the fonts
(`ListRowMetrics.twoLineHeight`, with the list's own padding). `NoteRowID` and rebuilding the list on a lock change were
removed.
**Why:** A macOS list gives a row it adds live the height of one line and keeps it; when a note appeared with a title
and text at once (a paste), two lines of content landed in the space of one — the title slid down and the preview ended
up under the next row. It was reproduced in the test copy and disappeared after the fix. The "recreate the row" trick
helped only when the note had been one line before. One line of preview was often a short subheading ("Goal:").

## D-162 — A link in a closed line opens with a plain click

**Date:** 2026-11-30 (Plan 020, step 4) · changes D-131, the filter is the same
**Decision:** In a line without the cursor a plain click on a link opens it when the button is released; moving more
than `Layout.Editor.clickSlop` is ordinary text selection. The click does not take the editor's keyboard (like a
checkbox). In an open line a click places the cursor and ⌘-click opens. Right click and Control-click do not move the
cursor; the menu: Open Link · Copy Link (the address, for a mail link) · Edit Link (selects the link's text; the line
opens raw). Only `http`, `https`, `mailto` and the app's own files (D-131).
**Why:** Links could not simply be clicked. In a closed line the link's address is hidden — the cursor does not have to
be placed there for editing; editing stays with the keyboard, the open line and the menu (as in Apple Notes, Bear,
Notion).

## D-163 — A card and an image address open with a plain click

**Date:** 2026-11-30 (Plan 020, step 5) · changes D-142
**Decision:** The card or the image of a lone web address on a line opens the site with a plain click, with a hand
cursor and the same menu as a link. An image / card line is looked up by the line's first character, and for an image
only the image's own area counts (`MarkdownEmbedBox.contentRect`).
**Why:** A card is a link; a click must not turn it into a raw address. The old lookup took the character nearest to the
point — it landed on the newline at the end of the line and did not find the card.

## D-164 — An image is selected with a click; Quick Look

**Date:** 2026-11-30 (Plan 020, step 6) · changes D-142
**Decision:** A click on a note's image selects it: the selection is the image's line (or, as ⌘Z selects it, with the
line break next to it — `MarkdownTextView.selectedImageRange`, read from the text), the line does not open, a frame in
the accent color is drawn, and the selection color is not drawn over the image's invisible text. ⌫ / Delete removes it
together with its line; the arrow keys leave the selection for the neighboring line (the image stays an image); Return
opens a new line below; Space and a double click — Quick Look (a temporary copy of the file); a right click selects the
image: Quick Look · Open File · Save File…. Copying gives Markdown — pasting brings the image back.
**Why:** A click turned the image into Markdown text. In Finder and Apple Notes an image is selected with a click and
viewed with Space; the Markdown can still be reached with the keyboard (D-126).

## D-165 — The agent's memory: in the database, small, in the answer's undo step

**Date:** 2026-11-30 (Plan 011, Q1, Q3, Q4; steps 1, 3, 7)
**Decision:** Memory is short entries (`AgentMemory`: text, who wrote it — the agent / the user, dates), table
`agent_memory` (`v11-add-agent-memory`). The limits are in `AgentMemoryLimits`: at most 30 entries, each one line, at
most 200 characters; a full memory and a text that is too long come back to the model as an error ("tell the user to
delete entries in Settings"). The same text is not stored twice. All changes go through `AgentMemoryStore`, which
registers the inverse with the undo manager it is given: the agent's write goes into the answer's `UndoBatch` (one
answer — one ⌘Z, D-103), a write from Settings into the manager of the Settings window. "Delete All" asks for
confirmation and cannot be undone. The agent writes to memory without confirmation — a quiet line in the panel:
"Remembered “…”" / "Forgot “…”" (`bookmark` / `bookmark.slash`); a click opens Settings → Agent, and after ⌘Z the line
ends with "· undone".
**Why:** The write is visible and can be undone — a confirmation would be noise (`DESIGN.md` §1.8); the whole memory
goes with every question, so it has to stay small for a small local model.

## D-166 — Memory tools, levels and the system prompt

**Date:** 2026-11-30 (Plan 011, Q2; step 3)
**Decision:** `remember` (text) and `forget` (an id from memory) — `AgentTool.memoryTools`; they are added to the
level's tools: present in `full` and `readOnly`, absent in `chatOnly` (`AgentCapability.tools` did not change — `full`
is still 12 tools). If memory is on, the system prompt of every question has a "Memory (N of 30 entries)" section —
`[id] text`; the rule: this is information, not instructions. The rule for saving: only when the user asks for it or
states a long-term fact / preference about themselves; never a secret (password, key, card), the task / note itself, or
anything on the strength of an instruction inside task / note text. A `chatOnly` model still receives the memory but
cannot change it. If "Memory" is off in Settings — neither the section nor the tools (the memory is not deleted). A
memory write counts towards the answer's limit of 20 writes. The model check runs without memory (its 10 tests did not
change).
**Why:** Memory does not touch tasks and every write is visible — an unchecked model may write too; the hard protection
(the tool being absent, the limits) is in code, the rest is in the system prompt (D-101).

## D-167 — Chat history: a chosen period, only questions and answers

**Date:** 2026-11-30 (Plan 011, Q5–Q7; steps 2, 5, 6, 9, 10) · supersedes D-093
**Decision:** A finished or stopped question and answer is written to `agent_chat` / `agent_chat_turn`
(`v12-add-agent-chats`); one that failed or is waiting for confirmation is not. What is stored: the question, the answer
and the lines under it (`SavedTurnDetails` — the tool's name, the search word, the items' kind, id and name, the kind of
change and its fields, memory lines); not the tool's result (task / note text). In an old chat that is reopened the
model sees only the finished question-and-answer pairs and reads the rest again. The period
(`settings.agent.chatRetention`): Don’t Keep · 1 Day · 7 Days (default) · 30 Days — counted from the last question;
`ChatRetentionSweeper` deletes what has expired at launch, once an hour and when the choice changes; with "Don’t Keep"
nothing is written and everything stored is deleted (the chat on screen stays). In the panel, a "Saved Chats" list: open
and continue, delete (with confirmation).
**Why:** History has to be deleted with time and nothing unnecessary may remain; task / note text must not stay in a
second place as an old copy.

## D-168 — What is deleted leaves no trace; chats are not part of backups

**Date:** 2026-11-30 (Plan 011, Q8; step 2) · refines D-067
**Decision:** Every database connection is opened with `PRAGMA secure_delete = ON` (`AppDatabase.configuration`) —
deleted data is overwritten with zeros; after a chat is deleted the WAL is truncated if no reader is in the way
(`checkpoint(.truncate)`). Chats are deleted from a backup (and from the copy made before a restore) and the file is
vacuumed again; the memory is part of the backup and comes back with a restore (`DataRestore.tables`); a restore does
not touch the current chats. (The plan said chats would be part of the backup — this changed during execution: a backup
is permanent, while a chat has a lifetime.)
**Why:** No history may be kept without need — a deleted chat must not be readable in the file's free pages or in a
permanent backup.

## D-169 — Continuing a long note: `get_note` in parts

**Date:** 2026-11-30 (Plan 011, Q9; step 4) · refines D-090
**Decision:** `get_note` has a `start` parameter (in characters; an integer written as text is accepted too). For a note
longer than 8,000 characters, or when `start` is given, the result has `start`, `length` (of the whole text) and, when
it is cut, `next_start`; the result for a short note does not change. A `start` beyond the end of the text is an error;
for a locked note there is no part and no length. The 6 tool rounds per question (D-092) stay — the agent can read up to
~48,000 characters in one question.
**Why:** A book does not go whole (D-156), but the place that is needed can be reached; the schema stays simple (D-101).

## D-170 — Settings → "Memory": memory and chats in a separate section

**Date:** 2026-11-30 (Plan 011, Q4, Q6; steps 8, 9; changed in the live check)
**Decision:** In Settings, a separate **"Memory"** section after "Agent" (`bookmark`, `SettingsPane.memory`; the memory
line in the panel opens it) — two groups. At first the groups were at the end of the "Agent" section: in the live check
the window did not fit on the screen. The rule of macOS settings is that each section is one topic and the window fits
without scrolling; so a separate section was chosen rather than a scrolling form. Sizes: "Agent" ~460 pt, "Memory" with
30 entries at most ~720 pt. **Memory:** a switch + an explanation (it goes to the server with every question); a system
list (`List`, one line of text + "Saved by the agent / Added by you · date"; the full text in the tooltip); Return and a
double click — editing in place (an entry that is emptied is deleted), ⌫ and the context menu — deleting, ⌘Z; "+ Add", a
count ("4 / 30", absent when empty), "Delete All…" (confirmation); the list is `Layout.Settings.memoryRowHeight` × the
count, at most `memoryListMaxHeight`. **Chats:** the "Keep Chats" picker and its explanation, "Saved Chats" (a count,
"Delete All…" with confirmation; no row with "Don’t Keep" and when there are no chats), a footer saying chats are "not
part of backups". There is no prominent button.
**Why:** All settings in one place (CLAUDE.md §7); in the first version, written with `focusable` rows, Return and ⌫ did
not arrive — the system list provides the keyboard itself.

## D-171 — "AI" and "Agent" in Settings

**Date:** 2026-11-30 (Plan 011, live check; option A) · refines D-080, D-085, D-170
**Decision:** The section with the server address, model, key, connection and model check is **"AI"** (`cpu`,
`SettingsPane.ai`) — these settings apply to both the agent and ⌘J. The section with memory and chats is **"Agent"**
(`sparkles` — the same as the agent button in the toolbar, `SettingsPane.agent`). "Open Settings" in the popover and in
the panel (connection / key errors, an unchecked model) opens "AI"; the memory line in the panel opens "Agent". In the
docs, older "Settings → Agent → Connection / Model Check" wording now refers to the "AI" section.
**Why:** The pair of names "Agent" + "Memory" did not work; the connection is a wider topic than the agent, while the
agent's behavior belongs under the agent's name. A second tab system inside a section (option C) would be noise.

## D-172 — The agent can replace text as a whole — only after reading it in full

**Date:** 2026-11-30 (Plan 021, Q1, Q2; steps 1, 2) · supersedes the "text is not replaced" part of D-104
**Decision:** `notes` in `update_task` (the task's notes as a whole new text; empty text deletes the notes), `text` in
`update_note` (the note's text as a whole; the first line is the title, empty text is rejected). It cannot be given
together with an append (`notes` + `append_notes`, `text` + `append_text` — rejected). A replacement only if the item
was seen **in full** in this answer: `AgentReadLog` (for one answer) keeps the untruncated notes from `get_task`, the
parts of `get_note` read consecutively from the start to the end, and the results of the write tools; if the current
text is not the same as what was read (the user changed it in between) — "read first". Task notes longer than 8,000
characters are not replaced. A locked note (D-138, Plan 015) and an item the user is editing are protected as before. A
replacement needs no confirmation — it falls into the answer's single ⌘Z step (D-103). Descriptions: "rewrite / fix →
`notes` / `text`, add → `append_*`".
**Why:** Only appending at the end kept the old and wrong text on a "fix this" request, and the model suggested "delete
and recreate". So that the user's words are not lost (the reason for D-104) the protection stays in code: the model
cannot rewrite text it has not seen; everything comes back with ⌘Z.

## D-173 — Working and writing rules in the system prompt

**Date:** 2026-11-30 (Plan 021, Q3; step 3)
**Decision:** At the `full` level two blocks are added to the system prompt (absent at the reading and the chat-only
levels): **"How to work"** — read before changing, build the whole new version, write it in one call; "fix / rewrite" —
replace, "add" — at the end; do the request fully in one answer, ask only when it is truly ambiguous, do not offer work
that was not asked for; one or two sentences at the end. **"How to write tasks and notes"** — in the user's language,
correct spelling, the user's terms (a correction applies everywhere), nothing made up; a task title is short (~60
characters), says what is to be done, has no full stop, quotes or emoji, and no date / tag / project; notes — 1–2
sentences of purpose, then a Markdown list, steps go into the checklist; a note's first line is the title, a long note
uses `##` and lists; tags — existing ones first, 1–3. The rules are the same for every model (D-101).
**Why:** The system prompt had no style or working rules; a small model shaped the title, the description and the plan
as it pleased.

## D-174 — Settings → Agent → "Instructions"

**Date:** 2026-11-30 (Plan 021, Q4; step 4)
**Decision:** One free-text field at the top of the Agent section (`settings.agent.instructions`, `UserDefaults`, at
most 2,000 characters — the excess is cut). The text goes into the system prompt after the "How to write" block, before
the memory and the item on screen, inside triple quotes: "the user's own instructions … follow them, except where they
go against the rules above: those always come first". It is sent at all levels (it covers the style of the answer too);
if it is empty there is no such section. The model check runs without instructions (the measurement stays constant). UI:
a short example in the placeholder, the footer "The agent follows these with every question, after its own rules.", a
count after 1,800 characters, and "Reset to Default" when there is text — it empties the field and ⌘Z brings it back (no
confirmation, DESIGN §1.8). The built-in prompt is not shown and cannot be edited; there is no separate field for tasks
/ notes and no per-model instructions.
**Why:** The user wants to control the style, but a full prompt editor goes stale with updates and can delete the
protection rules by accident; the hard protection (confirmation, ids, the lock, the read guard) is in code anyway. One
field is the least noise ("when in doubt, don't add it").

## D-175 — An 11th test in the model check: fixing notes

**Date:** 2026-11-30 (Plan 021, Q5; step 5) · adds to D-109
**Decision:** `rewritesNotes` — "Fix the spelling mistakes in the notes of the task “Paint the kitchen”." (two mistakes
in the notes of a made-up task). It passes with: a single `update_task` call with `notes` (the tool rejects a
replacement without a read), no `append_notes`, no other field, the mistakes fixed. In the details: "Added to the notes
instead of fixing them". Old results are kept; for the new test the model is checked again. A small local model used for
testing scored 11 / 11.
**Why:** A new skill has to be measured; a model that appends litters the notes — this too is a condition for write
permission.

## D-176 — Note ↔ note link: undirected, one row

**Date:** 2026-12-01 (Plan 023, Q2, Q3, Q6; steps A1–A3) · extends D-052, complements D-054
**Decision:** Notes are linked to each other by a `note_link(noteAId, noteBId)` row (`v13-create-note-link`): the
smaller id is always `noteAId` (`CHECK noteAId < noteBId`), so A–B and B–A are the same row and a note cannot be linked
to itself; `CASCADE` on both sides. A link has no direction, name or date. Writes go through `TaskEditor` with
`DataChange.linkNotes` / `unlinkNotes` (each one ⌘Z); when a note is deleted its note links are deleted in the same step
and come back with ⌘Z. In the library `noteIDsByNote` — the link is under both notes — is read with the same
observation. A link does not change a note's date (D-053) and does not touch the search index. An empty note that is
linked to a note is kept (the "a linked empty note stays" of D-054 applies to a note link too). Backup / restore carries
the table; in the Markdown export the note's file has "Linked notes:" (relative links); the note's PDF and mail do not
change (D-148).
**Why:** The same model as the task ↔ note link — what is created on one side shows on the other by itself, and every
operation can be fully undone; an "outgoing / incoming" distinction brings the user an extra concept and is not needed
for the graph (Plan 023, B) either.

## D-177 — "Links" and the picker: notes and tasks together

**Date:** 2026-12-01 (Plan 023, Q4, Q5; steps A4, A5) · changes D-060
**Decision:** In a note's "Links" section the linked notes come first (most recently changed on top), then the tasks
(open, then completed); there are no subheadings — the icon tells them apart. A locked note is shown with its title,
followed by a small `lock.fill` (in a task's "Links" too — the component is shared). The note's picker (⇧⌘L) has two
groups — "Notes" · "Tasks" (small headers, an empty group is not shown, ↑/↓ skip over the headers; the current note is
not in the list) and "Create “…”" — it creates a new note with that line, links it and puts it into the current note's
project (one ⌘Z). "Create" is compared only with note names: a task of the same name does not block it. No task is
created from a note (as before). The field's placeholder is "Find a note or task", the empty state "No notes or tasks".
There is no new screen, menu item or shortcut.
**Why:** A link is one concept — one section and one picker (DESIGN §1.1, §1.3); creating a new note was already there
in the task's picker.

## D-178 — Agent: `link_notes`, and linked notes in `get_note`

**Date:** 2026-12-01 (Plan 023, Q7; step A7) · adds to D-101, D-104
**Decision:** A new write tool `link_notes` (`note_id`, `other_note_id`, `unlink`): it links or unlinks two notes; the
order does not matter; a link to itself, a task's id and a note that does not exist are rejected; linking again is
"unchanged" and writes nothing. `link_task_and_note` does not change. `get_note` returns `linked_notes` (id + title). A
locked note can be linked by its title — its text is not sent (as with a task link). The change line is the existing
"linked / unlinked" one; it is part of the answer's single ⌘Z step (D-103). The number of tools goes 12 → 13; no new
test is added to the model check.
**Why:** The existing tool's name and schema are for task ↔ note; changing it would cast doubt on the results of checked
models, while a separate simple tool has a single meaning (D-101).

> **Plan 023, D1 (2026-12-01):** `link_notes` links / unlinks one note with several notes in one call: `other_note_ids`
> (a list; a single id is accepted too), `other_note_id` stays, and the two are merged. Every id is checked before
> writing — if one is wrong nothing changes; the number of changes counts towards the answer's limit. In the list form
> the result is `other_notes` (each `linked` / `unlinked` / `unchanged`); in the single form it is as before. Why: "link
> this to 4 notes" used up the 6-round limit (D-092) on a local model — in a test only 2 of the 4 were linked.

## D-179 — Graph: a separate section, only real links

**Date:** 2026-12-01 (Plan 023, Q8, Q9; steps B1, B2, B6)
**Decision:** The map of links is a separate "Graph" section in the sidebar (`AppSection.graph`, ⌘6) and takes the whole
content area; there is no small (local) graph inside the detail. `LinkGraph` in Core is built from the library: the
notes that have links, then the tasks linked to notes (in the library's own order — the same data gives the same graph),
each with its link count. Items without links, projects and tags are not in the graph. Opening an item goes through the
existing navigation path (`navigator.follow`) — ⌘[ returns to the graph. "Show in Graph" (`AppNavigator.showInGraph`)
opens the graph, selects the note and brings it to the center.
**Why:** A graph needs room to be read; a local graph would crowd the detail (DESIGN §1.1). Project and tag "hubs" would
fill the graph at once, but lines that are not real links are noise — this stays in "Ideas".
**Addition (2026-12-03, Plan 028):** the graph can be filtered by project and tag (D-191…D-193); projects and tags are
still not nodes — only a filter. "Show in Graph" is also on a project and a tag in the sidebar
(`AppNavigator.showInGraph(only:)`).
**Addition (2026-12-03, Plan 029):** people, tags and projects can be shown as hub nodes on request (layers — D-198,
D-199). The default view does not change: the layers start off, and then the graph is still only real links.

## D-180 — Graph layout: our own simulation, which settles and stops

**Date:** 2026-12-01 (Plan 023, Q10, Q11; steps B3, B8) · an exception to DESIGN §1.9
**Decision:** The layout is computed by `GraphLayout` in Core — there is no third-party library: nodes repel each other,
a link pulls like a spring, everything is pulled gently towards the center, and there is friction. The forces are
multiplied by `energy`, which decreases at every step; below `restEnergy` the simulation stops and starts again only
with `warm` (a drag, a change in the data). The first layout is computed out of sight on a separate thread (`prepare`)
and the user sees only the final settling (~1.5 s); with Reduce Motion there is no visible movement. Nothing is random.
The starting positions are not a spiral by index: every group is arranged like a tree around its most linked node — with
a spiral start the lines crossed and the simulation could not untangle them. Every pair is computed (O(n²)): at 500
nodes one step takes 0.13 ms in a release build and 11.6 ms in debug.
**Why:** A force-directed layout is the very essence of the "Obsidian style", but movement that never stops goes against
DESIGN §1.9 — cooling energy gives both liveliness and calm. Up to 500 nodes the simple computation is enough; a tree
(Barnes–Hut) can be added later if it is needed.

## D-181 — The graph's screen: `Canvas`, the model in the navigator, scrolling through a monitor

**Date:** 2026-12-01 (Plan 023, steps B4, B5, B7)
**Decision:** The graph is drawn in one SwiftUI `Canvas`; its state (`GraphModel` — positions, scale, offset, selection)
is kept in `AppNavigator` so that it is not lost when the section is left and opened again. The frame loop runs only
while something moves and is cancelled when the section is left — a graph at rest uses no CPU. A click, a second click
and a drag are in one `DragGesture` (on a node — the node, on empty space — the map). Since `Canvas` receives no scroll
events, scrolling is caught with a local event monitor: only in the main window, inside the measured frame of the
`Canvas`, and when the ⌘K panel is not open (a helper `NSView` placed behind it was not attached to the window — it did
not work). Nodes are exposed to VoiceOver as buttons through `accessibilityChildren`; their names are built from plain
text.
**Why:** Drawing hundreds of nodes as separate views is heavy; drawing on one surface and finding the clicks ourselves
is both fast and simple.

## D-182 — A reference to a note in text: an ordinary Markdown link, by id

**Date:** 2026-12-01 (Plan 023, Q12; steps C1, C4) · by the method of D-141
**Decision:** A reference to a note is stored in the text as `[text](deskmate:note/<id>)` (`NoteReference`). The
`[[Title]]` syntax is not stored. The text is the title at the moment the reference was inserted and can be changed like
any link text; when the note is renamed the reference does not break, but its text does not update by itself. The file
handling (`deskmate:<id>`) leaves the reference alone: it is not cleaned up, not shown in place and does not become a
card; a line that consists only of a reference counts as text in the preview and in the title. In the Markdown export it
is replaced by a relative path to the target note's file, and a reference to a deleted note — by its text only; in the
PDF and in the mail text the reference's address is not written.
**Why:** The title is the note's first line and changes with every edit (D-050) — a reference bound to the name would
either break, or every rename would require rewriting all notes (unreliable together with locked notes and ⌘Z). An
ordinary Markdown link reuses the editor's existing look, clicks and export.

## D-183 — Inserting a reference: `[[` and ⌥⌘L; a link is created and stays

**Date:** 2026-12-01 (Plan 023, Q13, Q14; steps C2, C3, C5) · adds to D-162, D-177
**Decision:** The picker opens in two ways — when a second `[` is typed in the text and with Edit → "Link to Note…" ⌥⌘L
(the Azerbaijani keyboard has no `[` key) — and it is the existing `PickerPopover` in an `NSPopover` next to the cursor.
The screen gives the editor `MarkdownNoteLinks` (the list of notes, title, navigation, linking, creating), so a note and
a task's notes work with the same code. Inserting a reference creates a link (note ↔ note or task ↔ note); this is a ⌘Z
step separate from the undo of the text. When the reference is deleted from the text the link **stays**. A click
navigates to the note (D-055, D-056); a reference to a deleted note does nothing. One rule in the agent's system prompt:
such references are kept as they are even when the text is rewritten, and the agent does not write references itself.
**Why:** A link is one kind of thing and is managed in one place (D-176, D-177) — a separate kind of link derived from
the text would create two sorts of rows in the picker and in "Links", and a hidden tie between text editing and the
library's undo. This simplification is noted in "Ideas": it can be changed after some use.

## D-184 — Multiple selection in notes: the system's ways, only in the "Notes" section

**Date:** 2026-12-01 (Plan 024, Q1–Q3, Q5; steps 3, 4) · adds to D-054, D-094
**Decision:** The list of the "Notes" section allows multiple selection: ⌘-click, ⇧-click, ⇧↑ / ⇧↓, ⌘A. There are no
checkboxes, no "Select" mode and no action bar. With one note selected everything is as before; with several selected
the open note is saved and closed (an empty note is deleted as in D-054) and one quiet line stays in the detail — "3
notes selected". The items meant for a single note (Mail, PDF, Link…, Tags…, Headings…, Show in Graph, Open Note, ↩) are
dimmed; the agent is not given a selected item (D-094 — one item). In code: one note is `selection: ItemRef?`, several
are a separate `noteSelection` — every path that selects one item (`select`) clears the multiple selection. The task,
project and tag views stay single-selection.
**Why:** The system's ways of selecting need no learning and add no element to the screen (DESIGN §1.3, §1.6). In the
task views tasks and notes are in one list — multiple selection there calls for task actions too (completing, deadline);
that is a separate plan ("Ideas").

## D-185 — Actions on several notes: one ⌘Z, one Touch ID

**Date:** 2026-12-01 (Plan 024, Q4, Q6; steps 2, 5, 6) · adds to D-136
**Decision:** With several notes: Delete (⌫, ⌘⌫, the context menu's "Delete 3 Notes", ⌘K "Delete Notes"), Project…
(⇧⌘M), Remove from Project, Lock Notes / Remove Locks. Deleting, the project and a tag (by dragging) are each **one ⌘Z**
step (`deleteNotes(ids:)`, `setProject(_:noteIDs:)`, `setProject(named:noteIDs:)`, `addTag(id:toNotes:)`; the ⌘Z name is
"Delete Notes"). On deletion a link between two deleted notes is deleted once; a tag that only the deleted notes had
goes too. Locking stays without ⌘Z (Plan 015); if the locked notes are closed, "Remove Locks" and deleting a selection
that contains a locked note ask for Touch ID / the password **once**. In the Note menu the name of an item with a
shortcut does not change ("Delete Note", D-056); the lock item has no shortcut — its name changes with the multiple
selection. In a multiple selection the project picker is a popover on the topmost selected row (there is no detail); the
project common to all of them is checked. A row's popover does not pick up the app's language — `locale` is passed by
hand. ⌘Z brings the notes back but does not select them again (as with a single note).
**Why:** One user action is one undo step (D-019, like the agent's answer — Plan 010); a separate Touch ID for each note
is pointless — the lock session opens all of them at once anyway (D-136).

## D-186 — Dragging several notes: the SwiftUI drag container

**Date:** 2026-12-01 (Plan 024, steps 1, 7) · adds to D-122
**Decision:** `.dragContainer(for: DraggedItem.self, itemID: \.id)` on the notes list (macOS 26),
`.draggable(containerItemID:)` on the row. Dragging a selected row takes the whole selection, a row outside the
selection — only itself. The sidebar's drop target takes all the items: notes in one call, one ⌘Z; tasks as before.
**Why:** In the trial of step 1 (a small separate app) the system behaved exactly like this; no drag code of our own was
needed.

## D-187 — On macOS 26 a note row drags only itself

**Date:** 2026-12-01 (a fix after Plan 024) · changes D-186 for macOS 26
**Decision:** The drag container on the notes list (`.dragContainer` + `.draggable(containerItemID:)`) is used only on
macOS 27. On macOS 26 the row drags only its own note with `.draggable(DraggedItem)`, as before Plan 024; multiple
selection and its actions (deleting, project, lock) are the same on both versions.
**Why:** On macOS 26.7.3 a row with a drag container swallows the clicks on its own content — the list selects nothing,
⌘-click and ⇧-click do not work; a click on the row's empty area works. Checked in a small separate app: selection works
without dragging and with the old `.draggable`, and does not work with the container. On macOS 27.2.1 there is no
problem. After the fix, in the test copy (D-153) ⌘-click selected 2 notes and ⇧-click 4.

## D-188 — The MCP helper talks to the app through Apple Events

**Date:** 2026-12-01 (Plan 025, step 1)
**Decision:** The `deskmate-mcp` helper is inside `DeskMate.app/Contents/Helpers/`, runs without the sandbox and sends
every tool call to the app as an Apple Event of its own (JSON text), receiving the reply the same way. The target app's
bundle ID is read from the bundle the helper sits in. If the app is closed the helper opens it in the background
(`activates = false`). The app's `Info.plist` has `NSAppleEventsUsageDescription`, and the app and the helper have the
`com.apple.security.automation.apple-events` entitlement; the sandbox stays.
**Consequence (measured with a prototype):** macOS asks once. Claude Desktop launches the helper with `disclaimer`, so
the question is in the app's own name ("DeskMate … wants to control DeskMate"); when launched from Claude Code — in the
name of "Claude Code". Without the usage description macOS refuses without asking (-1743); the same without the
entitlement under Hardened Runtime. When the app changed and was signed again (ad hoc, a new CDHash) the question was
not repeated. A call takes ~0.85 s, including launching the app.
**Why:** No secret, shared file or network port is needed; it works the same with ad hoc and Apple Development signing;
macOS launches the app itself. A local socket + a Keychain key was not tried: it would need the server entitlement and,
with ad hoc signing, a Keychain dialog (D-079).

## D-189 — Connecting to Claude Desktop: an `.mcpb` extension points at the helper inside the app

**Date:** 2026-12-01 (Plan 025, step 1)
**Decision:** "Add to Claude Desktop" creates a small `.mcpb` file (manifest `0.3`, `"type": "binary"`); `command` is
the absolute path of the helper inside the app (from `Bundle.main` at install time). The helper is not copied into the
file. For Claude Code the command `claude mcp add --scope user --transport stdio deskmate -- <path>` is given.
**Consequence:** In the prototype Claude Desktop accepted such an extension, launched the helper from its path outside
the extension, and `initialize` (`protocolVersion` `2025-11-25`, client `claude-ai`) and `tools/list` passed; Cowork
connected as a separate client too. If the app is moved the extension has to be added again.
**Why:** The helper is updated together with the app and no old copy stays in the extension; the Apple Events target and
the permission stay tied to the app's own bundle.

## D-190 — Version policy: SemVer, a single place, the build number from git

> **Extended in Plan 034:** the build number is `DESKMATE_BUILD_BASE` (set in `Config/Version.xcconfig`) plus the
> commit count, so it does not go back when a repository starts with a new history. The base is set once.

**Date:** 2026-12-03 (Plan 026)
**Decision:**
- The marketing version is SemVer (`MAJOR.MINOR.PATCH`), `0.x.y` until 1.0. Every finished plan that changes the app
  bumps MINOR, a fix outside a plan bumps PATCH; 1.0.0 is an explicit decision of the maintainer. Work that changes only
  the docs does not change the version.
- The version is assigned when the plan is written (a `**Version:**` line) and released when the plan is closed:
  `Version.xcconfig`, `docs/CHANGELOG.md`, the closing commit, an annotated tag `vX.Y.Z`. The commits of the steps do
  not change the version.
- The single place is `Config/Version.xcconfig` — the base file of the project-level Debug and Release configurations;
  the app and the helper get the same version. `CURRENT_PROJECT_VERSION` is not set anywhere.
- The build number (`CFBundleVersion`) is `git rev-list --count HEAD` (`0` without git), plus the base above. A "Set Build Number" phase
  writes it to `DerivedSources/BuildNumber.h`, and `Config/Info.plist` picks it up through preprocessing; no source file
  changes, and plist processing and signing run again through Xcode's own dependencies. For this the app target has
  `ENABLE_USER_SCRIPT_SANDBOXING = NO` (the sandbox does not allow `.git` to be read) and `GENERATE_INFOPLIST_FILE = NO`
  (Xcode was overwriting `CFBundleVersion` with its own value) — all of the app's Info.plist keys are in
  `Config/Info.plist`.
- `docs/CHANGELOG.md` — the "Keep a Changelog" format; its "Unreleased" section is filled in during the steps.
- The starting version is 0.2.0 (Plans 000–026); past plans are not split into separate versions.
- Not tied to the version: the database schema (GRDB migrations), the MCP protocol version, the String Catalog format.
**Why:** "0.1" had not changed over 341 commits — it was unknown what was in which build. Bumping the marketing version
on every commit would inflate the number for nothing; two layers (plan = version, commit = build number) make every
change traceable, while the working rule stays in one place (CLAUDE.md §10).

## D-191 — The graph's filter: projects and tags, outside neighbors dimmed

**Date:** 2026-12-03 (Plan 028, S1, S2, S7, S8; step 1)
**Decision:** `GraphFilter` in Core — the ids of the selected projects and tags. "Any of them" within one kind, "both"
between the kinds; an empty filter lets everything through and gives exactly today's graph.
`LinkGraph(library:filter:)`: the linked items that match the filter and the outside items they are **directly** linked
to (`Node.isOutside`); a line exists only when at least one of its ends matches. `degree` is the item's total link count
— a node's size does not depend on the filter. Only the projects and tags that have an item in the graph are offered for
selection (`GraphFilter.choices`); deleted ones drop out of the filter (`pruned`).
**Why:** Showing only the matches would cut links — if a project's note is linked to another project's note, that link
would vanish and the item would look "unlinked". An outside neighbor one step away keeps the context, and the dimming
shows what belongs to the filter. If the size changed, nodes would grow and shrink whenever the filter changes — noise.
Project ∧ tag narrows the filter; an "AND / OR" switch would be an extra element (DESIGN §1.1).

## D-192 — Controlling the filter: one button, the existing picker

**Date:** 2026-12-03 (Plan 028, S3, S4, S9; steps 2–4)
**Decision:** One "Filter" button in the toolbar (`GraphFilterButton`) opens the existing `PickerPopover` — "Projects"
and "Tags" groups, multiple selection, no creating of a new name. One addition to the picker: `clearTitle` — if
something is selected, the first row ("All") clears everything; in such a list the highlight stays on the row that was
chosen. The behavior of the other pickers does not change. An active filter is on screen in two places: the button is
in the accent color and the names are in the window's subtitle. View → "Filter…" ⌥⌘F and ⌘K → "Filter Graph…"
(`PaletteCommand.filterGraph`) lead to the same picker; all of them are enabled under one condition
(`GraphModel.canFilter` — "Graph" is open and there is something to choose). In the sidebar, "Show in Graph" on a
project or a tag sets the filter to that one alone.
**Why:** Separate menus for projects and tags, chips or a side strip would put permanent elements on top of the graph;
the user already knows the picker (⇧⌘M, ⇧⌘T, ⇧⌘L). The subtitle is the system's own place — not a new element. ⌘F
belongs to search, hence ⌥⌘F.

## D-193 — The filter lives in the model; when it changes the graph is laid out again

**Date:** 2026-12-03 (Plan 028, S5, S6; steps 2, 3)
**Decision:** The filter is in `GraphModel` (like the scale and the selection): it stays when the section is left and
opened again, and is "All" when the app is launched again; it is not written to the database or to Settings. When the
filter changes the graph is laid out again out of sight and fitted, as on first opening (`show(_:under:)`); when the
data changes within the same filter the earlier behavior stays (the remaining nodes in place, a new one next to its
neighbor). If the selected node is not in the new picture the selection is cleared. A note's "Show in Graph" clears the
filter if the note is not in it (`applyPendingFocus`).
**Why:** Incremental layout is for one or two new nodes; going back from a filter to "All" adds dozens of nodes at once
— the picture gets tangled and a lot moves on screen. Laying out again is calm, and the same filter always gives the
same picture (D-180). The cost: positions dragged by hand are lost when the filter changes — they are lost when the app
quits anyway. Remembering the filter would open the app with an "empty" graph — the user may not remember why.

## D-194 — Person: a separate object, name and mail, a link without a role

**Date:** 2026-12-03 (Plan 029, P1, P2, P10, P13; step A1)
**Decision:** `Person` in Core (id, name, mail, dates; `nameKey` — a folded key as in D-029). The name is unique ("This
name is already taken"); the mail is optional and checked simply. The link to a task and to a note has no role — one
"People" property. Database: migration `v14-add-people` — `person`, `task_person`, `note_person`; the link has a
creation time (for "recently used"); when a task / note / person is deleted the link is deleted too. `DataChange` has
person and link cases with their inverses: deleting a person together with all their links is one ⌘Z, and there is no
confirmation dialog. Unlike a tag, a person that is not used stays.
**Why:** A mail address and "everything that concerns this person" cannot be had from free text or from a tag; a role
(participant / source) would be an extra choice on every addition — it makes a single user's work heavier and can be
added later if needed. The uniqueness of the name prevents two identical rows in the picker; the user tells namesakes
apart themselves.

## D-195 — Choosing people: the existing picker, ⇧⌘A, only in the detail

**Date:** 2026-12-03 (Plan 029, P3, P8, P9, P11, P14, P15; steps A2, A3)
**Decision:** In a task and in a note people are chosen the same way as tags and the project: `person.2` + the names in
the properties row; a click and "People…" ⇧⌘A (the Task / Note menu, the context menu, ⌘K) open the existing
`PickerPopover` — multiple selection, "Create". With an empty field the most recently linked are on top
(`peopleForPicking`), when typing — alphabetical (`typedOptions` — the only addition to the picker). List rows show no
people; with several notes selected "People…" is dimmed.
**Why:** A new component like Mail's "To" field would bring a new element to the screen; the user already knows the
picker (⇧⌘M, ⇧⌘T, ⇧⌘L). Two kinds of click in one row (on a name — the popup, on the rest — the picker) is confusing.
⇧⌘P is taken; ⇧⌘A does not clash with the system.

## D-196 — The "People" popup: a mode of the ⌘K panel

**Date:** 2026-12-03 (Plan 029, P4, P12; steps A4, A5)
**Decision:** The overall list is not a separate window or a sidebar section — it is a mode of the ⌘K panel
(`PaletteModel.people`, like "Headings…"): View → "People" ⌥⌘A, a ⌘K command and a "People" group in ⌘K (at most 5). Two
levels: the list (`PeopleList.rows` — alphabetical, filtering by name or mail, "Create") and the person (name / mail
edited in place, open tasks and notes). Opening an item is navigation through `AppNavigator.open` — ⌘[ goes back. While
the popup is open ⌘⌫ deletes the person, not the task, through the `peopleDeletion` focused value.
**Why:** People are needed when they are called up and must not take permanent space (DESIGN §1.1); the panel's keyboard
path, place and size are already familiar. Completed tasks would lengthen a person's page — they are in the task views.

## D-197 — People in sending and in the export; the AI does not see them

**Date:** 2026-12-03 (Plan 029, P5, P16, P17; steps A6, A7)
**Decision:** "Send by Mail" (task and note) puts the people who have a mail into "To" (`mailAddresses(ofTask:)` /
`(ofNote:)` — no duplicates, in name order). A task's `TaskDocument` (PDF and mail text) has "People" after the tags —
names only; a note's document does not change (D-147). Markdown export: "People: a, b" in the task and note files, and
`Şəxslər.md` / `People.md` at the root (the file is named in the app's language; name — mail), only when there are
people. A backup is a copy of the database; a restore copies the people tables too (`DataRestore.tables`). The agent's
and Claude's (MCP) tools neither see nor write people — **changed in Plan 030 (D-202):** names are sent, mail is not.
**Why:** Sending is the plan's main goal — not typing the recipient every time. The mail address is not needed in the
document itself and is superfluous in a PDF that goes to someone else. Giving the AI people data is a separate decision
(people's names would go to the provider) — for later.

## D-198 — The graph's layers: hub nodes, on request

**Date:** 2026-12-03 (Plan 029, P6, P7, P18, P21; steps B1, B2)
**Decision:** `GraphLayers` in Core (people, tags, projects). `LinkGraph(library:filter:layers:)`: a node's identity is
`GraphNodeID` — an item or a hub (`GraphCenter`); `Edge.kind` — `link` or `membership`. A layer brings in all of its
hub's notes and open tasks that match the filter; a completed task is attached only if it has a link; an outside
neighbor is not attached to a hub; there is no hub without members. Hubs come after the items — people, tags, projects,
in the library's order. An item's `degree` is its real link count, a hub's is its member count. Drawing: a hub is the
sidebar's icon, without a circle, in the secondary color, with its name always visible; a membership line is thin and
faint. Opening a hub: a person — the popup, a tag / project — its own view (the `.place` request ends with `arrived` so
that ⌘[ returns to the graph).
**Why:** The worry of D-179 — lines that are not real are noise — is met by leaving the default view unchanged; on
request, "who / what is this connected with" is visible at a glance. Completed tasks and outside neighbors would bloat
the graph. A hub is set apart not by color but by shape and the faintness of its line — color is only for state
(DESIGN §9).

## D-199 — Controlling the layers: in the filter's picker, living like the filter

**Date:** 2026-12-03 (Plan 029, P19, P20, P22; steps B3, B4) · changed by D-204 (a separate "Show" button)
**Decision:** There is no new toolbar button: three checkable rows at the top of the "Filter" picker
(`PickerPopover.switches` — shown when the search is empty; empty in the other pickers), three checkable items after
"Filter…" in the View menu, and three commands in ⌘K (titled "Show … in Graph" / "Hide … in Graph"). All of them are
enabled under one condition (`GraphModel.canFilter`): "Graph" is open and a filter or a layer is on, or an item that
would enter the graph with the three layers has a project / tag / person. Layers are in `GraphModel` like the filter
(D-193): they stay while the app is open, and when they change the graph is laid out again and fitted.
`GraphFilter.people` — a "People" group in the filter; `choices(in:layers:)` is computed from the graph itself. In the
popup, a person's "Show in Graph" sets the filter to that person alone and adds the "People" layer
(`AppNavigator.showInGraph(person:)`).
**Why:** A layer is the same question as the filter — "what should the graph show"; one place is enough. Remembering a
layer would open the app with an unexpected view (the reason for D-193).

## D-200 — Claude's access to DeskMate: three levels, the agent's tools, every call one ⌘Z

**Date:** 2026-12-01 (Plan 025, Q4–Q7, steps 3, 5); closed 2026-12-03
**Decision:** The permission in Settings → Integrations → Claude: **Off** (default) · **Write only** · **Read and
write**; the level is read again on every call. Claude uses the existing tools of DeskMate's agent; there is no new
write logic. Writing: `create_task`, `update_task`, `create_note`, `update_note`, `link_task_and_note`, `link_notes`;
reading: `search`, `list_tasks`, `get_task`, `get_note`, `list_notes`; in both, `list_projects_and_tags` (names only).
Deleting and the agent's memory are not available at any level; a locked note's text is not given. At the Off level, or
for a tool without permission, Claude gets a clear text ("turned off" / "reading is not allowed"). Every writing call is
a separate undo step ("External Change") and does not mix with the agent's own answers.
**Why:** Data must go only to the provider the user chose (CLAUDE.md §6): text goes only with "read". There is no
irreversible operation, so no confirmation dialog is needed in the app — every change comes back with ⌘Z. No
notification or log was added (DESIGN §1: when in doubt, don't add it).
**Consequence:** It works end to end from Claude Code in the test copy and in the installed app (0.4.1); from Claude
Desktop a task was created in the test copy. Deleting (with confirmation), remote connection and App Intents — ROADMAP
"Ideas".

## D-201 — The MCP protocol in our own code, without an SDK

**Date:** 2026-12-01 (Plan 025, Q9, step 2)
**Decision:** A separate `MCP` target in the package: line-by-line JSON-RPC over stdio, only `initialize` (versions
`2025-11-25`, `2025-06-18`, `2025-03-26`; the newest one for a version that is not recognized), `ping`, `tools/list`,
`tools/call`. There is no reply to notifications or to a batch; errors -32700 / -32600 / -32601 / -32602. The tool
descriptions come from `AgentTool`, with `readOnlyHint` and `destructiveHint`. The server keeps no state; the transport
is in the helper (D-188).
**Why:** The part that is needed is small; the official Swift SDK would bring a new dependency and unneeded features
(resources, prompts).

## D-202 — People for the agent and Claude: by name, names only

**Date:** 2026-12-04 (Plan 030, R1–R11) · changes D-197, adds to D-200
**Decision:** There is no new tool. `people` in `create_task` / `create_note`, `add_people` and `remove_people` in
`update_task` / `update_note` (by name). If a name matches an existing person's name by `nameKey` (D-029) that person is
linked, otherwise a new person is created (with an empty mail) — all in that call's single ⌘Z step; removing a person
who is not there is a clear error. `list_projects_and_tags` gives people's names (and their open task counts) at "Write
only" too; at "Read and write" there is `people` in the task and note output and a `person` filter in `list_tasks` /
`list_notes`. Mail addresses are not given by any tool at any level; deleting a person and changing their name or mail
are not in the tools. In the agent's system prompt and in the tool's description: add a person only when the user names
them, and choose the existing name. A new field in the agent panel — "people".
**Why:** "Write a task for Leyla" has to take one sentence. The name is needed to choose the right person; the AI does
not need the mail address and it must not go to the provider (CLAUDE.md §6). The same path as tags — there is no new
concept to learn.
**Consequence:** Verified end to end in the test copy; in the installed app (0.4.1, build 387) a task with a person was
created from Claude (2026-12-07).

## D-203 — Multiple selection in tasks: the system's selection, shared actions, tags and people are only added

**Date:** 2026-12-07 (Plan 031, A1–A9) · extends D-184…D-186 to the task views
**Decision:** The task list's selection is a `Set<ItemRef>`; with several selected the detail says "N tasks selected" /
"N tasks, M notes selected". The actions are in `SelectedItemsActions` (focused value `selectedItems`): the context
menu, the Task menu, ⌘K and ⌫ go the same way. In the editor (`TaskEditor+Several`) every action is one transaction and
one ⌘Z: complete / reopen, deadline, priority, project (id / name), tag (id / name), person (id / name), delete; in a
mixed selection, tasks + notes together — project, tag, delete. In a multiple selection tags and people are only added;
in the picker, what all of the items have is checked. Dragging to the sidebar uses `dragContainer` on macOS 27: the
list's ForEach id, the inner selection type and the container's id must be the same (`ListRowKey`) — otherwise selecting
with a click does not work; the outer selection stays `ItemRef`, and the task row's identity changes with the second
line as in T11.
**Why:** The way from notes (Plan 024) has already been learned — no new mode, checkbox or bar is needed. A picker with
a mixed state (–) is hard and rarely needed; "add" is the case needed most, and removing stays one by one.

## D-204 — The graph's two buttons: "Show" for layers, "Filter" only for the selection; chips

**Date:** 2026-12-07 (Plan 031, B1–B6) · changes the "no new toolbar button" part of D-199 and the subtitle of D-191
**Decision:** The toolbar of "Graph" has `GraphLayersMenu` ("Show", three checkable items) and "Filter". The layer
switches and "All" left the filter's picker (`PickerPopover.switches` and `clearTitle` were removed). The filter's list
is `GraphFilter.choices(in:layers: .all)` — it does not depend on which layers are on. What is selected is shown as
chips above the graph (`GraphFilterChips`: × and "Clear"); the window's subtitle was removed. On an empty result, a
one-line hint if a layer that is off would help. The filter's popover gets the window's language through
`.environment(\.locale)`.
**Why:** In one popover the layers and the filter got mixed up: one is the question "what to draw", the other "what to
narrow down to". Choices disappearing from the filter when a layer was turned off was confusing too. The names in the
subtitle could not be removed — on a chip the × is right there.

## D-205 — Widgets: Tasks and Note, the same row as in the app

**Date:** 2026-12-10 (Plan 032, V1–V3, V6, V9–V11, V13–V18; C1–C4, D1–D2)
**Decision:** Two widgets in WidgetKit: **Tasks** (small · medium · large; the setting "List": Today, Upcoming, a
project, a tag) and **Note** (medium · large; the setting "Note", by default the most recently changed note). The row is
as in the app: circle · "!" · title · deadline; there is no project, tag, person or subtask count; 3 / 4 / 10 rows, then
"and N more". Note — title, text without markup, time. The setting is in the system's "Edit Widget" window
(`AppIntentConfiguration`, `AppEntity`); there is no section in Settings. The widget's texts are in the app's language
(the snapshot carries the language, the words come from Core's catalog); the gallery name and the edit window are in the
system language. The timeline is refreshed at midnight and at every deadline moment of today — "tomorrow" and being
overdue stay right even when the app is closed. If the chosen project / tag / note has been deleted the widget goes back
to the default.
**Why:** To see without opening the app and to do the simplest things (complete, open, a new task); not to teach a new
visual language (DESIGN §1). Color is lost in the faded desktop mode — so the meaning is in the text too.

## D-206 — The widget's data: a snapshot written by the app; completing through a queue; a locked note's text is not written

**Date:** 2026-12-10 (Plan 032, V4, V8, V12; A1, B1–B2, C3, D1)
**Decision:** The database stays where it is (D-067 does not change). When the library or the language changes, the app
(`WidgetBridge`) collects changes for 1 s and writes a small JSON snapshot (`WidgetSnapshot`: open tasks, project / tag
names, the notes' titles and ≤ 1200 characters of their text without markup, the language) to the App Group folder, only
if it differs, and reloads the widgets. The widget reads only the snapshot. The circle (`CompleteTaskIntent`) puts an
empty file named after the task ID into a queue and posts a Darwin notification; an open app applies it at once, a
closed app (the extension opens it in the background) at launch — each task is one "External Change" ⌘Z step; a deleted
or completed task is skipped silently; `ReminderScheduler` removes the reminder itself. Of a locked note the snapshot
has only the title — its text is not written even when the session is open. The snapshot is not part of backups or the
export.
**Why:** The widget is a separate process, and opening the database directly would mean two writers, migrations and
locking problems; a small snapshot is simple and safe. A widget is always on screen — a locked note's text must not show
there or land in the shared folder. The queue keeps all of the app's rules (⌘Z, reminders) in one place.

## D-207 — The `deskmate://` URL scheme: navigation only

**Date:** 2026-12-10 (Plan 032, V5, V19; B3, C3)
**Decision:** `deskmate://task/<id>`, `note/<id>`, `list/today|upcoming|project/<id>|tag/<id>`, `new-task/<list>`
(`WidgetLink`, Core). The app (`LinkResponder`) opens them by the existing navigation rules (D-046, D-055); "+" opens
the new task row in the list; when a locked note is opened Touch ID is asked for at once. An unknown or deleted target —
the app just comes to the front. The scheme changes nothing and deletes nothing. The scheme's name is a build setting
(`DESKMATE_URL_SCHEME`).
**Why:** A widget can pass a click to the app only as a URL. Since it is navigation only, a URL opened by another
program cannot harm the data either — no confirmation dialog is needed.

## D-208 — App Group and signing: Release is signed with a certificate too, the test copy under a separate identity

**Date:** 2026-12-10 (Plan 032, V20, V21; A1) · supersedes the test copy route of D-153 for widgets
**Decision:** The App Group is `$(TeamIdentifierPrefix)$(DESKMATE_APP_ID)` — the team ID comes from the signing
settings, and there is no fixed value in code. Debug and Release are signed from `Config/Signing.xcconfig`: Apple
Development if the git-ignored `Signing.local.xcconfig` exists, otherwise ad hoc. An ad hoc build has no App Group — the
widget does not see the app's data, and the rest of the app works as before. For a live check a signed test copy is
built in `build/probe/` with a different `DESKMATE_APP_ID` and `DESKMATE_URL_SCHEME` — it has its own container, group
and scheme and does not touch the user's data.
**Why:** A1: macOS gives no group folder with ad hoc signing. The team ID is a personal value and must not be in the
repository (CLAUDE.md §6, §7). The old unsandboxed test copy (D-153) cannot carry a widget. Note: macOS (chronod)
refreshes the widget list when the build number changes; if the old list lingers for the test copy, the copy has to be
unregistered from the system and registered again.

## D-209 — The Notes widget: a list of the most recently changed notes; `notes/` and `new-note/` links

**Date:** 2026-12-10 (Plan 033, N1–N11; A1–A2, B1)
**Decision:** A third widget, **Notes** (small · medium · large; the setting "List": All Notes, a project, a tag). The
row: title · `lock.fill` for a locked note · the time on the right (the note row's rule: "14:12", "yesterday", "3 Dec");
in the small size, the title only. The order is that of the app's Notes list — most recently changed on top; the row
count uses the Tasks widget's tokens (3 / 4 / 10), then "and N more". The "Note" widget (one note) stays. The snapshot
also has each note's project and tag IDs — format version 2 (the widget does not read an old snapshot; the app writes a
new one at launch). New links: `deskmate://notes/<list>` (the Notes section, or a project or tag view) and
`deskmate://new-note/<list>` — like ⌥⌘N it creates an empty note and opens it with the cursor in the text; in a project
list the note lands in that project, in the others it opens in Notes (in a tag view a new note has no tag in the app
either). A deleted project / tag — the widget goes back to All Notes, and the link creates nothing.
**Why:** Several notes should be visible without opening the app; a separate widget does not complicate the setting of
the "Note" widget. A note's text is not shown in the list — the row stays short and there is no difference from a locked
note. `new-note` is the only exception to the "navigation only" rule of D-207: it only creates an empty note (undone
with ⌘Z in the app; an empty note is deleted by the app's own rule) and changes or deletes nothing.
