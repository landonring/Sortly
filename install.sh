#!/usr/bin/env bash
# Mac Organizer installer / updater / uninstaller.
#
#   curl -fsSL https://your-host/install.sh | bash
#   bash install.sh ./MacOrganizer-1.1.0.zip
#   bash install.sh --uninstall
#
# Files fetched with curl carry no quarantine flag, so Gatekeeper doesn't block the
# app. That is the whole trick — and the reason this project ships no .dmg.
set -euo pipefail

SCRIPT_VERSION="1.1.0"
APP_NAME="Mac Organizer"
EXECUTABLE="MacOrganizer"
BUNDLE_ID="com.landonring.macorganizer"
VERSION="${MACORGANIZER_VERSION:-1.1.0}"
DEFAULT_BASE_URL="https://github.com/landonring/Mac-Organizer/releases/latest/download"
BASE_URL="${MACORGANIZER_BASE_URL:-$DEFAULT_BASE_URL}"

PREFIX=""
DO_LAUNCH=1
DO_UNINSTALL=0
DO_PURGE=0
SKIP_CHECKSUM=0
EXPECTED_SHA=""
SOURCE_ARG=""

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
Mac Organizer installer $SCRIPT_VERSION

Usage: install.sh [options] [path-or-url]

  (no argument)        download from the latest GitHub release
  ./file.zip           install from a local package
  https://…            install from an explicit URL

Options:
  --prefix DIR         install into DIR (default: /Applications, or ~/Applications)
  --uninstall          remove the app and its login item
  --purge              with --uninstall, also delete saved rules and history
  --no-launch          install without opening the app
  --skip-checksum      install a download without verifying its SHA-256
  --checksum SHA256    verify the download against this hash
  -h, --help           show this help
  --version            show versions

Environment:
  MACORGANIZER_BASE_URL   download folder holding MacOrganizer-$VERSION.zip + SHA256SUMS
                          (default: $DEFAULT_BASE_URL)
  MACORGANIZER_VERSION    version to fetch (default $VERSION)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix)        PREFIX="${2:-}"; [[ -n "$PREFIX" ]] || die "--prefix needs a directory"; shift 2 ;;
    --uninstall)     DO_UNINSTALL=1; shift ;;
    --purge)         DO_PURGE=1; shift ;;
    --no-launch)     DO_LAUNCH=0; shift ;;
    --skip-checksum) SKIP_CHECKSUM=1; shift ;;
    --checksum)      EXPECTED_SHA="${2:-}"; [[ -n "$EXPECTED_SHA" ]] || die "--checksum needs a hash"; shift 2 ;;
    -h|--help)       usage; exit 0 ;;
    --version)       echo "install.sh $SCRIPT_VERSION"; exit 0 ;;
    -*)              die "unknown option: $1" ;;
    *)               SOURCE_ARG="$1"; shift ;;
  esac
done

[[ "$(uname -s)" == "Darwin" ]] || die "Mac Organizer only runs on macOS."

ARCH="$(uname -m)"
case "$ARCH" in
  arm64|x86_64) info "macOS $(sw_vers -productVersion) on $ARCH" ;;
  *) warn "untested architecture: $ARCH" ;;
esac

if [[ -z "$PREFIX" ]]; then
  if [[ -w "/Applications" ]]; then
    PREFIX="/Applications"
  else
    PREFIX="$HOME/Applications"
  fi
fi
DEST="$PREFIX/$APP_NAME.app"

quit_running() {
  osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x "$EXECUTABLE" >/dev/null 2>&1 || return 0
    sleep 0.3
  done
  pkill -x "$EXECUTABLE" >/dev/null 2>&1 || true
}

remove_login_item() {
  local plist="$HOME/Library/LaunchAgents/$BUNDLE_ID.loginitem.plist"
  [[ -f "$plist" ]] && rm -f "$plist" && info "Removed login item"
  return 0
}

# ---------------------------------------------------------------- uninstall
if [[ "$DO_UNINSTALL" -eq 1 ]]; then
  info "Uninstalling $APP_NAME"
  quit_running
  if [[ -d "$DEST" ]]; then
    rm -rf "$DEST"
    info "Removed $DEST"
  else
    warn "Nothing installed at $DEST"
  fi
  remove_login_item
  if [[ "$DO_PURGE" -eq 1 ]]; then
    rm -rf "$HOME/Library/Application Support/Mac Organizer"
    info "Deleted saved rules and history"
  else
    info "Saved rules kept in ~/Library/Application Support/Mac Organizer"
  fi
  exit 0
fi

