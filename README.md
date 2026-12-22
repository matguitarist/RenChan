# RenChan

> [Version française](README.fr.md)

A free, open-source Mac app that keeps your Ren'Py visual novels in one native library and plays any of them natively on Apple silicon — including releases built only for Windows or Linux — with screen filters, mods, and save backups that never touch your original game files.

**[Download RenChan](https://github.com/matguitarist/RenChan/releases/latest/download/RenChan.dmg)** · macOS 26 or later.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/library-dark.webp">
  <img src="docs/screenshots/library-light.webp" alt="RenChan library showing visual novels, cover art, status, ratings, labels, and notes">
</picture>

## What it does

- **Unified library:** drop a game folder, `.app`, or archive (`.zip`, `.7z`, `.rar`) onto the window; browse in Cover Grid or sortable List view with status, ratings, labels, notes, and custom covers.
- **Automatic official runtimes:** detects each game's Ren'Py version, downloads the matching official SDK from [renpy.org](https://www.renpy.org) (SHA-256 verified), and runs the game natively on your Mac. Ren'Py itself is never bundled.
- **Safe copies & mods:** runs games from an isolated APFS-cloned working copy so your original download is never modified; manage mods and screen filters per game.
- **Save backups & quick resume:** backs up saves and persistent data before changes, and lets you continue your last game directly from the menu bar or Dock.
- **English & French:** follows macOS or switches in Settings, with Sparkle auto-updates.

Technical details on runtime detection and launching are in [docs/research/runtime.md](docs/research/runtime.md).

## Build

```zsh
./build.sh --open                     # builds, signs, and installs ~/Applications/RenChan.app
swift test --scratch-path ~/Library/Developer/RenChan/test-build
tools/selftest.sh                     # in-app self-test
```

## License

MIT. See [LICENSE](LICENSE). Ren'Py is © Tom Rothamel and contributors, under its own [license](https://www.renpy.org/doc/html/license.html).
