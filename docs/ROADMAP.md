# Roadmap

Long-term work. Each phase is discussed separately before it starts and is planned in `PLAN.md`.
The contents of the phases are not final — they can change in discussion.

## Phase 0 — Foundation

- [x] Working rules, document structure, UI/UX principles (Plan 000 — done)
- [x] App shell: project, design system, three-column window, two languages, Settings, local database
  (Plan 001 — done)

## Phase 1 — Tasks and notes

Split into six separate plans; each is discussed before it starts. The split is preliminary
(in the discussion of Plan 003, "Organizing and finding" was split in two; branding was added as a separate plan).
**Order of execution:** 002 → 003 → 007 → 004 → 005 → 006 — all done; Phase 1 is complete (2026-11-27).

**Plan 002 — Task basics** (done)

- [x] Task: create (⌘N, directly in the list), edit, complete, delete (undo with ⌘Z)
- [x] Task notes (Markdown), deadline, priority
- [x] Views: Today, Upcoming, All, Completed
- [x] Deadlines shown and entered in human language ("tomorrow 15:00")

**Plan 003 — Organizing** (done)

- [x] Projects (in the sidebar), tags (a collapsible section), subtasks (a checklist)
- [x] Searchable picker for project and tag (⇧⌘M, ⇧⌘T)

**Plan 007 — Branding** (done; carried out right after Plan 003; its number is an identifier, not its place in the
order — numbers 004–006 were not changed because Plan 003 already referred to them)

- [x] App icon in the macOS 26 style, with **Liquid Glass** support (layered icon, Icon Composer format):
  light, dark and transparent (clear / tinted) appearances; looks right in the Dock, Finder and Settings
- [x] Logo mark — the same shape as the icon; for the About window, the future first-launch wizard and the PDF header
- [x] A short "About" window: icon, name, version, a one-line description. Nothing else
- The brand color appears only in the icon and the logo; the interface accent color stays the system color
  (`DESIGN.md` §9)
- Name: **DeskMate** (D-026). Icon — "the writing assistant" (two dots + a cursor), brand color indigo (D-037…D-039)

**Plan 004 — Finding and reminders** (done)

- [x] Search (FTS5, ready for notes too; also matches without Azerbaijani letters) and the ⌘K command palette
  (search, navigation, commands)
- [x] Deadline reminders (system notifications; open and complete a task from the notification)
- [x] Settings: Tasks (reminder settings)
- Decisions: D-040…D-047

**Plan 005 — Notes and links** (done)