# ---------------------------------------------------------------- source
TMP="$(mktemp -d "${TMPDIR:-/tmp}/macorganizer.XXXXXX")"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT

PKG=""
ZIP_URL=""

if [[ -n "$SOURCE_ARG" ]]; then
  case "$SOURCE_ARG" in
    http://*|https://*)
      ZIP_URL="$SOURCE_ARG"
      ;;
    *)
      [[ -f "$SOURCE_ARG" ]] || die "No such file: $SOURCE_ARG"
      PKG="$(cd "$(dirname "$SOURCE_ARG")" && pwd)/$(basename "$SOURCE_ARG")"
      ;;
  esac
elif [[ -n "$BASE_URL" ]]; then
  ZIP_URL="${BASE_URL%/}/MacOrganizer-$VERSION.zip"
else
  die "No download source. Pass a local .zip path, a URL, or set MACORGANIZER_BASE_URL."
fi

if [[ -z "$PKG" ]]; then
  FILENAME="$(basename "${ZIP_URL%%\?*}")"
  [[ -n "$FILENAME" ]] || FILENAME="MacOrganizer-$VERSION.zip"
  PKG="$TMP/$FILENAME"
  info "Downloading $ZIP_URL"
  curl -fL --retry 3 --progress-bar -o "$PKG" "$ZIP_URL" || die "Download failed."

  if [[ "$SKIP_CHECKSUM" -eq 0 ]]; then
    SUMS_NAME="SHA256SUMS"
    SUMS_URL="$(dirname "$ZIP_URL")/$SUMS_NAME"
    if curl -fsL -o "$TMP/SHA256SUMS" "$SUMS_URL" 2>/dev/null; then
      EXPECTED_SHA="$(awk -v f="$FILENAME" '$2 == f || $2 == "*" f { print $1; exit }' "$TMP/SHA256SUMS")"
      [[ -n "$EXPECTED_SHA" ]] || die "SHA256SUMS has no entry for $FILENAME — refusing to install."
    elif [[ -z "$EXPECTED_SHA" ]]; then
      warn "No SHA256SUMS published next to the download."
      warn "Install anyway with --checksum <sha256>, or --skip-checksum to skip verification."
      die "Refusing to install an unverified download."
    fi
  fi

  if [[ -n "$EXPECTED_SHA" ]]; then
    ACTUAL_SHA="$(shasum -a 256 "$PKG" | awk '{ print $1 }')"
    [[ "$ACTUAL_SHA" == "$EXPECTED_SHA" ]] || die "Checksum mismatch — the download is corrupt or tampered with."
    info "Checksum verified"
  fi
fi

# ---------------------------------------------------------------- unpack
APP_SRC=""
case "$PKG" in
  *.zip)
    mkdir -p "$TMP/unpacked"
    ditto -x -k "$PKG" "$TMP/unpacked" || die "Could not unzip the package."
    APP_SRC="$TMP/unpacked/$APP_NAME.app"
    ;;
  *)
    die "Unsupported package: $(basename "$PKG") (expected .zip — this project ships no .dmg)"
    ;;
esac

[[ -d "$APP_SRC" ]] || die "The package did not contain $APP_NAME.app"

# ---------------------------------------------------------------- install
mkdir -p "$PREFIX" || die "Can't create $PREFIX"
info "Installing to $DEST"
quit_running
rm -rf "$DEST"
ditto "$APP_SRC" "$DEST" || die "Copy failed."
xattr -dr com.apple.quarantine "$DEST" >/dev/null 2>&1 || true

if codesign --verify --deep --strict "$DEST" >/dev/null 2>&1; then
  info "Code signature verified"
else
  warn "Signature check failed — the app may still open, but the download could be damaged."
fi

INSTALLED_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist" 2>/dev/null || echo unknown)"
INSTALLED_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$DEST/Contents/Info.plist" 2>/dev/null || echo unknown)"

if [[ "$DO_LAUNCH" -eq 1 ]]; then
  open "$DEST"
  info "Launched $APP_NAME"
fi

SELF_URL="${BASE_URL%/}/install.sh"
cat <<EOF

  $APP_NAME $INSTALLED_VERSION ($INSTALLED_BUILD) is installed.

  Location   $DEST
  Rules      ~/Library/Application Support/Mac Organizer

  It lives in the menu bar. The first time a rule points at your Desktop or
  Downloads, macOS asks for permission — allow it.

  Update     curl -fsSL $SELF_URL | bash
  Uninstall  curl -fsSL $SELF_URL | bash -s -- --uninstall
EOF
