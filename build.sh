#!/bin/sh
set -e
v=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' info.json)
d=dist/ore-mover_$v
rm -rf dist && mkdir -p "$d"
cp -r info.json data.lua data-final-fixes.lua settings.lua control.lua locale "$d"/
(cd dist && zip -qr "ore-mover_$v.zip" "ore-mover_$v")
rm -rf "$d"
echo "dist/ore-mover_$v.zip"
