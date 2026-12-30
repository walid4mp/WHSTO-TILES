"""Writes supabase/seed_charts.sql: how many tiles each chart holds and when the last one comes.
The server uses it to refuse impossible scores. Run it after adding or changing songs."""
import glob, json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); rows = []
for f in sorted(glob.glob(f'{ROOT}/data/charts/*.json')):
    c = json.load(open(f)); rows += [f"('{c['song']}', '{d}', {len(n)}, {n[-1][0]}, {200 * sum(x[2] for x in n) / (200 * sum(x[2] for x in n) + 100 * len(n)):.3f})" for d, n in c['charts'].items()]
open(f'{ROOT}/supabase/seed_charts.sql', 'w').write('-- Made by tools/make_server_charts.py. Safe to run again after an update.\ninsert into public.tiles_charts (song, difficulty, notes, last_at, holds) values\n' + ',\n'.join(rows) + '\non conflict (song, difficulty) do update set notes = excluded.notes, last_at = excluded.last_at, holds = excluded.holds;\n')
print(len(rows), 'charts')
