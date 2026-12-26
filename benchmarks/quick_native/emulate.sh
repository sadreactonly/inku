#!/bin/sh
# Run the packaged launcher with its actual ARM binaries in a private tmpfs.
set -eu
cd "$(dirname "$0")/../.."
docker run -v "$PWD/build/quick-native:/results" --rm --network none --tmpfs /tmp:exec,size=96m -v "$PWD/build/quick-native/package:/pkg:ro" flutter-probe-cross sh -ec '
mkdir -p /mnt/us
cp -R /pkg/quick-native /mnt/us/
cd /mnt/us/quick-native
# QEMU user mode requires explicitly invoking the ARM interpreter for exec.
sed -e "s/unset BENCH_DRY/export BENCH_DRY=1; unset/" \
    -e "s|\./start |qemu-arm -L /usr/arm-linux-gnueabihf |" \
    -e "s|    sleep 1|    :|" /pkg/documents/QuickNative.sh >/run.sh
cat >/check <<EOF
if [ "\$kind" = reader ]; then
  for n in 12 14 16 18; do cmp page0.pgm page\$n.pgm; done
  for n in 1 13 15 17 19; do if cmp -s page0.pgm page\$n.pgm; then exit 1; fi; done
  cp page0.pgm /results/\$app.pgm
  if [ "\$app" = native ]; then
    mkdir /frames
    mv page*.pgm /frames/
  else
    if [ "\$app" = freetype ]; then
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
