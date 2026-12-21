# UnDupe

A fast, native macOS app that shows what's using your disk — and safely clears
the duplicates.

![The UnDupe disk map](docs/treemap.png)

## What it does

- **Disk map** — every folder and file is a rectangle sized by its share of the
  disk. Click to zoom in, ⌘↑ to go back up. A radial sunburst view is one click
  away in the toolbar.
- **Large Files** — see files using at least 100 MB on disk in the current
  folder and its subfolders. Filter by path, preview with Quick Look or reveal
  in Finder. Files are sorted largest first.
- **Duplicate finder** — groups candidates by allocated size, prefix hash and
  full SHA-256. It collapses hard links and rechecks both sides before moving
  duplicates to the Trash. It skips Library folders and common dependency
  and version-control directories.
- **Storage Review** — choose caches, logs and developer files. Use **Scan
  Downloads** to list installers, archives and files of at least 100 MB at
  the top level of Downloads. Downloads and individual Xcode archives always
  require manual selection.
- **App Uninstaller** — keeps support data by default. Expand an app to review
  possible matches, which can include personal files or shared data.
- **Trash and recovery** — cleanup always uses the Trash. In disk scan results,
  ⌘Z restores the last move. For other actions, review the Trash in Finder.
  Space estimates describe selected items. Space is only released after
  emptying the Trash, and shared blocks can reduce the amount recovered.
- **Fast** — directory metadata is read in bulk via `getattrlistbulk(2)` instead
  of a `stat()` per file: about 37,000 files in 0.3 seconds.

Right-click anything — in the map, the inspector or the duplicate list — to
open, Quick Look, reveal in Finder, copy the path, or trash it.

## A first cleanup pass

1. Scan Home, open **Large Files** and filter by a filename or folder. Start
   with downloads and videos you recognize. Use **Duplicates** to review
   repeated files and check which path will be kept.
2. In **System Cleanup**, choose **Review** and then **Scan Downloads**.
   Keep archives you need for recovery, distribution or debugging.
3. Quit active apps and finish builds before **Automatic Cleanup**. Check the
   selected categories. Caches may need to download again and logs may help
   diagnose a problem.
4. Check that your files and apps work before emptying the Trash. Emptying
   the Trash also removes unrelated items already there.

## Install

Download the latest `.dmg` from [Releases](../../releases) and drag UnDupe to
Applications. It's signed with a Developer ID and notarized, so it opens with a
normal double-click.

Requires macOS 13 or later. Universal: Apple silicon and Intel.

UnDupe keeps itself current from **UnDupe ▸ Check for Updates…**. An update
installs only if it's signed by the same developer certificate as the copy
already running.

### Full Disk Access

UnDupe is not sandboxed — a disk scanner has to read what you point it at. To
scan beyond your home folder, add it under **System Settings ▸ Privacy &
Security ▸ Full Disk Access**. Without the grant it still runs, and when a scan
has to skip folders it can't read, the map says so and tells you how many.

## Build from source

```bash
Scripts/build-app.sh release   # build build/UnDupe.app
swift test                     # requires full Xcode
swift run undupe-scan ~/Downloads   # headless engine, for comparing against du
```

`Scripts/build-app.sh --dist` produces a signed, notarized, universal `.dmg`.

## Under the hood

A pure engine (`UnDupeCore`) with no UI dependencies, and a SwiftUI app that
consumes it. All filesystem, scanning and hashing logic lives in the engine.
**[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** covers the bulk-metadata
scanner, volume boundaries, the duplicate funnel, the deletion guard, the
squarified treemap and the update security model.

## Known limitations

- Hard links are counted per link in directory **totals**, so a tree like `/usr`
  can read ~1.5% above `du`. The duplicate finder doesn't have this problem.
- The disk map is drawn on a `Canvas` and isn't reachable by VoiceOver yet; the
  inspector and lists are.
- Undo covers the most recent trash only.
- Duplicates are compared for files of 1 MB and larger.
- APFS clones (a Finder "Duplicate") share storage, so trashing one copy of a
  cloned pair can free less than its listed size.

## License

MIT — see [LICENSE](LICENSE).
