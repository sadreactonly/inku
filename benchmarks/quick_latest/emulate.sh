#!/bin/sh
# Run the packaged launcher with its actual ARM binaries in a private tmpfs.
set -eu
cd "$(dirname "$0")/../.."
case ${1:-} in
    --memory) name=QuickMemory; folder=quick-memory ;;
    --idle) name=QuickIdle; folder=quick-idle ;;
    --simd) name=QuickSIMD; folder=quick-simd ;;
    '') name=QuickLatest; folder=quick-latest ;;
    *) echo 'Usage: emulate.sh [--simd|--idle|--memory]' >&2; exit 1 ;;
esac
pkg=$(mktemp -d "$PWD/build/$folder/check.XXXXXX")
trap 'rm -rf "$pkg"' EXIT
unzip -q "build/$name.zip" -d "$pkg"
docker run -e folder="$folder" -e name="$name" -v "$PWD/build/$folder:/results" --rm --network none --tmpfs /tmp:exec,size=96m -v "$pkg:/pkg:ro" flutter-probe-cross sh -ec '
mkdir -p /mnt/us
cp -R "/pkg/$folder" /mnt/us/
cd "/mnt/us/$folder"
# QEMU user mode requires explicitly invoking the ARM interpreter for exec.
sed -e "s/unset BENCH_DRY/export BENCH_DRY=1; unset/" \
    -e "s|\./start |qemu-arm -L /usr/arm-linux-gnueabihf |" \
    -e "s|    sleep 1|    :|" "/pkg/documents/$name.sh" >/run.sh
cat >/check <<EOF
if [ "\$kind" = reader ]; then
  for n in 12 14 16 18; do cmp page0.pgm page\$n.pgm; done
  for n in 1 13 15 17 19; do if cmp -s page0.pgm page\$n.pgm; then exit 1; fi; done
  cp page0.pgm /results/\$app.pgm
  if [ "\$app" = native ]; then
    mkdir /frames
    mv page*.pgm /frames/
  else
    if [ "\$app" = latest ]; then
      for file in page*.pgm; do cmp "\$file" "/frames/\$file"; done
    fi
    rm page*.pgm
  fi
fi
EOF
sed -i "/cat run.log$/r /check" /run.sh
sh /run.sh || { tail -20 result-*.txt; exit 1; }
grep -E "^(combined |glyph_cache|PASS|Exit code)" result-*.txt
grep -q "^PASS: eight runs" result-*.txt
'
