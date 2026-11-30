#!/bin/sh
# Copies the intro's picture layers (docs/design/onboarding-figures/layers/*.png, 960 x 660, transparent)
# into the iOS asset catalog, as intro_<screen>_<layer>. Run from anywhere after the pictures change:
#   sh ios/scripts/sync-intro.sh
# The family screen has no traveler layer (that file is empty), so it is left out.
# The setup screens after the intro are one whole picture each (full_scenes/): "Where are you staying?" is
# intro_5_stay, her people is intro_6_family, "Getting <city> ready" is intro_7_city.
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
for scene in 5-stay 6-family 7-city; do
  file="onb-$scene.png"
  dir="$ASSETS/intro_$(echo "$scene" | tr - _).imageset"
  mkdir -p "$dir"
  cp "../docs/design/onboarding-figures/full_scenes/$file" "$dir/$file"
  printf '{\n  "images" : [ { "filename" : "%s", "idiom" : "universal" } ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' "$file" > "$dir/Contents.json"
done
echo "Synced intro pictures into $ASSETS"