- [x] Notes: list, live Markdown editor (also in task notes), tags; notes in the tag view
- [x] Two-way task ↔ note link: the "Links" section, the ⇧⌘L picker, click to navigate and one step back (⌘[)
- [x] Notes added to search: a "Notes" group and note commands in the ⌘K palette
- [x] Fix for a known issue (content sliding under the toolbar after navigation)
- Decisions: D-048…D-060

**Plan 006 — Sharing and data** (done)

- [x] Exporting a task to PDF ("Save as PDF…" ⇧⌘E; logo, properties, notes, subtasks, linked notes)
- [x] Sharing a task by mail (the system mail window, text + PDF attachment; ⇧⌘I) — checked with Outlook
  (2026-11-28)
- [x] Settings: Data (backup, restore, Markdown export)
- [x] Fixes for two known issues (the "Help" title; an empty undo step)
- Decisions: D-061…D-072

## Interim phase — fixes after first use (2026-11-29)

After the app was put to real use, five problems were reported (creating a project is hard to find, a created project
disappeared, a note cannot go into a project, the task row is thin and there is no drag and drop, Markdown markers
show in notes). The recommendations were accepted in discussion and the work was split into two plans; the rest of
Phase 2 (Plan 011 — memory) was postponed until after them. **Order of execution:** 012 → 013 → 011. Numbers are
identifiers, not an order (as with Plan 007): "Plan 011" was not renumbered because older documents already refer to
it as the memory plan.

**Plan 012 — Organizing and the list** — **done**; checked against a real database

- [x] Investigating the disappearing project: it does not disappear in tests or in 9 live cases; the probable cause is
  the database replacements / restores during Plan 010 (database reliability — see "Ideas")
- [x] Creating a project: an always-visible "+ New Project" row in the sidebar, and right-click; the "+" on hover was
  removed; ⌫ does not delete in the sidebar, the Task menu has a fixed-name "Delete ⌘⌫" (D-115, D-116)
- [x] A note's project: `v7-add-note-project`; "Notes" in the project view; ⇧⌘M, the picker, "Remove from Project";
  a note created in a project, or from a task in a project, gets that project; included in backup, export and the
  agent tools (D-117–D-120, D-123, D-124)
- [x] Task row — the "comfortable row" (option B), the note row on the same template, hover (D-121)
- [x] Drag and drop: task and note → a project or tag in the sidebar (D-122)
- [ ] Remaining: a live check in the app of the agent writing a note into a project (covered by tests; step 15)

**Plan 013 — Markdown editor** — **done**; checked live on real notes

- [x] Live preview: markers show only on the cursor's line; "•", checkbox, quote bar, rule (D-126, D-127)
- [x] Clickable checkboxes, ⌘↩ and ⌘L; Enter continues a list, Tab indents (D-129, D-130)
- [x] Strikethrough `~~…~~` (⇧⌘X), bare URLs, ⌘-click to follow a link (http, https and mailto only)
  (D-128, D-131, D-133)
- [x] The agent's reply text has no markers (D-132); strikethrough in PDF
- [ ] Not checked live (covered by tests): reply text in the agent panel; the link tooltip; dead keys / IME;
  VoiceOver; minimum window size and a large system font; ⌘J with hidden markers

**Plan 014 — Signing the Debug build with an Apple Development certificate** — **done**; confirmed that the prompt
no longer appears in a new build

- [x] Signing through `Config/Signing.xcconfig` + a git-ignored local file; ad-hoc stays the default (D-134)
- [x] The Keychain prompt does not repeat after a new build; Hardened Runtime is enabled in Debug too

**Plan 015 — Note lock (Touch ID / Mac password)** — **done**; checked live (2026-11-29)

- [x] Note lock — a gate, not encryption; the session closes when the Mac locks (D-135, D-136)
- [x] A lock and a hidden preview in the list, "Open" in the detail; search by title only (D-137)
- [x] The agent and ⌘J do not get the text; title only in PDF / mail; export with Touch ID; the text stays readable
  in a backup (D-138, D-139)

**Plan 016 — Images, files and link previews in notes** — **done**; checked live (2026-11-29)
(the order was changed: before Plan 011 and sync, 2026-11-29)

- [x] Images and files: ⌘V / drag and drop, stored in the database (D-140), `![name](deskmate:…)` (D-141), shown in
  place in the editor (D-142, D-143)
- [x] Link preview card; for an image URL, the image itself; Settings → General (D-144)
- [x] `Files/` in the export, the name in PDF / mail; unreferenced files are deleted on launch

**Plan 017 — Sharing a note (PDF and mail)** — **done**; checked live (2026-11-29)

- [x] Note menu, context menu, ⌘K, toolbar; the same look as the task document; Touch ID for a locked note (D-145)

**Plan 018 — Readable notes and correct sharing** — **done**; checked live (2026-11-29)

- [x] In PDF: the image itself, clickable links, a lone URL shown as title and address; a note's PDF has only the
  title and the text (D-146…D-148)
- [x] Mail text has no markers; files in the text go as attachments (for tasks too) (D-149)
- [x] Line width in the editor (~75 characters), line spacing, heading spacing (D-150); the "Text size" setting (D-151)
- [x] Search in a note: ⌘F / ⌘G inside the text (D-152)
- [x] Live check: accepted as a whole (mail attachments, Touch ID, clicking a link and search in task notes were on
  the checklist; not each of them was confirmed separately)

**Plan 019 — Long notes** — **done**; checked live (2026-11-29); use case: a whole book pasted into a note as text

- [x] Typing speed: only the changed lines are read and styled, long text is handed to the screen after a pause — at
  330 pages a keystroke went from 1.3 s to ~2–4 ms, at 1000 pages from ~3 s to ~3–5 ms; the list no longer freezes in
  a database that contains a book (D-154, D-155)
- [x] The save delay for a book is 2 s; a single read on launch; a 24,000-character limit in ⌘J (D-155, D-156)
- [x] Reading position: each note opens at the line where it was left, across launches too (D-157)
- [x] Table of contents: Note → "Headings…" ⇧⌘O, the headings mode of ⌘K (D-158)
- [x] Enter continues a quote; lists inside a quote (D-159)
- [x] Live check: accepted as a whole (clicking the "Headings…" menu item and its disabled state, and ⌘Z in task
  notes were on the checklist; not each of them was confirmed separately)

**Plan 020 — The note row and clicks in text** — **done**; checked live (2026-11-30); two reports (2026-11-29): the
note row breaks in the list; clicking a link or an image reveals its markup instead of opening it

- [x] The note row is always two lines: time · the text after the title … project; the height of a row added live
  (D-161)
- [x] A link and a card open with a plain click; right-click menu: open · copy · edit (D-162, D-163)
- [x] An image is selected with a click: frame, ⌫, arrows, Return; Space / double-click — Quick Look (D-164)
- [x] Live check: accepted (the row of a locked note was on the checklist; not confirmed separately)

**Order (2026-11-30):** 018 → 019 → 020 → Plan 011 (memory) → the sync decision. 018, 019, 020 and 011 are done —
**next: the sync decision**.

## Note links and the graph (2026-12-01)

Request (2026-11-30): link a note to a note, and a place that shows the links in the Obsidian style, animated.
The recommendations were accepted in discussion; it was then decided to plan everything together and start the work.
**Order:** Plan 023 (A → B → C) → Plan 022 (chat history moved to after this).

**Plan 023 — Note links, the graph and in-text links** — **done** (2026-12-01)

- [x] A — Note ↔ note link: a two-way link (`note_link`), notes in the "Links" section, "Notes" · "Tasks" groups and
  "Create “…”" in the ⇧⌘L picker; backup, export, agent (`link_notes`) — D-176…D-178. Remaining (needs a real
  model): "Check Model" and asking the agent to "link these two notes"; navigating to a locked linked note with
  Touch ID
- [x] B — Graph: a "Graph" section in the sidebar (⌘6); linked notes and tasks; a map laid out by physics that
  settles and stops (an exception to DESIGN §1.9); hover, selection, opening, dragging, zoom; "Show in Graph" —
  D-179…D-181. Not checked live: two-finger pinch and Reduce Motion
- [x] C — In-text link: `[[` and "Link to Note…" ⌥⌘L; the link is stored by id (`deskmate:note/<id>`) and also
  creates the link between the notes — D-182, D-183
- [x] D — From real-use testing: `link_notes` links one note to several notes in a single call; when the tool rounds
  run out and the model returns an empty reply, an explanatory line in AZ / EN instead of an error — additions to
  D-178 and D-092
- Accepted and closed. Not checked on a real model (left for later testing): "Check Model" (13 tools, one rule added
  to the prompt), linking through the agent, navigating to a locked linked note with Touch ID

## Project and tag filter in the graph (2026-12-03)

Request (2026-12-03): choose tags and projects in the graph — everything when needed, a project and a tag when needed.

**Plan 028 — Project and tag filter in the graph** — **done**; version **0.3.0**, tag `v0.3.0`

- [x] Filter: projects and tags; the matching items and their direct outside neighbors (dimmed) — D-191
- [x] "Filter" in the toolbar with a searchable picker, the selection shown in the subtitle; View → "Filter…" ⌥⌘F,
  ⌘K → "Filter Graph…"; "Show in Graph" for a project and a tag in the sidebar — D-192
- [x] The filter lasts while the app is open; the graph is laid out again when it changes — D-193
- Accepted and closed. Not checked live: Reduce Motion (a system setting)

## People and graph layers (2026-12-03)

Request (2026-12-03): not to type a task's participants by hand every time — pick them from a list; when a note or
task came from someone or is tied to someone, that should be visible. The app is single-user; the yardstick is
writing, managing and, when needed, sending. People, tags and projects in the graph on demand, without changing the
default view.

**Plan 029 — People and graph layers** — **done**; version **0.4.0**, tag `v0.4.0`

- [x] Person: name and mail, a connection without roles, unique name, deletion is a single ⌘Z — D-194
- [x] The "People" property and picker in a task and a note, ⇧⌘A — D-195
- [x] The "People" popup (⌥⌘A, ⌘K): the list and the person page — D-196
- [x] Mail recipients, names in PDF, Markdown export, backup — D-197
- [x] Graph layers (people, tags, projects) and people in the filter; "Show in Graph" from the popup — D-198, D-199
- Accepted and closed. Not checked live: Reduce Motion (a system setting); filling of the "To" field in Mail — left
  for a manual check

## Multi-select in tasks and the graph's buttons (2026-12-07)

Request (2026-12-07): multi-select in tasks; the graph's filter popover is confusing.

**Plan 031 — Multi-select in tasks and the graph's two buttons** — **done**; version **0.6.0**, tag `v0.6.0`

- [x] Multi-select in the task views, task + note together in the project and tag views; shared actions, each a
  single ⌘Z; tags and people can only be added; dragging to the sidebar — D-203
- [x] "Show" (layers) and "Filter" as separate buttons in the graph, the list does not depend on the layers, chips,
  a hint in the empty state — D-204
- Checked in the installed app and accepted (2026-12-07)

## Widgets (2026-12-10)

Request (2026-12-10): bring tasks and notes to Apple widgets — with the best possible design and ease of use.

**Plan 032 — Widgets: tasks and a note** — **done**; version **0.7.0**, tag `v0.7.0`

- [x] **Tasks** widget (small, medium, large), a choice of list (Today, Upcoming, a project, a tag), completing from
  the widget and opening with a click — D-205, D-206
- [x] **Note** widget (medium, large): a chosen note or the most recently changed one; the text of a locked note
  never reaches the widget — D-205, D-206
- [x] `deskmate://` links — D-207; signing the Release build with a certificate, and the App Group — D-208
- Checked in the installed app and accepted (2026-12-10)

**Plan 033 — Notes widget** — **done**; version **0.8.0**, tag `v0.8.0`

- [x] **Notes** widget (small, medium, large): recently changed notes — all, a project or a tag; a row opens the
  note, "+" creates a new note — D-209
- Checked in the installed app and accepted (2026-12-10)

## Multi-select in notes (2026-12-01)

Request (2026-12-01): multi-select for notes. The recommendation was accepted in discussion; Plan 022 moved to after
this.

**Plan 024 — Multi-select in notes** — **done**; the Touch ID cases were checked live (2026-12-01)

- [x] The system's multi-select in the "Notes" section (⌘-click, ⇧-click, ⇧↑↓, ⌘A); "N notes selected" in the
  detail — D-184
- [x] Together: delete, project, remove from project, lock, dragging to the sidebar — each a single ⌘Z, Touch ID
  once — D-185, D-186

## Versioning policy (2026-12-03)

Request (2026-12-03): every change should be traceable to its version, with proper rules for the agent.

**Plan 026 — Versioning policy** — **done**; version **0.2.0**, tag `v0.2.0`

- [x] SemVer; a plan = MINOR, a fix outside a plan = PATCH; the single home of the version is
  `Config/Version.xcconfig` — D-190
- [x] The build number comes from the git commit count (a preprocessed Info.plist) — D-190
- [x] Rules for the agent (CLAUDE.md §10), `docs/CHANGELOG.md`, `**Version:**` in the plan template

## Open-source preparation (2027-01-01)

**Plan 034 — Open-source preparation** — **done**
([archive](archive/2027-01-01-plan-034-open-source-preparation.md)); the version did not change

- [x] All documents in English; the working notes of earlier plans are not part of the repository ("Plan index")
- [x] MIT license
- [x] The public repository starts with a single commit, tagged `v0.8.0`; the build number continues through a
  base (D-190)

## Phase 2 — AI agent

Split into four plans in the discussion of Plan 008 (D-073); in the discussion of Plan 009 the Claude provider moved
into a separate plan (D-087):

- **Plan 008** — provider foundation (an OpenAI-compatible server), the minimum of Settings → Agent, editing text
  with AI — **done**; checking the ⌘J actions on a real server is still open (see "Known issues")
- **Plan 009** — chat panel, tool calling, six read tools — **done**; checked live against a real server
- **Plan 010** — write tools, confirmation of deletes in the panel and the model check (calibration) — **done**;
  checked live on a real model (`qwen7b`)
- **Plan 011** — memory, chat history (deleted over time) and continuing a long note — **done**; checked live
  (2026-11-30); the "AI" and "Agent" sections in Settings (D-165…D-171)
- **Plan 021** — the agent's writing quality: replacing text as a whole (after reading it in full), writing and
  working rules, Settings → Agent → "Instructions", an 11th test in the model check — **done**; `qwen7b` 11 / 11,
  checked live (D-172…D-175)
- **Plan 022** — the chat history UI — **next**; Plan 024 is done, so it starts with planning
  (the order changed twice on 2026-12-01). Agreed in discussion (2026-11-30): the current popover covers the input
  field and the last reply, the status and two actions are squeezed into the bottom row, and there is no menu or
  shortcut (DESIGN §1.1, §1.2, §1.5, §7). Decisions:
  - a thin row at the top of the panel: the chat's name on the left, "Chats" and "New Chat" on the right; the bottom
    row is status only (the "the panel has no header" rule changes — DESIGN §7);
  - the history opens inside the panel in place of the messages, not in a popover; Esc returns; search; groups
    Today · Yesterday · Last 7 days · Earlier; a row is name + time;
  - "New Chat" and "Chats" in the menu with shortcuts; ↑↓, ↩, ⌫ in the list;
  - deletion is undone with ⌘Z, there is no confirmation dialog (DESIGN §1.8; changes D-167);
  - the model names the chat after the first reply (if that fails — the first question); the name can be changed by
    hand.
- **Claude API provider and the provider picker** — a separate plan (D-008, D-087)

- [x] Fixing text with AI (Plan 008): on the selected part (the whole field if there is no selection) of a task
  title, task notes and note text — fix, improve, shorten, expand, translate, a free-form instruction; suggesting a
  title from the content. The result is first shown as a suggestion, is applied only after it is accepted, and ⌘Z
  reverts it (requested 2026-11-27)
- [x] In-app chat panel (Plan 009): a third column on the right, ⇧⌘J, a toolbar button, asking from ⌘K; the reply is
  streamed, with Markdown; what the agent read is shown in one quiet line; the selected item as context (its name
  only)
- [ ] Provider abstraction: a local model (such as GLM) + the Claude API — the interface, the OpenAI-compatible
  provider (Plan 008) and tool calling (Plan 009) are done; the Claude API provider and the picker are in a separate
  plan
- [x] Agent tools: reading (Plan 009) and writing (Plan 010): create / change / complete a task or note, subtask,
  tag, linking, deletion (with confirmation); one reply — one ⌘Z; change lines in the panel
- [x] The model check (Plan 010): Settings → Agent → "Check Model" — 10 tests on made-up data; depending on the
  result the agent reads and writes / only reads / only chats; an unchecked model only reads
- [x] Memory: the agent decides by itself + "remember this" / "forget this" (Plan 011)
- [x] Memory visible, editable and deletable in Settings (Plan 011)
- [x] Chat history: a chosen period (7 days by default), saved chats in the panel, not included in backups (Plan 011)
- [x] The agent reads a long note piece by piece (`get_note` `start`, Plan 011)
- [x] Confirmation for irreversible actions (Plan 010): a block inside the panel; the general type is ready for
  Phase 3
- [ ] Settings: Agent (provider, model, key, memory) — address, model, key, "Test Connection" (Plan 008) and "Model
  Check" (Plan 010) are done; the provider picker comes with the Claude provider, memory came in Plan 011; manual
  permissions come with the integrations in Phase 3 (D-100)

## Phase 3 — Integrations

- [ ] Mail (Exchange, including on-premises mailboxes)
- [ ] Calendar
- [ ] Jira
- [ ] Confluence
- [ ] Settings: Integrations (each one is turned on separately, with its own permissions; the agent's manual
  permissions are here too — moved from Plan 010, D-100). Irreversible actions (sending mail and so on) are confirmed
  in the panel through `AgentConfirmation`. The section was created in Plan 025 (its first group is Claude); the
  modules join it as separate groups
- [x] From Claude to DeskMate: an MCP server — Claude Desktop (an extension) and Claude Code (a command), three
  permission levels, the agent's tools, every call a single ⌘Z (Plan 025; D-188…D-189, D-200, D-201)
- [x] People for Claude and the agent: adding / removing by name, names and a `person` filter when reading, never
  the mail address (Plan 030; D-202) — version **0.5.0**, tag `v0.5.0`

## Phase 4 — Set up by others

- [ ] First-launch wizard (language, profile, provider, integrations)
- [ ] Export / import of settings
- [ ] Distribution: a signed build, installation instructions

## Plan index

Code comments and documents refer to plans by number. The plans themselves were the working notes of development
and are not part of this repository; this index says what each one covered.

- **Plan 000** — Setting up the working rules
- **Plan 001** — Foundation and app shell (Phase 0)
- **Plan 002** — Task basics (Phase 1)
- **Plan 003** — Organizing (Phase 1)
- **Plan 004** — Finding and reminders (Phase 1)
- **Plan 005** — Notes and links (Phase 1)
- **Plan 006** — Sharing and data (Phase 1)
- **Plan 007** — Branding (Phase 1)
- **Plan 008** — AI foundation and text editing (Phase 2)
- **Plan 009** — Chat panel and read tools (Phase 2)
- **Plan 010** — Write tools, confirmation and the model check (Phase 2)
- **Plan 011** — Agent memory and chat history
- **Plan 012** — Organizing and the list: creating a project, a note's project, the task row, drag and drop
- **Plan 013** — Markdown editor: live preview and extra syntax
- **Plan 014** — Signing the Debug build with an Apple Development certificate
- **Plan 015** — Note lock (Touch ID / Mac password)
- **Plan 016** — Images, files and link previews in notes
- **Plan 017** — Sharing a note (PDF and mail)
- **Plan 018** — Readable notes and correct sharing
- **Plan 019** — Long notes
- **Plan 020** — The note row and clicks in text
- **Plan 021** — The agent's writing quality and instructions
- **Plan 022** — Chat history UI (not started)
- **Plan 023** — Note links, the graph and in-text links
- **Plan 024** — Multi-select in notes
- **Plan 025** — From Claude to DeskMate: MCP server
- **Plan 026** — Versioning policy
- **Plan 027** — Repository maintenance (no app change)
- **Plan 028** — Project and tag filter in the graph
- **Plan 029** — People and graph layers
- **Plan 030** — People for Claude and the agent
- **Plan 031** — Multi-select in tasks and the graph's buttons
- **Plan 032** — Widgets: tasks and a note
- **Plan 033** — Notes widget: a list of notes
- **Plan 034** — Open-source preparation

## Ideas (not planned yet)

- Continuation of Plan 025 (left out of scope): deletion through Claude — with a confirmation dialog in the app;
  people tools (done — Plan 030); macOS Shortcuts / Siri / Spotlight (App Intents) on top of the same tools; remote
  connection from Claude on a phone or from claude.ai (a separate decision — data leaves the Mac); a log of Claude's
  actions (only if a need shows up). (2026-12-03)
- From the discussion of Plan 024 (left out of scope): multi-select in the task, project and tag views (completing
  tasks together, setting a deadline — done in Plan 031); the "Tags…" picker working with a mixed state in a
  multi-selection; linking the selected notes to each other, merging them, sharing them in one PDF / mail; giving
  the selection to the agent as context ("summarize these 5 notes")

- Tags in the graph (like the "Tags" switch in Obsidian) — done in Plan 029 (layers, D-198). Remaining: coloring by
  hub. (2026-12-01)
- From the discussion of Plan 029 (left out of scope): a person's role (participant / source / waiting for) and extra
  fields (organization, position, phone), avatar and color; archiving, merging duplicate people, groups (adding a
  team with one click); import from macOS Contacts and vCard, the Exchange / Jira directory (Phase 3); choosing a
  person with `@` in text; people tools for the agent and Claude (MCP) (done — Plan 030); people in the sidebar,
  filtering task lists by person, dragging a task onto a person; people in list rows and in a multi-selection; a
  popup straight from a click on the name in the detail; remembering the layers when the app quits. (2026-12-03)
- Continuation of the graph filter (left out of the scope of Plan 028): saved filters and remembering the filter
  when the app quits; a "no project" / "no tag" choice; "all" (AND) between tags; a filter by kind (notes only /
  tasks only) and hiding completed tasks; "Show in Graph" for every project / tag in ⌘K. (2026-12-03)
- The agent should carry out every request in a single prompt: in the live check of Plan 021, `qwen7b` skipped the
  tag when asked to "fix the text and add a tag" and did not say so. A possible way — a "do every part, say what you
  could not do" rule in the prompt, or a two-part test in the model check
- Manual ordering by dragging, and dragging onto "Today" to set a deadline; dragging several items together (left
  out of scope in Plan 012, Q9)
- Dragging a task or note to another app (e.g. Mail) and dragging in from another app (Plan 012 covers only inside
  the app)
- A task row may also get a one-line height when it is added live (a finding of Plan 020, D-161): when a task
  appears with its second line straight away (e.g. with a "tomorrow" deadline) the `TaskRowID` trick may not help —
  needs checking
- The system's Writing Tools badge appears next to a selected image (as for a text selection) — hide it for an image
  selection (Plan 020)
- Copying a selected image to another app as an image with ⌘C (Markdown is copied now — inside the app the image
  comes back)
- Resizing an image and dragging it to another place; a card look for a file (left out of scope in Plan 020)
- **Bug (finding, 2026-11-29):** a task's subtask does not show in the detail — the row says "0/1", the detail has
  only the title and "Notes". The same in the build before Plan 012 (Plan 012, step 4); the cause has not been
  investigated
- Database reliability: checkpoint the WAL into the main file when the app quits (and periodically); backup and
  restore always with all three files together (`.sqlite`, `-wal`, `-shm`) or with SQLite's own backup API. Reason:
  all the data is in `-wal` and the main file is empty — a copy of the main file alone loses everything (Plan 012,
  step 1)
- Quick task entry with a global shortcut
- Menu bar icon
- Recurring tasks
- The agent's morning summary (today's tasks, deadlines, meetings)
- Creating a task from a mail / from Jira
- Letting the user drag the width of the list column (fixed in Plan 001, see D-015)
- Recognizing a deadline automatically from the task title ("Report tomorrow 15:00") — in Plan 002 only in the
  deadline field (D-025)
