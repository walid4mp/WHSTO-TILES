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
O = 'WHSTO Originals'
SONGS += [('kalinka', 'Folk', 'hype', 24, 0, 15), ('pixel_quest', O, 'electro', 25, 0, 14), ('jingle_bells', 'Pierpont', 'hype', 26, 3, 22), ('beach_party', O, 'hype', 27, 10, 20), ('fate', 'Beethoven', 'hype', 28, 16, 19),
 ('dabke_fire', O, 'oriental', 29, 22, 16), ('canon', 'Pachelbel', 'classical', 30, 30, 19), ('laser_show', O, 'hype', 31, 34, 15), ('synth_88', O, 'electro', 32, 48, 26), ('william_tell', 'Rossini', 'classical', 33, 52, 15),
 ('gnawa_night', O, 'rhythm', 34, 64, 27), ('swan_lake', 'Tchaikovsky', 'classical', 35, 75, 23), ('ama_sunset', O, 'rhythm', 36, 90, 19), ('thunder_drop', O, 'hype', 37, 105, 15), ('symphony_40', 'Mozart', 'classical', 38, 140, 17)]
SONGS += [('auld_lang_syne', 'Folk_sc', 'hype', 39, 0, 16), ('night_drift', O, 'hype', 40, 0, 16), ('sky_high', O, 'electro', 41 + 5, 5, 15), ('la_cucaracha', 'Folk_mx', 'rhythm', 51, 12, 13), ('wahran_nights', O, 'oriental', 42, 18, 19), ('pop_star', O, 'hype', 50, 26, 17),
 ('spring', 'Vivaldi', 'classical', 45, 32, 12), ('island_steel', O, 'rhythm', 44, 40, 17), ('iron_strings', O, 'hype', 41, 46, 14), ('sakura', 'Folk_jp', 'oriental', 47, 56, 24), ('sugar_plum', 'Tchaikovsky', 'classical', 43, 70, 9), ('hyper_rush', O, 'electro', 48, 85, 18), ('greensleeves', 'Folk_en', 'classical', 49, 110, 18), ('dune_drums', O, 'rhythm', 52, 130, 17)]
SONGS += [('twinkle', 'Folk_fr', 'piano', 60, 0, 14), ('drunken_sailor', 'Folk_sea', 'hype', 57, 0, 12), ('disco_light', O, 'rhythm', 56, 0, 18), ('entertainer', 'Joplin', 'piano', 53, 7, 15), ('sax_nights', O, 'hype', 54, 14, 17), ('algiers_sun', O, 'oriental', 61, 22, 18), ('when_saints', 'Folk_us', 'rhythm', 65, 29, 25), ('robot_dance', O, 'electro', 66, 36, 17),
 ('kalimba_rain', O, 'piano', 59, 44, 14), ('carol_bells', 'Leontovych', 'hype', 55, 52, 13), ('titan_march', O, 'hype', 58, 64, 15), ('scarborough', 'Folk_en', 'classical', 67, 78, 24), ('aures_fire', O, 'oriental', 63, 95, 17), ('toccata', 'Bach', 'classical', 62, 120, 11), ('first_light', O, 'electro', 64, 140, 24), ('dust_devil', O, 'hype', 68, 160, 14)]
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
 ('los_angeles', 760, ('expert', 'expert'), 1.15, ['bass_storm', 'sahara_rave', 'night_race', 'turbo', 'can_can']),
 ('vienna', 820, ('medium', 'advanced'), 1.08, ['canon', 'swan_lake', 'fate', 'symphony_40', 'william_tell']),
 ('moscow', 880, ('advanced', 'advanced'), 1.1, ['kalinka', 'jingle_bells', 'swan_lake', 'laser_show', 'pixel_quest']),
 ('beirut', 940, ('advanced', 'expert'), 1.12, ['dabke_fire', 'gnawa_night', 'fate', 'fire_rai', 'kalinka']),
 ('cancun', 1000, ('advanced', 'expert'), 1.13, ['beach_party', 'ama_sunset', 'synth_88', 'stadium', 'pixel_quest']),
 ('sydney', 1060, ('expert', 'expert'), 1.16, ['thunder_drop', 'laser_show', 'william_tell', 'symphony_40', 'bass_storm']),
 ('constantine', 1120, ('advanced', 'expert'), 1.12, ['wahran_nights', 'dabke_fire', 'dune_drums', 'fire_rai', 'night_drift']),
 ('kyoto', 1180, ('advanced', 'expert'), 1.13, ['sakura', 'spring', 'pop_star', 'sugar_plum', 'sky_high']),
 ('kingston', 1240, ('advanced', 'expert'), 1.15, ['island_steel', 'la_cucaracha', 'ama_sunset', 'beach_party', 'greensleeves']),
 ('las_vegas', 1300, ('expert', 'expert'), 1.18, ['iron_strings', 'hyper_rush', 'auld_lang_syne', 'thunder_drop', 'laser_show']),
 ('batna', 1360, ('advanced', 'expert'), 1.14, ['aures_fire', 'algiers_sun', 'desert_train', 'wahran_nights', 'dust_devil']),
 ('new_orleans', 1420, ('advanced', 'expert'), 1.15, ['when_saints', 'entertainer', 'sax_nights', 'pop_star', 'la_cucaracha']),
 ('venice', 1480, ('advanced', 'expert'), 1.16, ['toccata', 'spring', 'scarborough', 'carol_bells', 'william_tell']),
 ('berlin', 1540, ('expert', 'expert'), 1.2, ['first_light', 'robot_dance', 'disco_light', 'hyper_rush', 'titan_march'])]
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
