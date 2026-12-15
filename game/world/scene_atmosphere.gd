class_name SceneAtmosphere
extends RefCounted

## Palette, airflow and incident light for each location. These read only
## visual state, never the random stream that generates a room or an encounter.
const CLIMATES := {
	"greywake": ["rain", "ffca78"],
	"highwater": ["snow", "d9f3ff"],
	"crownkeep": ["cinders", "f7ba74"],
	"theme_mosswake_barrows": ["pollen", "dfed85"],
	"theme_sundered_delvings": ["dust", "ffc56d"],
	"theme_drowned_footings": ["drips", "a1e3c9"],
	"theme_lorn_ice_vaults": ["snow", "c2f6ff"],
	"theme_root_caught_cloister": ["leaves", "bdcf58"],
	"theme_quiet_workshops": ["sparks", "ffce80"],
	"theme_halls_of_lent_voices": ["wisps", "e9acd8"],
	"theme_bluecap_hollows": ["spores", "80ede3"],
	"theme_ember_underdeep": ["embers", "ff9954"],
	"theme_star_wheel_rooms": ["stars", "fddea1"],
	"theme_wind_carved_crown": ["gale", "d6e6d4"],
	"theme_the_unhoused_choir": ["echoes", "ffc3db"],
}
const SKY := {
	"greywake": ["50788d", "ddb58b", "587985", "38596a", "1d3545"],
	"highwater": ["334762", "acbdcd", "647c93", "394f69", "172c40"],
	"crownkeep": ["0d152e", "745069", "403d57", "282f4e", "121d34"],
}

var _place := ""
var _weather := ""
var _light := Color.WHITE
var _sky: GradientTexture2D
var _depth_fade: GradientTexture2D
var _halo: GradientTexture2D
var _time := 0.0
var _wind := 0.0
var _steady := false
var _reduced := false
var _sparse := false
var _phase := 0.0


func _init() -> void:
	# One sampled soft falloff shared by lamps, relics, reflections and sky.
	_halo = GradientTexture2D.new()
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)
	_halo.width = 96
	_halo.height = 96
	_halo.gradient = Gradient.new()
	_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_halo.gradient.add_point(0.4, Color(1, 1, 1, 0.32))
	_depth_fade = GradientTexture2D.new()
	_depth_fade.width = 8
	_depth_fade.height = 256
	_depth_fade.fill_to = Vector2(0, 1)
	_depth_fade.gradient = Gradient.new()
	_depth_fade.gradient.colors = PackedColorArray([Color("#081624", 0), Color("#061120", 0.94)])


func prepare(level: Dictionary, motion: SceneMotion) -> void:
	var place := String(level.get("settlement", level.get("theme", "")))
	if place != _place:
		_place = place
		var climate: Array = CLIMATES.get(place, ["dust", "f7d593"])
		_weather = climate[0]
		_light = Color(climate[1])
		if SKY.has(_place):
			var palette: Array = SKY[_place]
			_sky = GradientTexture2D.new()
			_sky.width = 8
			_sky.height = 256
			_sky.fill_to = Vector2(0, 1)
			_sky.gradient = Gradient.new()
			_sky.gradient.colors = PackedColorArray([Color(palette[0]), Color(palette[4])])
			_sky.gradient.add_point(0.34, Color(palette[1]))
			_sky.gradient.add_point(0.55, Color(palette[3]))
	_phase = posmod(int(level.seed), 593) / 593.0
	_time = motion.elapsed
	_steady = motion.steady
	_reduced = motion.reduced
	_sparse = motion.sparse
	_wind = 0.4 + 0.5 * sin(_time * 1.8 + _phase * TAU) + 0.15 * sin(_time * 4.3)


func halo(canvas: CanvasItem, point: Vector2, radii: Vector2, color: Color) -> void:
	canvas.draw_texture_rect(_halo, Rect2(point - radii, radii * 2.0), false, color)


