#!/bin/sh
# Packs a version: sh release.sh 16.13 <folder for the zips>
# Writes the number into project.godot, from where the window title and the start screen get it,
# exports the game for Windows and zips the game and the source. Import first if files are new.
set -e
[ $# -eq 2 ] || { echo "Usage: sh release.sh <version> <folder>"; exit 1; }
case "$1" in *[!0-9.]*|"") echo "The version is only a number, like 16.13"; exit 1;; esac
cd "$(dirname "$0")"
mkdir -p "$2" build
out=$(cd "$2" && pwd)
name=Voidwright-v$1
for kind in source windows; do
	[ ! -e "$out/$name-$kind.zip" ] || { echo "$out/$name-$kind.zip is already there"; exit 1; }
done
sed -i "s/^config\/version=.*/config\/version=\"$1\"/" project.godot
grep -q "^config/version=\"$1\"$" project.godot
godot --headless --path . --export-release Windows build/Voidwright.exe
work=$(mktemp -d)
mkdir "$work/Voidwright" "$work/voidwright-source"
cp build/Voidwright.exe CREDITS.md "$work/Voidwright/"
tar c --exclude=./.git --exclude=./.godot --exclude=./build . | tar x -C "$work/voidwright-source"
(cd "$work" && zip -qr windows.zip Voidwright)
mkdir "$work/source"
mv "$work/voidwright-source" "$work/source/voidwright"
(cd "$work/source" && zip -qr ../source.zip voidwright)
cp "$work/windows.zip" "$out/$name-windows.zip"
cp "$work/source.zip" "$out/$name-source.zip"
rm -r "$work"
echo "$name is in $out"
