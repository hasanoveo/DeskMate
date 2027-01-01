# UI/UX principles

Goal: a **calm, smart, easy-to-use** interface. No visual noise — the screen shows only what is needed
right now. Every UI task is planned against this document and checked at the end with the checklist in it.

This is a living document: as screens are built, the concrete decisions are added here.

## 1. Core principles

1. **Content first.** Tasks and notes are the heart of the screen; buttons, panels and frames are kept to a minimum.
2. **One screen — one main job.** Each view emphasizes only one primary action.
3. **Show it when it is needed.** Secondary information and actions open on selection, hover or from a menu;
   empty fields (no deadline, no tags) are not shown at all.
4. **Color carries meaning.** A neutral palette + one accent color. Color only reports a state
   (overdue, today, done) — it is never used for decoration.
5. **Keyboard first.** Every action is possible from the keyboard; the mouse is never required.
6. **Speak the system's language.** Standard macOS controls, the system font, SF Symbols, light/dark mode,
   standard shortcuts. The user does not have to learn anything new.
7. **Smart defaults.** The app works without touching the settings. Autosave — there is no "Save" button.
8. **Don't ask, undo.** Reversible actions have no confirmation dialog — there is ⌘Z.
   Confirmation is only for irreversible actions.
9. **Calm motion.** Animations are short and functional; the "Reduce Motion" setting is respected.
   *The only exception is the graph (§5, Plan 023):* motion there is physics-driven and may last longer than 0.3 s,
   but it starts only when something changes, settles in about a second and a half and stops completely; with
   Reduce Motion it does not move.
10. **The agent helps, it does not get in the way.** The agent appears when called; it opens no windows of its own
    and does not distract.

## 2. Window layout

```
┌────────────┬──────────────────────┬─────────────────────────┐
│ Sidebar    │ List                 │ Detail                  │
│            │                      │                         │
│ Today      │ ○ Task title         │ Title                   │
│ Upcoming   │ ○ Task title tomorrow│ Notes…                  │
│ All        │ ○ Task title         │                         │
│ Notes      │                      │ deadline · tag · link   │
│            │                      │                         │
│ Projects   │                      │                         │
└────────────┴──────────────────────┴─────────────────────────┘
```

- **Sidebar:** navigation only. Counters only where they mean something (Today). It can be collapsed.
- **List:** one row — one item. The density is comfortable, with breathing room between rows.
- **Detail:** the full content of the selected item. If nothing is selected — a calm empty state.
- **Agent panel:** opens/closes from the right, closed by default. In a narrow window it takes the place of the
  detail — there are never four columns at once.
- **Toolbar:** minimal — new item, search, share, agent. Everything else is in the menus.
- **Settings:** the standard macOS Settings window (⌘,), with sections.

**Decisions made (Plan 001):**

- Window: the `Layout.Window` size on first launch; minimum 468×452 pt. When the content area is narrow the detail
  column is hidden and the list takes the full width (D-015). Position, size and the selected section are restored.
  A single main window.
- The list and the detail share one background — the columns read as one surface; the only divider is between them.
- Toolbar: the sidebar button and "New Task" (+) (Plan 002); other buttons are added when their feature arrives.
- Menu: the sections are in the View menu (⌘1–⌘5 — "Completed" was added in Plan 002), the sidebar is ⌃⌘S. Standard
  items that have no function are removed and brought back only when they become useful — the menu has no dead items
  (the Edit commands came back in Plan 002; there is no Help yet).
- Settings: each section is a `Form` (grouped); each setting is a picker + a one-line explanation below it. Language
  names are in their own language ("Azərbaycan", "English") — taken from the system, not translated.

**Decisions made (Plan 007):**

- *Icon:* a "writing assistant" (two dots + a cursor) on an indigo background; with Liquid Glass the system builds the
  Default, Dark, Clear and Tinted styles (D-037, D-038).
- *"About"* (app menu → "About DeskMate"): a small fixed window, the title bar hidden, only the close button is
  active. Top to bottom, centered: the icon (`Layout.About.iconSize`) → "DeskMate" (title, not translated) →
  "Version 0.1" (secondary, secondary color; no row if there is no version) → a one-line description (body, secondary
  color, at most 2 lines). No buttons, links or brand color. ⌘W closes it; calling it again brings the existing window
  to the front. For VoiceOver the icon is decorative (D-039).

**Decisions made (Plan 004):**