func draw_horizon(canvas: CanvasItem, camera: IsometricCamera) -> void:
	if not SKY.has(_place):
		return
	var view := camera.viewport_rect
	var palette: Array = SKY[_place]
	var coast := _place == "greywake"
	var night := _place == "crownkeep"
	var left := view.position.x
	var right := view.end.x
	var horizon := view.position.y + view.size.y * 0.38
	var drift := camera.current_position.x * 0.025
	var sun := view.position + view.size * Vector2(0.22 if coast else 0.76, 0.18) - Vector2(drift, 0.0)
	canvas.draw_texture_rect(_sky, view, false)
	if night:
		for i in range(78):
			var point := view.position + Vector2(fposmod(i * 213.8 - drift * 0.3, view.size.x), fposmod(i * 59.3, view.size.y * 0.36))
			canvas.draw_circle(point, 0.8 + 0.55 * (i % 3), Color("#e3f2ff", 0.43))
	halo(canvas, sun, Vector2(146, 120), Color("#ffe7bf", 0.43 if coast else 0.22))
	canvas.draw_circle(sun, 29.0 if night else 22.0, Color("#faeacd", 0.83))
	if night:
		canvas.draw_circle(sun - Vector2(10, 7), 25.0, Color("#34314b"))
	for i in range(5):
		var veil := view.position + Vector2(100 + fposmod(i * 317.3 - 6.5 * _time - drift, view.size.x - 200), 46 + i * 23)
		halo(canvas, veil, Vector2(107.0, 13.0 + i * 3.0), Color(palette[1], 0.14 if night else 0.28))
	# Drift at separate depths. Layer edges wrap off-screen, never over the HUD.
	for band in range(2):
		var y := horizon + 25.0 * band
		var strip := PackedVector2Array([Vector2(left, view.end.y)])
		var offset := camera.current_position.x * (0.044 + 0.044 * band)
		for i in range(46):
			var x := view.size.x * i / 45.0
			var u := (x + offset) * 0.017 + band * 2.0
			var height := (37.0 + 27.0 * sin(u) + 9.0 * sin(u * 3.2) + 17.0 * cos(u * 1.6))
			var peak := Vector2(left + x, maxf(view.position.y + 4, y - height * (0.67 if coast else 1.65)))
			strip.append(peak)
		strip.append(Vector2(right, view.end.y))
		canvas.draw_colored_polygon(strip, Color(palette[2 + band]))
		if not coast:
			for i in range(2, strip.size() - 2):
				var peak := strip[i]
				if peak.y < strip[i-1].y and peak.y < strip[i+1].y:
					var ice := PackedVector2Array([strip[i-1], peak, strip[i+1], peak + Vector2(7, 19), peak + Vector2(-3, 11)])
					canvas.draw_colored_polygon(ice, Color("#dce5ed", 0.32 if not night else 0.14))
	# A distant quay or line of trees silhouettes the horizon.
	var ledge := Color(palette[4])
	for i in range(35):
		var x := left + 10.0 + fposmod(i * 109.37 - drift * 4.6, view.size.x - 20.0)
		var base := Vector2(x, horizon + 44.0)
		var height := 18.0 + fposmod(73.7 * i, 53.0)
		if coast or night:
			var peak := base - Vector2(0, height)
			var half := 6.0 + float(i % 3)
			canvas.draw_rect(Rect2(peak - Vector2(half, 0), Vector2(half * 2, height)), ledge)
			if night and i % 3 == 0:
				for tooth in range(3):
					canvas.draw_rect(Rect2(peak + Vector2(-half + tooth * 5, -4), Vector2(3, 5)), ledge)
			else:
				canvas.draw_colored_polygon(PackedVector2Array([peak + Vector2(-9, 0), peak - Vector2(0, height * 0.34), peak + Vector2(9, 0)]), ledge)
			canvas.draw_line(peak + Vector2(half - 1, 1), base + Vector2(half - 1, -1), Color(palette[2], 0.51))
			canvas.draw_rect(Rect2(peak + Vector2(-3, 6), Vector2(2, 5)), Color("#e9b474", 0.68))
		else:
			for layer in range(3):
				var width := 5 + 2 * layer
				var trunk := base - Vector2(0, height * (2 - layer) * 0.24)
				canvas.draw_colored_polygon(PackedVector2Array([trunk - Vector2(width, 0), trunk - Vector2(0, height * 0.51), trunk + Vector2(width, 0)]), ledge)
	# Ground every silhouette. The landing floats above water at the quay;
	# both mountain horizons fade down into a deeper rock shelf.
	var shore := horizon + 43.0
	canvas.draw_rect(Rect2(left, shore, view.size.x, 8 if coast else view.end.y - shore), ledge)
	if coast:
		canvas.draw_line(Vector2(left, shore + 8), Vector2(right, shore + 8), Color("#ccaa83", 0.42), 1.4)
	canvas.draw_texture_rect(_depth_fade, Rect2(left, shore, view.size.x, view.end.y - shore), false)
	var mist := Vector2(view.get_center().x + 13.0 * sin(_time * 0.35), horizon + 36.0)
	halo(canvas, mist, Vector2(0.59 * view.size.x, 84.0), Color(palette[1], 0.22))
	if coast:
		for i in range(54):
			var pt := Vector2(left + 15 + fposmod(97.0 * i - drift * 6.0 + 6.0 * sin(i + 1.2 * _time), view.size.x - 30.0),
				horizon + 57.0 + fposmod(91.7 * i, view.size.y * 0.46))
			var reflection := maxf(0.0, 1.0 - absf(pt.x - sun.x) / 110.0)
			canvas.draw_line(pt - Vector2(11, 0), pt + Vector2(11, 0), Color("#b7d4cf", 0.18 + reflection * 0.32))


