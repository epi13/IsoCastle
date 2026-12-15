class_name SceneMotion
extends RefCounted

## Cosmetic motion sits between committed turns. All integration uses projected
## world units, not screen pixels, so pan/zoom, a dropped frame or a held input
## cannot alter occupancy, number of turns, or RNG state.
const CONTACT_LIFE := 0.68
const MAX_CONTACTS := 24

var elapsed := 0.0
var reduced := false
var steady := false
var sparse := false
var contacts: Array[Dictionary] = []
var _actors: Dictionary = {}
var _current_level: Dictionary = {}
var _next_frame := 0.0
var _moving := false


func configure(settings: Dictionary) -> void:
	reduced = bool(settings.get("reduced_motion", false))
	steady = reduced or bool(settings.get("reduced_flashing", false))
	sparse = bool(settings.get("reduced_particles", false))
	if reduced:
		contacts.clear()
		_actors.clear()
		_moving = false
		elapsed = 0.0


func set_level(level: Dictionary) -> void:
	# Even a reload of the exact same seed is a new scene.
	if not is_same(level, _current_level):
		_current_level = level
		_actors.clear()
		contacts.clear()
		_moving = false
		elapsed = 0.0
		_next_frame = 0.0


func advance(delta: float, speed: float) -> bool:
	if reduced:
		return false
	elapsed += maxf(0.0, delta) * clampf(speed, 0.5, 2.0)
	while not contacts.is_empty() and elapsed - float(contacts.front().time) >= CONTACT_LIFE:
		contacts.pop_front()
	if _moving or elapsed >= _next_frame:
		# Interpolated steps redraw each rendered frame. Idle scenery runs at a
		# lower cadence, never catching up missed frames on a hidden browser tab.
		_next_frame = elapsed + 1.0 / 25.0
		return true
	return false


static func _actor_key(entry: Dictionary) -> String:
	match entry.kind:
		"player":
			return "player"
		"enemy":
			return entry.value.id
		"resident":
			return entry.value.definition_id
	return ""


func _passing_lanes(entries: Array[Dictionary]) -> Dictionary:
	# Residents yield by swapping cells with the traveler. Arc around each
	# other rather than superimposing both silhouettes at the midpoint.
	if not _current_level.has("settlement") or not _actors.has("player"):
		return {}
	var source: Vector2i = _actors.player.target
	var target: Vector2i = source
	for entry in entries:
		if entry.kind == "player":
			target = entry.position
			break
	if source != target:
		for entry in entries:
			if entry.kind == "resident" and entry.position == source:
				var key := _actor_key(entry)
				if _actors.has(key) and _actors[key].target == target:
					var path := IsometricCamera.project_grid(target - source)
					var arc := Vector2(22, -12 if path.x * path.y >= 0 else 12)
					return {"player": arc, key: -arc}
	return {}


