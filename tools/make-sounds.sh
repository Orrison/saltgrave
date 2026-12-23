#!/usr/bin/env bash
# Renders the music and sound effects from tools/sound/sound.blood and compresses them into
# web/sound/. The compressed files are kept in Git, like the icons, so building the game does
# not need ffmpeg. Needs the Blood compiler, Clang and ffmpeg with libmp3lame.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd tools/sound && blood build sound.main -o "$work/sound")
"$work/sound" "$work"
mkdir -p web/sound
rm -f web/sound/*.mp3
for wav in "$work"/*.wav; do
  name=$(basename "$wav" .wav)
  if [[ $name == music ]]; then
    ffmpeg -loglevel error -y -i "$wav" -codec:a libmp3lame -b:a 112k "web/sound/$name.mp3"
  else
    ffmpeg -loglevel error -y -i "$wav" -ac 1 -codec:a libmp3lame -b:a 64k "web/sound/$name.mp3"
  fi
done
ls -l web/sound
