#!/bin/sh
# Pre-rendered pitched copies of short effects (AVAudioPlayer.rate changes speed, not pitch):
# sfx_<name>_p<semitones>.caf, made with asetrate (pitch and speed together, like a real instrument).
# Usage: sh tools/pitch_sfx.sh
set -e
cd "$(dirname "$0")/../HushHoard/Resources/Audio"
mk() { # name, semitones...
  n=$1; shift
  for st in "$@"; do
    r=$(python3 -c "print(round(44100*2**($st/12)))")
    ffmpeg -loglevel error -y -i "$n.caf" -af "asetrate=$r,aresample=44100" -c:a pcm_s16le "${n}_p$st.caf"
  done
}
mk sfx_sparkle 1 2 3 4 5 6 7 8 9 10 11 12
mk sfx_coin 1 2 3 4 5 6 7
mk sfx_thud 6
mk sfx_dig_reveal 1 2 3
mk sfx_card_flip 1 2 3
