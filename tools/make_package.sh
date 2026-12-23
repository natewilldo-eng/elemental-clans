#!/usr/bin/env bash
# Makes the Windows test package: a folder and a zip that run on a PC without Godot.
#
#   GODOT=/path/to/Godot_v4.4.1-stable_win64.exe tools/make_package.sh [output folder]
#
# The game's files go into Haven.pck (export_presets.cfg says which: never config/, so never an API key).
# Haven.exe is the Godot program itself, which runs the .pck beside it. That needs no export templates; with
# them installed a smaller release build could be made instead (Project > Export).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT:?Set GODOT to Godot_v4.4.1-stable_win64.exe}"
version="$(git rev-parse --short HEAD)"
build="${BUILD:-$(git rev-list --count HEAD)}"  # (goes up with every commit: which package is the newer one, S5-37)
key="${UPDATE_KEY:-config/update_signing.key}"  # signs it, so guests take it as an update (tools/sign_update.gd)
[ -s "$key" ] || { echo "No signing key at $key (set UPDATE_KEY)"; exit 1; }
trap 'rm -f data/build.json' EXIT
printf '{"build": %s, "version": "%s"}\n' "$build" "$version" > data/build.json
out="${1:-build}"
dir="$out/Haven"
if [ -e "$dir" ] && [ ! -e "$dir/Haven.pck" ]; then echo "$dir exists and is not a package: not touching it"; exit 1; fi
rm -rf "$dir"
mkdir -p "$dir"
touch "$out/.gdignore"
"$GODOT" --headless --path . --export-pack "Windows Desktop" "$(cygpath -am "$dir/Haven.pck" 2>/dev/null || echo "$PWD/$dir/Haven.pck")" < /dev/null
[ -s "$dir/Haven.pck" ] || { echo "No Haven.pck was made"; exit 1; }
if grep -aq "PRIVATE KEY-----" "$dir/Haven.pck"; then echo "The package holds a private key: stopping"; rm -rf "$dir"; exit 1; fi
if grep -aqE "secrets\.cfg($|[^.a-z])" "$dir/Haven.pck" && grep -aqE "AIza[0-9A-Za-z_-]{30}" "$dir/Haven.pck"; then echo "The package holds an API key: stopping"; rm -rf "$dir"; exit 1; fi
"$GODOT" --headless --path . -s tools/sign_update.gd -- --key="$(cygpath -am "$key" 2>/dev/null || echo "$key")" --pack="$(cygpath -am "$dir/Haven.pck" 2>/dev/null || echo "$PWD/$dir/Haven.pck")" \
	--build="$build" --version="$version" --out="$(cygpath -am "$dir/Haven.update.json" 2>/dev/null || echo "$PWD/$dir/Haven.update.json")" < /dev/null
[ -s "$dir/Haven.update.json" ] || { echo "The package was not signed"; exit 1; }
# What a copy hosting from the project hands to guests with an older package.
mkdir -p "$out/updates"
cp "$dir/Haven.pck" "$dir/Haven.update.json" "$out/updates/"
cp "${GODOT/_console/}" "$dir/Haven.exe"  # (the one without a console window)
cp addons/zylann.voxel/bin/libvoxel.windows.editor.x86_64.dll "$dir/"
sed "s/{VERSION}/$version/; s/\r*$/\r/" tools/PLAY_TOGETHER.txt > "$dir/HOW TO PLAY TOGETHER.txt"
printf '@echo off\r\nrem The same game with the other graphics mode, for PCs where it freezes.\r\nstart "" "%%~dp0Haven.exe" --rendering-driver vulkan\r\n' > "$dir/Start Haven (Vulkan).bat"
mkdir -p "$dir/licenses"
cp addons/zylann.voxel/LICENSE.md "$dir/licenses/Voxel Tools LICENSE.txt"
"$GODOT" --headless --path . -s tools/engine_license.gd < /dev/null | sed -n '/^BEGIN LICENSE/,/^END LICENSE/p' | sed '1d;$d' > "$dir/licenses/Godot Engine LICENSE.txt"
echo "Made $dir (version $version, build $build)"
