#!/bin/bash
# Optional local build with Xcode or its Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/FolderHue-build.XXXXXXXX")
if [[ "${1:-}" = "--test" ]]; then
    xcrun clang -std=c11 -O2 Artwork.c ArtworkTests.c -o "$work/artwork-tests"
    "$work/artwork-tests"
    xcrun clang -O2 -fobjc-arc -fblocks -framework Cocoa -mmacosx-version-min=11.0 Smoke.m FolderStore.m Artwork.c -o "$work/test"
    "$work/test"
    exit 0
fi
app="$work/FolderHue.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
for path in "../FolderHue.app" "/Applications/FolderHue.app" "$HOME/Applications/FolderHue.app"; do
    if [[ -f "$path/Contents/Resources/FolderHue.icns" ]]; then
        cp "$path/Contents/Resources/FolderHue.icns" "$app/Contents/Resources/"
        break
    fi
done
xcrun clang -arch "$(uname -m)" -mmacosx-version-min=11.0 -O2 -fobjc-arc -fblocks -framework Cocoa \
    main.m Controls.m FolderStore.m Artwork.c -o "$app/Contents/MacOS/FolderHue"
/usr/bin/codesign -s - --force "$app"
/usr/bin/codesign --verify --strict --verbose=2 "$app"
dest="$(mktemp -d "$HOME/FolderHue-Local.XXXXXXXX")"
mv "$app" "$dest/FolderHue.app"
printf 'Local build saved to %s\n' "$dest/FolderHue.app"
/usr/bin/open -R "$dest/FolderHue.app"
