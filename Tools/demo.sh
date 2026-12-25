#!/bin/bash
# A made-up Download folder for `make test` and `make preview`. Needs ffmpeg (brew install ffmpeg).
set -e
command -v ffmpeg >/dev/null || { echo "ffmpeg is missing: brew install ffmpeg"; exit 1; }
D=/private/tmp/sweep-demo/Download
rm -rf /private/tmp/sweep-demo; mkdir -p "$D"; cd "$D"

ff() { ffmpeg -nostdin -loglevel error -y "$@"; }
noise() { dd if=/dev/urandom of="$1" bs=1m count="$2" 2>/dev/null; }
video() { ff -f lavfi -i "gradients=s=1280x720:c0=$2:c1=$3:c2=$4:nb_colors=3:d=$5:seed=$6" -vf noise=alls=30:allf=t \
  -c:v libx264 -preset ultrafast -b:v "$7" -pix_fmt yuv420p "$1"; }
picture() { ff -f lavfi -i "gradients=s=$2:nb_colors=$3:seed=$4:d=1" -frames:v 1 -q:v 4 "$1"; }

video intervista-studio-cam-A.mp4 0x23344f 0xe9825a 0xf9d59a 8 1 60M &
video riprese-evento-completo.mp4 0x51407c 0xe87f86 0xfbd7a6 6 2 60M &
video lancio-giorno-1.mov 0x17414a 0x5aa79a 0xeadfae 5 3 50M &
video intervista-cliente-cam-B.mp4 0x1f3b63 0x6f9fd0 0xf3e2c4 4 4 40M &
wait
cp lancio-giorno-1.mov "lancio-giorno-1 (1).mov"
for i in 1 2 3 4 5 6 7 8; do picture "ritratto-team-0$i.png" 1600x1100 4 $((i + 20)) & done; wait
for i in 01 02 03 04 05 06 07 08 09 10; do picture "miniatura-$i.jpg" 500x300 2 $((10#$i + 40)) & done; wait
ff -f lavfi -i "anoisesrc=d=60:c=pink" -ar 48000 ambient-loop-notte.wav
ff -f lavfi -i "sine=d=20" voce-prova-02.wav
ff -f lavfi -i "sine=440:d=30" traccia-04.mp3
for n in catalogo-carta-2026 contratto-affitto scheda-prodotto-04; do sips -s format pdf ritratto-team-01.png --out "$n.pdf" >/dev/null; done
printf 'Appunti di prova\n' > note.txt
printf '{"a":1}' > configurazione-04.json

# Folders, and an archive that was already opened
mkdir -p "Materiali evento Milano/foto" "Font progetto" texture-pack-vol2
cp intervista-cliente-cam-B.mp4 "Materiali evento Milano/apertura.mp4"
cp ritratto-team-0[1-4].png "Materiali evento Milano/foto/"
cp catalogo-carta-2026.pdf ambient-loop-notte.wav "Materiali evento Milano/"
cp ritratto-team-0[5-8].png texture-pack-vol2/; noise texture-pack-vol2/grana.raw 2
zip -qr texture-pack-vol2.zip texture-pack-vol2
cp note.txt "Font progetto/licenza.txt"; noise "Font progetto/Titoli.otf" 3

# The installer of an app you have, and of one you do not
app=$(ls /Applications | sed -n 's/\.app$//p' | grep -E '^[A-Za-z]{5,}$' | head -1)
noise "${app:-Safari}-3.2.dmg" 9; noise Rinomina-tool-2.1.dmg 5
echo "OK  $D"
