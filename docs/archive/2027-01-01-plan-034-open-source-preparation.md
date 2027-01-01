## Plan 034 — Open-source preparation

**Status:** done (2027-01-01)
**Started:** 2027-01-01
**Version:** unchanged (the app does not change); the first commit of the public repository gets the tag `v0.8.0`

### Goal

The repository becomes ready to be public: all documents are in English, nothing in it describes a private or
internal environment, there is a license, and the public repository starts without the old history — with one clean
commit. The full history so far is not lost: it stays in a private archive repository and in a backup outside the
repository.

**Decisions made** (discussion 2027-01-01, the recommended variant was chosen):

| # | Decision |
|---|---|
| K1 | `README.md`, `CLAUDE.md` and the 5 documents under `docs/` are translated into English. Numbers do not change: D-001…D-209, DESIGN §1–13, CLAUDE §1–10 — references in code keep working |
| K2 | `CLAUDE.md` §9: documents, code, commits — English; conversation with the user — Azerbaijani |
| K3 | The 34 archived plans do not go into the public repository (deleted, not translated). `docs/archive/` stays — future plans are archived there in English |
| K4 | Code has 784 "plan NNN" references (245 files) — left as they are. Instead `ROADMAP.md` gets a short "Plan index": number → title, one line each |
| K5 | Removed during translation: quotes from development conversations, specific computers, details of the development environment, repository housekeeping, and descriptions of any organization's internal infrastructure as facts. D-004 and D-007 are written as product decisions (what the app supports), not as a description of an environment |
| K6 | Unchanged: the 3 `Localizable.xcstrings` files (Azerbaijani interface), Azerbaijani sample texts in tests, Azerbaijani date words in code ("sabah", "cümə") — they are the app's two languages |
| K7 | License: MIT, `Copyright (c) 2026 Emil Hasanov` (the same name as the commit author, §5) |
| K8 | Public history: one root commit + this plan's closing commit. Author as before (§5) |
| K9 | The build number must not go back: number = base + commit count; the base lives in `Config/Version.xcconfig` and is set to the old commit count at the switch (addition to D-190) |
| K10 | GitHub: the current private repository is renamed and stays private; the new `DeskMate` is created **private** first, checked, and only then made public |

### Out of scope

- Any change in the app's behavior; the content of tests; localization.
- Translating the archived plans; removing the "plan NNN" references from code.
- CONTRIBUTING, SECURITY, CI, issue templates, screenshots, distributing a ready build.
- Deleting the old private repository.

### Steps

**A. Content (in the current repository, with ordinary commits)**

- [x] 1. **Backup.** A full copy of the repository (`git clone --mirror`) outside the repository. — *done when: the
  copy has all commits and the 8 tags.*
- [x] 2. **Working rules.** `CLAUDE.md` (K2; §5 keeps only the identity rule), `PLAN.md` (the template and this
  plan), `README.md` — in English. From here on the log is written in English. — *done when: the three files have
  no Azerbaijani letters (Azerbaijani-language examples excepted); the sections' count and meaning are the same; the
  user approved the text of `CLAUDE.md`.*
- [x] 3. **`CHANGELOG.md`** in English; links to the archive are removed, plan numbers stay as text. — *done when:
  versions and dates are the same; no Azerbaijani letters and no `archive/` links.*
- [x] 4. **`ROADMAP.md`** in English (K5); the "Plan index" is added (K4). — *done when: no Azerbaijani letters
  and no `archive/` links; the index covers 000–034; a search for the K5 keywords finds nothing.*
- [x] 5. **`DESIGN.md`** in English; interface texts are written as in the English localization. — *done when:
  §1–13 are in place; Azerbaijani letters only in the "two languages" examples; `DESIGN.md §N` references in code
  land in the right section.*
- [x] 6. **`DECISIONS.md` D-001…D-070** in English (K5; D-004 and D-007 rewritten).
- [x] 7. **`DECISIONS.md` D-071…D-140** in English.
- [x] 8. **`DECISIONS.md` D-141…D-209** in English. — *done when (6–8): 209 decisions, the same numbers;
  Azerbaijani letters only in Azerbaijani-language examples; a search for the K5 keywords finds nothing.*
