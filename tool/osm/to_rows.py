"""Macht aus tool/osm/munich_pois.json Zeilen für die Tabelle osm_import.

Kategorie, Art (Google-ähnlicher Typ, damit die App-Regeln weiter greifen),
deutsches Label, Kurzadresse und "fame" (0-3, eigene Schätzung, wie bekannt
ein Ort ist; ersetzt die Google-Sterne fürs Ranking).

Aufruf: python3 tool/osm/to_rows.py tool/osm/munich_pois.json rows.json
"""
import json
import re
import sys

# OSM-Wert -> (Kategorie, Typ, Label)
KIND = {
    ('amenity', 'cafe'): ('cafe', 'cafe', 'Café'),
    ('amenity', 'ice_cream'): ('cafe', 'ice_cream_shop', 'Eisdiele'),
    ('shop', 'coffee'): ('cafe', 'coffee_shop', 'Kaffeerösterei'),
    ('shop', 'bakery'): ('cafe', 'bakery', 'Bäckerei'),
    ('amenity', 'restaurant'): ('food', 'restaurant', 'Restaurant'),
    ('amenity', 'bar'): ('bar', 'bar', 'Bar'),
    ('amenity', 'pub'): ('bar', 'pub', 'Kneipe'),
    ('amenity', 'biergarten'): ('outdoor', 'beer_garden', 'Biergarten'),
    ('amenity', 'nightclub'): ('nightlife', 'night_club', 'Club'),
    ('amenity', 'music_venue'): ('nightlife', 'live_music_venue', 'Livemusik'),
    ('amenity', 'theatre'): ('culture', 'performing_arts_theater', 'Theater'),
    ('amenity', 'cinema'): ('culture', 'movie_theater', 'Kino'),
    ('amenity', 'arts_centre'): ('culture', 'cultural_center', 'Kulturzentrum'),
    ('tourism', 'museum'): ('culture', 'museum', 'Museum'),
    ('tourism', 'gallery'): ('culture', 'art_gallery', 'Galerie'),
    ('tourism', 'viewpoint'): ('outdoor', 'observation_deck', 'Aussichtspunkt'),
    ('tourism', 'attraction'): ('culture', 'tourist_attraction', 'Sehenswürdigkeit'),
    ('leisure', 'park'): ('outdoor', 'park', 'Park'),
    ('leisure', 'garden'): ('outdoor', 'garden', 'Garten'),
    ('leisure', 'bathing_place'): ('outdoor', 'beach', 'Badestelle'),
    ('leisure', 'beach_resort'): ('outdoor', 'beach', 'Badestelle'),
    ('leisure', 'sports_centre'): ('sport', 'sports_complex', 'Sportzentrum'),
    ('leisure', 'fitness_centre'): ('sport', 'gym', 'Fitnessstudio'),
    ('sport', 'climbing'): ('sport', 'climbing_gym', 'Kletterhalle'),
    ('sport', 'bouldering'): ('sport', 'climbing_gym', 'Boulderhalle'),
}
ORDER = ['amenity', 'tourism', 'shop', 'sport', 'leisure']

