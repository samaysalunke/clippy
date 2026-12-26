# Clippy for macOS & iPadOS

A lightweight native Apple floating companion widget for instant to-do capture and checklist review.

## Features

- **Dual Presence on macOS**: Keep a draggable floating companion badge on screen (with an open-task badge counter), or hide it completely into the macOS menu bar while still summoning it anywhere via shortcut.
- **Global Shortcut (`⌥P`)**: Opens a compact frosted-glass input card over any app—including full-screen Spaces—with zero Accessibility permissions required. Customizable inside Settings.
- **Quick-Add → Auto-Hide**: Type a single task or multiple lines (`⇧↵` for newline, `⌘V` to paste a bulleted/numbered list), hit `↵` to append to your checklist, auto-hide, and restore focus to your previous app.
- **Interactive Checklist + Refresh**: Check off tasks in place, click **Refresh (`↻`)** to sweep away all checked items, double-click any task to edit inline, confirm before clearing all, or **Pin** the checklist on screen.
- **Dates & repeats in plain words**: `Pay rent jan 1 every month`, `Send deck by friday`, `Standup every weekday`. A live preview shows what was understood, and **Keep as typed** ignores it.
- **Tags, Today & search**: Add `#work` anywhere in a task, then filter by tag or by what's due. Search appears once the list grows.
- **One thing now**: Hover a task and click the target icon. It stays beside the character, with a check-in after about 45 quiet minutes. Timers, meetings and time away don't count.
- **Plan my day (`⌘P`)**: Fits today's tasks between your meetings, up to your wrap-up time, and tells you when each one starts.
- **After-meeting follow-ups**: When a meeting with other people ends, Clippy asks for follow-ups and saves each line as a task.
- **Insights (`⌘I`)**: Streak, plus seven days of finished tasks and focus time.
- **Your data**: Export, import and copy as Markdown from Settings → Data. Import only adds what's missing.
- **6 Avatars & 7 Colors**: Choose between **Clip**, **Pip**, **Bot**, **Cat**, **Ghost**, and **Minimal** paired with **Cobalt**, **Coral**, **Amber**, **Mint**, **Violet**, **Rose**, and **Graphite**.
- **iPadOS Ready**: Includes `Clippy-iPad.swiftpm` (Slide Over & Split View ready, hardware keyboard shortcuts, all 6 avatars, all 7 colors, and Refresh button) ready to open directly in Swift Playgrounds on iPad or in Xcode for TestFlight.

## Build, Test & Package for Distribution

Requires macOS 14+ and Apple Command Line Tools (`swift`). No Xcode installation needed for macOS builds or packaging.

```bash
# Run unit tests
swift test

# Build signed Clippy.app only
./scripts/build-app.sh

# Build ALL shareable packages into dist/
#   - dist/Clippy-macOS.dmg
#   - dist/Clippy-macOS.zip + dist/Clippy-macOS.zip.sha256
#   - dist/Clippy-iPad.swiftpm & dist/Clippy-iPad.swiftpm.zip
#   - dist/INSTALL.txt
./scripts/package-dist.sh
```

## Pushing Updates Without Reinstalling (macOS)

Clippy has a built-in GitHub Releases updater pinned to `samaysalunke/clippy` (with automatic SHA-256 & `codesign` verification and 1-click **Update & Relaunch**):

Whenever you ship a new version (e.g. `2.1.0`):
```bash
CLIPPY_VERSION=2.1.0 ./scripts/package-dist.sh
gh release create v2.1.0 dist/Clippy-macOS.zip dist/Clippy-macOS.zip.sha256 dist/Clippy-macOS.dmg dist/Clippy-iPad.swiftpm.zip --generate-notes
```
Everyone running `Clippy.app` in `/Applications` will see an inline **"Clippy v2.1.0 available"** banner and can click **Update** to download, verify, swap, and relaunch automatically.

### Signed & notarized builds

With an Apple Developer ID certificate installed and credentials stored once via `xcrun notarytool store-credentials clippy`:
```bash
CLIPPY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" CLIPPY_NOTARY_PROFILE=clippy ./scripts/package-dist.sh
```

## Keyboard Shortcuts

| Platform | Shortcut | Action |
|---|---|---|
| macOS | `⌥P` (customizable) | Summon or dismiss Clippy from anywhere |
| macOS | `↵` / `⇧↵` | Save & auto-hide / Insert new line |
| macOS | `⌘L` / `⌘N` / `⌘,` | Checklist / Quick Add / Settings |
| macOS | `⌘I` | Insights |
| macOS | `⌘P` | Plan my day |
| macOS | `⎋` | Cancel edit or close overlay |
| iPadOS | `⌘N` / `⌘↵` | Open Quick Add / Save tasks |
| iPadOS | `⇧⌘R` / `⌘,` | Refresh (clear checked) / Settings |