- [x] 9. **Archive and comments.** The 34 archived plans are deleted (`.gitkeep` stays); the 3 code comments that
  name an Azerbaijani section title are fixed. — *done when: `docs/archive/` has no plans; the build and
  `swift test` pass.*
- [x] 10. **License.** `LICENSE` (K7) and one line in the README. — *done when: the file exists and its text is
  the standard MIT text.*
- [x] 11. **Build number base** (K9): a base in `Version.xcconfig` (0 for now), the build script adds it; a note in
  D-190. — *done when: the build passes and `CFBundleVersion` = commit count (unchanged while the base is 0).*
- [x] 12. **Final check.** A search over all tracked files: Azerbaijani letters (only the K6 list), email
  addresses, paths, hosts, the K5 keywords; build and tests. The result is shown to the user. — *done when: no
  unexpected finding; the user said to start the switch.*

**B. The switch (every step is asked separately — push, repository name, visibility)**

- [x] 13. **Archive repository.** The final state is pushed to the current repository; on GitHub it is renamed and
  stays private. — *done when: all commits and tags are in the renamed private repository.*
- [x] 14. **Clean history.** The local repository moves to a single root commit (the tree is the one from step 12,
  base = the old commit count); the old `main` and tags are deleted locally (they stay in the step-1 copy and in
  the archive repository); the root commit gets the tag `v0.8.0`. — *done when: `git log` shows 1 commit; the only
  difference in the tree is the base line; the build number is higher than before; the build and tests pass.*
- [x] 15. **New repository.** An empty **private** `DeskMate` on GitHub; `origin` points to it; `main` and `v0.8.0`
  are pushed. — *done when: GitHub shows 1 commit, 1 tag, English documents, and recognizes the MIT license.*
- [x] 16. **Public.** On the user's explicit word the repository is made public; the signed-out view is checked. —
  *done when: the repository opens from outside; nothing unexpected in the commit list or the files.*
- [x] 17. **Closing.** The user's approval → the plan goes to the archive → `PLAN.md` back to empty → `ROADMAP.md`
  is updated → closing commit and push.

### Execution log

- 2027-01-01 — Discussion: the repository was reviewed (code, commit messages and tags are already in English; the
  history has no keys, real addresses or paths; the documents are in Azerbaijani and describe the development
  environment in places). The recommended variant was chosen. Plan written.
- 2027-01-01 — Approved; execution started. Step 1: a full copy outside the repository (`git clone --mirror`) —
  426 commits, 8 tags.
- 2027-01-01 — Step 2: `CLAUDE.md`, `PLAN.md` and `README.md` are in English; §9 now says documents are written in
  English; 10 sections as before. Left in progress until the user approves the text of `CLAUDE.md`.
- 2027-01-01 — Step 3: `CHANGELOG.md` in English; the same 9 headings (Unreleased, 0.8.0 … 0.2.0) with the same
  dates, no `archive/` links; interface labels as in the English localization. The only Azerbaijani left is the
  export's real file name `Şəxslər.md`.
- 2027-01-01 — Step 10 (done ahead, while the large documents are being translated): `LICENSE` with the standard
  MIT text and the copyright line of K7; a "License" section at the end of the README.
- 2027-01-01 — Step 4: `ROADMAP.md` in English. The same decision references as before, the same sections in the
  same order minus the repository housekeeping one, plus "Plan index" (000–034, with 022 as not started). No
  `archive/` links; the K5 keyword search finds nothing; the only Azerbaijani letters are in a known issue about
  the letter "ə" in the code font.
- 2027-01-01 — Step 5: `DESIGN.md` in English; §1–13 and the numbered principles 1.1–1.10 are in place, with the
  same decision references, plan numbers, shortcuts and code spans as before. Interface labels come from the
  English localization. Azerbaijani letters remain in three lines only: the language's own name and the
  diacritic-insensitive search examples. §13 gained a "Screen layout" label for the widget comments (step 9).
