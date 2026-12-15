class_name VaultChart
extends Control

const INK := Color("#172831")
const PARCHMENT := Color("#d9bc7e")
const CYAN := Color("#7ae4ef")
const AMBER := Color("#ffae51")

var level: Dictionary
var seen: Dictionary
var traveler: Vector2i
var host: Vector2i
var host_marked: bool
var surveyed: bool
var threats: Array[Vector2i] = []
var people: Array[Vector2i] = []
var route: Array[Vector2i] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 375
	if host_marked or surveyed:
		route = GridPathfinder.find_path(level.tiles, traveler, level.exit)


func _project(tile: Vector2i) -> Vector2:
	var midpoint := Vector2i(int(level.width) / 2, int(level.height) / 2)
	return size * 0.5 + IsometricCamera.project_grid(tile - midpoint) * _scale()


func _scale() -> float:
	var span := float(level.width + level.height)
	return minf((size.x - 32.0) / (48.0 * span), (size.y - 24.0) / (24.0 * span))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#09141d"))
	var w := 48.0 * _scale()
	var h := w * 0.5
	var diamond := PackedVector2Array([Vector2(0, -h), Vector2(w, 0), Vector2(0, h), Vector2(-w, 0)])
	for y in range(level.height):
		for x in range(level.width):
			var p := Vector2i(x, y)
			if not GridPathfinder.is_walkable(level.tiles, p) or not (surveyed or seen.has(p)):
				continue
			var color := Color("#526673") if seen.has(p) else INK
			match level.tiles[y][x]:
				"ice": color = Color("#79a5b4")
				"water": color = Color("#326880")
				"bridge": color = Color("#9a7351")
			draw_set_transform(_project(p))
			draw_colored_polygon(diamond, color)
	draw_set_transform(Vector2.ZERO)
	if route.size() > 1:
		var path := PackedVector2Array()
		for p in route:
			path.append(_project(p))
		draw_polyline(path, Color("#d6b773be"), 2.5, true)
	for object: Dictionary in level.objects:
		if object.get("opened", false) or object.get("hidden", false) or object.get("taken", false) or object.get("disarmed", false):
			continue
		var point := _project(object.position)
		if object.type in ["echo", "landmark"]:
			draw_circle(point, 6, CYAN if object.type == "echo" else AMBER, false, 2.5)
		elif seen.has(object.position):
			if object.type == "trap":
				draw_circle(point, 3, Color("#c690d9"))
			elif object.type in ["chest", "key"]:
				draw_rect(Rect2(point - Vector2(3, 3), Vector2(6, 6)), PARCHMENT)
	for position in threats:
		draw_circle(_project(position), 4, Color("#fa7761"))
	if people.is_empty():
		draw_circle(_project(host), 4, Color("#98da8f"))
	for index in people.size():
		var mark := _project(people[index])
		draw_circle(mark, 10, INK)
		draw_circle(mark, 8, Color("#98da8f"))
		draw_string(ThemeDB.fallback_font, mark + Vector2(-4, 4), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	var exit := _project(level.exit)
	for i in range(-1, 2):
		draw_line(exit + Vector2(-6, i * 4), exit + Vector2(6, i * 4), PARCHMENT, 2.5)
	var origin := _project(traveler)
	draw_circle(origin, 7, INK)
	draw_circle(origin, 5, Color.WHITE)
