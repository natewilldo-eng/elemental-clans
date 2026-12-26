#!/usr/bin/env bash
# Makes the Mac test package, build/Haven-Mac-test.zip: Haven.app for Macs with Apple and Intel chips. Runs on Windows too.
#
#   GODOT=/path/to/Godot_v4.4.1-stable_win64_console.exe tools/make_mac_package.sh [output folder]
#
# Needs Godot's export templates for 4.4.1 (Editor > Manage Export Templates). It is signed "ad hoc" only: macOS asks before it
# opens it the first time (tools/PLAY_ON_MAC.txt). It is made from the last commit, in a copy of the project: Macs need
# a setting in project.godot that the Windows game does without.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT:?Set GODOT to the Godot 4.4.1 program}"
templates="${TEMPLATES:-$(cygpath -u "${APPDATA:-}" 2>/dev/null || echo "$HOME/.local/share")/Godot/export_templates/4.4.1.stable}"
[ -s "$templates/macos.zip" ] || { echo "No Mac export template at $templates/macos.zip"; exit 1; }
version="$(git rev-parse --short HEAD)"
build="${BUILD:-$(git rev-list --count HEAD)}"
out="$(mkdir -p "${1:-build}" && cd "${1:-build}" && pwd)"
touch "$out/.gdignore"
work="$(mktemp -d)"
trap '[ -n "${KEEP_LOGS:-}" ] && cp "$work"/*.log "$KEEP_LOGS"/; rm -rf "$work"' EXIT
native() { cygpath -am "$1" 2>/dev/null || echo "$1"; }
git archive HEAD | tar -x -C "$work"
[ -d .godot ] && cp -r .godot "$work/.godot"  # (what is imported already need not be again)
# (As a plain library: Godot cannot sign it in the bare framework folder it comes in, and Macs do not run what is not signed.)
lib=addons/zylann.voxel/bin/libvoxel.macos.template_release.universal
cp "$work/$lib.framework/$(basename "$lib")" "$work/$lib.dylib"
sed -i "s#^macos.release = .*#macos.release = \"./bin/$(basename "$lib").dylib\"#" "$work/addons/zylann.voxel/voxel.gdextension"
printf '{"build": %s, "version": "%s"}\n' "$build" "$version" > "$work/data/build.json"
sed -i 's/^\[rendering\]\r*$/[rendering]\n\ntextures\/vram_compression\/import_etc2_astc=true/' "$work/project.godot"
grep -q import_etc2_astc "$work/project.godot" || { echo "Could not set up the copy"; exit 1; }
"$GODOT" --headless --path "$(native "$work")" --import < /dev/null > "$work/import.log" 2>&1 || echo "(Godot stopped with an error after importing: going on, the package is checked below)"
zip="$work/Haven-Mac-test.zip"
"$GODOT" --headless --path "$(native "$work")" --export-release "macOS" "$(native "$zip")" < /dev/null > "$work/export.log" 2>&1 || true
[ -s "$zip" ] || { grep -v "^ *at:" "$work/export.log" | grep -A8 ERROR | head -30; echo "No package was made"; exit 1; }
if grep -q "CodeSign failed" "$work/export.log"; then echo "The app could not be signed: Macs would not open it"; grep -i "codesign\|Code Signing" "$work/export.log"; exit 1; fi
# Look inside before anybody else does.
mkdir "$work/look"
if [ -x /c/Windows/System32/tar.exe ]; then /c/Windows/System32/tar.exe -xf "$(native "$zip")" -C "$(native "$work/look")"; else unzip -q "$zip" -d "$work/look"; fi
pack="$(find "$work/look" -name "*.pck" | head -1)"
[ -s "$pack" ] || { echo "There is no game in the package"; exit 1; }
[ -n "$(find "$work/look" -name "libvoxel.macos*" -type f)" ] || { echo "The voxel library is missing from the package"; exit 1; }
if grep -aq "PRIVATE KEY-----" "$pack"; then echo "The package holds a private key: stopping"; exit 1; fi
if grep -aqE "AIza[0-9A-Za-z_-]{30}" "$pack"; then echo "The package holds an API key: stopping"; exit 1; fi
if find "$work/look" -name "secrets*" -o -name "*.key" | grep -q .; then echo "The package holds a secret file: stopping"; exit 1; fi
mv "$zip" "$out/Haven-Mac-test.zip"
sed "s/{VERSION}/$version/" tools/PLAY_ON_MAC.txt > "$out/HOW TO PLAY ON A MAC.txt"
echo "Made $out/Haven-Mac-test.zip (version $version, build $build)"
