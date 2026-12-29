#!/usr/bin/env python3
"""Builds data/songs.json and data/levels.json. Edit the tables below to add songs, cities or levels."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SONGS = [  # id, artist, genre, cover, stars needed, preview start (s)
 ('night_pulse', 'WHSTO Originals', 'electro', 0, 0, 31), ('fur_elise', 'Beethoven', 'classical', 2, 0, 2), ('rain_strings', 'WHSTO Originals', 'piano', 3, 0, 36),
 ('atlas_winds', 'WHSTO Originals', 'oriental', 1, 8, 47), ('moon_letters', 'WHSTO Originals', 'electro', 7, 20, 39), ('neon_casbah', 'WHSTO Originals', 'oriental', 6, 36, 27),
 ('desert_train', 'WHSTO Originals', 'rhythm', 4, 56, 29), ('turkish_march', 'Mozart', 'classical', 5, 80, 18),
 ('oran_dance', 'WHSTO Originals', 'oriental', 8, 14, 26), ('ode_to_joy', 'Beethoven', 'classical', 14, 28, 28), ('music_box', 'WHSTO Originals', 'piano', 12, 45, 28), ('ney_dawn', 'WHSTO Originals', 'oriental', 9, 68, 34),
 ('minuet', 'Petzold', 'classical', 15, 95, 2), ('skyline', 'WHSTO Originals', 'electro', 11, 125, 31), ('drum_market', 'WHSTO Originals', 'rhythm', 10, 160, 33), ('storm_keys', 'WHSTO Originals', 'piano', 13, 200, 28)]
SONGS += [('stadium', 'WHSTO Originals', 'hype', 16, 0, 17), ('fire_rai', 'WHSTO Originals', 'hype', 17, 5, 17), ('can_can', 'Offenbach', 'hype', 18, 12, 13), ('turbo', 'WHSTO Originals', 'hype', 19, 25, 15),
 ('sahara_rave', 'WHSTO Originals', 'hype', 20, 40, 16), ('mountain_king', 'Grieg', 'hype', 21, 60, 26), ('night_race', 'WHSTO Originals', 'hype', 22, 85, 15), ('bass_storm', 'WHSTO Originals', 'hype', 23, 120, 13)]
SONGS.sort(key=lambda s: s[4])
# city, stars to open, (difficulty for first / second half), base speed, songs in rotation
CITIES = [('algiers', 0, ('beginner', 'beginner'), .92, ['night_pulse', 'fur_elise', 'rain_strings', 'moon_letters', 'atlas_winds']),
 ('oran', 24, ('beginner', 'medium'), 1.0, ['atlas_winds', 'night_pulse', 'moon_letters', 'fur_elise', 'neon_casbah']),
 ('tunis', 60, ('medium', 'advanced'), 1.0, ['neon_casbah', 'rain_strings', 'desert_train', 'night_pulse', 'atlas_winds']),
 ('cairo', 110, ('advanced', 'advanced'), 1.04, ['desert_train', 'turkish_march', 'neon_casbah', 'moon_letters', 'night_pulse']),
 ('paris', 170, ('advanced', 'expert'), 1.06, ['turkish_march', 'desert_train', 'fur_elise', 'night_pulse', 'neon_casbah']),
 ('istanbul', 235, ('medium', 'advanced'), 1.06, ['oran_dance', 'ode_to_joy', 'ney_dawn', 'music_box', 'minuet']),
 ('dubai', 300, ('advanced', 'advanced'), 1.08, ['skyline', 'oran_dance', 'drum_market', 'ney_dawn', 'ode_to_joy']),
 ('london', 365, ('advanced', 'expert'), 1.08, ['minuet', 'storm_keys', 'skyline', 'music_box', 'turkish_march']),
 ('tokyo', 430, ('expert', 'expert'), 1.1, ['drum_market', 'skyline', 'desert_train', 'storm_keys', 'oran_dance']),
 ('new_york', 500, ('expert', 'expert'), 1.14, ['storm_keys', 'night_pulse', 'drum_market', 'ode_to_joy', 'skyline']),
 ('marrakesh', 560, ('medium', 'advanced'), 1.08, ['fire_rai', 'can_can', 'stadium', 'sahara_rave', 'mountain_king']),
 ('rio', 620, ('advanced', 'advanced'), 1.1, ['stadium', 'fire_rai', 'turbo', 'can_can', 'drum_market']),
 ('seoul', 690, ('advanced', 'expert'), 1.12, ['night_race', 'turbo', 'mountain_king', 'bass_storm', 'stadium']),
 ('los_angeles', 760, ('expert', 'expert'), 1.15, ['bass_storm', 'sahara_rave', 'night_race', 'turbo', 'can_can'])]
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
