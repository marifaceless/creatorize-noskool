#!/bin/bash
# One-line install of the newest Creatorize Suite no-Skool build (macOS, Apple Silicon or Intel).
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/marifaceless/creatorize-noskool/main/get.sh)
#
# Uses nothing but tools every Mac has: curl, sed, tr, shasum, ditto, bash.
# No Python, no Xcode Command Line Tools, no Homebrew, no GitHub account.

set -uo pipefail
REPO="marifaceless/creatorize-noskool"
red=$(printf '\033[31m'); dim=$(printf '\033[2m'); off=$(printf '\033[0m')

die() { printf '\n%sStopped:%s %s\n' "$red" "$off" "$1"; exit 1; }
say() { printf '%s\n' "$1"; }

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    say ''
    say 'Windows: paste this into PowerShell (Start menu > "powershell"), not this:'
    say ''
    say "  irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex"
    say ''
    say 'Or download Creatorize-Suite-Setup-*.exe from the release page and run it'
    say "(Windows may warn it is unsigned: More info > Run anyway)."
    exit 0 ;;
  Darwin) ;;
  *)
    say ''
    say 'Creatorize Suite ships for macOS and Windows only, so there is nothing to install here.'
    say ''
    exit 0 ;;
esac

case "$(uname -m)" in
  arm64|aarch64) ARCH=arm64 ;;
  x86_64|amd64) ARCH=x64 ;;
  *) die "unknown Mac CPU: $(uname -m)" ;;
esac
[ "$(/usr/bin/sw_vers -productVersion | cut -d. -f1)" -ge 12 ] || die "macOS 12 (Monterey) or newer is needed."

say 'Looking up the newest build ...'
TAG=""
LATEST=$(/usr/bin/curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest" 2>/dev/null) || LATEST=""
case "$LATEST" in
  */releases/tag/*) TAG="${LATEST##*/tag/}" ;;
esac
[ -n "$TAG" ] || die "could not reach GitHub. Check the connection, then run this again."
VER="${TAG#v}"
say "newest build: $TAG ($ARCH)"

BASE="https://github.com/$REPO/releases/download/$TAG"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
/usr/bin/curl -fL --retry 3 -o "$TMP/m.json" "$BASE/update-manifest.json" 2>/dev/null || die "the release list did not download."
MANIFEST_VERSION=$(/usr/bin/tr -d ' \n\r\t' < "$TMP/m.json" | /usr/bin/sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
[ "$MANIFEST_VERSION" = "$VER" ] || die "the release list is for $MANIFEST_VERSION, expected $VER. Try again in a minute."

# the release list is small JSON; pull one asset's size and sha256 out of it with sed only
flat=$(/usr/bin/tr -d ' \n\r\t' < "$TMP/m.json" | /usr/bin/tr '}' '\n')
NAME=""
for candidate in "Creatorize-Suite-$VER-mac-$ARCH.zip"; do
  if printf '%s\n' "$flat" | /usr/bin/grep -Fq "\"$candidate\""; then NAME="$candidate"; fi
done
[ -n "$NAME" ] || die "this release has no $ARCH build (only another Mac kind?). Tell whoever gave you this."

entry=$(printf '%s\n' "$flat" | /usr/bin/grep -F "\"$NAME\"")
WANT=$(printf '%s\n' "$entry" | /usr/bin/sed -n 's/.*"sha256":"\([0-9a-fA-F]*\)".*/\1/p')
BYTES=$(printf '%s\n' "$entry" | /usr/bin/sed -n 's/.*"size":\([0-9]*\).*/\1/p')
[ -n "$WANT" ] || die "the release list has no checksum for $NAME."
MB=$(( ${BYTES:-0} / 1000000 ))

say "downloading $NAME (about $MB MB) ..."
/usr/bin/curl -fL --progress-bar --retry 4 --retry-all-errors -o "$TMP/a.zip" "$BASE/$NAME" || die "the download failed. Run this again."

HAVE=$(/usr/bin/shasum -a 256 "$TMP/a.zip" | cut -d' ' -f1)
[ "$HAVE" = "$WANT" ] || die "the download does not match its checksum. Run this again (a proxy or antivirus can do this)."
say "checksum ok"

/usr/bin/ditto -x -k "$TMP/a.zip" "$TMP/x" || die "the download could not be unpacked."
[ -d "$TMP/x/Creatorize Suite.app" ] || die "the download does not contain the app (report it)."

/usr/bin/curl -fsSL -o "$TMP/i.command" "https://raw.githubusercontent.com/$REPO/main/installer/Install%20Creatorize%20Suite.command" || die "the installer did not download."
/bin/bash -n "$TMP/i.command" || die "the installer is unreadable (report it)."
CZ_NO_PAUSE=${CZ_NO_PAUSE:-} CZ_APP_SRC="$TMP/x/Creatorize Suite.app" /bin/bash "$TMP/i.command"
