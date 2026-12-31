"""Writes admin/data.json (Arabic song and country names) and admin/config.json for the staff's web panel.
Run it after adding songs or changing data/server.json."""
import csv, json, os
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); t = {r['keys']: r['ar'] for r in csv.DictReader(open(f'{R}/i18n/text.csv', encoding='utf-8'))}
songs = json.load(open(f'{R}/data/songs.json', encoding='utf-8')); songs = songs if isinstance(songs, list) else songs['songs']
json.dump({'songs': {s['id']: t[s['id']] for s in songs}, 'countries': {c[0]: c[1] for c in json.load(open(f'{R}/data/countries.json', encoding='utf-8'))}}, open(f'{R}/admin/data.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
c = json.load(open(f'{R}/data/server.json')); json.dump({'url': c['url'], 'key': c['key']}, open(f'{R}/admin/config.json', 'w')); print(len(songs), 'songs')
