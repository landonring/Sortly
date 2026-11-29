<p align="center">
  <img src="Sources/Sortly/Resources/icon-1024.png" alt="Sortly app icon" width="144">
</p>

# Sortly

<p align="center">
  <a href="https://github.com/landonring/Sortly/releases/latest"><img alt="Download the latest release" src="https://img.shields.io/badge/download-latest_release-2ea44f?style=for-the-badge"></a>
  <img alt="macOS 13 or later" src="https://img.shields.io/badge/macOS-13%2B-1f6feb?style=for-the-badge">
  <img alt="Universal binary" src="https://img.shields.io/badge/Intel_%2B_Apple_Silicon-universal-8b949e?style=for-the-badge">
  <img alt="No dependencies" src="https://img.shields.io/badge/dependencies-none-brightgreen?style=for-the-badge">
</p>

<p align="center">
  <b>Your files, sorted the moment they land.</b><br>
  A tiny borderless menu-bar app that watches the folders you choose and moves each new file
  where it belongs — using rules you write in a sentence, not a script.
</p>

<p align="center">
  <img src="docs/rules.png" alt="Sortly main window with the 3D prints rule open" width="860">
</p>

---

## What it is

Every Mac has three folders that turn into junk drawers: **Desktop**, **Downloads**, and whatever
you call the one where screenshots pile up. You know what should happen to each file — the 3D print
goes with the other 3D prints, the invoice goes to accounting, the screenshot goes to the folder you
actually look in — but doing it by hand is the kind of five-second chore you never get around to.

Sortly is that chore, removed. You describe a rule once:

> *"When a file ending in `3mf, step, stl` arrives in **Desktop**, move it to **3D Prints**."*

…and from then on the app does it silently, the instant the file appears. No scripts to maintain, no
folder actions to debug, no drag-and-drop ritual. It sits in the menu bar, uses about 100 MB of
memory, and stays out of the way until you want to look at it.

It's written in plain Swift and SwiftUI with **no dependencies at all**, ships as a 2 MB universal
binary (Intel and Apple Silicon), and installs with one terminal command. There is no subscription,
no account, no analytics, and nothing ever leaves your Mac.

---

## Features

**Rules that fire on arrival**
- Watch a file's exact moment of creation — not a timer, not a scheduled scan.
- As many rules as you like, each independently switchable.
- **Several source folders per rule** (e.g. Desktop *and* Downloads → the same destination).
- Optional **subfolder** watching.
- When two rules match, the top one wins — drag rules to reorder.

**Five ways to describe a match**

| Condition | Matches | Example |
|---|---|---|
| **Ends with** | File extensions, comma-separated | `3mf, step, stl` |
| **Screenshot** | Anything macOS names like a screenshot | `Screenshot 2026-11-29 at 4.40.12 PM.png` |
| **Name contains** | A word or phrase anywhere in the name | `invoice` |
| **Regex** | A regular expression, for the exacting | `^IMG_\d{4}\.HEIC$` |
| **Any file** | Everything dropped in the folder | — |

**Sensible when a name is taken**
Keep both (adds ` 2`), replace the old file, or skip the newcomer — per rule.

**A log you can undo**
Every move is recorded with size, destination, and time. Filter by rule, reveal the file in Finder,
or undo a move to put it back.

**Totals that add up**
Files sorted, bytes moved, and roughly how much time you got back — overall and per rule.

**Updates in place**
When a new release is out, a small window appears with what changed and an **Update** button. It
downloads the release, checks it against the published checksum, verifies the signature, then swaps
the app and reopens it — no terminal, no dragging to the Trash.

**Looks how you want**
Five palettes plus free colour pickers for the accent and second colour. The window, the rule
badges, the app icon and the menu-bar icon all follow the palette; change it and they repaint live.

**Quiet by design**
- Lives in the menu bar — closing the window doesn't quit it.
- **Idle mode:** after a spell with no new files it stops listening for live changes and checks
  every 90 seconds instead, so it costs nothing while you're away.
- Runs at login if you want it to.
- Double-click the header to fill the desktop, the way a browser zooms — double-click
  again to put it back. The green button still goes full screen.

---

## Install

One command in Terminal. Copy it, paste it, press Return.

```bash
curl -fsSL https://github.com/landonring/Sortly/releases/latest/download/install.sh | bash
```

That's the whole install. It takes a few seconds and puts **Sortly.app** in `/Applications`,
then launches it.

What the script does, so there are no surprises:

1. Downloads `Sortly-<version>.zip` from the latest release.
2. Checks it against the published `SHA256SUMS` and stops if they don't match.
3. Verifies the app's code signature.
4. Replaces any older copy in `/Applications` and opens the app.

