#!/bin/sh
set -e
v=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' info.json)
d=dist/ore-mover_$v
rm -rf dist && mkdir -p "$d"
cp -r info.json data.lua data-final-fixes.lua settings.lua control.lua locale graphics "$d"/
if command -v zip >/dev/null 2>&1; then
  (cd dist && zip -qr "ore-mover_$v.zip" "ore-mover_$v")
else
  z=$(command -v 7z || echo "/c/Program Files/7-Zip/7z.exe")
  (cd dist && "$z" a -tzip -bso0 "ore-mover_$v.zip" "ore-mover_$v")
fi
rm -rf "$d"
echo "dist/ore-mover_$v.zip"