func draw_ground(canvas: CanvasItem, center: Vector2, tile: String, stamp: int, zoom: float) -> void:
	var phase := posmod(stamp, 997) / 997.0
	var wave := phase * TAU + _time * 1.7
	if tile == "water" or tile == "river":
		# Glints shear separately from the broad atlas wave. Rain and ceiling
		# drips disturb the surface at different points in its cycle.
		var at := center + Vector2(12.0 * sin(wave), 7.0 * cos(phase * TAU)) * zoom
		var sheen := Color("#bbe8f1", 0.42 if _steady else 0.35 + 0.20 * sin(wave))
		canvas.draw_line(at - Vector2(6, 0) * zoom, at + Vector2(9, 0) * zoom, sheen, 1.25 * zoom)
		if not _reduced and (_weather in ["rain", "drips"] or posmod(stamp, 4) == 0):
			var t := fposmod(_time * 0.73 + phase, 1.0)
			if t < 0.60:
				SceneMotion.ripple(canvas, center, (2.0 + 26.0 * t) * zoom, Color("#bdedec", 0.56 * (1.0 - t / 0.60)))
		return
	if tile == "ice":
		var glint := center + Vector2(sin(wave) * 12.0, cos(wave) * 4.0) * zoom
		halo(canvas, glint, Vector2(24, 10) * zoom, Color("#c3f6ff", 0.20))
		return
	if tile != "floor":
		return
	if _weather == "rain" and posmod(stamp, 3) == 0:
		halo(canvas, center, Vector2(31, 13) * zoom, Color("#b8ddea", 0.19))
		var fall := fposmod(_time * 1.4 + phase, 1.0)
		if fall < 0.45 and not _reduced:
			SceneMotion.ripple(canvas, center, (1.5 + 14.0 * fall) * zoom, Color("#bcd8e5", 0.4 * (1.0 - fall / 0.45)))
	elif _weather in ["pollen", "leaves", "spores"] and posmod(stamp, 4) == 0:
		# A clump of bent shoots near a joint, with shared wind and local sway.
		var root := center + Vector2(14.0 * signf(phase - 0.5), 7.0) * zoom
		for i in range(3):
			var bend := Vector2(2.7 * _wind + 1.4 * sin(wave + i) + (i - 1) * 3.5, -6.5 + sin(i * 3.7 + phase) * 3.5)
			canvas.draw_line(root, root + bend * zoom, Color(_light, 0.51), 1.25 * zoom)
	elif _weather == "snow" and posmod(stamp, 3) == 0:
		halo(canvas, center + Vector2(5, 7) * zoom, Vector2(32, 13) * zoom, Color("#d8e8f3", 0.30))
	elif _weather in ["embers", "cinders"] and posmod(stamp, 6) == 0:
		var heat := 0.24 if _steady else 0.22 + 0.07 * sin(wave)
		halo(canvas, center, Vector2(31, 16) * zoom, Color("#ff8546", heat))
		canvas.draw_polyline(PackedVector2Array([center - Vector2(13,-4) * zoom, center + Vector2(-2,-1) * zoom, center + Vector2(1,1) * zoom, center + Vector2(11,-3) * zoom]), Color(_light, heat + 0.20), zoom)
	elif _weather == "dust" and posmod(stamp, 3) == 0:
		for i in range(3):
			var chip := center + Vector2(10 * i - 11, 5 * sin(i + phase * 5)) * zoom
			canvas.draw_line(chip, chip + Vector2(4, 2) * zoom, Color("#45332d", 0.66), 3.0 * zoom)
			canvas.draw_line(chip, chip + Vector2(3, 1) * zoom, Color("#c89e73", 0.66), zoom)