func pose_actors(entries: Array[Dictionary], visible: Dictionary) -> void:
	_moving = false
	if reduced:
		return
	var still_visible := {}
	var lanes := _passing_lanes(entries)
	for entry in entries:
		var key := _actor_key(entry)
		if key.is_empty():
			continue
		var target: Vector2i = entry.position
		var material: String = _current_level.tiles[target.y][target.x]
		var actor: Dictionary = _actors.get(key, {"target": target})
		var previous: Vector2i = actor.target
		if previous != target:
			# Turning around mid-stride starts the next trajectory at the current
			# rendered foot, rather than snapping to the previous destination.
			var distance := previous.distance_squared_to(target)
			if distance <= 2 and visible.has(previous):
				var stride := 0.16 * (sqrt(2.0) if distance == 2 else 1.0)
				if material == "water":
					stride *= 1.26
				if material == "ice":
					stride *= 1.13
				var source := IsometricCamera.project_grid(previous)
				var displacement := source - IsometricCamera.project_grid(target)
				var residual: Vector2 = actor.get("offset", Vector2.ZERO)
				actor = {"target": target, "origin": previous, "start": elapsed, "duration": stride,
					"lane": lanes.get(key, Vector2.ZERO), "from": displacement + residual.limit_length(18.0)}
			else:
				actor = {"target": target}
		if actor.has("start") and not visible.has(actor.origin):
			actor = {"target": target}
		if actor.has("start"):
			var t := clampf((elapsed - float(actor.start)) / float(actor.duration), 0.0, 1.0)
			var path := smoothstep(0.0, 1.0, t)
			var lift := 3.4 * sin(PI * t)
			if material == "ice":
				# Glide through the center and settle, entirely within the tile.
				path = 1.0 - (1.0 - t) * (1.0 - t) * cos(2.18 * t)
				lift *= 0.32
			actor.offset = Vector2(actor.from) * (1.0 - path) + Vector2(actor.lane) * sin(PI * t)
			entry.pose = {"offset": actor.offset, "lift": lift, "frame": mini(3, int(t * 4.0))}
			entry.sort += actor.offset.y * 1000.0 / (IsometricCamera.TILE_HEIGHT * 0.5)
			if t >= 1.0:
				if contacts.size() >= MAX_CONTACTS:
					contacts.pop_front()
				contacts.append({"at": target, "time": elapsed, "material": material,
					"direction": -Vector2(actor.from).normalized(), "player": key == "player"})
				actor = {"target": target}
			else:
				_moving = true
		still_visible[key] = actor
	# A newly revealed actor must not betray a previous position in the fog.
	_actors = still_visible


func bridge_drop(tile: Vector2i) -> float:
	var value := 0.0
	for step in contacts:
		if step.material == "bridge" and step.at == tile:
			var age: float = elapsed - step.time
			value += 3.9 * exp(-age * 9.0) * sin(age * 26.0)
	return clampf(value, -1.5, 2.5)


static func droplet(origin: Vector2, velocity: Vector2, gravity: float, age: float) -> Vector2:
	return origin + velocity * age + Vector2.DOWN * (0.5 * gravity * age * age)


func draw_contacts(canvas: CanvasItem, camera: IsometricCamera, visible: Dictionary) -> void:
	for step in contacts:
		if not visible.has(step.at) or step.material == "bridge":
			continue
		var age: float = elapsed - step.time
		var center := camera.grid_to_screen(step.at)
		var strength := (1.0 - age / CONTACT_LIFE) * (1.0 if step.player else 0.52)
		var wet: bool = step.material == "water"
		var ice: bool = step.material == "ice"
		var z := camera.zoom
		if wet:
			for lag in [0.0, 0.13]:
				if age > lag:
					ripple(canvas, center, (13.0 + 33.0 * (age - lag)) * z, Color("#beecf0", 0.72 * strength))
		elif ice:
			for side in [-1, 1]:
				var toe := center + Vector2(side * 5.0, 0.0) * z
				canvas.draw_line(toe - Vector2(step.direction) * 30.0 * z, toe, Color("#e5fbff", 0.72 * strength), 1.4 * z)
		if sparse:
			continue
		# Constant gravity and a surface-specific impulse. The two wavefronts
		# make splash contacts readable without advancing the gameplay RNG.
		var count := 8 if wet else 5
		var tint := Color("#b6edf7") if wet else (Color("#e7f7fd") if ice else Color("#e1c896"))
		for i in range(count):
			var side := 1.0 if i % 2 == 0 else -1.0
			var velocity := Vector2(side * (20 + (i * 17) % 39), -38 - (i * 31) % 46)
			if wet:
				velocity.y *= 1.55
			var point := droplet(Vector2(side * 9, 0), velocity, 535.0, age)
			if point.y < 0.0:
				canvas.draw_circle(center + point * z, (1.7 if wet else 1.25) * z, Color(tint, 0.84 * strength))


static func ripple(canvas: CanvasItem, center: Vector2, radius: float, tint: Color) -> void:
	var ring := PackedVector2Array()
	for i in range(17):
		var angle := TAU * i / 16.0
		ring.append(center + Vector2(cos(angle), 0.44 * sin(angle)) * radius)
	canvas.draw_polyline(ring, tint, 1.15, true)