- Toolbar: sidebar button · (in a narrow window) back · search (`magnifyingglass`, opens the ⌘K palette) · "New Task" (+).
- Menu: View → "Command Palette" ⌘K (after "Show Sidebar"), Edit → "Find…" ⌘F (in place of the system's Find group).
- Settings: the "General" and "Tasks" (`checklist`) sections (§3, Plan 004).

**Decisions made (Plan 005):**

- Toolbar: sidebar button · back (only when going back is possible: an item open in a narrow window, or after a click
  on a link; tooltip "Back to List" / "Back") · search · "+" ("New Note" in "Notes", "New Task" elsewhere).
- Menu: a "Note" menu after Task (§4); Edit → "Bold" ⌘B · "Italic" ⌘I (after the Paste group, active only while the
  cursor is in the Markdown editor). The shortcuts shared by the Task and Note menus (⇧⌘T, ⇧⌘L, ⌘↓, ⌘[, ⌘⌫) act on
  whatever is selected (D-059).
- A menu item whose shortcut uses a non-letter key does not change its name while the app is running (D-056).
- The content area does not pass its own height requirement on to the window — new detail views shrink inside this
  area (D-048).

**Decisions made (Plan 006):**

- Toolbar: sidebar button · back · search · **Share** (`square.and.arrow.up`; a two-item menu, §3) · "+". Share is
  disabled when no task is selected and absent in "Notes". In a window narrower than 540 pt macOS collects the trailing
  buttons into its own "»" menu — no button is hidden (D-065).
- Menu: in the Task menu, a separate group after "Link…" — "Send by Mail…" ⇧⌘I · "Save as PDF…" ⇧⌘E. An empty "Help"
  menu does not appear in the menu bar (D-072).
- Settings: "General" · "Tasks" · **"Data"** (`externaldrive`). In "Data" each row is a name + an explanation + one
  plain button on the right (no prominent button): "Backup" ("Create…"; under the explanation "Last backup: today
  14:02" — only when a backup exists) · "Restore" ("Choose File…") · "Previous data" ("Bring Back…"; only when a
  pre-restore copy exists) and, in a separate group, "Export" ("Export…"). An error or a rejection reason is one line
  under the action's own row. If the database did not open, there is a one-line error at the top and the buttons are
  disabled (D-067…D-070).
- The restore dialog (the only confirmation in the section): "Replace all data with this backup?" — how many tasks and
  notes the backup holds, that a copy of the current data is kept, that the undo history is cleared; "Cancel" ·
  "Restore" (destructive). There is no default button: Enter does nothing, Esc cancels (D-068).

**Decisions made (Plan 008):**

- Settings: "General" · "Tasks" · "Data" · **"Agent"** (`sparkles`). In "Agent" one group — "Server address"
  (placeholder `https://`), "Model", "Key" — and, in a separate group, "Connection" ("Test Connection"). A one-line
  explanation under each row; the reason an address is not acceptable is one line under the address, the result of
  the test one line under "Connection". Once the key is saved, "Saved" and "Remove" appear in place of the field — the
  key is never shown again. If the address or the model is empty there is no warning and no color: "Not set up yet.",
  the button is disabled. There is no provider picker and no on/off switch; no prominent button (D-080).
- The result of the test: "Checking…" (after 300 ms) → "Works · 0.7 s" (just "Works" for a very fast answer) or a
  one-sentence error (§8). The test takes at most 30 s; the result is cleared when a setting changes and when the
  section is left.
- The Settings window can open at any section (`SettingsRouter`): "Open Settings" in the AI popover → "Agent"
  (D-085).
- Menu: Edit → after "Bold" and "Italic", a separator and **"Edit with AI…" ⌘J** (disabled when there is no text to
  edit). The same item is first in the editor's context menu (D-083).

**Decisions made (Plan 010):**

- Settings → Agent: after "Connection", a **"Model Check"** group (absent when AI is not set up) — a one-line status and
  one plain button ("Check Model" / "Stop" while running); with a "Reads only" result, "Details" below it (a disclosure
  button, the failed tests) and a "Changes" row — "Allow Changes Anyway" / "Take Back". One line under the group: "The
  model gets 10 short tests with made-up tasks. None of your data is sent." No prominent button (D-111).
- Edit menu: the agent's answer is one undo step — "Undo Agent Changes" (D-103).

**Decisions made (Plan 011):**

- Settings: "General · Tasks · Data · **AI** (`cpu` — server, model, key, connection, model check) · **Agent**
  (`sparkles` — memory and chats)" (D-171). Every section must fit the window without scrolling (with everything in one
  section it did not fit the screen). In "Agent" the first group is **"Memory"** — a switch and its explanation, the
  list of entries (the system's `List`: the text on one line + "Saved by the agent / Added by you · date", Return /
  double-click — edit in place, ⌫ / context menu — delete, ⌘Z), "+ Add", the count "N of 30", "Delete All…" (a
  confirmation dialog); the empty state is one line. Then **"Chats"** — "Keep Chats" (Don’t Keep · 1 Day · 7 Days ·
  30 Days) and "Saved Chats" (the count, "Delete All…"). No prominent button. The list is at most 8 rows, then it
  scrolls (D-170).

**Decisions made (Plan 025 — from Claude to DeskMate):**

- Settings: "General · Tasks · Data · AI · Agent · **Integrations**" (`puzzlepiece.extension`). The Phase 3 modules
  (mail, calendar, Jira, Confluence) later come to this section as separate groups.
- The "Claude" group: an "Access" picker — Off (default) · Write only · Read and write; below it a one-line explanation
  of the selected level (for "Read and write": tasks and notes go to Claude's servers). When it is Off there are no
  other rows. When it is on, two rows: "Claude Desktop" — "Add to Claude Desktop" (an extension file is created and
  opened in Claude Desktop; if that fails the reason is in the line below: "Claude Desktop was not found.") and
  "Claude Code" — "Copy Command" ("Copied" for 2 s; the line below: run the command once in Terminal). Both buttons are
  plain, there is no prominent button (D-200).
- Edit menu: each of Claude's tool calls is a separate undo step — "Undo External Change".
  There is no notification, log or "recent actions" list: the change is visible in the list at once (D-200).
- Plan 030: the explanation of "Write only" — "Claude can create and change tasks and notes. It sees only the names of
  projects, tags and people." No other screen changes (D-202).

**Decisions made (Plan 009):**

- *Agent panel* — a third column in `ContentArea` after the detail, `Layout.Agent.width` wide. If list + detail + panel
  fit, all are shown; if not, the detail is hidden (list + panel); if list + panel do not fit either, the panel takes
  the content area. The window's minimum size does not change (468×452); the panel is closed on every launch (D-095).
- *Toolbar:* search · share · **agent** (`sparkles`, in a group of its own; highlighted while the panel is open,
  VoiceOver name "Agent") · "+". Tooltip: "Agent (⇧⌘J)". At the minimum width the toolbar buttons collapse into the
  "»" menu (the idea from D-065).
- *Menu:* View → after "Command Palette ⌘K", **"Agent Panel" ⇧⌘J** (checked while open).
- *Focus:* on opening it moves to the message field; on closing, and on Esc in an empty field, it returns to where it
  was before the panel opened.

## 3. Tasks

**A list row**, left to right: the check circle · the title · (if any) the deadline.
Small icons only when they apply: a linked note, subtasks. Nothing else.

- Priority shows as a thin mark only when it is "high"; ordinary tasks show nothing.
- The deadline is in human language: "today", "tomorrow", "Friday", "3 days overdue". Overdue — red, today — the
  accent color.
- A completed task fades out calmly and leaves the list; "Completed" is a separate view.

**Detail:** title → notes (Markdown) → subtasks → "Links" (linked notes) → a quiet properties row
(deadline, priority, project, tags). A property is visible only when it has a value or while it is being added. (Because
the properties row stays fixed at the bottom, subtasks moved above it in Plan 003 and "Links" in Plan 005.)

**Quick add:** ⌘N opens a new row right in the list — there is no separate form or dialog.
Type and press Enter — the task is ready; the details come later.

**Sharing and PDF:** under the standard macOS "Share" button (Mail, Save as PDF). No separate buttons.

**Decisions made (Plan 002):**

- *Sidebar:* Today · Upcoming · All · Completed · Notes (⌘1–⌘5; "Graph" ⌘6 was added in Plan 023 — §5). The counter
  is only on "Today" (overdue + today's open tasks) and is not shown at 0.
- *Views:* Today — overdue first, then by time; Upcoming — with day headings ("Tomorrow", "Friday", "Dec 5"),
  only the time in the row; All — tasks with a deadline first, then creation order; Completed — most recently completed
  first, the completion day on the right ("today", "yesterday", a date).
- *Row:* rows are separated by spacing, not by lines. High priority — a secondary "!" before the title.
  The text on the right is always on one line, a long title is truncated with an ellipsis. In a selected row the
  status colors give way to the selection style.
- *Completing:* the circle fills, the task stays in place, dimmed, for ~1 s, then leaves calmly (no animation with
  Reduce Motion); a second click during this time brings it back.
- *Quick add:* the entry row is above the list (a field inside a macOS `List` is not reliable). Enter — a task and a
  new empty row; Esc or an empty Enter — exit. The deadline follows the view: Today → today, Upcoming → tomorrow,
  All → none; in Completed ⌘N switches to All; in Notes it is disabled. The empty state has one action — "New Task".
- *Detail:* circle + title (wraps to several lines; shown as plain text when not focused) → notes (Markdown text) →
  at the bottom the properties row (deadline, "High priority", "Completed yesterday" — only those with a value) and one
  quiet "+" menu. When space runs out the properties stack vertically. A completed task's deadline is a plain date (no
  overdue state).
- *Deadline popover:* a text field (e.g. "tomorrow 3pm") → one line: how it was understood, or "Didn’t understand" →
  a small calendar → (if set) "Remove Deadline". Enter applies, Esc closes.
- *Narrow window:* with no detail column the task opens in place of the list (⌘↓, double-click); back — ⌘[ or the back
  button at the left of the toolbar (visible only in this state).
- *Menus:* the Task menu — New Task ⌘N · Mark as Completed ⌘↩ · Deadline… ⇧⌘D · High priority ⇧⌘P ·
  Open Task ⌘↓ · Back to List ⌘[ · Delete Task ⌘⌫. The row's context menu has the same task items as the Task menu.
  In the list ⌫ deletes, ↩ edits the title in place. The Edit menu (Undo/Redo, Cut/Copy/Paste) is back.

**Decisions made (Plan 003):**

- *Sidebar:* after the sections, "Projects" (always visible; a quiet "+" when hovering over the header) and "Tags"
  (visible only when there are tags; collapses the system way, its state is remembered). A row: the `folder` / `tag`
  icon + the name; no color, no counter; alphabetical order of the selected language. A new project (⇧⌘N, "+") is typed
  in place in the sidebar: Enter creates and opens it, Esc cancels, an existing name opens that project. With focus in
  the sidebar ↩ / double-click renames, ⌫ deletes; when another item's name is typed, one line under the field: "This
  name is already taken". Deleting the open item opens "All".
- *Project and tag views:* sorted like "All", open tasks only; the title is the name; a task created with ⌘N
  gets that project / tag. Empty state: "No open tasks in this project" + "New Task".
- *List row:* the project and tags are not shown in the row. With subtasks, a secondary `checklist` + "2/5" before the
  deadline.
- *Detail:* the properties row has the project (`folder` + name) and the tags (`tag` + "a, b", alphabetical); a click
  opens the picker. The "+" menu: Deadline… · High priority · Project… · Tags… · Subtask. Tooltip "Add to Task".
- *Picker (the same for projects and tags):* a search field on top, a short list below; folded filtering as you type
  ("rubluk" → "Rüblük"), ↑/↓, Enter, Esc, click; for a new name "Create “…”" at the end; if there is nothing, "Type a
  name". Project — single choice, "No Project" on top (only if it has a project), Enter closes. Tag — checked multiple
  choice, Enter toggles the check and the popover stays open. On opening the highlight is on the current choice. The
  highlight is the system's selection color.
- *Subtasks:* a list with no header; a circle + an editable title; a completed subtask stays in place, dimmed.
  At the end an "Add Subtask" field (Enter adds and stays in the field, Esc / an empty Enter leaves). A subtask whose
  text is cleared is deleted. A long list scrolls within itself. With no subtasks nothing is shown. While a subtask has
  focus ⌘↩ and ⌘⌫ apply to it (D-036). In a narrow, short window the notes area shrinks, the title is not squeezed.
- *Quick add:* when it closes with Esc or an empty Enter, focus returns to the list; on a mouse click elsewhere focus
  stays there.
- *Menus:* the Task menu — New Task ⌘N · New Project ⇧⌘N · Mark as Completed ⌘↩ · Deadline… ⇧⌘D · High
  priority ⇧⌘P · Project… ⇧⌘M · Tags… ⇧⌘T · Add Subtask ⇧⌘C · Open Task ⌘↓ · Back to List ⌘[ · Delete Task
  ⌘⌫. The row's context menu has the same task items. The project/tag context menu in the sidebar: Rename · Delete.
- *Limitation:* the "Tags" section can be collapsed only with the mouse (the system sidebar does not offer it to the
  keyboard).

**Decisions made (Plan 012) — these change the ones above:**

- *Sidebar:* an always-visible quiet "+ New Project" row at the end of the projects (secondary color, not selectable,
  ↑/↓ skip over it, VoiceOver "New Project, button"); the hover "+" in the header is gone. Right-click: in empty space
  "New Project"; on a project row Rename · Delete Project · — · New Project. In the sidebar a plain ⌫ **does not
  delete**; ⌘⌫ and the context menu do (D-116).
- *List row (variant B, D-121):* first line — circle · ("!") · title; second line (secondary, only the values that
  exist, separated by spacing): deadline · project (`folder` + name) · `checklist` + "2/5" · `note.text`. Depending on
  the view: only the time in Upcoming, the completion day in Completed, no project in the project's own view. With no
  values the row has a single line. In a narrow column the project name is truncated, and not shown when very narrow;
  the deadline and the counts are never truncated. Hover — a quiet rounded background (the same inset as the
  selection), selection — the system's. During an in-place rename the second line stays where it is.
- *Project view (D-119):* the open tasks, then a small "Notes" heading and the project's notes; in a project ⌥⌘N
  creates the note in that project and opens it in place. Right-click in the list's empty space: New Task · New Note
  (project and tag views).
- *Dragging (D-122):* a task or note row can be dragged onto a project (moves it) or a tag (adds it) in the sidebar;
  the target row is highlighted across its full width in a faded accent color; the sections and "+ New Project" do not
  accept drops. Each drop is one ⌘Z.
- *Menus:* in the Task menu ⌘⌫ is **"Delete"**, with a fixed name (it deletes whatever has focus: a subtask / the
  sidebar's project or tag / a task — D-116). In the task row's context menu, after "Project…" (when it has a project),
  "Remove from Project".

**Decisions made (Plan 004) — reminders:**

- *Notification:* the system's own look. A deadline with a time, or the day's only deadline without a time — the title
  is the task's name, the text "Deadline: today 15:00", the button "Mark as Completed"; several deadlines without a
  time on one day — "Today: 3 tasks", the text is the list of names, no button. It is shown even while the app is in
  front (D-044, D-046).
- *Click:* opens the task (by the rule in §6), the summary notification opens "Today"; the notification of a deleted
  task opens "All". "Mark as Completed" does not bring the app to the front and has no ⌘Z — the task is reopened from
  "Completed".
- *Settings → Tasks:* a "Reminders" switch · "Deadlines with a time" (At the deadline, 5/15/30 minutes before, 1 hour
  before) · "Deadlines without a time" (the system's time picker, default 09:00); a one-line explanation under each.
  With the switch off the two sub-settings are hidden. If macOS does not allow notifications, one line at the end and
  an "Open System Settings" button (side by side, VoiceOver reads each separately); if permission is granted or has not
  been asked yet, nothing extra is shown (D-045, D-047).

**Decisions made (Plan 005):**

- *Notes:* the same editor as in notes (§4) — live Markdown styling, ⌘B / ⌘I. The placeholder, saving and ⌘Z are as
  before (D-057).
- *List row:* a task with a linked note has a small secondary `note.text` icon before the deadline (VoiceOver
  "Has a note").
- *Detail:* "Links" after the subtasks (§5). The "+" menu: Deadline… · High priority · Project… · Tags… ·
  Subtask · Link….
- *Tag view:* after the open tasks, a small secondary "Notes" heading (the same style as the day headings in
  "Upcoming") and the notes with that tag; the row is the same as in the "Notes" section. ↑/↓ move from tasks to notes,
  and when a note is selected it opens in the detail. With no notes there is no heading either; no tasks but some
  notes — only the "Notes" part; the empty state appears only when there is nothing at all (D-051).
- *Quick add:* in "Notes" ⌘N and "+" create a new note (it was disabled there in Plan 002).
- *Menus:* the Task menu — New Task ⌘N ("New Note" in "Notes") · New Project ⇧⌘N · Mark as Completed ⌘↩ ·
  Deadline… ⇧⌘D · High priority ⇧⌘P · Project… ⇧⌘M · Tags… ⇧⌘T · Add Subtask ⇧⌘C · Link… ⇧⌘L · Open Task ⌘↓ ·
  Back to List ⌘[ · Delete Task ⌘⌫. "Link…" is also added to the row's context menu.

**Decisions made (Plan 006) — sharing and PDF:**

- *From where:* Share in the toolbar, the Task menu, the row's context menu, ⌘K — the same two commands everywhere.
  Completed tasks can be shared too. Nothing is shown on success; cancelling does nothing (D-065).
- *The PDF document* (white background, dark text — independent of the appearance; the system's paper size): a top
  band — the logo mark on the left (brand color), the creation day on the right, on the first page only → title →
  properties in two columns (gray label, value; only those with a value; overdue state is not shown) → a thin rule →
  notes (styled Markdown, without the markers) → "Subtasks" (□ / ☑, completed — gray) → "Linked notes". Section
  headings are small and gray. A page number ("1 / 2") only when there are several pages. There is no app name or
  "Created with …" text. Labels are in the interface language, dates are absolute (D-061…D-064).
- *Mail:* the subject is the title; the body is plain text with the same content as the PDF; the recipient is empty,
  there is no signature.
- *Settings → Tasks → "PDF and mail":* "Linked notes" — Not shown · Titles only (default) · Full text;
  a one-line explanation below. The task itself is always included.

**Decisions made (Plan 029 — people, D-194, D-195, D-197):**

- *Person:* a name (required, unique — "This name is already taken") and a mail address (optional). No role, avatar,
  color or picture. Unlike a tag, a person stays even when unused.
- *Detail:* in the properties row, after the tags, `person.2` + the names ("a, b", alphabetical); not shown when there
  are no people. A click opens the picker, tooltip "Change People". In the "+" menu, "People…" after "Tags…". People are
  not shown in list rows.
- *Picker:* the existing searchable picker, multiple choice — the field is "Find or add a person"; with an empty field
  the most recently used come first, then alphabetical; while typing — alphabetical and folded filtering; if no name
  matches, "Create “…”" at the end. ↩ / click toggles the check, the picker stays open. Each change is one ⌘Z
  ("Change People").
- *Menus:* in the Task menu, **"People…" ⇧⌘A** after "Tags… ⇧⌘T"; the same command in the row's context menu and in ⌘K.
- *Sending:* "Send by Mail" puts the people who have a mail address into the "To" field (nothing is asked about those
  without one); in the PDF and in the mail body, "People" after the tags — names only.

**Decisions made (Plan 031 — multiple selection in tasks, D-203):**

- *Selection:* in every view with a task list ⌘-click, ⇧-click, ⇧↑ / ⇧↓, ⌘A — the system's selection color; in project
  and tag views tasks and notes can be selected together. No checkboxes, no mode, no action bar.
- *Detail:* with several selected, one centered line — "3 tasks selected", for a mix "2 tasks, 1 note selected"
  (`EmptyState`).
- *Actions (tasks only):* right-click — "Complete 3 Tasks / Reopen 3 Tasks" · Deadline… · High priority · — ·
  Project… · Remove from Project · Add Tag… · Add Person… · — · "Delete 3 Tasks". In a mixed selection only the shared
  ones: Project… · Remove from Project · Add Tag… · — · "Delete 3 Items". The Task menu and ⌘K offer the same commands
  with the same shortcuts; the single-item entries (Mail, PDF, Link…, subtask, Show in Graph, rename) are disabled.
  Each action is one ⌘Z; when a locked note is deleted, Touch ID once. After completing and after deleting the
  selection is cleared.
- *Pickers:* the ones from a single task, next to the topmost selected row. In a multiple selection tags and people
  are **only added**: one that all items have is checked, and clicking it does nothing.
- *Dragging:* on macOS 27, dragging a selected row onto a project / tag in the sidebar takes the whole selection (one
  ⌘Z); on macOS 26 only its own row (D-187).

## 4. Notes

- List: title + a one-line preview + the date.
- Editor: a clean writing area, Markdown is formatted as you type; there is no formatting bar (there are shortcuts).
- The title is the note's first line — there is no separate "name" field.

**Decisions made (Plan 005):**

- *List row (changed in Plan 020 — see below):* first line — the title (one line, truncated) and, on the right, the
  day of the last change ("today", "yesterday", a date; small, secondary); second line — a one-line preview
  (secondary). With no preview the second line takes no space. A note without text is "New Note" (secondary color).
  Tags and links are not shown in the row. Order: most recently changed first; tags and links do not change the order
  (D-053).
- *New note:* ⌘N (in "Notes"), ⌥⌘N (from anywhere — "Notes" opens), "+". The note is created at once, selected, and the
  cursor is in the editor; in a narrow window it opens in place. There is no form. A note left empty is silently
  deleted when you leave it (D-054).
- *Empty state:* "No notes yet" + "New Note". If nothing is selected the detail is calmly empty.
- *Keyboard:* in the list ↑/↓ select, ↩ / double-click put the cursor at the end of the text, ⌫ or ⌘⌫ delete; in the
  editor Esc returns focus to the list. In a narrow window ⌘↓ opens the note, ⌘[ and Esc return to the list.
- *Deleting:* no confirmation dialog; ⌘Z brings the note back with its text, tags and links.
- *Detail:* top to bottom — the editor (takes all the free space) → "Links" (if any, §5) → at the bottom a fixed
  properties row: tags (`tag` + "a, b"; only when there are tags, a click opens the picker) and one quiet "+" menu
  (Tags… · Link…; tooltip "Add to Note"). There is no separate title field, date row or "Save" button. In a narrow,
  short window the editor shrinks.
- *Editor (D-049, D-057; changed in Plan 013 — D-126…D-133):* a faded "Start writing" in an empty note. **Live
  preview:** on the lines where the cursor is not, the Markdown markers are hidden — `#` / `##` / `###` at heading
  size, `**…**` bold, `_…_` / `*…*` italic, `` `…` `` monospaced, `~~…~~` struck through, link text in the accent color
  (the address is hidden and shown in the tooltip on hover); the list marker is "•" (a number stays as it is),
  `- [ ]` / `- [x]` a checkbox (the text of a checked item in the secondary color), a thin bar to the left of a quote,
  `---` a thin rule. The lines the selection touches (from Enter to Enter) are shown raw, the markers faded in the
  tertiary color; when the editor loses the keyboard everything is hidden. While selecting with the mouse the lines do
  not open — they open on release. A line made only of markers and a code block (with its fence) stay as they are.
  Copying gives raw Markdown. There is no mode and no button.
- *Checkboxes:* toggled with a click (if the editor is not focused the click does not take focus — the change is one
  step of the window's ⌘Z); while the cursor is on a checkbox line the Task menu's "Mark as Completed" ⌘↩ item toggles
  the checkbox (its name does not change, D-056).
- *Lists:* Enter in an item opens the next item (the same marker, number +1, an empty checkbox); Enter in an empty item
  removes the marker — leaving the list; ⇧↩ is a plain line. Tab / ⇧Tab move the item one level (2 spaces) in / out;
  elsewhere they work as before.
- *Links (changed in Plan 020 — see below):* `[text](address)` and a bare `http(s)://…` address. ⌘-click opens it in
  the default browser, a plain click places the cursor. Only `http`, `https` and `mailto` are opened. While the cursor
  is in a link, Edit → "Open Link"; it is in the right-click menu too.
- *Edit menu:* … · Bold ⌘B · Italic ⌘I · Strikethrough ⇧⌘X · Checklist Item ⌘L · Open Link · Link to Note… ⌥⌘L (Plan
  023, §5) · — · Edit with AI… ⌘J.
  ⌘B / ⌘I / ⇧⌘X wrap the selection (with no selection they insert an empty pair) and remove it when pressed again;
  ⌘L turns the lines into `- [ ] ` items and turns them back if all of them already are. There is no automatic quote
  or dash substitution. There is no formatting bar.
- *Undo:* while the cursor is in the text ⌘Z first undoes what was typed here; if nothing was typed, the window's last
  step. On leaving the editor what was typed becomes one step.
- *The "Note" menu:* New Note ⌥⌘N · Tags… ⇧⌘T · Link… ⇧⌘L · Open Note ⌘↓ · Back to List ⌘[ · Delete Note ⌘⌫. The
  row's context menu: Tags… · Link… · Delete Note (the same in "Notes" and in a tag view).
- *VoiceOver:* the editor is "Note text"; a list row reads the title, the preview and the date.

**Decisions made (Plan 012):**

- *List row (changed in Plan 020):* the same template, spacing and hover as the task row (D-121). Second line: the
  preview on the left (truncated), the project on the right (`folder` + name; at most half of the row; not in the
  project's own view). With neither, the second line takes no space. VoiceOver reads the project too ("Project: …").
- *Detail:* the properties row — project (`folder` + name; a click opens the picker; tooltip "Change Project") · tags ·
  the "+" menu: Project… · Tags… · Link…. The picker is the same as the task's.
- *The "Note" menu:* New Note ⌥⌘N · Project… ⇧⌘M · Tags… ⇧⌘T · Link… ⇧⌘L · Open Note ⌘↓ · Back to List ⌘[ · Delete
  Note ⌘⌫ (disabled while the sidebar has focus). The row's context menu: Project… · Tags… · Link… · (when it has a
  project) Remove from Project · Delete Note. In ⌘K, the note's "Project…" command. A note created from a task gets
  the task's project.

**Decisions made (Plan 015 — lock, D-135…D-139):**

- *Lock:* the Note menu, the row's context menu and ⌘K — "Lock Note" / "Remove Lock" (no shortcut). Locking has no
  dialog; "Remove Lock", entering a locked note, deleting it and exporting ask for Touch ID / the Mac password. One
  check opens all locked notes; when the Mac is locked or goes to sleep they all close. ⌘Z does not touch the lock.
- *Row (Plan 020: the lock is to the right of the title):* a small `lock.fill` (tertiary) to the left of the date; no
  preview while the session is locked. VoiceOver: "Locked".
- *Detail:* while the session is locked, in place of the editor a centered lock, "This note is locked" (secondary) and
  "Open" (↩); the properties row and "Links" are visible. While it is unlocked — the ordinary editor, ⌘J disabled.

**Decisions made (Plan 016 — images, files, link previews, D-140…D-144):**

- *Adding:* ⌘V and drag-and-drop — each file on its own line; no formatting bar and no "Add" button. A sheet for a file
  that is too large.
- *Image:* on its own line, when the cursor is not there — as wide as the text, at most its own size, with rounded
  corners (`Radius.medium`).
- *File:* like a link (accent color), ⌘-click opens it (Plan 020: a plain click too); right-click "Open File" · "Save
  File…".
- *Card:* a lone address on its own line — a thin border, a square picture on the left, the title (bold) and the host
  (secondary); if the address is an image, the image itself. Until it is fetched, an ordinary link.
- *Settings → General:* "Link previews" + an explanation.

**Decisions made (Plan 017 — sharing, D-145):** the Note menu, the row's context menu, ⌘K and the toolbar's "Share"
button — "Send by Mail… ⇧⌘I" and "Save as PDF… ⇧⌘E"; disabled for an empty note, Touch ID first for a locked note.

**Decisions made (Plan 020 — the note row and clicks in the text, D-161…D-164):**

- *Note row* ("Notes", tag and project views): always two lines, the height never changes. First — the title takes the
  full width (one line, truncated), with `lock.fill` on the right for a locked note. Second (`Typography.secondary`,
  secondary) — the time (today the clock time "23:15", yesterday "yesterday", otherwise a short date) · the preview …
  the project on the right (at most half the width). The preview is the text after the title gathered into one line,
  without markers; a line that is only an image / a file is skipped. With no preview, or while a locked note is
  closed — only the time. A note without text is "New Note" + the time.
- *Link (on a closed line):* a plain click opens it (on mouse-up; if the mouse moved — text is selected), a hand
  cursor, the address in the tooltip; if the editor does not hold the keyboard the click does not take it. On an open
  line (the cursor is there) a click places the cursor, ⌘-click opens. A file of the app opens in its default
  application.
- *Card and image address:* a plain click opens the site, a hand cursor.
- *Right-click (link, card, image):* the cursor stays where it is. Link and card: Open Link · Copy Link · Edit Link
  (the link's text is selected — the line opens raw). File: Open File · Save File…. Image: Quick Look · Open File ·
  Save File….
- *Image (a file of the note):* a click selects it — a border in the accent color
  (`Layout.Editor.imageSelectionWidth`), the line does not open raw. On a selected image: ⌫ / Delete removes it with
  its line (⌘Z brings it back, the image stays selected); ⌘C / ⌘X copy the Markdown; Space and double-click — Quick
  Look (Space / Esc close it); ←/↑ go to the end of the previous line, →/↓ to the start of the next; Return opens a new
  line below; typing replaces the image. Arriving on the line with the keyboard shows the raw Markdown.

**Decisions made (Plan 018 — a readable note and sharing, D-146…D-152):**

- *Reading measure:* the note's text is a column at most ~75 characters wide (`Layout.Editor.measure`); if the pane is
  wide the column is centered, "Links" and the properties row line up with it, the scroll bar is at the pane's edge.
  Line spacing is ~1.45 times the text size; extra space before a heading line. In a task's notes the spacing is the
  same, the width does not change.
- *Text size:* Settings → General → "Text size" (Standard · Large · Larger) + a one-line explanation; only the note's
  text and a task's notes. Applied at once.
- *Find:* while the cursor is in the text ⌘F opens the system's find bar above the text; ⌘G / ⇧⌘G next / previous; Esc
  closes it, the found word stays selected. Edit: Find… ⌘F · Find Next ⌘G · Find Previous ⇧⌘G. No button is added to
  the toolbar or to the note.
- *A note's PDF:* logo + date → title → text; an image in its place (at most the width of the text and half the
  page's height), links are clickable, a lone address — the title with the gray address below. No Project, Tags or
  "Linked tasks".
- *Mail:* the text without markers + the PDF + the files in the text as separate attachments.

**Decisions made (Plan 019 — long notes, D-154…D-159):**

- *Speed:* in a book-length note typing, the arrow keys and Enter behave as in an ordinary note; the look does not
  change (D-154, D-155).
- *Reading position:* there is no element. A note opens at the line where it was last seen (after switching to another
  note and back, in a narrow / wide window, after quitting and reopening the app); when "Text size" changes the same
  line stays at the top too. ↩ / "Open Note" put the cursor where it was left; a note with no position — at the end,
  as before (D-157).
- *Table of contents:* the Note menu's "Headings…" ⇧⌘O (after "Link…") — while a note with headings is on screen; a
  headings mode in the ⌘K palette (§6). There is no new element above or beside the note (D-158).
- *Quote:* Enter continues the quote (`> `, `> > `) and leaves it on an empty quote line; a list inside a quote
  continues too (D-159).
- *⌘J:* with no selection, on text longer than 24,000 characters the popover shows one line: "The text is too long.
  Select a part of it." (D-156).

**Decisions made (Plan 024 — multiple selection in notes, D-184…D-186):**

- *Selection ("Notes" only):* ⌘-click, ⇧-click, ⇧↑ / ⇧↓, ⌘A — the system's selection color. No checkboxes, no mode, no
  action bar. Task, project and tag views are single-selection. (Changed in Plan 031 — they have multiple selection
  too, §3.)
- *Detail:* when several notes are selected the editor closes (what was typed is saved); one centered line "3 notes
  selected" (`EmptyState`). In a narrow window there is no detail, ⌘↓ is disabled. When the selection drops to one note
  the editor comes back.
- *Actions:* the Note menu (Project… ⇧⌘M · Lock Notes / Remove Locks · Delete Note ⌘⌫ — a fixed name), ⌫, right-click
  (Project… · Remove from Project · — · lock · — · "Delete 3 Notes"), ⌘K (Project…, lock, "Delete Notes"). The
  single-note items (Tags…, Link…, Headings…, Show in Graph, Mail, PDF, Open Note) are disabled; "Share" is disabled.
  Each action is one ⌘Z; if locked notes are closed, Touch ID once.
- *Project picker:* the task's picker, to the right of the topmost selected row; a shared project is checked.
- *Dragging:* dragging a selected row onto a project / tag in the sidebar takes them all; a row outside the
  selection — only itself.

**Decisions made (Plan 029 — people, D-194, D-195):**

- *Detail:* in the properties row, after the tags, `person.2` + the names; "People…" in the "+" menu. The picker is the
  same as the task's. In a locked note it behaves as tags and the project do.
- *The "Note" menu:* "People…" ⇧⌘A after "Tags… ⇧⌘T"; the row's context menu and ⌘K. Disabled when several notes are
  selected.
- *Sending:* a note's "Send by Mail" puts the people who have a mail address into "To"; the note's PDF does not change.

## 5. Links (task ↔ note, note ↔ note)

- The same quiet "Links" section on both sides; with no links the section is not shown.
- Adding: a searchable picker (type → find → Enter). A click on a link jumps straight to it, back with ⌘[.
- A link is two-way: created on one side, it appears on the other automatically.

**Decisions made (Plan 023 — note ↔ note, D-176…D-178) — these complete the ones below:**

- *A note's "Links":* linked notes first (`note.text` + title; most recently changed first), then tasks (as before).
  No sub-headings. After a locked note's title a small tertiary `lock.fill` (VoiceOver "Locked") — in a task's "Links"
  too. The note row in the list has no link badge.
- *A note's picker* ("+" → "Link…", ⇧⌘L, the context menu, ⌘K): the field is "Find a note or task"; two groups —
  "Notes" (by last change, without the current note) · "Tasks" (open, then completed); the group heading is small and
  secondary (as in the ⌘K palette), an empty group is not shown, ↑/↓ skip over the headings. At the end "Create “…”" —
  a new note (in the current note's project), and the picker closes at once; a task is never created from a note. If
  there is nothing, "No notes or tasks". A task's picker does not change.
- *Jump and back:* a click on a linked note jumps straight to it, ⌘[ goes one step back (the rule below).

**Decisions made (Plan 005):**

- *Section:* a small secondary "Links" heading and rows. In a task's detail: the `note.text` icon + the note's title.
  In a note's detail: the task's circle (empty / filled — it only shows the state, a click does not complete it) + its
  title; a completed task in the secondary color. Position: after the subtasks in a task, after the editor in a note,
  before the properties row. A long list scrolls within itself (`Layout.Detail.linksMaxHeight` — five rows and half of
  the sixth).
- *Adding:* "Link…" in the "+" menu, ⇧⌘L, the row's context menu. The picker works like the tag picker: Enter toggles
  the check, the popover stays open, Esc closes. From a task: notes by last change, at the end "Create “…”" — a new
  note is created with that line and linked. From a note: open tasks first, then completed; no creating. If there is
  nothing, "No notes" / "No tasks" (D-060).
- *Removing:* uncheck it in the picker, or "Remove Link" in the context menu of the row in the section. ⌘Z brings it
  back.
- *Jump:* a click on a row jumps straight to it — to a note: in the current view if it shows the note, otherwise in
  "Notes"; to a task: in the current view, otherwise "All", or "Completed" if it is completed. In a narrow window it
  opens in place (D-055).
- *Back:* after a jump ⌘[ and the back button at the left of the toolbar return to the view and selection you came
  from — once. Any other navigation (selecting in the list, the sidebar, ⌘1–⌘5, ⌘K) clears the way back. In a narrow
  window ⌘[ first returns to where you came from, then to the list. There is no full history (D-056).
- *Limitation:* keyboard focus on a link row depends on the system's "Keyboard navigation" setting; without it the same
  item can be reached with ⌘K (D-060).

**Decisions made (Plan 023 — graph, D-179…D-181):**

- *Place:* **"Graph"** (`point.3.connected.trianglepath.dotted`) in the sidebar after "Notes", ⌘6, ⌘K → "Go To". It
  takes the whole content area — no list and no detail; the agent panel opens beside it. There is no line under the
  toolbar. In "Graph" ⌘N and "+" switch to "All" and open the task row, as in "Completed"; "Share" is disabled.
- *What is shown:* notes that have links and the tasks linked to notes; items without links, projects and tags are not
  shown. A note — a filled circle, an open task — a ring, a completed task — a faded filled circle; the radius follows
  the number of links (`Layout.Graph.nodeMin…nodeMax`). The line is thin, in the tertiary color. Color is state only:
  selected — the accent color, the neighbors of the focused node — the primary color, the rest faded
  (`dimmedOpacity`).
- *Names:* under the node, `Typography.small`, at most 24 characters; a note without text — "New Note". They appear
  gradually with the zoom (none below 0.4, full above 0.75); the focused node and its neighbors always have names.
- *Motion (the exception to §1.9):* the first layout is computed out of sight; on opening, the nodes move a little and
  stop. The neighbors of a dragged node follow it and settle on release. When a link changes the other nodes stay in
  place and the new one appears next to its neighbor. A graph at rest draws no frames. The same data always gives the
  same picture. On leaving the section and coming back, the zoom, position and selection remain.
- *Mouse:* hover — the node and its neighbors are highlighted (with `Motion.fast`), a hand cursor; click — selects; a
  second click — opens (a note in "Notes", a task in its own view; ⌘[ returns to the graph); dragging a node — moves
  it; dragging empty space and scrolling — pan; pinch and ⌘ + scroll — zoom; a click on empty space — clears the
  selection.
- *Keyboard:* ←→↑↓ — the nearest node in that direction (the middle one if nothing is selected); ↩ — opens; Esc —
  clears the selection. View menu: "Zoom In ⌘+" · "Zoom Out ⌘−" · "Show All ⌘0" — active only in "Graph".
- *"Show in Graph":* the Note menu (after "Headings…", no shortcut), the note row's context menu (after "Link…"),
  ⌘K — opens the graph, selects the note, centers it, zoom at least 1. Disabled for a note without links.
- *Empty state:* "No links yet" and below it "Link a note to another note or to a task, and it appears here." No
  button.
- *VoiceOver:* every node is a button — "Note: title, 3 links" / "Task: title, 1 link"; activating it opens the item.
- *Small window:* the graph is not refitted — it is clipped; ⌘0 fits it.

**Decisions made (Plan 028 — the graph's filter, D-191…D-193):**

- *Filter:* projects and tags. Several projects — any of them; several tags — any of them; a project together with a
  tag — both. With nothing selected — "All" (the whole graph). It stays while the app is open; after a relaunch it
  is "All".
- *Button:* "Filter" (`line.3.horizontal.decrease`) in the toolbar, only in "Graph", in its own group to the left of
  "Search" — the other buttons do not move. Tooltip: "Filter (⌥⌘F)". Disabled when there is nothing to choose. While
  the filter is active it is in the accent color (VoiceOver: "selected").
- *Picker:* the existing searchable picker — the field is "Project or tag", the groups "Projects" and "Tags" (in the
  sidebar's order), a check on the selected ones; only those that have items in the graph (plus the selected ones). A
  click or ↩ — selects / deselects, the picker stays open, the graph updates at once; the highlight stays on the
  chosen row. If something is selected the first row is **"All"**. New names cannot be created.
- *Title:* while the filter is active the window's subtitle lists the selected ones — projects, then tags, joined
  with " · ". No chips, no bar, no counter.
- *Graph:* matching items are drawn normally; the outside items they are directly linked to, with their lines and
  names, are faded (`Layout.Graph.outsideOpacity`). While an outside node has focus (hovered, selected) it and its
  neighbors are fully visible. No line is drawn between two outside items. A node's size does not depend on the
  filter. When the filter changes the picture is laid out again and refitted out of sight; the same filter always
  gives the same picture.
- *Empty result:* "No links in this selection"; no button — "Filter" in the toolbar stays highlighted.
- *Other ways:* View → "Filter…" ⌥⌘F (active only in "Graph"); ⌘K → "Filter Graph…" (visible only in "Graph"); in the
  sidebar, the right-click menu of a project or tag — "Show in Graph" · — · "Rename" · — · "Delete": it sets the
  filter to that one only and opens "Graph"; disabled if it has no items in the graph.
- *Edge cases:* a deleted project / tag drops out of the filter (when the last one drops out — "All"); a note's "Show
  in Graph" clears the filter if the note is not visible in it and keeps it if it is.

**Decisions made (Plan 029 — the graph's layers, D-198, D-199):**

- *Layers:* **People · Tags · Projects**, each on its own; all start off, and with them off the graph is the same as
  in Plan 028. They stay while the app is open and are off after a relaunch.
- *Hub:* each person / tag / project of a layer is one node — the sidebar's icon (`person`, `tag`, `folder`), no
  circle, secondary color (accent when selected); its size follows the number of members
  (`Layout.Graph.centerMin…centerMax`). Its name is always visible, whatever the zoom. Color is state only — there is
  no coloring by hub.
- *Membership:* a layer brings all the notes and open tasks of its hub into the graph; a completed task is attached
  only if it has a link. The line is thinner and fainter than a real link (`membershipWidth`, `membershipOpacity`).
  There is no hub without members. An item's size is still its number of real links.
- *With the filter:* the filter picks the items first; hubs exist only for the matching ones; a faded outside
  neighbor is not attached to a hub. The filter has a "People" group (alphabetical); the subtitle lists projects ·
  tags · people.
- *Picker:* the search field is "Project, tag or person"; with an empty field, three checked rows on top — "Show
  People" · "Show Tags" · "Show Projects" — and a line below them; then "All" (if the filter is active) and the
  groups. A row does not close the picker. VoiceOver: "Shown" / "Hidden".
- *The "Filter" button and the items:* active in "Graph" when there is something to choose or to turn on (or when a
  filter / layer is on). In the View menu, three checked items after "Filter…" (no shortcuts); in ⌘K "Show People in
  Graph / Hide People in Graph" and so on — only in "Graph". There is no separate toolbar button or badge for layers.
- *Working with a hub:* on hover it and its members are highlighted; a click selects; a second click / ↩ — a person
  opens in the popup, a tag or a project in its own view (⌘[ returns to the graph); it can be dragged. VoiceOver:
  "Person: name, 3 items" / "Tag: …" / "Project: …".
- *When a layer or the filter changes:* the graph is laid out again and refitted out of sight (D-193).
- *"Show in Graph" on a person:* right-click in the "People" popup — sets the filter to that person only, turns the
  "People" layer on and opens "Graph"; disabled if the person has no item that would appear in the graph.

**Decisions made (Plan 031 — the graph's two buttons and chips, D-204):** these replace the "Button", "Picker",
"Title", "Empty result" and "The Filter button" items of Plans 028 and 029.

- *Toolbar (in "Graph"):* **"Show"** (`square.3.layers.3d`, tooltip "Show") — a menu: People · Tags · Projects, as
  checked items; the button is not highlighted. Next to it **"Filter"** — highlighted while active. Both are enabled
  by one condition (`GraphModel.canFilter`). The View menu and ⌘K do not change.
- *The filter's picker:* only the search and the groups (Projects · Tags · People); no layer switches and no "All"
  row. The list does not depend on the layers that are on — it holds the projects, tags and people of the items that
  would be in the graph with all three layers on (plus the selected ones). After a choice the highlight returns to
  the first row.
- *Chips:* while the filter is active, at the top left of the graph — icon + name + ×, with "Clear" at the end; a
  `Palette.quietFill` capsule, small text. They float over the graph and do not push it; one that does not fit wraps
  to the next line. × removes one, "Clear" removes all. VoiceOver: "Filter: name", a "Remove" action. The window's
  subtitle no longer has names.
- *Empty result:* "No links in this selection"; if turning on a layer that is off would show something, "Turn on a
  layer in “Show”" below it.

**Decisions made (Plan 023 — a link to a note in the text, D-182, D-183):**

- *Inserting:* in a note's text and in a task's notes, as soon as a second `[` is typed (`[[`), or Edit → **"Link to
  Note…" ⌥⌘L** (also in the editor's right-click menu) — a picker opens next to the cursor: the field is "Find or
  create a note", notes by last change (without the current note), "Create “…”" at the end. Enter inserts the link: in
  place of `[[` (its text is the note's title), or with ⌥⌘L in place of the selected text (its text is the selected
  word). Esc closes it, the typed `[[` stays in the text. Because the Azerbaijani keyboard layout has no `[` key,
  ⌥⌘L is the main way.
- *Look:* like an ordinary link — the accent color, the address hidden; raw Markdown on the cursor's line
  (`[text](deskmate:note/…)`).
- *Click:* on a closed line a plain click jumps to the note (⌘[ back), on an open line ⌘-click; Edit → "Open Link"
  jumps too. The tooltip shows the note's current title; for a link to a deleted note, "Note not found", and a click
  does nothing.
- *Right-click:* "Open Note" · "Edit Link" (no "Copy Link" — the address means nothing outside the app).
- *Link:* inserting the link creates a note ↔ note link (task ↔ note in a task's notes) — it appears in "Links"; if it
  exists already, nothing happens. When the link is deleted from the text (and with the text's ⌘Z) the link stays: it
  is managed from "Links".
- *Sharing:* in the Markdown export the link is a relative link to the note's file; in the PDF and in mail only its
  text remains. In the list preview the link's text is plain text.

## 6. Search and commands

- **⌘K — the command palette:** search, navigation and actions in one place (find a task, open a note, go to a
  setting, ask the agent).
- Search gives results as you type; tasks and notes together, grouped by kind.

**Decisions made (Plan 004):**

- *Place:* the home of search is the ⌘K palette; ⌘F and the toolbar's search button open it too (D-043). Exception
  (Plan 018, D-152): while the cursor is in the text of a note or of a task's notes, ⌘F searches within that text
  (§4). The palette floats inside the main window, top center: the system's glass background, `Radius.large`, width
  `Layout.Palette.width` (in a narrow window it fits with `Spacing.l` at the edges), `Layout.Palette.topInset` from
  the top; the backdrop is not dimmed. If the main window is closed it is opened first.
- *Structure:* the field ("Search or type a command") → groups: Tasks (at most 7) · Go To (sections, projects, tags;
  at most 5) · Commands. The group heading is small and secondary; an empty group is not shown. The list scrolls when
  it is longer than `Layout.Palette.maxListHeight`.
- *Empty field:* Go To — the five sections; Commands — New Task, New Project, Settings…
- *Task row:* circle · title · on the right the deadline (in its status color) or the completion day. If the match is
  not in the title, the matching line of the notes or of a subtask below it (without Markdown markers, in the original
  letters). Completed tasks come after the open ones, with a filled circle and secondary text.
- *Go To row:* the section's icon / `folder` / `tag` + the name. *Command row:* the name + on the right its menu
  shortcut (secondary). The commands of the selected task (Mark as Completed, Deadline…, High priority, Project…,
  Tags…, Add Subtask, Delete) appear only while typing and while a task is selected.
- *Keyboard:* ↑/↓ across all groups (the highlight is the system's selection color), Enter runs, Esc / ⌘K again / a
  click outside closes. On closing, focus returns to where it was; when a command runs, the command itself takes the
  focus (a new row, a popover).
- *Opening a task:* if it is in the current view it is selected there, otherwise in "All", or in "Completed" if it is
  completed; in a narrow window it opens in place (D-043).
- *States:* "No results" (only after the search has answered); there is no waiting indicator; if the database did not
  open there is no Tasks group, Go To and Commands still work.
- *Search rule:* each word matches the beginning of a word ("hesab" → "hesabat"), all words are required, and
  Azerbaijani letters are optional ("rubluk" → "Rüblük", "emeliyyat" → "Əməliyyat") (D-040, D-042).

**Decisions made (Plan 005):**

- *Groups:* Tasks (at most 7) · **Notes (at most 5)** · Go To · Commands (D-058).
- *Note row:* the `note.text` icon · title · on the right the day of the last change. If the match is not in the
  title, the matching line of the text below it (without Markdown markers, in the original letters) — as in the task
  row. Enter jumps to the note (by the rule in §5).
- *Empty field:* Commands — New Task, New Note, New Project, Settings… (no "New Task" in "Notes" — ⌘N already creates
  a note there).
- *The commands of the selected item* (only while typing): for a task "Link…" is added to the earlier ones; for a
  note — Tags…, Link…, Delete Note.

**Decisions made (Plan 006):**

- *The commands of the selected task* (only while typing): "Send by Mail…" (when a mail service exists) and "Save as
  PDF…" are added to the earlier ones; after they run, focus returns to where it was. There are no commands for
  backup, restore and export — there is "Settings…".

**Decisions made (Plan 008):**

- *Commands for the text of the task or note on screen* (only while typing, while the detail is on screen): "Edit with
  AI…" (⌘J on the right) — when there is text; "Suggest Title" — when there is text to derive a title from (the task's
  notes, the note's text) (D-083).

**Decisions made (Plan 009):**

- If the typed text is not empty, **"Ask the Agent: “…”"** (`sparkles`) in an "Agent" group at the end of the list —
  even when there are no matching results. ↩ closes the palette, opens the agent panel and sends the text together with
  the item on screen; if it cannot be sent (an answer is being written, AI is not set up) the text is put into the
  panel's field (D-099).

**Decisions made (Plan 019 — table of contents, D-158):**

- *Headings mode:* Note → "Headings…" ⇧⌘O, or "Headings…" in ⌘K (only while typing; ⇧⌘O on the right), opens the
  palette in this mode. The field's placeholder is "Find a heading"; the list holds only the headings of the note on
  screen, in text order, one group, no group heading. A row is the heading's text without markers (one line,
  truncated); the note's top level has no indent, the next one down one step (`Spacing.l`), deeper ones two steps. On
  opening, the chapter being read is selected and visible. It filters as you type (the palette's rule); if nothing
  matches, "No results". ↑/↓, ↩ — the heading comes to the top of the text; Esc / a click outside closes. If the
  keyboard was in the text the cursor is placed at the end of the heading line (the line opens raw); if not, only the
  view changes. The mode has no tasks, notes, Go To or "Ask the Agent"; the ordinary ⌘K does not change.

**Decisions made (Plan 029 — the "People" popup, D-196):**

- *Opening:* View → **"People" ⌥⌘A** (a second time closes it) · ⌘K → "People" · a "People" group when a name is
  typed in ⌘K (at most 5, after the notes; ↩ opens the popup on that person). The popup is a mode of the ⌘K palette —
  the same place and size.
- *List:* the field is "Find or add a person"; alphabetical; a row — the name, the mail address in the secondary
  color, the number of open tasks on the right (nothing at 0). It filters by name or mail address as you type; if no
  name matches, "Create “…”" at the end — creates and opens the person. ↑↓ / ↩ / Esc. ⌘⌫ and right-click → "Delete"
  (no confirmation, one ⌘Z brings the person back with all their links); "Show in Graph" in the right-click menu.
  Empty state: "No people yet. Type a name and press Return."
- *Person:* "‹" back; the name (title font) and the mail address are edited in place — the lines "This name is already
  taken" / "This is not a mail address". Below, "Tasks" (open, in the order of "All") and "Notes"; an empty group is
  not shown; if there is nothing, "No open tasks or notes for this person". ↩ / click opens the item and closes the
  popup (⌘[ back). Esc returns to the list; if it was opened directly from ⌘K it closes.

## 7. Agent

- The chat panel is simple: messages and an input field. No avatar, no decoration, no extra heading.
- The changes the agent makes (created a task, changed a note) are shown as a quiet line and open with a click.
- Before an irreversible action, a clear confirmation inside the panel: what will be done, and to whom/what.
- Everything it remembers is visible, editable and deletable in Settings → Agent → Memory.
- Which provider (local / cloud) is in use is always visible — as a small, quiet indicator.
- In a change line people are named as a field too: "Changed “Report” — tags, people" (Plan 030, D-202).

**Decisions made (Plan 008) — editing text with AI:**

- *Where:* the task's title in the detail, a task's notes, a note's text. On the selection if there is one, otherwise
  on the whole field. It opens with ⌘J, the Edit menu, the editor's context menu, ⌘K. There is no permanent button,
  icon or panel (D-083).
- *The popover* (`AIEditPopover`) opens **below the last line** of what is being edited (for a title — below the
  title); the original stays above, selected and untouched. It has two states (D-082):
  1. **Choice:** a "What should I do?" field and a list — Fix · Improve · Shorten · Expand · Translate · Suggest
     Title (only when there is a source). It works like the project and tag picker: ↑/↓, Enter, Esc; the actions are
     filtered as you type (also without Azerbaijani letters) and an "Instruction: “…”" row at the end runs what was
     typed as a free-form instruction.
  2. **Proposal:** the chosen action on top (small, secondary), the proposal below — it appears as it is written, as
     plain text like in the editor (with the Markdown markers), and scrolls if it is long. Buttons: "Try Again" (⌘R) ·
     **"Replace"** (↩; the single primary action, disabled until the answer is complete; "Insert" for a title proposal
     in a note). Esc or a click outside — cancel: the request is aborted, the text does not change.
- *The footer line* (small, tertiary) in both states: what is sent — "Selected text" / "Whole text" / "All
  notes" — and where: the model's name · the server's name. This is the form the "the provider is always visible" rule
  of §7 takes on this screen.
- *Accepting:* the text is changed through the editor's own editing and the new text stays selected. ⌘Z in the field
  brings the original back; after leaving the field the session is one step, as before. Accepting in a title is a
  separate undo step. If the original changed in the meantime the proposal is not applied: "The text has changed. Try
  again."
- *Title proposal:* in a task it replaces the title (the popover is below the title); in a note it is added as a new
  first line (D-084).
- *Waiting:* nothing for the first 300 ms; then a quiet indicator in place of the proposal, gone when the first text
  arrives. If the model is thinking, its thinking is not shown.
- *If it is not set up:* instead of the field and the list, one line — "AI isn’t set up yet." — and one button, "Open
  Settings" (↩).
- *VoiceOver:* the field is "AI instruction", the rows are read by the action's name (button), the proposal is read
  under the name "Proposal" and announced when ready ("The proposal is ready.").
- *What is sent:* only the selected text (the whole field if there is no selection); for a title proposal all the
  notes / the whole text. The surrounding context, the task's other fields and other items are not sent (D-081).


**Decisions made (Plan 009) — the chat panel:**

- *Structure:* no heading; the messages (scrolls down on a new message) · a divider · the input field and a footer
  line. A question is on the right, on a `Palette.quietFill` background, at most `Layout.Agent.questionMaxWidth` wide;
  an answer is full width, with no background, in the notes' Markdown style (the markers visible, dimmed), and can be
  selected and copied (D-096).
- *The tools line* is above the answer, small, secondary: "Read 3 tasks and 1 note" / "Searched “…” — nothing
  found" / "Read the projects and tags". It expands / collapses (›); the items are an icon + a name and open with a
  click; if the detail is not visible the click closes the panel, the chat remains. Names in the answer's text are not
  links (D-097).
- *Input field:* "Message the Agent…", grows up to `Layout.Agent.inputMaxLines` lines. ↩ sends, ⇧↩ / ⌥↩ a new line.
  On the right a single primary button: Send (↑), Stop (■) while working. Esc: stops while working, returns the focus
  when idle.
- *The footer line* (small, tertiary): "“Selected item” · model · server" — the form the "the provider is always
  visible" rule of §7 takes in the panel; a long name is shortened separately. On the right "New Chat"
  (`square.and.pencil`) — only when there are messages (D-094).
- *States:* empty — "Ask about your tasks and notes."; AI not set up — in place of the field "AI isn’t set up yet."
  and "Open Settings"; waiting — a quiet indicator after 300 ms (during thinking and tool runs too), the thinking text
  is not shown; a stopped answer — the part that was written and a small "Stopped"; an error — one sentence under the
  last message, "Try Again" (only on the last question) and, when needed, "Open Settings" (D-098).
- *The chat* is in memory only: it stays when the panel closes, "New Chat" and quitting the app clear it (D-093;
  changed in Plan 011 — below).
- *What is sent:* the question, the name and id of the selected item, what the agent read with its tools — only to the
  server in Settings → Agent. (In Plan 009 the agent did not write; writing — Plan 010.)
- *VoiceOver:* the field is "Message to the Agent"; "You: …" / "Agent: …" (the answer is read without markers); the
  tools line is a button whose value is "Expanded" / "Collapsed"; the footer line is one element; a finished answer is
  announced ("The answer is ready.").

**Decisions made (Plan 010) — the agent making changes:**

- *Level:* depending on the model check the agent either reads and makes changes, or only reads, or only chats; an
  unchecked model only reads. In the footer line "· read only" / "· chat only" (nothing is added at the full level);
  with an unchecked model a small line under the empty state, "To let the Agent make changes, check the model in
  Settings.", and "Open Settings" (D-108, D-111).
- *Change lines* — under the reading line, small, secondary, with no color: an icon + "Created task “…”",
  "Changed “…” — deadline, tags", "Completed “…”", "Linked “…” ↔ “…”", "Deleted “…”". The text is built by the app,
  not by the model. A click opens the item (the reading line's rule); more than 3 collapse into "N changes" (›); after
  ⌘Z "· undone", and a deleted item and an undone creation cannot be clicked (D-107). One answer — one ⌘Z, there is no
  separate button in the panel (D-103).
- *Confirmation* — only for deleting, a block on a `Palette.quietFill` background in place of the answer: "Delete 2
  tasks?" / "Delete 1 note?" / "Delete 1 task and 1 note?", the names (up to 5, "and N more"), on the right "Cancel"
  (Esc) and "Delete" (↩, the single primary action). When the block appears it is announced to VoiceOver, the input
  field is locked until the answer, then focus returns to the field. Stopping, "New Chat" and closing the panel mean
  "no"; after a "no", a dimmed "Not deleted" (D-106).
- *While editing:* while the user is typing in an item's text the agent does not touch it and asks them to finish
  first (D-113).

**Decisions made (Plan 011) — memory and chats:**

- *Memory lines* — under the change lines, in the same style: `bookmark` + "Remembered “…”", `bookmark.slash`
  + "Forgot “…”"; a click opens Settings → Agent; after ⌘Z "· undone" (D-165).
- *Saved chats* — `clock.arrow.circlepath` in the footer line, to the left of "New Chat" (only if the period is not
  "Don’t Keep" and there are chats; disabled while an answer is being written; tooltip "Saved Chats"). A system list in
  a popover (`Layout.Agent.chatsWidth`, `chatRowHeight`, at most `chatsMaxHeight`): the first question on one line + a
  relative time ("3 hours ago"), the open chat with a `checkmark`. ↑/↓, Return and double-click open; the context menu
  is "Open · Delete…" (confirmation: "Delete this chat?" / "This cannot be undone."). An opened chat returns to the
  screen and continues (D-167).
- *A chat* is kept only on the user's Mac for the chosen period and deletes itself when its time is up; it is not part
  of backups (D-168).

**Decisions made (Plan 021) — the agent's writing and instructions:**

- *Settings → Agent → "Instructions"* — at the very top of the section, the heading "Instructions", a multi-line field
  below it (`Layout.Settings.instructionsMinHeight`…`instructionsMaxHeight`, then it scrolls). When empty the field
  shows a dimmed example ("For example: Start task titles with a verb. …"). The footer line (small, secondary): "The
  agent follows these with every question, after its own rules."; on the right, only when there is text, a small
  "Reset to Default" (empties the field, ⌘Z brings it back, no confirmation) and, past 1,800 characters, a count
  ("1,850 / 2,000"). Saved automatically. VoiceOver: "Instructions to the Agent" (D-174).
- *In the panel* there is no new element: replaced text shows up in the existing change line ("Changed “…” — notes").

## 8. States and feedback

- **Empty state:** a one-line explanation + one action. No illustration and no long text.
- **Success:** no notification is shown — the result itself is visible.
- **Error:** where it happened, in plain language: what happened and what can be done. A technical code only under
  "details".
- **Waiting:** nothing is shown for work shorter than 300 ms; for longer work, a quiet indicator in place.
- If the database does not open, a one-line error is shown in the list column in place of the empty state (Plan 001).
- The agent's delete confirmation is not a modal dialog — it is a block inside the panel (Plan 010, D-106).
- Modal dialogs are only for irreversible actions. Exception (Plan 006, D-070): when a file cannot be written, a
  one-sentence alert sheet on the main window — the command has no place in the window to show the error. In Settings
  the error is under the row.

- AI errors (Plan 008, D-077) are one sentence where they happen — in the popover in place of the proposal, in
  Settings under "Connection": "AI isn’t set up yet." · "The key couldn’t be read from the Keychain." · "Couldn’t
  connect to the server." · "The server didn’t accept the key." · "The server doesn’t have this model." · "The server
  didn’t respond." · "The server returned an error (500)." · "The model returned an empty answer." In the popover
  every error has "Try Again" next to it; those that only a setting can fix ("not set up", "key not accepted", "key
  not read") also have "Open Settings". On an error the user's text does not change.

## 9. Visual system

- **Font:** the system font; 3–4 size steps (title, body, secondary, small).
- **Spacing:** a 4 pt based scale (4 / 8 / 12 / 16 / 24 / 32). No arbitrary values.
- **Color:** the system's semantic colors (background, text, separator); the accent is the user's system accent color.
- **Icons:** SF Symbols, single-color, in one weight.
- **Separators:** separate with spacing wherever possible; a line only when needed.
- All values come from design tokens — screens contain no hard-coded numbers or colors.
- **Brand (Plan 007):** the brand color is indigo `#4B3FD6` (`#C9C4FF` on a dark background), only in the icon and the
  logo; it is not used in the interface. The logo mark is the icon's foreground layers (two dots + a cursor), with no
  background: `Brand/logo-mark.svg` (brand color, switching to the light color by itself on a dark background) and
  `Brand/logo-mark-mono.svg` (in the text's color, `currentColor`). The logo's proportions and spacing are not
  changed and nothing is placed on top of it; the smallest size is 20 pt wide. Inside the app the logo is added to the
  bundle only at its first real use (the PDF header — Plan 006). "About" shows the icon, not the logo.
- The tokens are in the `DesignSystem` module: `Spacing` (xs…xxl = 4…32), `Typography` (title, body, secondary,
  small — on top of the system's text styles), `Palette` (the system's semantic colors + status: overdue, today, done),
  `Radius` (4/8/12), `Motion` (0.15 / 0.25 s, max. 0.3 s; no animation with Reduce Motion),
  `Layout` (window and column sizes).
- In Plan 023: `Layout.Graph` (node sizes, the hit area, line and ring width, the name's gap and length, the zoom
  levels at which names appear, the zoom limits and step, the fitting margin, the fading).
- Base components: `SidebarRow`, `ListRow` (an empty part takes no space), `EmptyState` (one line + at most one
  action).
- Tokens added in Plan 003: `Palette.highlight` / `textOnHighlight` (the system's selection colors — the keyboard
  highlight in the picker), `Layout.Picker` (the picker's width, the list's maximum height),
  `Layout.Detail.subtasksMaxHeight`. In Plan 007: `Layout.About` (the width of the "About" window and the icon size).
  In Plan 004: `Layout.Palette` (the ⌘K palette's width, its distance from the top, the list's maximum height). Shared
  components in the app: `InlineNameField` (editing a name in a row — tasks and the sidebar), `PickerPopover` (the
  project and tag picker), `CommandPaletteView` (the ⌘K palette).
- Tokens added in Plan 005: `Typography.Editor` (the editor's text, headings 1–3, code — from the system's text
  styles, no fixed sizes), `Layout.Detail.linksMaxHeight`. Shared components in the app: `MarkdownEditor`
  (notes and task notes), `LinksSection` ("Links" — in the task and note detail), `NoteRow` ("Notes" and the tag
  view); `PickerPopover` is now used for links too and has a "no creating" mode.

- In Plan 006: the paper's own tokens — `PDFStyle` (the `Export` module): the margin, the font steps (title 20, body
  11, small 9, note headings 15 / 13 / 11, code 10 pt), spacing on the 4 pt scale, the gray steps. They are separate
  from the screen tokens — paper is not the interface. The logo is used in the app for the first time in the PDF's top
  band (28 pt wide; D-064). Shared in the app: `TaskSharing` (PDF and mail), `DataSettingsView`.

- In Plan 008: `Layout.AIEdit` (the AI popover's width, the proposal's maximum height). Shared in the app:
  `AIEditPopover` (an `NSPopover` in the editor, a SwiftUI popover on the title — the same look), `AIText` (the texts
  of the AI errors), `AgentSettingsView`.

- In Plan 009: `Layout.Agent` (the panel's width, the input field's maximum lines, the question's maximum width), two
  thresholds in `Layout` (`agentBesideDetailThreshold`, `agentBesideListThreshold`), `Palette.quietFill` (the
  question's quiet background — the system's `quaternarySystemFill` color). In the app: `AgentPanel`, `AgentTurnView`,
  `AgentActivityLine`, `AnswerText` (the answer's Markdown — in the editor's style, read-only; without markers since
  Plan 013: "•", "☐ / ☑", a clickable link), `AgentPanelModel`.

- In Plan 013: `Layout.Editor` (the quote's indent, the bar's width and position, the rule's thickness, the checkbox
  size). In the app: `MarkdownEditor` (a view that gives the cursor's position to the menus), `MarkdownTextEditor` /
  `MarkdownTextView` (TextKit 1), `MarkdownLayoutManager` (hidden markers, "•", the checkbox, the bar, the rule).

- In Plan 018: `Layout.Editor.measure` (the text column's width, in ems), `lineSpacing` (the extra share added to the
  line height), `headingSpacing`; `Typography.Editor.scale` (the text size setting — editors only). On paper:
  `imageSpacing`, `imageMaxHeightShare`, `imageMaxPixels`, `imageQuality` in `PDFStyle`. In the app: `MarkdownFinder`
  (find in text), `NoteEmbeds.assets` (the PDF's images), `TextColumn` (the rows under a note in one column with the
  text).

- In Plan 011: `Layout.Settings.memoryListMaxHeight`, `memoryRowHeight` (the memory list), `Layout.Agent.chatsWidth`,
  `chatsMaxHeight`, `chatRowHeight` (saved chats). In the app: `AgentMemoryLines`, `AgentChatsList`,
  `AgentMemorySection`, `AgentChatsSection`, `AppChatArchive`.

- In Plan 021: `Layout.Settings.instructionsMinHeight`, `instructionsMaxHeight` (the "Instructions" field). In the app:
  `AgentInstructionsSection`.

- In Plan 010: no new tokens (the existing `Spacing`, `Typography`, `Palette.quietFill`, `Radius` are used). In the
  app: `AgentChangeLines`, `AgentConfirmationView`, `ModelCheckSection`, `AppAgentWriter`.

- In Plan 012: `Palette.rowHover` (a row's hover background — the system's `quaternarySystemFill`),
  `Palette.dropTarget` (the drop target — the accent color, faded), `Layout.List.rowInset` (the system's selection
  inset — the row's own background follows it), `Layout.List.detailMinWidth` (the smallest width of the part of the
  second line that may be truncated). `ListRow` is a two-line template (first line: mark · title · an extra on the
  right; second line: `ListRowDetails` — one of them may be truncated (`listRowDetailShortenable`), or
  `ListRowSplit` — two parts, the second at most half the width), `listRowHover`. In the app: `DraggedItem` (a dragged
  task / note, type `app.deskmate.item`), `TaskRowParts` (Core — the parts of a row).

- In Plan 032: `Layout.Widget` — row counts (`smallRows` 3, `mediumRows` 4, `largeRows` 10), `headerSpacing`,
  `rowSpacing`, `rowItemSpacing`, `noteSpacing` (from `Spacing`), `circleHitWidth` (the circle's click area: the
  circle + the gap after it — on the desktop a bare circle is a hard target; the look does not change). No new colors
  or fonts for widgets. In the widget target: `TasksWidgetView`, `NoteWidgetView`, `WidgetEnvironment`; in Core
  `WidgetSnapshot`, `WidgetStrings`.
  In Plan 033 the Notes widget (`NotesWidgetView`) uses the same tokens — no new tokens.

## 10. Two languages

- Azerbaijani text is usually longer than English — every screen is checked in both languages, text is never cut off.
- Date, time and number formats follow the selected language.
- Text is short and plain; no jargon and no technical terms.
- The text lives in a String Catalog (source language EN, every key has a comment). macOS's own menu items stay in the
  system's language (D-014). A language change applies to the content at once and to the menus on the next launch
  (D-016).

## 11. Accessibility

- Every element has a name for VoiceOver.
- Full keyboard navigation, a visible focus.
- Contrast is checked in light and dark mode; meaning is never given by color alone (there is an icon or text too).

## 12. Checklist for every screen

A UI step counts as done only when the answer to all of these is "yes":

- [ ] Is every element on the screen needed right now? Is anything left that could be removed?
- [ ] Is only one primary action emphasized?
- [ ] Are empty values hidden?
- [ ] Is color used only for meaning?
- [ ] Is everything possible from the keyboard?
- [ ] Does it look right in light and dark mode?
- [ ] Does the text fit in Azerbaijani and in English?
- [ ] Are there empty, waiting and error states?
- [ ] Does the layout hold when the window shrinks and grows?
- [ ] Has a screenshot been taken and shown to the user?

## 13. Widgets

Plan 032 (D-205…D-208), Plan 033 (D-209). A widget is the same as the app's list row — there is no new visual
language; it is for seeing things and doing the simplest job without opening the app, not a replacement for the app.

**Screen layout:**

- **Three widgets:** **Tasks** (small · medium · large), **Note** (medium · large) and **Notes** (small · medium ·
  large). On the desktop and in Notification Center.
- **Background and corners** are the system's widget background; no frame, shadow, brand color, logo or animation of
  its own.
- **Tasks:** the header has the list's name (with its own icon for a project or a tag); on the right the number of
  open tasks in the small size, "+" in medium and large. A row: circle · "!" for high priority · title (one line,
  truncated) · the deadline on the right (never truncated). In the small size only the circle and the title. Row
  count 3 / 4 / 10; those that do not fit — "and N more". In "Today" nothing is written to the right of a task due
  today without a time; in "Upcoming" the day and the time ("tomorrow 15:00").
- **Note:** title (bold, one line) → text (secondary, without Markdown markers: "•", "☐ / ☑", image and file lines are
  skipped, ends with "…") → the time at the bottom (tertiary). A locked note — the title and `lock.fill`, never the
  text; without text — "New Note"; if there are no notes — "No notes yet".
- **Notes:** the header has the list's name ("Notes", a project / tag with its own icon); on the right the number of
  notes in the small size, "+" in medium and large. A row: title (one line, truncated) · a tertiary `lock.fill` for a
  locked note · a tertiary time on the right; no time in the small size. The note's text is not in the list. No
  color — a note has no state. Row count 3 / 4 / 10, "and N more".
- **Color is state only:** overdue — `Palette.overdue`, today — the accent; the meaning is in the text too ("2 days
  overdue"), so it can be read in the desktop's faded mode as well.
- **Click:** the circle completes the task (one ⌘Z in the app); a row opens the task; empty space opens the list; "+"
  opens the new task row in the list; the small widget as a whole opens the list (the system gives the small size one
  link). The Note widget opens the note; for a locked note the app asks for Touch ID.
- **Notes click:** a row opens the note (Touch ID for a locked one); empty space opens the list (All Notes → the Notes
  section); "+" creates a new note like ⌥⌘N and opens it with the cursor in the text — in a project's list the note
  goes into that project. Empty: "No notes yet" / "No notes in this project" / "No notes with this tag".
- **Empty and error:** in an empty list one line in the middle ("No tasks for today"), no button; if the app has not
  been opened yet, "Open DeskMate". If the chosen project / tag / note was deleted the widget quietly returns to the
  default.
- **Configuration** is in the system's "Edit Widget" window (Tasks — "List", Note — "Note", Notes — "List":
  All Notes · project · tag); Settings has no widget section. The widget's text is in the app's language; the gallery
  name and the edit window are in the system's language (D-014).
- **Checking (§12):** the keyboard item does not apply to widgets (macOS widgets are not operated from the
  keyboard) — instead every button has a VoiceOver name. Every size is checked in light / dark, AZ / EN and the
  desktop's faded mode.
