"""Liest munich.geojsonseq (osmium export) und schreibt kompakte Orte-JSON.

Aufruf: python3 tool/osm/extract.py munich.geojsonseq tool/osm/munich_pois.json
"""
import json
import sys

KEEP = {
    'amenity': {'cafe', 'bar', 'pub', 'biergarten', 'restaurant', 'nightclub', 'ice_cream', 'theatre', 'cinema', 'arts_centre', 'music_venue'},
    'tourism': {'museum', 'gallery', 'viewpoint', 'attraction'},
    'leisure': {'park', 'sports_centre', 'fitness_centre', 'garden', 'bathing_place', 'beach_resort'},
    'shop': {'bakery', 'coffee'},
    'sport': {'climbing', 'bouldering'},
}
TAGS = {'name', 'amenity', 'tourism', 'leisure', 'shop', 'sport', 'cuisine', 'opening_hours', 'website', 'contact:website',
        'addr:street', 'addr:housenumber', 'addr:suburb', 'addr:postcode', 'addr:city', 'brand', 'brand:wikidata',
        'wikidata', 'wikipedia', 'outdoor_seating', 'diet:vegan', 'wheelchair', 'disused:amenity', 'access', 'fee'}


def centroid(geom):
    t, c = geom['type'], geom['coordinates']
    if t == 'Point':
        return c
    pts = []
    def walk(x):
        if isinstance(x[0], (int, float)):
            pts.append(x)
        else:
            for y in x:
                walk(y)
    walk(c)
    return [sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)]


out = []
with open(sys.argv[1], encoding='utf-8') as f:
    for line in f:
        line = line.strip().lstrip('\x1e')
        if not line:
            continue
        ft = json.loads(line)
        p = ft.get('properties', {})
        if not p.get('name') or not any(p.get(k) in v for k, v in KEEP.items()):
            continue
        lng, lat = centroid(ft['geometry'])
        oid = ft.get('id') or p.get('@id') or ''
        out.append({'id': oid, 'lat': round(lat, 6), 'lng': round(lng, 6), 'tags': {k: v for k, v in p.items() if k in TAGS}})
json.dump(out, open(sys.argv[2], 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print(len(out), 'Orte')
