# DeskMate — working rules

A personal desktop app for macOS: daily tasks, notes, and an AI agent with access to them.
Technical decisions and their reasons: [docs/DECISIONS.md](docs/DECISIONS.md).

## 1. Workflow (mandatory)

Every piece of work goes through three stages. The next stage starts **only with the user's explicit approval**.

1. **Discussion** — clarify the request, give the options and your own recommendation, ask the open questions.
   No code or file is changed at this stage.
2. **Planning** — write the plan into `docs/PLAN.md` (format below) and wait for approval.
   Only documents under `docs/` may change at this stage.
3. **Execution** — carry out the approved plan only, step by step.

Rules:

- Approval must be explicit ("ok", "approved", "go on"). A vague answer is not approval — ask again.
- Approving one stage does not carry over to the next; every transition is asked separately.
- If execution has to leave the plan: stop, explain why, ask.
- Questions, explanations and reading need no plan.
- One- or two-line fixes need no plan, but are still asked first.

## 2. Documents

| File | Purpose |
|---|---|
| `docs/PLAN.md` | The single active plan and its execution status |
| `docs/archive/` | Finished plans: `YYYY-MM-DD-short-name.md` |
| `docs/ROADMAP.md` | Long-term work, phases, ideas, open questions |
| `docs/DECISIONS.md` | Decisions made and their reasons |
| `docs/DESIGN.md` | UI/UX principles and the checklist for every screen |
| `docs/CHANGELOG.md` | Versions and what changed in each (§10) |

**Session start:** every new session begins by reading `docs/PLAN.md` and `docs/ROADMAP.md`
and giving the user a short status: what is done, what is left, what the next step is.

## 3. Plan rules

- There is only **one** active plan at a time.
- A plan contains: version (§10), goal, what is out of scope, steps, a "done when" criterion for every step,
  and an execution log.
- Steps are small and can be checked one by one.
- Statuses: `[ ]` pending · `[~]` in progress · `[x]` done · `[!]` blocked (with the reason).
- The status is updated right after each step, not saved for later.
- A step becomes `[x]` only after it is checked: the build passes, the app was launched, the change was seen.
  Unchecked work is never marked as done.
- When all steps are done: get the user's approval → move the plan to `docs/archive/` →
  return `PLAN.md` to "No active plan" → update `ROADMAP.md` →
  turn the version into a release (§10: `Version.xcconfig`, `CHANGELOG.md`, closing commit, tag).

## 4. Scope

- Nothing outside the plan is done — no "while we're here" refactoring or extra features.
- A new idea that comes up during work is not implemented; it is written into the "Ideas" section of
  `docs/ROADMAP.md`.
- An important technical choice is added to `docs/DECISIONS.md`.

## 5. Git

- A separate commit after every finished step, with a meaningful message.
- `push`, deleting branches and commands that rewrite history only when the user says so.
- The commit author is the same on every computer: `Emil Hasanov <45140837+hasanoveo@users.noreply.github.com>`
  (GitHub noreply, so no real address is shown). It is set with the repository's local `git config user.name` /
  `user.email`, checked before every commit and push, and fixed first if it does not match.
- Commit messages, tag messages and pull request descriptions carry no attribution line for an AI assistant
  (no `Co-Authored-By:` trailer, no "Generated with" footer): the commit author above is the only author.

## 6. Security and privacy

- API keys, passwords and tokens are kept only in the macOS Keychain; they never reach the repository, logs or tests.
- Tests and examples use no real bank data, real email addresses or real people's names.
- The repository is public — everything is written for the public: code, documents and commits do not describe
  internal systems (company servers, mail, Jira and so on), specific computers or personal data.
- User data (tasks, notes, mail, agent memory) goes only to the AI provider the user chose;
  the default provider is a local model.
- The agent's irreversible actions (deleting, sending mail, changing an external system) require the user's
  confirmation in the app.

## 7. Architecture principles

- **Local-first:** all data is stored on the user's Mac.
- **Provider abstraction:** the AI model sits behind one interface; local (GLM) and cloud (Claude and others)
  providers are switched in Settings.
- **Nothing is hardcoded:** no value that belongs to a person or an organization (server address, name, domain)
  is in the code — all of it comes from Settings, so another user can set the app up for themselves.
- **Modular integrations:** mail, calendar, Jira and Confluence are separate modules; each is turned on and off
  on its own.
- **Two languages:** the interface is localized in Azerbaijani and English from the start; no fixed text in code.
- **All settings in one place:** every setting of the app is in the Settings section.

## 8. UI/UX

The interface must be calm, smart and easy to use; visual noise is unacceptable.
Details: [docs/DESIGN.md](docs/DESIGN.md).

- Any work that touches the UI is planned according to `DESIGN.md`; the plan describes the screen's layout and
  behavior before the code.
- Before adding a new element, ask: can we do without it? If in doubt — don't add it.
- Screens contain no fixed colors, sizes or spacing — design tokens only.
- A UI step is done once the checklist in `DESIGN.md` passes and a screenshot was shown to the user
  (light/dark mode, AZ/EN).
- If the principles have to be left, ask first; the agreed change is written into `DESIGN.md`.

## 9. Language

- Conversation with the user: Azerbaijani.
- Documents under `docs/`, code, comments, commit messages: English.

## 10. Version

Details: `docs/DECISIONS.md` D-190. The version is SemVer: `MAJOR.MINOR.PATCH`, `0.x.y` until 1.0.

- **One place:** `Config/Version.xcconfig` → `MARKETING_VERSION`. Nowhere else (`project.pbxproj`, code, Info.plist)
  is the version written; it is read.
- **MINOR** (`0.3.0`): every finished plan that changes the app. **PATCH** (`0.3.1`): a fix outside a plan.
  **MAJOR** / `1.0.0`: only when the user says so. Work that changes only `docs/` or the working rules does not
  change the version.
- **When a plan is written** its version is set: `**Version:** 0.x.0` at the top of the plan.
- **Step commits do not change the version.** In every step, a change the user will see is written as one line
  into the "Unreleased" section of `docs/CHANGELOG.md`.
- **When a plan is closed** (§3, after archiving): `MARKETING_VERSION` becomes the plan's version → "Unreleased" in
  the CHANGELOG gets the version's name and date → closing commit → annotated tag `vX.Y.Z`
  (`git tag -a vX.Y.Z -m "..."`).
- **A fix outside a plan** (including the one- or two-line case of §1): PATCH goes up in the same commit, it is
  written into the CHANGELOG, and a tag is set.
- **The build number** (`CFBundleVersion`) is never changed by hand: it is written at build time from the number of
  commits in git.
- Pushing, deleting or moving a tag — only when the user says so (§5).
- Not tied to the version: the database schema (migrations), the MCP protocol version, the String Catalog format.
