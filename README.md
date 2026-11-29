# Mac Organizer

A borderless menu-bar app for macOS that moves files for you. Write a rule —
*“when a file ending in `.3mf` lands in Desktop, put it in 3D Prints”* — and from
then on it just happens.

Native Swift + SwiftUI. No dependencies, no sandbox, no telemetry.

---

## Install

### One line (recommended)

```bash
curl -fsSL https://github.com/landonring/Mac-Organizer/releases/latest/download/install.sh | bash
```

The script downloads `MacOrganizer-<version>.zip` and `SHA256SUMS` from the same
release, verifies the hash, installs into `/Applications` and launches it.
Re-running the same command updates the app. Override the source with
`MACORGANIZER_BASE_URL` if you mirror the files somewhere else.

### From a file you already have

```bash
bash install.sh ~/Downloads/MacOrganizer-1.1.0.zip
bash install.sh ~/Downloads/MacOrganizer-1.1.0.zip --prefix ~/Applications
bash install.sh --uninstall                             # remove the app
bash install.sh --uninstall --purge                     # remove rules and history too
```

### Without the script

```bash
curl -fLO https://github.com/landonring/Mac-Organizer/releases/latest/download/MacOrganizer-1.1.0.zip
ditto -x -k MacOrganizer-1.1.0.zip /tmp/mo && cp -R "/tmp/mo/Mac Organizer.app" /Applications/
xattr -dr com.apple.quarantine "/Applications/Mac Organizer.app"
open -a "Mac Organizer"
```

**Why terminal install works without a paid Apple account:** Gatekeeper vets apps
that arrive with the quarantine flag, and since macOS Sequoia an unnotarized app
can only be opened through System Settings → Privacy & Security → Open Anyway.
`curl` doesn't set that flag, so the app launches normally. Checksums are verified
before anything is installed. Piping a script to `bash` is a trust decision —
read `install.sh` first; it's short.

**There is deliberately no .dmg.** A disk image is opened by double-clicking, and
anything downloaded carries the quarantine flag, so on any Mac but the one that
built it macOS shows “Apple could not verify…”. Notarization (a $99/year account)
is the only thing that removes that wall. The zip + `install.sh` route sidesteps it
completely and works with a free Apple account.

---

## Writing rules

A rule is: **one or more folders to watch → what to match → where to put it.**
Add as many folders as you like to a rule (Desktop *and* Downloads, say) — they all
feed the same destination.

| Match | Example | Notes |
|---|---|---|
| **Ends with** | `3mf, step, stl` | Comma-separate several |
| **Screenshot** | — | Reads the screenshot flag macOS writes to the file, then Spotlight metadata, then names like `Screenshot…`, `Screen Shot…`, `CleanShot…` |
| **Name contains** | `invoice` | Case-insensitive |
| **Regex** | `^IMG_\d+\.jpe?g$` | Matched against the file name |
| **Any file** | — | Everything that lands there |

Options per rule: include subfolders, and what to do when the destination already
has a file with that name — **Keep both** (`model 2.3mf`), **Replace**, or **Skip**.

Rules are evaluated top to bottom; the first match wins. Drag cards in the left
rail to reorder, toggle one off without deleting it, or hit Pause in the header to
stop everything. Double-click the header (or click the green dot) for full screen.
**Activity** shows only the selected rule's moves — with an **All rules** chip when
you want the whole log. It leads with what the app has saved you: files sorted,
bytes moved, and an estimated time saved at four seconds a file — for everything,
or just the selected rule.

**Right-click a rule** for Rename, Turn On/Off, Duplicate, Move Up/Down, Reveal
watched folder, Reveal destination, Clear this rule's activity, and Delete.

**System** shows what the app is using (CPU and memory for the app itself, GPU for
the whole machine — macOS has no per-app GPU figure) and your power source.

**Settings** holds the colors (five presets or your own accent + second color), the
idle timeout, open-at-login, the data folder, and clearing the log. The chosen
colors recolor the window buttons, every icon and badge, the switches, the status
dot and the menu-bar icon. Only failures keep a warning color. The Finder icon is
baked into the build, so it stays as shipped. Pick **Never**
to keep live watching forever, or 1–60 minutes: after that much quiet the app stops
listening for live changes and checks every 90 seconds instead, then wakes straight
back up when something new appears. Full screen squares off the window corners so
it reaches every edge of the display.

## What it will and won't touch

- **Existing files move too.** When you create a rule, point it at a folder, or change
  what it matches, that folder is checked right away and anything already in it that
  matches moves — not just files that arrive later. Files that arrived while the app
  was quit are picked up on the next launch.
- A file is only moved once its size and modification date have stopped changing,
  so a slow copy or download is never yanked out mid-write.
- Hidden files, `.DS_Store` and partial downloads (`.download`, `.crdownload`,
  `.part`, `.tmp`) are ignored.
- Moves made by the app itself are ignored, and a file that would bounce between
  two rules is skipped and logged instead of looping.
- Every move is listed under **Activity** with a one-click **Undo**.

Data lives in `~/Library/Application Support/Mac Organizer/` as plain JSON:
`rules.json`, `activity.json`, and `index.json` (the record of files already seen).

**Permissions:** the app needs access to the folders you point it at. Choosing a
folder through the drop zone or picker grants that access; macOS may still ask for
Desktop, Documents or Downloads the first time — allow it, or add the app under
System Settings → Privacy & Security → Full Disk Access if you watch lots of places.

---

## Build it yourself

Requires Xcode command line tools (Swift 6). macOS 13 or newer runtime.

```bash
./build.sh                 # → dist/Mac Organizer.app + zip + SHA256SUMS
VERSION=1.1.0 ./build.sh   # bump the version
REGEN_ICON=1 ./build.sh    # redraw the icon
```

`build.sh` picks a signing mode automatically:

| Found on your Mac | Result |
|---|---|
| `Developer ID Application` | Hardened runtime, timestamped signature. If `NOTARY_PROFILE` is set it also submits the app to `notarytool` and staples it, so it opens anywhere without a warning. |
| `Apple Development` (free account) | Signed for your Mac and for terminal installs. Free certificates expire after 7 days — the app keeps working, re-run `./build.sh` to re-sign. |
| Nothing | Ad-hoc signed; still runs locally. |

Signing identity matters beyond Gatekeeper: macOS ties folder-access grants and
the login item to the signature, so rebuilding with the same identity keeps your
approvals, while a different one makes the app ask again.

### Notarizing (needs the paid Developer Program)

```bash
xcrun notarytool store-credentials macorganizer \
  --apple-id you@example.com --team-id ABCDE12345 --password app-specific-password

NOTARY_PROFILE=macorganizer ./build.sh
```

The notarization branch is skipped with a message when no Developer ID is present.

---

## Uninstall

```bash
bash install.sh --uninstall          # app + login item
bash install.sh --uninstall --purge  # also deletes saved rules and history
```

Or drag the app to the Trash and remove `~/Library/Application Support/Mac Organizer`.

---

## Troubleshooting

- **“Apple could not verify…”** — the app was copied from a download without
  going through `install.sh`, so it kept its quarantine flag. Run
  `xattr -dr com.apple.quarantine "/Applications/Mac Organizer.app"`, or reinstall
  with the script.
- **Nothing moves** — check the rule is toggled on and both folders are set; the
  header shows how many rules are active and how many folders are watched.
- **A folder stops being watched** — an unplugged drive or a renamed folder. Point
  the rule at the folder again.
- **Launch at login says it needs approval** — System Settings → General → Login
  Items.