- Weekday headers in the Azerbaijani calendar shown as short names instead of numbers (the system's short form for
  Azerbaijani is a number)
- In the Upcoming view, the new-task row opening inside the "Tomorrow" group (in Plan 002 it is above the list)
- "Remind me later" (snooze) in the notification and a separate reminder time for each task (left out of scope in
  the discussion of Plan 004)
- Creating a task straight from the text typed in the ⌘K palette: a "New Task: “…”" row (discussion of Plan 004)
- Manual ordering of projects and subtasks (again left out of scope in the discussion of Plan 012)
- Archiving a project
- Collapsing the "Tags" section in the sidebar with the keyboard (mouse only in Plan 003)
- In the editor (after Plan 013): draw the checkbox and "•" on the cursor's line too (it shows raw now — D-126);
  automatic renumbering of a nested list; search with ⌘F in the editor; a hand cursor over a link while ⌘ is held
  (the code exists, not checked live)
- Menus (Edit, Task) in the new language after the language changes — now they sometimes stay in the old language
  even on the next launch (seen in the check of Plan 013, D-016)
- Tables in notes (images — "Images and files", above)
- From the execution of Plan 018 (findings, outside the plan): tests leave `deskmate.tests.<UUID>.plist` files in
  `~/Library/Preferences` (538 of them — the tests do not delete their own defaults domain); in the editor the text
  of a checked checkbox sits a few pixels to the right of the text of an unchecked one; the second line of a long
  list item has no indent; the labels of the find bar are in the system language and the text darkens during a
  search (it could be replaced with our own highlight); in the check script `keystroke ","` is sent as ⌘2 on the
  Azerbaijani keyboard (it has to be sent by key code)