**Coming from Mac Organizer?** Run the same command. The installer moves your rules, activity log,
totals and colours into Sortly, deletes `/Applications/Mac Organizer.app` and its old login item,
then leaves nothing behind. Drag-installed copies do the same on their first launch.

**The first time a rule points at your Desktop or Downloads, macOS asks permission** — click
**Allow**. That's the standard "this app wants to watch your files" prompt; it's a one-time thing.

### Updating

Sortly watches its own GitHub releases: it checks shortly after launch and every six hours after
that. When something newer is out, a small window appears with the release notes and an **Update**
button. It downloads `Sortly-<version>.zip`, checks it against the published `SHA256SUMS`,
verifies the app's signature, swaps the bundle and reopens itself. Your rules, history and totals
are untouched. You can ask any time from the menu bar → **Check for Updates…**, or from Settings.

The terminal command still does the same thing by hand:

```bash
curl -fsSL https://github.com/landonring/Sortly/releases/latest/download/install.sh | bash
```

It fetches whichever release is newest and keeps your rules.

### Uninstalling

The installer is the uninstaller — there's no `install.sh` file on your Mac to run
(it was streamed straight into `bash`), so pipe it with the flag:

```bash
curl -fsSL https://github.com/landonring/Sortly/releases/latest/download/install.sh | bash -s -- --uninstall
```

That quits the app, deletes `/Applications/Sortly.app`, and removes the login
item. Your rules and history stay put — add `--purge` to delete those too:

```bash
curl -fsSL https://github.com/landonring/Sortly/releases/latest/download/install.sh | bash -s -- --uninstall --purge
```

If you do have the script on disk (after cloning the repo), `bash install.sh
--uninstall` does the same thing. Dragging the app to the Trash also works, but it
leaves the login item behind.

### Why there's no .dmg

A disk image has to be opened by double-clicking, and anything you download that way carries a
quarantine flag — so on any Mac but the one that built it, macOS shows the *"Apple could not verify
this app is free of malware"* wall. Getting past that permanently needs a $99/year notarization
account.

Files fetched with `curl` never get that flag, so this installer sidesteps the problem entirely and
works with a free Apple developer certificate. If the app ever does complain (for example because
you copied it from a download by hand), clear it with:

```bash
xattr -dr com.apple.quarantine "/Applications/Sortly.app"
```

---

## Your first rule

1. Click the Sortly icon in the menu bar and choose **Open window** (or click the app in
   `/Applications`).
2. Press **+** in the top-right corner.
3. Under **When a file arrives in**, click **Change** and pick the folder to watch — **Desktop** is
   the classic starting point. **Watch another folder** adds a second source.
4. Under **That**, choose a condition and fill in the box. Start with **Ends with** and type
   `png, jpg` (or **Screenshot** to catch screenshots without typing anything).
5. Under **Move it to**, pick the destination.

The grey **Preview** line at the bottom reads the rule back to you in English before you ever rely on
it:

> *When a file ending in 3mf, step, stl arrives in Desktop, move it to 3D Prints.*

Close the window. Drop a matching file in the watched folder and it disappears from there and shows
up in its new home within a second or so.

**Right-click a rule** in the sidebar to rename it, duplicate it, move it up or down, reveal it, or
delete it.

---

## A look around

| Activity — every move, filterable, undoable | System — what the app itself is using |
|---|---|
| <img src="docs/activity.png" width="420"> | <img src="docs/system.png" width="420"> |

| Settings — palettes, idle mode, login, data | The rule editor, close up |
|---|---|
| <img src="docs/settings.png" width="420"> | <img src="docs/rules.png" width="420"> |

**Activity** counts files sorted, megabytes moved and time saved, then lists each file with where it
went. Switch between **This rule** and **All rules**, click a file to reveal it, or undo the move.

