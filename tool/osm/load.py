"""Schreibt munich_rows.json per RPC osm_load in Supabase und ruft osm_apply.

Umgebung: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY. Aufruf: python3 tool/osm/load.py rows.json
"""
import json
import os
import sys
import urllib.request

url = os.environ['SUPABASE_URL'].rstrip('/')
key = os.environ['SUPABASE_SERVICE_ROLE_KEY']


def rpc(name, body):
    req = urllib.request.Request(f'{url}/rest/v1/rpc/{name}', data=json.dumps(body).encode(), method='POST', headers={
        'apikey': key, 'Authorization': f'Bearer {key}', 'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.loads(r.read() or 'null')


rows = json.load(open(sys.argv[1], encoding='utf-8'))
if len(rows) < 5000:
    sys.exit(f'Nur {len(rows)} Orte: Download vermutlich unvollständig, nichts geladen.')
total = 0
for i in range(0, len(rows), 1000):
    total += rpc('osm_load', {'p_rows': rows[i:i + 1000], 'p_reset': i == 0})
print('geladen', total)
print('osm_apply', rpc('osm_apply', {}))