- Reading and sharing a note (left out of scope in the discussion of Plan 018): footnotes (`[^1]`); images in the
  body of the mail itself (HTML mail — unreliable in Outlook); a full-screen / distraction-free reading mode;
  exporting a single note as Markdown + a folder; an image inside text (on one line); a warning about the total
  size of a mail
- Long notes (from the discussion and execution of Plan 019): a separate look for a nested quote (editor, PDF and
  mail together); the agent reading the continuation of a long note (done in Plan 011 — D-169); the library keeping
  notes with their full text (all notes are read again after every write — a single ~190 ms freeze on focus / exit
  in a database with 5 books); speeding up the folding of text for the search index (~270 ms per save at 1000
  pages); the window's ⌘Z in a long note (0.8 s at 330 pages, 2.5 s at 1000 pages); the memory used by undo (two
  full texts per editing session, unbounded); selecting the last open note on launch; syncing the reading position
  between devices (with the sync decision)
- From the execution of Plan 019 (findings, outside the plan, the same in the older build): the letter "ə" is not
  drawn in the code font ("bənd" shows as "bnd" in a code block); the ⌘J popover without a selection opens to the
  left of the text column when the end of the text is off screen; the timing test `aThousandTasksStayFast` has an
  absolute limit and occasionally fails under load in the full suite (move it to a relative limit as in D-160)
