#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p data Delivery
if [[ ! -f data/cm.osm.pbf ]]; then
  url=$(python3 -c 'import json;print(json.load(open("regions/chiang-mai.json"))["sources"][0]["url"])')
  curl -fL --retry 3 "$url" -o data/country.osm.pbf
  osmium extract --set-bounds -O -s smart -S types=multipolygon,restriction -b 98.92,18.73,99.05,18.85 data/country.osm.pbf -o data/cm.osm.pbf
fi
./teleportos build --config regions/chiang-mai.json --output Delivery/ChiangMai.traverse
osmium cat Tests/Fixture/sample.osm -o Tests/Fixture/sample.osm.pbf -O
./teleportos build --config Tests/Fixture/config.json --output Tests/Fixture/test.traverse
python3 Audit/gates.py
python3 Audit/control.py
swift test -c release
