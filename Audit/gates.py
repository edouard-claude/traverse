import sqlite3, json, collections, heapq, math

db = sqlite3.connect("Delivery/ChiangMai.traverse")
ring = set(json.load(open("regions/moat.json"))[0]["ids"])
nodes = {
    i: (x, y, f)
    for i, x, y, f in db.execute(
        "select * from point where x between 98.973 and 98.998 and y between 18.776 and 18.800"
    )
}
ways = {
    i: (name, json.loads(tags))
    for i, name, tags in db.execute(
        "select id,name,tags from way where substr(kind,1,1)!='_'"
    )
}
walk = collections.defaultdict(list)
bike = set()
road = collections.defaultdict(set)
for i, w, a, b, f, r, _, cross in db.execute("select * from segment"):
    if a not in nodes or b not in nodes:
        continue
    for u, v, m in [(a, b, f), (b, a, r)]:
        if w in ring:
            road[u].add(w)
        if m == 1 and not nodes[u][2] & 1:
            bike.add(u)
        if m == 2:
            walk[u].append((v, w, cross))


def interior(n):
    x, y, _ = nodes[n]
    return (
        98.9785 + (y - 18.795) * 0.05 < x < 98.99355 + (y - 18.795) * 0.06
        and 18.78135 - (x - 98.986) * 0.025 < y < 18.79545 - (x - 98.986) * 0.025
    )


def trace(start):
    h = [(0, start, [], False)]
    seen = set()
    while h:
        d, n, path, prev = heapq.heappop(h)
        if d > 800:
            break
        if (n, prev) in seen:
            continue
        seen.add((n, prev))
        if n in bike and not interior(n):
            rr = [
                (u, w)
                for u, _, _ in path
                for w in road[u]
                if not ways[w][1]["highway"].endswith("link")
            ]
            if len(set(ways[w][0] for u, w in rr)) >= 2:
                return d, n, path, rr
        for v, w, c in walk[n]:
            if nodes[n][2] & 1 and not (
                prev and c or (nodes[n][2] & 2 and (prev or c))
            ):
                continue
            x, y, _ = nodes[n]
            X, Y, _ = nodes[v]
            heapq.heappush(
                h,
                (
                    d + math.hypot((x - X) * 105300, (y - Y) * 111200),
                    v,
                    path + [(n, w, c)],
                    c,
                ),
            )


results = {}
for u in bike.intersection(walk):
    if not interior(u):
        continue
    r = trace(u)
    if r:
        d, n, path, rr = r
        k = tuple(w for _, w in rr)
        if k not in results or d < results[k][0]:
            results[k] = d, u, n, path, rr
out = []
for d, u, n, path, rr in sorted(results.values()):
    rev = all(
        any(z == a and w == way for z, w, c in walk[b])
        for (a, way, _), b in zip(path, [p[0] for p in path[1:]] + [n])
    )
    row = dict(
        meters=round(d),
        inside=nodes[u][:2],
        outside=nodes[n][:2],
        roads=[(ways[w][0], w, i) for i, w in rr],
        steps=list(
            dict.fromkeys(
                (w, "passage" if c else "pont" if "bridge" in ways[w][1] else "liaison")
                for _, w, c in path
            )
        ),
        reverse=rev,
    )
    print(row["meters"], row["inside"], row["outside"], row["roads"], rev)
    out.append(row)
json.dump(
    dict(
        source="OSM Geofabrik TH 2026-12-14",
        status="Candidats topologiques, aucun contrôle terrain. Refuges et accessibilité physique inconnus. Sens inverse vérifié sur arcs piétons uniquement.",
        paths=out,
    ),
    open("Audit/gates.json", "w"),
    ensure_ascii=False,
    indent=2,
)