CUISINE = {
    'italian': 'Italienisch', 'pizza': 'Pizzeria', 'german': 'Deutsch', 'bavarian': 'Bayerisch', 'regional': 'Regional',
    'asian': 'Asiatisch', 'vietnamese': 'Vietnamesisch', 'thai': 'Thai', 'japanese': 'Japanisch', 'sushi': 'Sushi',
    'chinese': 'Chinesisch', 'korean': 'Koreanisch', 'indian': 'Indisch', 'turkish': 'Türkisch', 'greek': 'Griechisch',
    'mexican': 'Mexikanisch', 'spanish': 'Spanisch', 'french': 'Französisch', 'lebanese': 'Libanesisch',
    'persian': 'Persisch', 'syrian': 'Syrisch', 'ethiopian': 'Äthiopisch', 'burger': 'Burger', 'steak_house': 'Steakhaus',
    'seafood': 'Fisch', 'vegan': 'Vegan', 'vegetarian': 'Vegetarisch', 'austrian': 'Österreichisch',
    'mediterranean': 'Mediterran', 'middle_eastern': 'Orientalisch', 'american': 'Amerikanisch', 'ramen': 'Ramen',
    'georgian': 'Georgisch', 'peruvian': 'Peruanisch', 'brunch': 'Brunch',
}
CUISINE_TYPE = {'italian': 'italian_restaurant', 'pizza': 'pizza_restaurant', 'japanese': 'japanese_restaurant',
                'sushi': 'sushi_restaurant', 'vietnamese': 'vietnamese_restaurant', 'thai': 'thai_restaurant',
                'indian': 'indian_restaurant', 'greek': 'greek_restaurant', 'mexican': 'mexican_restaurant',
                'burger': 'hamburger_restaurant', 'brunch': 'brunch_restaurant', 'vegan': 'vegan_restaurant'}


def row(p):
    t = p['tags']
    hit = None
    for k in ORDER:
        if (k, t.get(k)) in KIND:
            hit = KIND[(k, t.get(k))]
            break
    if not hit:
        return None
    cat, typ, label = hit
    if t.get('access') in ('private', 'no'):
        return None
    cuisine = (t.get('cuisine') or '').split(';')[0].strip()
    if typ == 'restaurant' and cuisine in CUISINE:
        label = f'{CUISINE[cuisine]}es Restaurant' if CUISINE[cuisine].endswith('isch') else f'Restaurant · {CUISINE[cuisine]}'
        typ = CUISINE_TYPE.get(cuisine, typ)
    if typ == 'cafe' and cuisine == 'coffee_shop':
        typ = 'coffee_shop'
    street = t.get('addr:street')
    addr = None
    if street:
        addr = f"{street} {t.get('addr:housenumber', '')}".strip()
    website = t.get('website') or t.get('contact:website')
    # Wie bekannt ist der Ort? Eigene Schätzung aus OSM-Merkmalen.
    fame = 0
    if t.get('wikidata') or t.get('wikipedia'):
        fame = 3
    elif website and t.get('opening_hours'):
        fame = 2
    elif website or t.get('opening_hours'):
        fame = 1
    # Belal 15.12.: Wikidata allein macht Bar/Café/Club/Verein nicht berühmt
    # (Filmcasino, TSV Milbertshofen landeten ganz oben). Echte Aushängeschilder
    # stehen in der Tabelle top_spots.
    if fame == 3 and cat in ('bar', 'cafe', 'nightlife', 'sport'):
        fame = 2
    chain = bool(t.get('brand') or t.get('brand:wikidata'))
    if chain:
        fame = 0
    return {
        'osm_id': p['id'], 'lat': p['lat'], 'lng': p['lng'], 'name': t['name'][:120], 'category': cat, 'kind': typ,
        'kind_label': label, 'address': addr, 'district': t.get('addr:suburb'), 'opening_hours': (t.get('opening_hours') or None),
        'website': website, 'fame': fame, 'chain': chain,
        # Wikidata-Eintrag des Ortes selbst (nicht der Kette): darüber findet
        # "spot-photos" ein freies Foto auf Wikimedia Commons.
        'wikidata': (t.get('wikidata') or None) if not chain else None,
    }


rows = [r for r in (row(p) for p in json.load(open(sys.argv[1], encoding='utf-8'))) if r]
# Unbenannte Teilflächen von Parks ("Wiese") o. ä. weglassen
rows = [r for r in rows if not re.fullmatch(r'(wiese|spielplatz|grünanlage|grünfläche)', r['name'].lower())]
json.dump(rows, open(sys.argv[2], 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
from collections import Counter
print(len(rows), Counter(r['category'] for r in rows), Counter(r['fame'] for r in rows))
