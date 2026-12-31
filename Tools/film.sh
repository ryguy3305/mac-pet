#!/bin/zsh
# Renders the demo film to "build/Mac Pet.mp4" and its first scene to assets/demo.gif. Needs ffmpeg.
set -e
cd "${0:A:h}/.."
mkdir -p build
swiftc -O -swift-version 5 Sources/{PetArt,Pet,Pose,Puppet,Options,Memory}.swift Tools/film.swift -parse-as-library -o build/film
link=$(git remote get-url origin | sed -E 's#^(git@|https://)##; s#:#/#; s#\.git$##')
raw=(-f rawvideo -pix_fmt bgra -s 1440x1080 -r 60 -i -)
build/film - "$link" | ffmpeg -v error -y $raw -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" \
  -c:v libx264 -preset medium -crf 16 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -movflags +faststart "build/Mac Pet.mp4"
ffmpeg -v error -y -t 8.4 -i "build/Mac Pet.mp4" -vf "fps=20,scale=800:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" assets/demo.gif
rm build/film
