class_name DungeonGenerator
extends RefCounted

const WIDTH := 29
const HEIGHT := 23
const MAX_ATTEMPTS := 12

# Each edge joins two cells of a 3 x 3 plan (0..8, row major). Rooms move
# independently inside the cells. Mirroring also moves the landing and stairs.
const PLANS := {
	"cloister": [[0,1],[1,2],[2,5],[5,8],[8,7],[7,6],[6,3],[3,0],[4,1],[4,7]],
	"gallery": [[0,3],[3,6],[0,1],[1,2],[2,5],[5,8],[3,4],[4,5],[6,7],[7,8]],
	"fault": [[0,1],[1,2],[1,4],[4,3],[4,5],[4,7],[3,6],[5,8],[6,7]],
	"wheel": [[4,1],[4,3],[4,5],[4,7],[0,3],[0,1],[1,2],[2,5],[5,8],[7,8],[6,7]],
}
const THEME_PLANS := {
	"theme_mosswake_barrows": "cloister", "theme_sundered_delvings": "gallery",
	"theme_drowned_footings": "gallery", "theme_lorn_ice_vaults": "fault",
	"theme_root_caught_cloister": "cloister", "theme_quiet_workshops": "wheel",
	"theme_halls_of_lent_voices": "gallery", "theme_bluecap_hollows": "fault",
	"theme_ember_underdeep": "fault", "theme_star_wheel_rooms": "wheel",
	"theme_wind_carved_crown": "cloister", "theme_the_unhoused_choir": "wheel",
}


func generate(seed_value: int, theme_id: String, depth: int = 0) -> Dictionary:
	for attempt in range(MAX_ATTEMPTS):
		var result := _generate_attempt(seed_value + attempt * 7919, theme_id, depth, attempt)
		if validate(result):
			return result
	return {}