- Locking the whole app on launch (Touch ID); turning the note lock into encryption — after the sync decision
  (Plan 015)
- Dragging a task onto "Today" / "Upcoming" to set a deadline; selecting and dragging several items at once; the
  toolbar "+" button becoming a "New task / note / project" menu (discussion of Plan 012)
- Creating a task from text in a note (discussion of Plan 005; the note ↔ note link and `[[...]]` links moved to
  Plan 023)
- From the execution of Plan 023 (findings, outside the plan): the graph does not fit itself when the window shrinks
  (⌘0 is needed); names overlap in dense areas; when the picker is opened with `[[`, the typed text could also show
  in the text after `[[` (now only in the picker's field); the link tooltip has not been checked by eye; two traps
  for the check tooling — passing the section as a launch argument pins the app to that section, and after System
  Events sends the "[" character in the Azerbaijani layout the following letters are lost (layout-independent
  Unicode events must be used)
- From the discussion of Plan 023 (left out of scope): showing projects and tags in the graph as "hub" nodes
  (done in Plan 029), filters (by project and tag — done in Plan 028), a local graph, remembering node positions;
  an automatic link derived from text (removing the link when the in-text link is deleted); updating the link text
  with the note's name; task ↔ task links
- Pinning notes; putting the tag automatically on a note created in the tag view (discussion of Plan 005)
- A full keyboard path to the buttons in Settings → Data and to the restore dialog (now Tab to the buttons depends
  on the system's "Keyboard navigation" setting; Enter does nothing in the dialog — D-068)
- A compact toolbar so that the toolbar buttons do not collapse into the "»" menu in a window narrower than 540 pt
  (D-065)
- A PDF of a whole list (e.g. "Today"); printing (⌘P) (left out of scope in the discussion of Plan 006)
- The system's full share list ("More…") in the Share menu — only mail and PDF in Plan 006
- Automatic (daily) backups; encrypting a backup with a password (discussion of Plan 006)
- Import from other apps and from the export folder; JSON and CSV export (discussion of Plan 006)
- Restore from Settings → Data when the database does not open (in Plan 006 the buttons are disabled then)
- Keyboard navigation to a row in "Links": rows focusable regardless of the system setting, or a separate shortcut
  (in Plan 005 navigation is by click; with the keyboard it is possible through ⌘K — D-060)
- Full navigation history (forward / back) — Plan 005 has only one step back (D-056)
- Updating the styling immediately when the system text size changes while the editor is open (now on the next edit
  or on reopening — D-057; not checked live)

- In AI editing: creating text from an instruction in an empty field; refining a suggestion with a second
  instruction; showing the difference from the original (diff); sending the text around the selection as context
  (with the selection); translation into languages other than AZ and EN; AI editing during in-place renaming in the
  list and in subtasks (left out of scope in the discussion of Plan 008)
- In the agent settings: fetching the models from the server as a list; detailed parameters such as temperature,
  the token limit and limiting the model's thinking; a limit and a clear message for very long text (now the
  server's error is shown)
- A trust setting for unencrypted `http` to a non-local address and for servers with a self-signed certificate
  (Plan 008 allows only `https` and local `http` — D-076)
- Seeing and deleting the keys of old addresses in the Keychain from Settings (a key is tied to an address — D-078;
  when the address changes, the key of the previous address stays in the Keychain)
- Shortcut hints (↩, ⌘R) on the buttons of the AI popover — now ⌘J shows only in the menu and in ⌘K

- In the agent panel (from the discussion and execution of Plan 009): clickable task / note names in the reply
  text; editing a question and sending it again, regenerating a reply; shortening a long chat / a context limit; a
  keyboard path to the tools line and the panel buttons that does not depend on the system's "Keyboard navigation"
  setting; a tool that finds a project from a task name (the model confuses a task with a project); keeping the chat
  history (done in Plan 011)
- Reading the key from the Keychain off the main thread — so that the app does not look frozen while the prompt is
  open (D-078; in the live check of Plan 010 the app really froze when the prompt stayed unanswered for 10 minutes)

- In the agent's writing (from the discussion and execution of Plan 010): **an OpenAI Responses API
  (`/v1/responses`) provider** — some reasoning models accept tools only there (D-112), and such a model is "chat
  only" now; replacing the text of a note / task notes as a whole (now only appending to the end); renaming and
  deleting a subtask; creating a project, renaming / deleting a project and a tag; choosing the items one by one in
  the confirmation; an "Undo" button in the panel; a multi-step chat test in the model check ("this task" after
  earlier questions; saying "done" without calling a tool) and a repeat count for the tests; preventing a second
  create with the same name in one reply; the agent also waiting during in-place renaming in the list (now only the
  detail and the note editor — D-113); field-level undo on a conflict (now the whole row — D-033); the server's
  `Retry-After` header in the check

- From Plan 011 (discussion and execution): a memory test in the model check (not obeying a "remember this"
  instruction inside a note); ⌘K search in chats, exporting and renaming a chat; showing multi-line text in the
  memory list (now one line + a tooltip); including memory in the Markdown export; opening the last chat by itself
  when the app launches (now from the list)
- From the discussion of Plan 031 (left out of scope): removing a tag and a person in a multi-selection (a picker
  with a mixed state); multi-select of subtasks; sending several tasks in one mail / PDF; dragging a task onto
  "Today" / "Upcoming"; remembering the filter, saved filters, a "no project" / "no tag" filter. (2026-12-07)

## Known issues

- **A project with a short name does not show in the task row** (found in the live check of Plan 031, 2026-12-07):
  when the width of a name like "Ev" with its folder icon is smaller than `Layout.List.detailMinWidth` (64),
  `ListRowDetailsLayout` treats it as "does not fit" and drops it from the row — even when there is room. The limit
  should apply only to a long name that does not fit. To be fixed outside a plan (PATCH).

Not checked (Plan 008):

- **The ⌘J actions have not been checked on a real server.** Since 2026-11-28 a real server is available: a Qwen
  model was set up, "Test Connection" passed, and in Plan 009 the agent was checked live on that server (the format,
  streaming and tool calling are correct). Remaining: every ⌘J action on made-up sample text — Markdown and the
  language are preserved, translation goes in the right direction, a title is one line, no thinking text leaks into
  the suggestion. The prompts may be refined on a real model.
- The Keychain prompt: in a Debug build signed with a certificate (D-134) it appears once and does not repeat after
  a new build. In a build without the local signing file (ad-hoc) it appears after every new build as before
  (D-079). While the prompt is open the app waits for its answer (the key is read on the main thread, D-078) — see
  "Ideas".
- An app opened while a build is running cannot read the key ("The key couldn’t be read from the Keychain.", with no
  prompt): the process keeps the old signature while the disk has the new one (D-134). Not a bug — quit the app and
  open it after the build finishes.

Known limitation (Plan 009):

- With a small model the agent sometimes misunderstands the question (e.g. looks up a task name as a project name
  and says "not found") — it does not make things up, it asks for clarification. The prompt and the tool
  descriptions may be refined in real use.

Known limitation (Plan 010, live check, `qwen7b` — passes the check 10 / 10):

- "Move everything overdue to tomorrow" — the model also moved a task in the "Today" view that was not overdue.
- Given a task's name in place of a project name that does not exist, the model does not create a project but puts
  the task into that task's project (without asking).
- Before deleting, the model sometimes asks in text and shows ids and the text of the call in its reply (against
  the prompt).
- In a long chat the model once said "changed" without calling a tool — this is visible because there is no change
  line.
All of these are undone with ⌘Z and show in the change lines; the prompt was not changed with a model-specific rule
(D-101).

(The "Help" title and the empty undo step were fixed in Plan 006 — D-071, D-072; sliding under the toolbar in
Plan 005 — D-048.)

## Open questions

1. **Exchange:** the access method — EWS, or through an account added to macOS (EventKit for the calendar)?
   Microsoft Graph may be unavailable for on-premises mailboxes. To be discussed before Phase 3.
2. **Cloud API and sensitive data:** the capability is built into the app (see D-008), but whether their data may be
   sent to a cloud provider is for each user to settle before turning it on.

### Closed questions

- Jira / Confluence — self-hosted servers, with a per-user API token (D-007).
- Local model (such as GLM) — an OpenAI-compatible API with tool calling is supported (D-003).
- Minimum macOS version — macOS 26 (D-009).
