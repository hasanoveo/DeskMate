# DeskMate

A personal desktop app for macOS: daily tasks, notes and (in later phases) an AI agent.
All data is stored locally.

Working rules: [CLAUDE.md](CLAUDE.md) · Active plan: [docs/PLAN.md](docs/PLAN.md) ·
Decisions: [docs/DECISIONS.md](docs/DECISIONS.md) · Design: [docs/DESIGN.md](docs/DESIGN.md)

## Requirements

- macOS 26 or later
- Xcode 27 (Swift 6.2+)

No Homebrew or other tools are needed.

## Layout

```
DeskMate.xcodeproj          — thin app target
App/                        — entry point, windows, menu
Config/                     — entitlements
Packages/DeskMateKit/
  Sources/Core/             — models, settings, logic (no UI)
  Sources/Storage/          — database, migrations
  Sources/DesignSystem/     — tokens, base components
  Tests/                    — tests for every module
```

## Build

In the project folder:

```bash
xcodebuild -project DeskMate.xcodeproj -scheme DeskMate -configuration Debug -derivedDataPath build build
```

Result: `build/Build/Products/Debug/DeskMate.app`. The version is in `Config/Version.xcconfig`, the changes are in
`docs/CHANGELOG.md`. To work in Xcode, open `DeskMate.xcodeproj` and press ⌘R.

**Signing and widgets.** The default build is ad-hoc signed and builds on any Mac without a certificate, but then
the widgets cannot see the app's data (there is no App Group). To sign with your own certificate, create
`Config/Signing.local.xcconfig` (git-ignored) — the two lines are in the comment of `Config/Signing.xcconfig`.

## Run

```bash
open build/Build/Products/Debug/DeskMate.app
```

## Connecting Claude (MCP)

DeskMate lets Claude on the same Mac (Claude Desktop, Claude Code) write tasks and notes. Everything is local:
Claude starts the helper inside the app (`DeskMate.app/Contents/Helpers/deskmate-mcp`), and the helper passes the
work to the running DeskMate.

1. DeskMate → Settings → Integrations → Claude → "Access": "Write only" or "Read and write".
2. Claude Desktop: "Add to Claude Desktop" → "Install" in Claude Desktop. Claude Code: "Copy Command" → run the
   command once in Terminal.
3. On the first call macOS asks for permission once ("… wants access to control DeskMate").

If the app is moved somewhere else, the connection has to be added again. Every change Claude makes can be undone
in DeskMate with ⌘Z; Claude cannot delete. Claude can put people on a task or a note by name ("write a task for
Leyla"); people's email addresses are not sent to Claude.

## Tests

The logic tests run without Xcode, in the package folder:

```bash
swift test --package-path Packages/DeskMateKit
```

## License

[MIT](LICENSE).
