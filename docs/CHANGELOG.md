# Changelog

The app's versions and what changed in each. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow [SemVer](https://semver.org/) (rules: CLAUDE.md §10, D-190).

Sections in every version (only those needed): **Added** · **Changed** · **Fixed** · **Removed**.
A new change is first written under "Unreleased"; when a version is released, that section takes the version's name.

## Unreleased

## 0.8.0 — 2026-12-10

### Added

- **Notes** widget (small, medium, large): a list of the notes changed last — title and time, a lock on a locked
  note; those that do not fit become "and N more". The list can be chosen: all notes, a project or a tag ("Edit
  Widget" → List). A row opens the note, the empty space opens the list, "+" creates a new note (in a project's
  list, in that project) (Plan 033).

## 0.7.0 — 2026-12-10

### Added

- **Tasks** widget (desktop and Notification Center; small, medium, large): today's tasks listed like a row in the
  app — circle, "!", title, deadline; those that do not fit become "and N more". It speaks the app's language.
- The Tasks widget's list can be chosen: Today, Upcoming, any project or tag ("Edit Widget" → List).
- A task can be completed from the widget (click the circle; one ⌘Z in the app brings it back, and it works even
  when the app is closed); a row opens the task, the empty space opens the list, "+" opens the new-task row.
- **Note** widget (medium, large): a note you choose or the one you changed last — title, text, time; a click opens
  the note. A locked note shows only its title and a lock; its text never reaches the widget.

### Changed

- The app is signed with a certificate (so the widgets can see the app's data). After the update macOS may ask once
  for access to the Keychain (Plan 032).

## 0.6.0 — 2026-12-07

### Added

- Several tasks can be selected (tasks and notes together in a project's or a tag's view): completing, deadline,
  priority, adding a project, a tag and a person, deleting — all undone with one ⌘Z; the selection is dragged
  together onto a project or a tag in the sidebar.

### Changed

- In the graph the layers are in a separate "Show" menu; "Filter" only picks projects, tags and people, and its
  list does not depend on which layers are on; what is picked appears above the graph as chips (with × and
  "Clear"). The filter's picker is now in the app's language (Plan 031).

## 0.5.0 — 2026-12-07

### Added

- Claude (MCP) and the app's agent can put a person on a task or a note and take one off — by name; a name that is
  not in the list creates a new person, and one ⌘Z undoes it all. With "Write only" Claude sees only people's
  names; with "Read and write" it also sees who is on a task or a note and can filter lists by person. Email
  addresses are never sent (Plan 030).

## 0.4.1 — 2026-12-03

### Fixed

- With the ⌘K palette open, ⌘⌫ deleted the task or note selected behind it; now it only deletes the text typed in
  the palette.

## 0.4.0 — 2026-12-03

### Added

- People on tasks and notes: "People…" (⇧⌘A) picks from the list or adds a newly typed name; recently used people
  come first, and the names are in the detail's properties row (Plan 029).
- The "People" popup (View → "People", ⌥⌘A, ⌘K): all people with their email and number of open tasks; search, new
  person, delete (⌘⌫, ⌘Z brings it back). Inside a person the name and email are edited in place, and their open
  tasks and notes open (⌘[ goes back). A "People" group in ⌘K when a name is typed.
- Sharing by mail puts the people who have an email address into the "To" field (task and note); a "People" line —
  names only — in the task's PDF and in the mail text.
- In the Markdown export, a "People" line in task and note files, and all people with their email addresses in one
  file at the root (`Şəxslər.md` / `People.md`). Backup and restore keep people with their links.
- People, tag and project layers in the graph (Plan 029): "Show People / Tags / Projects" at the top of the
  "Filter" picker, in the View menu and in ⌘K. Each is a dot with an icon; its notes and open tasks are joined to
  it by a thin, faint line; a double click opens a person in the popup, a tag and a project in their own view (⌘[
  returns to the graph). The default view does not change. A "People" group in the filter; people's names in the
  subtitle.
- "Show in Graph" in a person's context menu in the "People" popup: the graph opens with only that person and the
  "People" layer.

## 0.3.0 — 2026-12-03

### Added

- A filter in the graph: the "Filter" toolbar button picks one or several projects and tags; the graph keeps their
  notes, tasks and those items' direct links (outside neighbors are faint), and "All" brings the whole graph back
  (Plan 028).
- Other ways to the filter: View → "Filter…" (⌥⌘F), "Filter Graph…" in ⌘K, "Show in Graph" in the context menu of a
  project or a tag in the sidebar. What is picked is written under the window's title.

## 0.2.0 — 2026-12-03

The start of the version policy: all work done up to this day (Plans 000–025). The earlier "0.1" had never been
changed, so it is not split into separate versions.

### Added

- Tasks: creating, deadlines ("sabah 15:00" / "tomorrow 15:00"), priority, projects, tags, subtasks, reminders; the
  Today, Upcoming, All and Completed views.
- Notes: a live Markdown editor, images and files, link previews, a lock (Touch ID), long notes, a table of
  contents, note ↔ note and task ↔ note links, the graph, multi-select.
- Search and the ⌘K command palette; sharing as PDF and by mail; backup, restore, Markdown export.
- AI agent: text editing, the chat panel, read and write tools, memory, chat history, confirmation for irreversible
  actions.
- From Claude to DeskMate: an MCP server (Claude Desktop, Claude Code), Settings → Integrations (Plan 025).
- Version policy: the version lives in `Config/Version.xcconfig`, plus this list (Plan 026).
