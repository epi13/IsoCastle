class_name FloorCheckpoint
extends RefCounted

# Optional v4 extension. Keep only changes to the seeded floor, never live
# Resources, Vector2s, textures, animation timestamps or scene references.
const LAYOUT_VERSION := 1
const OBJECT_FIELDS := ["hidden", "disarmed", "opened", "taken", "locked"]
const ENEMY_FIELDS := ["health", "alive", "state", "memory_turns", "direction"]


static func capture(level: Dictionary, player: Dictionary, enemies: Array[Dictionary], discovered: Dictionary, turn_seed: int) -> Dictionary:
	var result := {
		"layout": LAYOUT_VERSION, "seed": level.seed, "depth": level.depth, "turn_seed": turn_seed,
		"player": _index(player.position), "discovered": [], "objects": {}, "enemies": {},
	}
	for tile: Vector2i in discovered:
		result.discovered.append(_index(tile))
	if level.has("settlement"):
		result["district"] = level.settlement
		result["residents"] = DistrictPlan.capture(level)
	for object: Dictionary in level.objects:
		var changes := {}
		for field: String in OBJECT_FIELDS:
			if object.has(field):
				changes[field] = object[field]
		result.objects[str(_index(object.position))] = changes
	for enemy in enemies:
		var actor := {"position": _index(enemy.position), "last_known": _index(enemy.last_known)}
		for field: String in ENEMY_FIELDS:
			actor[field] = enemy[field]
		result.enemies[enemy.id] = actor
	return result


static func restore(saved: Dictionary, level: Dictionary, player: Dictionary, enemies: Array[Dictionary], discovered: Dictionary) -> bool:
	if int(saved.get("layout", -1)) != LAYOUT_VERSION or int(saved.get("seed", -1)) != level.seed or int(saved.get("depth", -1)) != level.depth:
		return false
	var position := _point(int(saved.get("player", -1)))
	if not GridPathfinder.is_walkable(level.tiles, position):
		return false
	if saved.get("district", "") != level.get("settlement", ""):
		return false
	if level.has("settlement") and not DistrictPlan.restore(level, saved.get("residents", {}), position):
		return false
	player.position = position
	for index in saved.get("discovered", []):
		if int(index) >= 0 and int(index) < level.width * level.height:
			discovered[_point(int(index))] = true
	for object: Dictionary in level.objects:
		var changes: Dictionary = saved.get("objects", {}).get(str(_index(object.position)), {})
		for field: String in OBJECT_FIELDS:
			if object.has(field) and changes.has(field):
				object[field] = changes[field]
	for enemy in enemies:
		var actor: Dictionary = saved.get("enemies", {}).get(enemy.id, {})
		if actor.is_empty():
			continue
		var tile := _point(int(actor.get("position", -1)))
		if not GridPathfinder.is_walkable(level.tiles, tile):
			continue
		enemy.position = tile
		enemy.last_known = _point(int(actor.get("last_known", _index(enemy.home))))
		for field: String in ENEMY_FIELDS:
			# JSON numbers parse as floats. Keep combat counters integral.
			var value: Variant = actor.get(field, enemy[field])
			enemy[field] = int(value) if field in ["memory_turns", "health"] else value
	return true


static func _index(point: Vector2i) -> int:
	return point.y * DungeonGenerator.WIDTH + point.x


static func _point(index: int) -> Vector2i:
	return Vector2i(index % DungeonGenerator.WIDTH, index / DungeonGenerator.WIDTH)