- 2027-01-01 — Step 6: D-001…D-070 in English. D-003, D-004, D-007 and D-008 are written as product decisions;
  "source: …" attributions are gone. Azerbaijani letters only in the folding and search examples (D-029, D-040).
- 2027-01-01 — Step 7: D-071…D-140 in English; no Azerbaijani letters. Mentions of a particular network, server
  and test model are worded generally (D-086, D-087, D-088, D-101, D-112).
- 2027-01-01 — Step 8: D-141…D-209 in English. The whole file: 209 decisions, D-001…D-209 in order; the only
  Azerbaijani letters are in Azerbaijani-language examples and the export file name `Şəxslər.md`; the K5 keyword
  search finds nothing. Spelling in the file is American, as in the code comments.
- 2027-01-01 — Step 11: `DESKMATE_BUILD_BASE = 0` in `Version.xcconfig`; the "Set Build Number" phase of both
  targets writes base + commit count. Checked: the build passes and `CFBundleVersion` equals the commit count in
  the app and the widget extension; a build with the base overridden to 1000 gave count + 1000. Note added to D-190.
- 2027-01-01 — Step 9: the archived plans are removed — 33 files, not 34 as counted when the plan was written
  (plan 022 was never written); `.gitkeep` stays. Four comments, not three, named an Azerbaijani section title:
  `NewTaskRow`, `TaskDetailView`, `TasksWidgetView`, `NotesWidgetView` now point to the English titles in
  `DESIGN.md`. The build passes; `swift test` passes except the known load-sensitive `aThousandTasksStayFast`,
  which passes when its suite runs alone.
- 2027-01-01 — Step 12 (waiting for the user): spelling in the documents made American throughout. Search over all
  tracked files: Azerbaijani letters only in the 3 string catalogs, 67 test files, 9 source files that show
  Azerbaijani-language behavior (deadline words, folding, the language's own name, model-check samples) and in
  examples inside the documents; no email address other than `example.*` samples and the commit identity in
  `CLAUDE.md` §5; no home paths or host names; the K5 keywords find nothing; no links into the removed archive.
  The build and the tests are those of step 9 (only documents changed since).
- 2027-01-01 — The user approved the text of `CLAUDE.md` and the start of the switch: steps 2 and 12 are done.
  Step 13 started.
- 2027-01-01 — Step 13: the final state is pushed to the current repository, which is then renamed on GitHub and
  stays private; `origin` follows the new name. Checked: the remote `main` equals the local one and all 8 tags are
  there.
- 2027-01-01 — The user asked to carry out the remaining steps without stopping. Step 14: the repository now starts
  with this commit; the base is 441, the number of commits before it. The tree differs from the last archived
  commit only in the base line and this log. The old branch and tags are removed locally and stay in the step-1
  copy and the archive repository. Checked on this commit: the build passes with build number 442 (higher than
  before), version 0.8.0; the tests pass except the known load-sensitive `aThousandTasksStayFast`, which passes
  when its suite runs alone. Tag `v0.8.0` is set on this commit.
- 2027-01-01 — Step 15: an empty private `DeskMate` repository on GitHub (no README, .gitignore or license added
  there); `origin` points to it; `main` and `v0.8.0` pushed. Checked on GitHub and in a fresh clone: 1 commit, 1 tag,
  English documents, the MIT license is recognized, an empty `docs/archive/`, and the step-12 searches find nothing.
- 2027-01-01 — Step 16: the repository is public. Checked signed out: the page and an anonymous clone open; the API
  reports it public with 1 commit, 1 tag, 1 branch and the MIT license; the archive repository is not visible.
- 2027-01-01 — Step 17: closed as the user asked (carry on to the end). The plan is archived, `PLAN.md` is empty,
  `ROADMAP.md` has the section for this plan. The version stays 0.8.0.
