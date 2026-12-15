"""Generate the compact moat review layer with the associated pedestrian paths."""

import json
from pathlib import Path


def read(path):
    return json.loads(Path(path).read_text())


closed = set(read("regions/moat.json")[0]["ids"])
features = read("Delivery/ChiangMai.geojson")["features"]
layer = []
for f in features:
    p = f["properties"]
    x, y = f["geometry"]["coordinates"][0]
    if p["way"] in closed:
        p["stroke"] = "#cc281a"
    elif p["kind"] == "crossing" and 98.977 < x < 98.995 and 18.780 < y < 18.797:
        p["stroke"] = "#f19c00"
    else:
        continue
    p["stroke-width"] = 3
    layer.append(f)
for i, row in enumerate(read("Audit/gates.json")["paths"], 1):
    for side in ("inside", "outside"):
        layer.append(
            dict(
                type="Feature",
                geometry=dict(type="Point", coordinates=row[side]),
                properties=dict(
                    id=i,
                    side=side,
                    status="OSM · terrain inconnu",
                    meters=row["meters"],
                ),
            )
        )
Path("Audit/ceinture.geojson").write_text(
    json.dumps(dict(type="FeatureCollection", features=layer), ensure_ascii=False)
)
print(len(closed), len(layer))