func draw_wall(canvas: CanvasItem, foot: Vector2, variant: int, stamp: int, zoom: float) -> void:
	if variant >= 4:
		return
	var local_time := _time + posmod(stamp, 67)
	var pulse := 0.55 if _steady else 0.55 + 0.08 * sin(local_time * 2.8) + 0.04 * sin(local_time * 5.4)
	if variant == 3 or (variant == 2 and _weather == "dust"):
		var light_position := foot + Vector2(-1, -60 if variant == 3 else -56) * zoom
		halo(canvas, light_position, Vector2(57, 50) * zoom, Color(_light, pulse))
		halo(canvas, foot - Vector2(0, 7) * zoom, Vector2(49, 21) * zoom, Color(_light, pulse * 0.42))
	elif variant == 2 and _weather in ["snow", "echoes", "spores", "stars", "embers"]:
		halo(canvas, foot - Vector2(0, 60) * zoom, Vector2(42, 52) * zoom, Color(_light, pulse * 0.56))
	elif variant == 2 and _weather == "sparks":
		var axle := foot + Vector2(-6, -62) * zoom
		for i in range(4):
			var arm := Vector2.from_angle(local_time * 0.55 + i * PI * 0.5) * zoom
			canvas.draw_line(axle + 3.0 * arm, axle + 14.0 * arm, Color(_light, 0.88), 2.2 * zoom)
	elif variant == 2 and _weather in ["gale", "wisps"]:
		var tip := foot + Vector2(23, -89) * zoom
		canvas.draw_polyline(PackedVector2Array([tip, tip + Vector2(9, 4.0 * _wind) * zoom, tip + Vector2(17, 7.0 * _wind - 3.0) * zoom]), Color(_light, 0.80), 1.7 * zoom)


func draw_air(canvas: CanvasItem, camera: IsometricCamera) -> void:
	if _reduced:
		return
	var view := camera.viewport_rect.grow(-14.0)
	var rain := _weather in ["rain", "drips"]
	var snow := _weather in ["snow", "gale"]
	var fire := _weather in ["cinders", "sparks", "embers"]
	var count := 84 if rain or snow else 40
	if _sparse:
		count = count / 3
	for i in range(count):
		var depth := 0.45 + fposmod(i * 0.2371, 0.55)
		var age := _time + float(i * 183 % 557) * 0.19 + _phase
		var fall := 255.0 if rain else (44.0 if snow else -20.0)
		if _weather in ["dust", "leaves", "pollen"]:
			fall = 13.0
		var drift := -54.0 if rain else (38.0 if snow else 9.0)
		if _weather == "gale":
			drift = 124.0
		if _weather == "drips":
			drift = 0.0
		var p := Vector2(age * drift, age * fall) * depth - camera.current_position * depth * 0.47
		if not rain:
			p.x += sin(age * 1.7 + i) * 8.0 + _wind * 3.5
			p.y += cos(age + i) * 3.5
		p = view.position + Vector2(fposmod(p.x + i * 121.31, view.size.x), fposmod(p.y + i * 51.73, view.size.y))
		var fade := clampf(minf(minf(p.x - view.position.x, view.end.x - p.x), minf(p.y - view.position.y, view.end.y - p.y)) / 32.0, 0.0, 1.0)
		var alpha := fade * depth * (0.56 if _steady else 0.52 + 0.20 * sin(age * 1.9))
		if rain:
			canvas.draw_line(p, p + Vector2(drift * 0.05, 12.0) * depth, Color("#c5e2ed", alpha * 0.65), 1.1)
		elif _weather in ["gale", "leaves"]:
			canvas.draw_line(p, p + Vector2(9.0 if snow else 4.0, -1.7 * _wind) * depth, Color(_light, alpha), 1.8)
		elif _weather in ["wisps", "echoes", "stars"]:
			halo(canvas, p, Vector2(9, 15) * depth, Color(_light, alpha * 0.52))
			canvas.draw_line(p - Vector2(0, 2), p + Vector2(0, 2), Color(_light, alpha), 1.3)
			if _weather == "stars":
				canvas.draw_line(p - Vector2(2, 0), p + Vector2(2, 0), Color(_light, alpha), 1.3)
		else:
			if fire or _weather == "spores":
				halo(canvas, p, Vector2(9, 9) * depth, Color(_light, alpha * 0.58))
			canvas.draw_circle(p, depth * (2.15 if snow or fire else 1.7), Color(_light, alpha))
