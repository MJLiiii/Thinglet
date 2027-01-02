<p align="center">
  <img src="docs/icon.png" width="128" alt="Thinglet icon: a white star in a blue checkbox">
</p>

<h1 align="center">Thinglet</h1>

<p align="center">Your Today list from <a href="https://culturedcode.com/things/">Things 3</a>, in the Mac menu bar.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/popover-dark.png">
    <img src="docs/popover-light.png" width="320" alt="The Thinglet popover with sample to-dos, grouped by project, and a This Evening section">
  </picture>
</p>

## What it does

- Shows how many to-dos are left today next to a star in the menu bar.
- Lists Today grouped by project and area, with This Evening at the end.
- Marks deadlines, notes and checklists.
- Checks off a to-do in Things. Click again within two seconds to undo.
- Shows a to-do's notes, checklist, tags and dates when you click its title, with a button to open it in Things.

Right-click the star for Launch at Login, the keyboard shortcut, Check for Updates and Quit. There is nothing else to set up, and no adding or editing: that's what Things is for.

## Keyboard

Press ⌃⌥⌘T in any app to open or close the list. You can pick another shortcut, or turn it off, in the right-click menu.

| Key | What it does |
| --- | --- |
| ↑ ↓ | Move through the list |
| Space | Check off a to-do, or undo it within two seconds |
| Return | Show or hide its details |
| ⌘ Return | Open it in Things |
| Escape | Close the list |

## Install

You need Things 3 and macOS 14 or later. Thinglet has only been tested on macOS 27 with Things 3.26.

[Download Thinglet](https://github.com/MJLiiii/Thinglet/releases/latest/download/Thinglet.zip), unzip it, move it to Applications and open it. It isn't notarized by Apple, so macOS blocks it the first time: click Open Anyway in System Settings > Privacy & Security. The [tutorial](https://mjliiii.github.io/Thinglet/tutorial.html) covers this and everything after it.

Or install it with [Homebrew](https://brew.sh). macOS blocks it the first time here too, so the Open Anyway step is the same:

```bash
brew tap mjliiii/thinglet https://github.com/MJLiiii/Thinglet
brew install --cask mjliiii/thinglet/thinglet
```

To build it yourself, install Apple's command line tools (`xcode-select --install`) and run:

```bash
git clone https://github.com/MJLiiii/Thinglet.git
cd Thinglet
./build.sh
```

Then move `build/Thinglet.app` to Applications and open it.

## Permissions

Thinglet needs two permissions:

- **Access to data from other apps**, to read your to-dos from Things.
- **Control of Things**, to check them off.

Thinglet opens Things' database read-only and makes no network connections. Check for Updates only opens the download page in your browser. To-dos are checked off through Things' own scripting interface.

If Thinglet still says it can't read or check off to-dos after you allowed it, or after you update or rebuild it, macOS is still holding on to the previous build. Quit Thinglet, clear its permissions and open it again:

```bash
tccutil reset All local.thinglet.Thinglet
```

macOS doesn't always ask again. If it doesn't, turn the permissions on in System Settings > Privacy & Security, then reopen Thinglet.

To avoid this with your own builds, create a code signing certificate named `Thinglet Signing` in your login keychain. `build.sh` uses it when it's there.

## Development

```bash
swift test
swift run Thinglet --snapshots <existing folder>   # pictures of the popover with sample data
```

The database format isn't documented by Cultured Code, so an update to Things could break Thinglet. To compare Thinglet with Things' own Today list, run this and read the report. It contains only counts, never your to-dos.

```bash
open -n /Applications/Thinglet.app --args --self-check /tmp/thinglet.txt
```

The website is the `docs` folder. To make a release, set the version in `Info.plist` and push a matching tag such as `v1.0`. GitHub builds the app and drafts the release, which you then publish. Publishing it also updates the Homebrew cask in `Casks`.

---

Thinglet is an independent project and isn't affiliated with Cultured Code. Things is a trademark of Cultured Code GmbH & Co. KG.
