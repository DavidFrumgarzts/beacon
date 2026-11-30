#!/bin/sh
# Copies the intro's picture layers (docs/design/onboarding-figures/layers/*.png, 960 x 660, transparent)
# into the iOS asset catalog, as intro_<screen>_<layer>. Run from anywhere after the pictures change:
#   sh ios/scripts/sync-intro.sh
# The family screen has no traveler layer (that file is empty), so it is left out.
# "Where are you staying?" is one whole picture (full_scenes/onb-5-stay.png), copied in as intro_5_stay.
# BeaconTests/IntroPagesTests.swift fails if the copies here fall behind the originals.
set -e
cd "$(dirname "$0")/.."
ASSETS="Beacon/Assets.xcassets"
for art in 1-walk 2-nosignal 3-people 4-sos; do
  for layer in objects people traveler; do
    [ "$art-$layer" = "3-people-traveler" ] && continue
    file="onb-$art-$layer.png"
    dir="$ASSETS/intro_$(echo "$art" | tr - _)_$layer.imageset"
    mkdir -p "$dir"
    cp "../docs/design/onboarding-figures/layers/$file" "$dir/$file"
    printf '{\n  "images" : [ { "filename" : "%s", "idiom" : "universal" } ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' "$file" > "$dir/Contents.json"
  done
done
file="onb-5-stay.png"
dir="$ASSETS/intro_5_stay.imageset"
mkdir -p "$dir"
cp "../docs/design/onboarding-figures/full_scenes/$file" "$dir/$file"
printf '{\n  "images" : [ { "filename" : "%s", "idiom" : "universal" } ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' "$file" > "$dir/Contents.json"
echo "Synced intro pictures into $ASSETS"
