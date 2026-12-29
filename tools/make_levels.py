#!/usr/bin/env python3
"""Builds data/songs.json and data/levels.json. Edit the tables below to add songs, cities or levels."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SONGS = [  # id, artist, genre, cover, stars needed, preview start (s)
 ('night_pulse', 'WHSTO Originals', 'electro', 0, 0, 31), ('fur_elise', 'Beethoven', 'classical', 2, 0, 2), ('rain_strings', 'WHSTO Originals', 'piano', 3, 0, 36),
 ('atlas_winds', 'WHSTO Originals', 'oriental', 1, 8, 47), ('moon_letters', 'WHSTO Originals', 'electro', 7, 20, 39), ('neon_casbah', 'WHSTO Originals', 'oriental', 6, 36, 27),
 ('desert_train', 'WHSTO Originals', 'rhythm', 4, 56, 29), ('turkish_march', 'Mozart', 'classical', 5, 80, 18)]
# city, stars to open, (difficulty for first / second half), base speed, songs in rotation
CITIES = [('algiers', 0, ('beginner', 'beginner'), .92, ['night_pulse', 'fur_elise', 'rain_strings', 'moon_letters', 'atlas_winds']),
 ('oran', 24, ('beginner', 'medium'), 1.0, ['atlas_winds', 'night_pulse', 'moon_letters', 'fur_elise', 'neon_casbah']),
 ('tunis', 60, ('medium', 'advanced'), 1.0, ['neon_casbah', 'rain_strings', 'desert_train', 'night_pulse', 'atlas_winds']),
 ('cairo', 110, ('advanced', 'advanced'), 1.04, ['desert_train', 'turkish_march', 'neon_casbah', 'moon_letters', 'night_pulse']),
 ('paris', 170, ('advanced', 'expert'), 1.06, ['turkish_march', 'desert_train', 'fur_elise', 'night_pulse', 'neon_casbah'])]
PER_CITY = 20
levels, n = [], 0
for ci, (city, need, diffs, speed, rot) in enumerate(CITIES):
    for i in range(PER_CITY):
        n += 1; lap = i // len(rot)
        levels.append(dict(id=f'{city}_{i + 1:02d}', number=n, city=city, song=rot[(i + lap * 2) % len(rot)], difficulty=diffs[i * 2 // PER_CITY],
            speed=round(speed + .035 * lap, 3), mirror=lap % 2 == 1, coins=40 + 15 * ci + (60 if i == PER_CITY - 1 else 0)))
json.dump([dict(id=a, artist=b, genre=c, cover=d, stars=e, preview=f, **{k: v for k, v in json.load(open(f'{ROOT}/data/charts/{a}.json')).items() if k in ('bpm', 'length')}) for a, b, c, d, e, f in SONGS], open(f'{ROOT}/data/songs.json', 'w'), indent=1)
json.dump(dict(cities=[dict(id=c[0], stars=c[1], difficulty=c[2][1]) for c in CITIES], levels=levels), open(f'{ROOT}/data/levels.json', 'w'), indent=1)
print(len(SONGS), 'songs,', len(levels), 'levels')
