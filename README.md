# KOReader plugins

Independent plugins for [KOReader](https://github.com/koreader/koreader). Each folder under [plugins](plugins/) installs separately.

## Dot Shelf

[Plugin source](plugins/dotshelf.koplugin/) · [Installation and controls](docs/dotshelf.txt) · [Tests](tests/dotshelf.lua)

**0.6 beta** targets KOReader 2026.07.2 on the 11th-generation Kindle Paperwhite in portrait mode.

- **Library** shows books in progress. When the list is empty, choose **Browse Files** to start a book.
- **Reading stats** show pages and time for today and the year to date, plus a streak for consecutive days with at least 10 minutes of reading. Uses KOReader’s Statistics plugin.
- **Files** keeps your author folders and displays covers, titles, authors and reading progress. Tap a finished book to resume or start over.
- **Navigation** remembers your folder and page when you return from reading. Swipe right to go back, left to go forward and down for the KOReader menu.
- **Sleep cover** frames the current cover with a dotted progress strip, page count and battery level. You can turn it off in Dot Shelf.

### Install

1. Quit KOReader. Back up any existing copy of Dot Shelf.
2. Copy the entire [dotshelf.koplugin](plugins/dotshelf.koplugin/) folder into the Kindle's existing `koreader/plugins/` folder.
3. Check that `koreader/plugins/dotshelf.koplugin/main.lua` exists. Eject the Kindle and restart KOReader.
4. From the file manager, open the first menu tab and select **NEW: Dot Shelf → Open library**.

**Reset progress** and **Start over** change the saved reading position. Keep a backup of book settings if you need to restore a previous position. See the [guide](docs/dotshelf.txt) for sync behavior and removal.

### Test and package

Run from the repository root with Lua, luac, make and zip installed.

```sh
make test
make dotshelf
```

The tests simulate KOReader and screen dimensions. Check the actual display, touch controls and sleep behavior on a reader before promoting a beta. The package target creates `dist/DotShelf-0.6-beta.zip` with the plugin folder and guide.

### Add another plugin

Put its installable files in `plugins/<name>.koplugin/`, its guide in `docs/` and a standalone Lua test in `tests/`. Add a section here and a package target in the Makefile. Tag releases independently, following `dotshelf-v0.6-beta`.

## License

Dot Shelf uses [GPL-3.0-or-later](LICENSE).
