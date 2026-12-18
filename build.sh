#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")"
folder="${1:-build}"
mkdir -p "$folder" .module-cache
folder="$(cd "$folder" && pwd)"
if [[ -e "$folder/Pelagic.app" ]]; then
  echo "Please choose a fresh build folder. Pelagic.app already exists in $folder." >&2
  exit 1
fi
# Sign on local storage before copying to a possibly cloud-managed folder.
stage="$(mktemp -d "${TMPDIR:-/tmp}/pelagic-build.XXXXXXXX")"
dest="$stage/Pelagic.app"
mkdir -p "$dest/Contents/MacOS" "$dest/Contents/Resources"
cp -X Info.plist "$dest/Contents/"
cp -RX Resources/ "$dest/Contents/Resources/"
cp -X Menu.pdf Pelagic.icns "$dest/Contents/Resources/"
args=()
if [[ "${2:-}" = "check" ]]; then
  plutil -replace CFBundleIdentifier -string local.pelagic.wallpaper.check "$dest/Contents/Info.plist"
  args=(-D VERIFY Checks.swift CameraChecks.swift)
fi
xcrun swiftc -swift-version 5 -module-cache-path "$PWD/.module-cache" -O -target "$(uname -m)-apple-macosx13.0" \
  main.swift Desktop.swift Controller.swift Audio.swift Panel.swift "${args[@]}" -o "$dest/Contents/MacOS/Pelagic"
plutil -lint "$dest/Contents/Info.plist"
codesign --force --sign - --options runtime --timestamp=none "$dest"
codesign --verify --deep --strict --verbose=2 "$dest"
ditto -c -k --keepParent --norsrc --noextattr "$dest" "$folder/Pelagic-macOS.zip"
mv "$dest" "$folder/Pelagic.app"
rmdir "$stage"
echo "Built $folder/Pelagic.app and $folder/Pelagic-macOS.zip"