**System** shows CPU, memory, GPU load and power state — sampled only while the pane is open, so it
costs nothing otherwise. (macOS doesn't publish per-app GPU numbers, so that figure is the whole
machine's load.)

**Settings** holds the palettes and colour pickers, the idle timeout, **Open at login**, and
shortcuts to the data folder and to clearing the activity log.

**The menu bar icon** has a dropdown with your rules and their switches, **Pause** for a temporary
break, and **Quit**.

---

## Where your data lives

Everything is plain JSON in one folder — nothing hidden, nothing synced anywhere:

```
~/Library/Application Support/Sortly/
├── rules.json      your rules
├── activity.json   the log of moves (with the info needed to undo them)
└── stats.json      running totals
```

Settings → **Reveal Data Folder** opens it. Copy it to move your setup to another Mac. Delete it to
start from scratch.

Sortly never reads file *contents*, has no accounts and no telemetry. The only network request it
ever makes is that version check against GitHub's release feed — it sends the request and nothing
else, no identifier, no file names, nothing about your rules. Ignore the prompt and it keeps
working exactly as it does now.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| Nothing moves when a file arrives | Check the rule's switch is on and the app isn't **Paused** (menu bar → Pause / Resume). Then confirm the source folder is the one the file actually landed in. |
| Files are ignored in Desktop or Downloads | macOS denied folder access. System Settings → Privacy & Security → **Files and Folders** → Sortly → enable the folder (or run it once and click **Allow** on the prompt). |
| "Apple could not verify…" | The app was copied from a download without going through `install.sh`, so it kept its quarantine flag. Run the `xattr` command above, or reinstall with the script. |
| It doesn't start after login | Turn **Open at login** off and on again in Settings — macOS sometimes drops the login item when the app is replaced. |
| Two files want the same name | That's the **If that name already exists** option at the bottom of the rule: *Keep both*, *Replace*, or *Skip*. |
| A move needs reversing | Activity pane → find the file → **Undo**. |
| **Update** fails | The app has to be somewhere it can replace itself — `/Applications` is fine. If it still fails, run the one-line install command again; your rules stay. |
| Upgrading from Mac Organizer | Rules, history and colours move across automatically — by the installer, or on Sortly's first launch if you installed it by hand. Folder permissions are tied to the app, so approve the Desktop/Downloads prompt once more. |
| "Sortly is damaged" | The zip was unpacked and edited. Reinstall with `install.sh`, which verifies the signature. |

Still stuck? [Open an issue](https://github.com/landonring/Sortly/issues) with your macOS
version and what the rule looked like.

---

## Build from source

Requires macOS 13 or later, Xcode or the Command Line Tools, and nothing else — there are no
package dependencies.

```bash
git clone https://github.com/landonring/Sortly.git
cd Sortly
./build.sh
```

`build.sh` produces `dist/`:

```
dist/Sortly.app          ready to run
dist/Sortly-1.1.0.zip    the release artifact
dist/SHA256SUMS            its checksum
```

It compiles `arm64` and `x86_64` separately and merges them with `lipo`, so the result runs natively
on both Intel and Apple Silicon.

### Signing

`build.sh` picks the best identity it can find:

| What's in your keychain | Result |
|---|---|
| `Developer ID Application` | Hardened runtime, timestamped signature. If `NOTARY_PROFILE` is set it also submits the app to `notarytool` and staples it, so it opens anywhere without a warning. |
| `Apple Development` | Signed for your own machines and for anyone installing through `install.sh`. **This is the normal case with a free Apple account.** |
| Nothing | Ad-hoc signature — runs locally, and `install.sh` still verifies it. |

To notarize:

```bash
xcrun notarytool store-credentials sortly \
  --apple-id you@example.com --team-id XXXXXXXXXX --password app-specific-password
NOTARY_PROFILE=sortly ./build.sh
```

### Installing a build you made

```bash
bash install.sh "dist/Sortly-1.1.0.zip"
```

The same script that people download, pointed at a local file. It checks the checksum and signature
before touching `/Applications`.

### Publishing a release

Attach these three files to a GitHub release tagged `vX.Y.Z`:

- `install.sh`
- `Sortly-X.Y.Z.zip`
- `SHA256SUMS`

That's what the one-line installer downloads, so a release without them leaves the install command
pointing at nothing.

### Project layout

```
Sources/Sortly/
├── App/        app lifecycle, menu bar, window, runtime icon drawing
├── Engine/     folder watching, matching, moving, sweeps
├── Models/     Rule, ActivityEntry, SortingStats
├── Store/      RuleStore — rules, activity, stats, settings
├── System/     CPU / memory / GPU / power sampling
├── UI/         RootView, rule editor, activity, system, settings, theme
└── Resources/  Info.plist, .icns
```

---

## License

**Free to download and use. Not free to republish.**

You can download Sortly, install it on as many Macs as you own or control, use it for
personal or internal work, keep it forever, and read or modify the source for your own private use —
all at no cost.

What you can't do is redistribute it: no re-uploading the source or a build to another repository,
website, package manager or app store, no shipping it inside another product, and no selling it or
charging for access to it. Modified copies stay private too.

That's the whole agreement — the full text is in [LICENSE](LICENSE). If you want to redistribute or
bundle it, open an issue and ask first.

---

<p align="center"><sub>Made for people whose Desktop is a to-do list.</sub></p>

<p align="center"><sub>Built with <a href="https://freebuff.com/?ref=ref-d2668242-e8dc-4a64-9b1d-12246cdd8f1d&via=rewards_link">Freebuff</a> — the coding agent it was written with.</sub></p>
