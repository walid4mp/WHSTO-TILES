class_name Season
## A free 28-day season: playing earns points, points open 30 rewards. Nothing here is sold.

const SECONDS := 2419200
const FIRST := 743   ## the season that began in December 2026 is number 1
const TIERS := 30
const STEP := 100    ## points per tier
const PRIZES := {10: "prism", 20: "fx_crowns", 30: "stage_champion"}
const OWNED_COINS := 500  ## instead of an item the player already has

static func number(unix := Time.get_unix_time_from_system()) -> int: return int(unix) / SECONDS
static func ends(unix := Time.get_unix_time_from_system()) -> int: return (number(unix) + 1) * SECONDS
## Turning the clock back never renews a season.
static func state(n := number()) -> Dictionary:
	if int(Save.data.season.id) < n: Save.data.season = {"id": n, "points": 0, "claimed": []}
	return Save.data.season
static func points() -> int: return int(state().points)
static func tier() -> int: return mini(TIERS, points() / STEP)
static func add(n: int) -> int: state().points = points() + n; return n
static func earned(r: Run, won_duel: bool) -> int: return r.stars() * 8 + r.crowns() * 10 + (10 if won_duel else 0)

## What tier n gives: {item} or {coins, shields, wide}.
static func reward(n: int) -> Dictionary:
	if PRIZES.has(n): return {"coins": OWNED_COINS} if Game.owns(PRIZES[n]) else {"item": PRIZES[n]}
	if n % 5 == 0: return {"shields": 2}
	if n % 5 == 3: return {"wide": 15}
	return {"coins": 40 + 10 * n}
static func claimed(n: int) -> bool: return str(n) in state().claimed
static func waiting() -> int: return range(1, tier() + 1).filter(func(n): return not claimed(n)).size()
static func claim(n: int) -> Dictionary:
	if n < 1 or n > tier() or claimed(n): return {}
	var g := reward(n); state().claimed.append(str(n))
	if g.has("item"): Save.data.owned.append(g.item)
	if g.has("shields"): Save.data.boost.shields = Game.shields() + g.shields
	if g.has("wide"): Game.add_wide(g.wide)
	Game.add_coins(g.get("coins", 0)); return g