func _generate_attempt(seed_value: int, theme_id: String, depth: int, attempt: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tiles: Array = []
	for y in range(HEIGHT):
		var row: Array[String] = []
		row.resize(WIDTH)
		row.fill("wall")
		tiles.append(row)

	var plan: String = THEME_PLANS.get(theme_id, "cloister")
	var mirror_x := rng.randi_range(0, 1) == 1
	var mirror_y := rng.randi_range(0, 1) == 1
	var transpose := rng.randi_range(0, 1) == 1
	var rooms: Array[Rect2i] = []
	for index in range(9):
		var cell := Vector2i(index % 3, index / 3)
		if transpose:
			cell = Vector2i(cell.y, cell.x)
		if mirror_x:
			cell.x = 2 - cell.x
		if mirror_y:
			cell.y = 2 - cell.y
		var size := Vector2i(rng.randi_range(4, 7), rng.randi_range(3, 5))
		if index == 0 or (index == 4 and plan == "wheel"):
			size = Vector2i(7, 5)
		var corner := Vector2i(2 + cell.x * 9 + rng.randi_range(0, 7 - size.x),
			2 + cell.y * 7 + rng.randi_range(0, 5 - size.y))
		var room := Rect2i(corner, size)
		_carve_room(tiles, room, index != 0 and (plan == "fault" or rng.randf() < 0.5))
		rooms.append(room)

	for edge: Array in PLANS[plan]:
		var from := _center(rooms[edge[0]])
		var to := _center(rooms[edge[1]])
		_carve_corridor(tiles, from, to, rng.randi_range(0, 1) == 1)
	# Shift the cross route on each expedition rather than always leading
	# through a single obligatory fight.
	var cross := 3 if rng.randi_range(0, 1) == 0 else 5
	if plan == "gallery":
		cross = 1 if rng.randi_range(0, 1) == 0 else 7
	_carve_corridor(tiles, _center(rooms[cross]), _center(rooms[4]), not transpose)
	_dress_terrain(tiles, rooms, theme_id, rng)

	var start := _center(rooms.front())
	var exit := _center(rooms.back())
	tiles[exit.y][exit.x] = "stairs"
	var objects: Array[Dictionary] = []
	# Preserve the landing and every enemy's spawn. Never put two objects
	# (including hidden traps) on the same tile.
	var reserved: Dictionary = {}
	for room in rooms:
		reserved[_center(room)] = true
	var route := GridPathfinder.find_path(tiles, start, exit)
	if route.size() < 12:
		return {}
	var echo := start + Vector2i(-2, 1)
	if depth > 0:
		var midway := route.size() / 2
		for index in range(midway, route.size() - 3):
			if not reserved.has(route[index]):
				echo = route[index]
				break
	var side_room := rooms[2 if rng.randf() < 0.5 else 6]
	var landmark := _center(side_room) + Vector2i.LEFT
	if landmark == echo:
		landmark = _center(side_room) + Vector2i.UP
	for site: Dictionary in [{"type": "echo", "position": echo}, {"type": "landmark", "position": landmark}]:
		site.opened = false
		objects.append(site)
		reserved[site.position] = true
		tiles[site.position.y][site.position.x] = "floor"

	var free: Array[Vector2i] = []
	for y in range(1, HEIGHT - 1):
		for x in range(1, WIDTH - 1):
			var position := Vector2i(x, y)
			if tiles[y][x] == "floor" and not reserved.has(position) and not rooms.front().has_point(position):
				free.append(position)
	for index in range(free.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var held := free[index]
		free[index] = free[swap_index]
		free[swap_index] = held
	if free.size() < 16:
		return {}
	for i in range(3 + mini(5, depth / 2)):
		objects.append({"type": "trap", "position": free.pop_back(), "hidden": true, "disarmed": false})
	for i in range(4):
		objects.append({"type": "chest", "position": free.pop_back(), "opened": false})
	objects.append({"type": "key", "id": "floor_key", "position": free.pop_back(), "taken": false})
	objects.append({"type": "locked_door", "key": "floor_key", "position": free.pop_back(), "locked": true})
	objects.append({"type": "secret_door", "position": free.pop_back(), "hidden": true, "opened": false})
	return {
		"seed": seed_value, "attempt": attempt, "theme": theme_id, "depth": depth, "plan": plan,
		"width": WIDTH, "height": HEIGHT, "tiles": tiles, "rooms": rooms,
		"start": start, "exit": exit, "objects": objects,
	}


func validate(level: Dictionary) -> bool:
	if level.is_empty() or not level.has("tiles") or not level.has("start") or not level.has("exit"):
		return false
	var reachable := GridPathfinder.reachable(level.tiles, level.start)
	if not reachable.has(level.exit):
		return false
	var occupied := {}
	var locked := {}
	var keys := {}
	for object: Dictionary in level.get("objects", []):
		if not reachable.has(object.position) or occupied.has(object.position) or object.position in [level.start, level.exit]:
			return false
		occupied[object.position] = true
		if object.type == "key":
			keys[object.id] = object.position
		elif object.type == "locked_door":
			locked[object.position] = object.key
	var before_unlock := GridPathfinder.reachable(level.tiles, level.start, locked)
	for key_id: String in locked.values():
		if not keys.has(key_id) or not before_unlock.has(keys[key_id]):
			return false
	return before_unlock.has(level.exit)


func _carve_room(tiles: Array, room: Rect2i, trim_corners: bool) -> void:
	for y in range(room.position.y, room.end.y):
		for x in range(room.position.x, room.end.x):
			if trim_corners and x in [room.position.x, room.end.x - 1] and y in [room.position.y, room.end.y - 1]:
				continue
			tiles[y][x] = "floor"


func _dress_terrain(tiles: Array, rooms: Array[Rect2i], theme_id: String, rng: RandomNumberGenerator) -> void:
	for index in range(rooms.size()):
		var room := rooms[index]
		var middle := _center(room)
		var axis := rng.randi_range(0, 1)
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				var offset := Vector2i(x, y) - middle
				if tiles[y][x] != "floor" or offset == Vector2i.ZERO:
					continue
				# Leave the welcome party and the player's first steps dry.
				if index == 0 and offset.length_squared() <= 4:
					continue
				match theme_id:
					"theme_drowned_footings":
						if absi(offset[axis]) <= 1:
							tiles[y][x] = "bridge" if offset[1 - axis] == 0 else "water"
					"theme_lorn_ice_vaults", "theme_wind_carved_crown":
						if absi(offset.x + offset.y) <= 1 or offset[axis] == 1:
							tiles[y][x] = "ice"
					"theme_mosswake_barrows", "theme_root_caught_cloister", "theme_bluecap_hollows":
						if offset[axis] == -2 or (offset[axis] == -1 and offset[1 - axis] < -1):
							tiles[y][x] = "water"
					"theme_sundered_delvings", "theme_ember_underdeep", "theme_quiet_workshops":
						if offset[axis] == 0 and (index % 2 == 0 or offset[1 - axis] < 0):
							tiles[y][x] = "bridge"
					_:
						if absi(offset.x) == absi(offset.y):
							tiles[y][x] = "ice" if index % 2 == 0 else "bridge"


func _carve_corridor(tiles: Array, start: Vector2i, end: Vector2i, horizontal_first: bool) -> void:
	var cursor := start
	for axis: int in ([0, 1] if horizontal_first else [1, 0]):
		while cursor[axis] != end[axis]:
			tiles[cursor.y][cursor.x] = "floor"
			cursor[axis] += signi(end[axis] - cursor[axis])
	tiles[end.y][end.x] = "floor"


func _center(room: Rect2i) -> Vector2i:
	return room.position + room.size / 2
