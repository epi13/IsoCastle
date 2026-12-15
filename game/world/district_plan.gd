class_name DistrictPlan
extends RefCounted

# These outdoor spaces have their own layouts, separate from all twelve vault
# seeds. Keep checkpoint indexing identical to the existing dungeon grid.
const LARGE := ["inn", "forge", "shop", "cottage", "lodge", "tower", "gate"]
const WIDTH := DungeonGenerator.WIDTH
const HEIGHT := DungeonGenerator.HEIGHT


static func point(coords: Array) -> Vector2i:
	return Vector2i(int(coords[0]), int(coords[1]))


static func build(definition: Dictionary, seed_value: int, theme: String, roster: Dictionary) -> Dictionary:
	var tiles := []
	for y in range(HEIGHT):
		var row: Array[String] = []
		row.resize(WIDTH)
		row.fill("void")
		tiles.append(row)
	_paint(tiles, definition.bounds, "floor")
	for area: Array in definition.water:
		_paint(tiles, area, "river")
	for coords: Array in definition.bridges:
		var tile := point(coords)
		tiles[tile.y][tile.x] = "bridge"
	var roads := {}
	for road: Array in definition.roads:
		for y in range(int(road[1]), int(road[3]) + 1):
			for x in range(int(road[0]), int(road[2]) + 1):
				roads[Vector2i(x, y)] = true
	var sites: Array[Dictionary] = []
	for placement: Array in definition.sites:
		var center := Vector2i(int(placement[1]), int(placement[2]))
		var radius := 1 if placement[0] in LARGE else 0
		if placement[0] != "boat":
			_paint(tiles, [center.x - radius, center.y - radius, center.x + radius, center.y + radius], "building")
		else:
			tiles[center.y][center.x] = "river"
		sites.append({"kind": placement[0], "position": center, "large": radius > 0})
	var residents: Array[Dictionary] = []
	for home: Dictionary in definition.residents:
		residents.append({
			"definition_id": home.npc, "definition": roster[home.npc], "home": home,
			"position": point(home.pos), "direction": "s", "phase": 0, "animation_started": -1000,
		})
	var exit := point(definition.exit)
	tiles[exit.y][exit.x] = "stairs"
	var fires: Array[Dictionary] = []
	for fire: Dictionary in definition.get("fires", []):
		fires.append({"id": fire.id, "position": point(fire.pos), "name": fire.name, "line": fire.line})
	return {
		"settlement": definition.id, "theme": theme, "definition": definition,
		"tiles": tiles, "width": WIDTH, "height": HEIGHT, "depth": maxi(0, int(definition.next) - 1),
		"seed": seed_value + 981137 + int(definition.next), "start": point(definition.start),
		"exit": exit, "sites": sites, "residents": residents, "roads": roads, "fires": fires,
		"rooms": [], "objects": [],
	}


static func _paint(tiles: Array, bounds: Array, kind: String) -> void:
	for y in range(int(bounds[1]), int(bounds[3]) + 1):
		for x in range(int(bounds[0]), int(bounds[2]) + 1):
			tiles[y][x] = kind


static func resident_at(level: Dictionary, tile: Vector2i) -> Dictionary:
	for actor: Dictionary in level.residents:
		if actor.position == tile:
			return actor
	return {}


static func closest(level: Dictionary, traveler: Vector2i) -> Dictionary:
	var best := {}
	var distance := 3
	for actor: Dictionary in level.residents:
		var score := traveler.distance_squared_to(actor.position)
		if score < distance:
			best = actor
			distance = score
	return best


static func next_fire(level: Dictionary, flags: Dictionary, traveler: Vector2i) -> Dictionary:
	var best := {}
	var distance := 1000
	for fire: Dictionary in level.fires:
		var score := traveler.distance_squared_to(fire.position)
		if not flags.get("fire_" + fire.id, false) and score < distance:
			best = fire
			distance = score
	return best


static func destination(level: Dictionary, flags: Dictionary, traveler: Vector2i) -> Vector2i:
	var fire := next_fire(level, flags, traveler)
	return level.exit if fire.is_empty() else fire.position


static func face_delta(step: Vector2i) -> String:
	# Grid east projects down/right in the isometric view.
	return {
		Vector2i.RIGHT: "se", Vector2i.LEFT: "nw", Vector2i.DOWN: "sw", Vector2i.UP: "ne",
		Vector2i(1, 1): "s", Vector2i(-1, -1): "n", Vector2i(1, -1): "e", Vector2i(-1, 1): "w",
	}.get(step, "s")


static func step_actor(actor: Dictionary, tile: Vector2i) -> void:
	actor.direction = face_delta(tile - actor.position)
	actor.position = tile
	actor.animation_started = Time.get_ticks_msec()


static func pass_resident(level: Dictionary, traveler: Vector2i, target: Vector2i) -> void:
	# Residents yield to the player by trading places, never jumping through a wall.
	var actor := resident_at(level, target)
	if not actor.is_empty():
		step_actor(actor, traveler)


static func advance(level: Dictionary, traveler: Vector2i, turn: int) -> void:
	var busy := {traveler: true, level.exit: true}
	for fire: Dictionary in level.fires:
		busy[fire.position] = true
	for resident: Dictionary in level.residents:
		busy[resident.position] = true
	var offset := 0
	for resident: Dictionary in level.residents:
		offset += 1
		var route: Array = resident.home.get("route", [])
		var destination_tile := point(resident.home.pos)
		if not route.is_empty():
			if (turn + offset) % 2 != 0:
				continue
			destination_tile = point(route[int(resident.phase)])
			if resident.position == destination_tile:
				resident.phase = (int(resident.phase) + 1) % route.size()
				continue
		if resident.position == destination_tile:
			continue
		var path := GridPathfinder.find_path(level.tiles, resident.position, destination_tile, busy)
		if path.size() > 1:
			busy.erase(resident.position)
			step_actor(resident, path[1])
			busy[resident.position] = true


static func capture(level: Dictionary) -> Dictionary:
	var state := {}
	for actor: Dictionary in level.residents:
		state[actor.definition_id] = {
			"pos": [actor.position.x, actor.position.y], "phase": actor.phase, "direction": actor.direction
		}
	return state


static func restore(level: Dictionary, state: Dictionary, player_position: Vector2i) -> bool:
	# Validate the entire set first. Never accept a partially overlapping cast.
	var occupied := {player_position: true}
	for actor: Dictionary in level.residents:
		var data: Dictionary = state.get(actor.definition_id, {})
		if not data.get("pos") is Array or data.pos.size() != 2:
			return false
		var position := point(data.pos)
		if occupied.has(position) or not GridPathfinder.is_walkable(level.tiles, position):
			return false
		occupied[position] = true
	for actor: Dictionary in level.residents:
		var data: Dictionary = state.get(actor.definition_id, {})
		actor.position = point(data.pos)
		actor.phase = posmod(int(data.get("phase", 0)), maxi(1, actor.home.get("route", []).size()))
		actor.direction = String(data.get("direction", "s"))
	return true
