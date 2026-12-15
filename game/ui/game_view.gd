class_name GameView
extends Control

signal return_to_menu

const TILE_WIDTH := IsometricCamera.TILE_WIDTH
const TILE_HEIGHT := IsometricCamera.TILE_HEIGHT
const PLAYER_ANIMATIONS := ["idle", "walk", "run", "melee_attack", "ranged_attack", "cast", "hit", "block", "use_item", "interact", "death", "victory"]
const ENEMY_ANIMATIONS := ["idle", "move", "attack", "hit", "special", "death"]
const NPC_ANIMATIONS := ["idle", "walk", "interact", "sleep"]

var level: Dictionary = {}
var chapter: Dictionary = {}
var depth := 0
var player: Dictionary = {}
var enemies: Array[Dictionary] = []
var visible_tiles: Dictionary = {}
var discovered: Dictionary = {}
var combat_log: PackedStringArray = []
var item_catalog: Dictionary = {}
var spell_catalog: Dictionary = {}
var hud_label: RichTextLabel
var log_label: RichTextLabel
var help_label: Label
var modal: PanelContainer
var modal_title: Label
var modal_body: RichTextLabel
var modal_actions: VBoxContainer
var hover_tile := Vector2i(-1, -1)
var turn_seed := 0
var screenshot_mode := false
var texture_cache: Dictionary = {}
var floor_texture: Texture2D
var wall_texture: Texture2D
var effect_state: Dictionary = {}
var npc: Dictionary = {}
var landing_visitors: Array[Dictionary] = []
var debug_enabled := false
var inventory_drag_active := false
var inventory_slot_controls: Array[InventorySlot] = []
var inventory_focus_source: Dictionary = {}
var camera_model := IsometricCamera.new()
var world_view_rect := Rect2(Vector2(12, 62), Vector2(930, 580))
var sidebar_expanded := true
var camera_dragging := false
var player_direction := "s"
var player_animation := "idle"
var player_animation_started := 0
var motion := SceneMotion.new()
var environment := SceneAtmosphere.new()
var _actor_pose: Dictionary = {}
var top_bar: ColorRect
var place_label: Label
var side_panel: ColorRect
var side_divider: HSeparator
var bottom_bar: ColorRect
var sidebar_toggle: Button
var quick_actions: HBoxContainer


func _ready() -> void:
	motion.configure(SettingsService.values)
	set_process(true)
	set_process_unhandled_input(true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for item: Dictionary in ContentDB.all("items"):
		item_catalog[item.id] = item
	for spell: Dictionary in ContentDB.all("spells"):
		spell_catalog[spell.id] = spell
	_build_hud()
	resized.connect(_layout_interface)
	_restore_or_start()
	_resume_location()
	_layout_interface()
	WebBridge.set_screen("gameplay")
	WebBridge.set_value("turn", int(GameSession.state.world.turn))
	WebBridge.publish_inventory(GameSession.state.inventory, GameSession.state.equipment)


func _process(delta: float) -> void:
	var redraw := camera_model.update(1.0 if motion.reduced else delta)
	if motion.advance(delta, float(SettingsService.get_value("animation_speed"))):
		redraw = true
	if player_animation != "idle" and Time.get_ticks_msec() - player_animation_started > 460:
		player_animation = "idle"
		redraw = true
	if not effect_state.is_empty():
		var elapsed := (Time.get_ticks_msec() - int(effect_state.started)) / 1000.0
		if elapsed >= 0.48:
			effect_state.clear()
			redraw = true
		else:
			effect_state.frame = 1 if motion.steady else mini(3, int(elapsed / 0.12))
			redraw = true
	if redraw:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_layout_interface()
	if what == NOTIFICATION_DRAG_END and inventory_drag_active:
		inventory_drag_active = false
		for slot_control: InventorySlot in inventory_slot_controls:
			if is_instance_valid(slot_control):
				slot_control.self_modulate = Color.WHITE
		if not inventory_focus_source.is_empty():
			for slot_control: InventorySlot in inventory_slot_controls:
				if slot_control.source == inventory_focus_source:
					slot_control.grab_focus.call_deferred()
					break


func _build_hud() -> void:
	top_bar = ColorRect.new()
	top_bar.color = Color("#101925f4")
	add_child(top_bar)

	place_label = Label.new()
	place_label.name = "PlaceLabel"
	place_label.text = "MOSSWAKE BARROWS  •  THE BELL BELOW"
	place_label.add_theme_font_size_override("font_size", 18)
	place_label.add_theme_color_override("font_color", Color("#e8c77f"))
	add_child(place_label)

	help_label = Label.new()
	help_label.text = "Move %s/%s/%s/%s  •  %s interact  •  %s cast  •  %s ranged  •  %s inventory  •  %s pause" % [
		SettingsService.primary_binding_text("move_north"), SettingsService.primary_binding_text("move_west"),
		SettingsService.primary_binding_text("move_south"), SettingsService.primary_binding_text("move_east"),
		SettingsService.primary_binding_text("interact"), SettingsService.primary_binding_text("cast_prepared"),
		SettingsService.primary_binding_text("ranged_attack"), SettingsService.primary_binding_text("inventory"),
		SettingsService.primary_binding_text("ui_cancel"),
	]
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_label.add_theme_font_size_override("font_size", 13)
	help_label.add_theme_color_override("font_color", Color("#9bb0b7"))
	add_child(help_label)

	side_panel = ColorRect.new()
	side_panel.color = Color("#101822f5")
	add_child(side_panel)

	sidebar_toggle = Button.new()
	sidebar_toggle.name = "SidebarToggle"
	sidebar_toggle.text = "Hide panel"
	sidebar_toggle.tooltip_text = "Collapse the character, objective, and event panel"
	sidebar_toggle.pressed.connect(_toggle_sidebar)
	sidebar_toggle.add_theme_font_size_override("font_size", 13)
	add_child(sidebar_toggle)

	hud_label = RichTextLabel.new()
	hud_label.bbcode_enabled = true
	hud_label.fit_content = false
	hud_label.scroll_active = true
	hud_label.add_theme_font_size_override("normal_font_size", 16)
	hud_label.add_theme_color_override("default_color", Color("#e8e0d1"))
	add_child(hud_label)

	side_divider = HSeparator.new()
	add_child(side_divider)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_active = true
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 14)
	log_label.add_theme_color_override("default_color", Color("#d4d9d7"))
	add_child(log_label)

	bottom_bar = ColorRect.new()
	bottom_bar.color = Color("#111923f2")
	add_child(bottom_bar)
	quick_actions = HBoxContainer.new()
	quick_actions.name = "QuickActions"
	quick_actions.add_theme_constant_override("separation", 7)
	add_child(quick_actions)
	_add_quick_button("Inventory", _show_inventory, "inventory")
	_add_quick_button("Spellbook", _show_spellbook, "spellbook")
	_add_quick_button("Character", _show_character_sheet)
	_add_quick_button("Journal", _show_journal, "journal")
	_add_quick_button("Map", _show_map_help, "map")
	_add_quick_button("Pause", _show_pause, "ui_cancel")

	modal = PanelContainer.new()
	# Paint beyond the content box without moving chart or inventory hit targets.
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#0d1e2d")
	frame.border_color = Color("#bc985f")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(5)
	frame.set_content_margin_all(0.0)
	frame.set_expand_margin_all(18.0)
	frame.shadow_size = 8
	modal.add_theme_stylebox_override("panel", frame)
	modal.visible = false
	modal.z_index = 100
	add_child(modal)
	var modal_box := VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 12)
	modal.add_child(modal_box)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 32)
	modal_title.add_theme_color_override("font_color", Color("#e0bd76"))
	modal_box.add_child(modal_title)
	modal_body = RichTextLabel.new()
	modal_body.bbcode_enabled = true
	modal_body.custom_minimum_size = Vector2(700, 390)
	modal_body.add_theme_font_size_override("normal_font_size", 17)
	modal_box.add_child(modal_body)
	modal_actions = VBoxContainer.new()
	modal_actions.add_theme_constant_override("separation", 6)
	modal_box.add_child(modal_actions)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(_close_modal)
	modal_box.add_child(close)
	_layout_interface()


func _add_quick_button(text_value: String, callback: Callable, action: String = "") -> void:
	var button := Button.new()
	button.text = text_value if action.is_empty() else "%s  [%s]" % [text_value, SettingsService.primary_binding_text(action)]
	button.custom_minimum_size = Vector2(104, 42)
	button.pressed.connect(callback)
	quick_actions.add_child(button)


func _layout_interface() -> void:
	if top_bar == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var top_height := 54.0
	var bottom_height := 66.0
	var expanded_width := clampf(size.x * 0.19, 300.0, 560.0)
	var sidebar_width := expanded_width if sidebar_expanded else 58.0
	var sidebar_x := size.x - sidebar_width
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(size.x, top_height)
	place_label.position = Vector2(22, 12)
	place_label.size = Vector2(minf(480.0, size.x * 0.38), 30)
	help_label.visible = size.x >= 1120.0
	help_label.position = Vector2(maxf(430.0, sidebar_x - 720.0), 14)
	help_label.size = Vector2(maxf(180.0, sidebar_x - help_label.position.x - 18.0), 24)
	side_panel.position = Vector2(sidebar_x, top_height)
	side_panel.size = Vector2(sidebar_width, size.y - top_height)
	sidebar_toggle.position = Vector2(sidebar_x + 8, top_height + 8)
	sidebar_toggle.size = Vector2(sidebar_width - 16, 34)
	sidebar_toggle.text = "Hide panel" if sidebar_expanded else "»"
	var side_padding := 20.0
	var side_content_x := sidebar_x + side_padding
	var side_content_width := maxf(10.0, sidebar_width - side_padding * 2.0)
	var available_side_height := maxf(240.0, size.y - top_height - 58.0)
	var summary_height := clampf(available_side_height * 0.51, 280.0, 460.0)
	hud_label.position = Vector2(side_content_x, top_height + 54)
	hud_label.size = Vector2(side_content_width, summary_height - 12.0)
	side_divider.position = Vector2(side_content_x, top_height + 54 + summary_height)
	side_divider.size = Vector2(side_content_width, 8)
	log_label.position = Vector2(side_content_x, side_divider.position.y + 14)
	log_label.size = Vector2(side_content_width, maxf(100.0, size.y - log_label.position.y - 18.0))
	hud_label.visible = sidebar_expanded
	side_divider.visible = sidebar_expanded
	log_label.visible = sidebar_expanded
	bottom_bar.position = Vector2(0, size.y - bottom_height)
	bottom_bar.size = Vector2(sidebar_x, bottom_height)
	quick_actions.position = Vector2(16, size.y - bottom_height + 10)
	quick_actions.size = Vector2(maxf(300.0, sidebar_x - 32.0), bottom_height - 18.0)
	world_view_rect = Rect2(Vector2(12, top_height + 10), Vector2(maxf(320.0, sidebar_x - 24.0), maxf(240.0, size.y - top_height - bottom_height - 20.0)))
	var level_size := Vector2i(int(level.get("width", 1)), int(level.get("height", 1)))
	camera_model.configure(world_view_rect, level_size)
	if not player.is_empty():
		camera_model.focus_grid(player.get("position", Vector2i.ZERO))
	var modal_size := Vector2(minf(900.0, size.x - 80.0), minf(650.0, size.y - 80.0))
	modal.size = modal_size
	modal.position = (size - modal_size) * 0.5
	modal_body.custom_minimum_size = Vector2(maxf(420.0, modal_size.x - 60.0), maxf(180.0, modal_size.y - 185.0))
	queue_redraw()


func _toggle_sidebar() -> void:
	sidebar_expanded = not sidebar_expanded
	_layout_interface()
	WebBridge.set_value("sidebar_expanded", sidebar_expanded)


func _restore_or_start() -> void:
	combat_log.clear()
	turn_seed = 0
	var stored: Dictionary = GameSession.state.get("player", {})
	if stored.is_empty():
		stored = {
			"name": "Wayfarer", "background": "Returned Apprentice", "practice": "cinderweave",
			"level": 1, "xp": 0, "might": 3, "finesse": 3, "resolve": 4,
			"max_health": 28, "health": 28, "max_mana": 18, "mana": 18,
			"accuracy": 68, "evasion": 8, "armor": 1, "speed": 100, "critical": 5,
			"silver": 40, "statuses": [], "alive": true,
		}
	player = stored.duplicate(true)
	player["base_armor"] = int(player.get("base_armor", player.get("armor", 1)))
	player["position"] = Vector2i.ZERO
	player["alive"] = int(player.get("health", 1)) > 0
	if GameSession.state.inventory.is_empty() and GameSession.state.get("player", {}).is_empty():
		GameSession.state.inventory = [
			{"id": "weapon_club", "count": 1, "identified": true, "state": "ordinary"},
			{"id": "consumable_redroot_draught", "count": 2, "identified": true, "state": "ordinary"},
		]
	if GameSession.state.known_spells.is_empty():
		GameSession.state.known_spells = ["spell_coal_spark"]
	_apply_equipment_stats()


func _resume_location() -> void:
	var world: Dictionary = GameSession.state.world
	var district: String = world.get("district", "")
	if ContentDB.has_entry("settlements", district):
		TownLife.welcome(self, district)
	else:
		_enter_depth(int(world.get("floor", 0)), true)


func _enter_depth(new_depth: int, resuming: bool = false) -> void:
	GameSession.state.world.erase("district")
	WebBridge.set_value("district", "")
	depth = new_depth
	var themes := ContentDB.all("themes")
	var theme: Dictionary = themes[depth % themes.size()]
	chapter = ContentDB.get_entry("chapters", theme.id)
	var generator := DungeonGenerator.new()
	level = generator.generate(int(GameSession.state.seed) + depth * 104729, theme.id, depth)
	if level.is_empty():
		push_error("Dungeon generation failed")
		return
	floor_texture = load(theme.floor_tile)
	wall_texture = load(theme.wall_tile)
	AudioDirector.play_music(theme.ambient_track)
	discovered.clear()
	effect_state.clear()
	player.position = level.start
	enemies.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(level.seed) + 101
	var rooms: Array = level.rooms.slice(1, -1)
	var count := 3 if GameSession.state.difficulty == "story" else (6 if GameSession.state.difficulty == "grim" else 4)
	var offset := rng.randi_range(0, chapter.encounters.size() - 1)
	while not rooms.is_empty() and enemies.size() < count:
		var room: Rect2i = rooms.pop_at(rng.randi_range(0, rooms.size() - 1))
		var position := room.position + room.size / 2
		if position.distance_squared_to(level.start) < 49:
			continue
		var i := enemies.size()
		var id: String = chapter.encounters[(offset + i) % chapter.encounters.size()]
		var definition := ContentDB.get_entry("enemies", id)
		var stats: Dictionary = definition.stats
		var max_health := mini(int(stats.health), 15 + depth * 3)
		enemies.append({
			"id": "%s_%d" % [definition.id, i], "definition_id": definition.id, "name": definition.name,
			"position": position, "home": position,
			"health": max_health, "max_health": max_health, "armor": 1 + depth / 4,
			"accuracy": int(stats.accuracy), "evasion": int(stats.evasion), "might": int(stats.might),
			"speed": int(stats.speed), "resistances": definition.resistances,
			"vision": int(definition.perception.vision), "hearing": int(definition.perception.hearing),
			"archetype": definition.ai_archetype, "reach": 1, "range": 6,
			"state": "idle", "last_known": position, "memory_turns": 0, "alive": true,
			"direction": "s", "animation": "idle", "animation_started": 0,
		})
	var npc_definition := ContentDB.get_entry("npcs", chapter.witness)
	var npc_position: Vector2i = level.start
	for direction: Vector2i in GridPathfinder.DIRECTIONS:
		var candidate: Vector2i = level.start + direction
		if GridPathfinder.is_walkable(level.tiles, candidate) and _enemy_at(candidate) < 0:
			npc_position = candidate
			break
	npc = {
		"definition_id": npc_definition.id, "name": npc_definition.name,
		"role": npc_definition.role, "position": npc_position,
		"sprite": npc_definition.sprite, "portrait": npc_definition.portrait,
		"activity": _scheduled_activity(npc_definition)
	}
	_place_landing_visitors(npc_position)
	var checkpoint: Dictionary = GameSession.state.world.get("checkpoint", {})
	var restored := FloorCheckpoint.restore(checkpoint, level, player, enemies, discovered)
	if restored:
		turn_seed = int(checkpoint.turn_seed)
	else:
		GameSession.state.world.erase("checkpoint")
	GameSession.state.world.floor = depth
	GameSession.state.world.location = "postgame_greywake" if GameSession.state.flags.get("campaign_complete", false) else theme.id
	place_label.text = "%s  •  DEPTH %d" % [String(theme.name).to_upper(), depth + 1]
	_recalculate_visibility()
	_log("[color=#e0bd76]%s[/color]  •  %s" % [theme.name, chapter.echo])
	_log("%s: speak to %s for a route. %s: view chart." % [
		SettingsService.primary_binding_text("interact"), npc.name, SettingsService.primary_binding_text("map")])
	_advance_campaign_for_depth(restored)
	_unlock_practice_spell()
	# Stair recovery is a travel reward, never a side effect of resuming an
	# older save whose layout does not carry a compatible floor checkpoint.
	if not restored and depth > 0 and not resuming:
		var rest := 1.0 if GameSession.state.difficulty == "story" else (0.25 if GameSession.state.difficulty == "journey" else 0.0)
		player.health = mini(int(player.max_health), int(player.health) + roundi(int(player.max_health) * rest))
		player.mana = mini(int(player.max_mana), int(player.mana) + roundi(int(player.max_mana) * rest))
	WebBridge.set_value("floor", depth + 1)
	WebBridge.set_value("turn", int(GameSession.state.world.turn))
	_update_hud()
	camera_model.set_zoom(float(SettingsService.get_value("world_zoom")))
	_layout_interface()
	camera_model.reset_pan(player.position, true)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if inventory_drag_active:
		return
	if event is InputEventMouseMotion:
		if camera_dragging:
			camera_model.pan_screen(event.relative)
		else:
			hover_tile = screen_to_grid(event.position) if world_view_rect.has_point(event.position) else Vector2i(-1, -1)
		queue_redraw()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			camera_dragging = event.pressed and world_view_rect.has_point(event.position)
			get_viewport().set_input_as_handled()
			return
		if event.pressed and world_view_rect.has_point(event.position) and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_adjust_world_zoom(0.10 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.10)
			get_viewport().set_input_as_handled()
			return
	if not event.is_pressed() or event.is_echo():
		return
	if modal.visible:
		if event.is_action_pressed("ui_cancel"):
			_close_modal()
		return
	if event.is_action_pressed("ui_cancel"):
		_show_pause()
		return
	if event.is_action_pressed("inventory"):
		_show_inventory()
		return
	if event.is_action_pressed("spellbook"):
		_show_spellbook()
		return
	if event.is_action_pressed("journal"):
		_show_journal()
		return
	if event.is_action_pressed("map"):
		_show_map_help()
		return
	if event.is_action_pressed("search"):
		_search()
		return
	if event.is_action_pressed("interact"):
		_interact()
		return
	if event.is_action_pressed("quick_save"):
		_save()
		return
	if event.is_action_pressed("quick_load"):
		_load()
		return
	if event.is_action_pressed("camera_zoom_in"):
		_adjust_world_zoom(0.10)
		return
	if event.is_action_pressed("camera_zoom_out"):
		_adjust_world_zoom(-0.10)
		return
	if event.is_action_pressed("camera_reset"):
		camera_model.reset_pan(player.position)
		return
	if event.is_action_pressed("toggle_sidebar"):
		_toggle_sidebar()
		return
	if event.is_action_pressed("screenshot_mode"):
		screenshot_mode = not screenshot_mode
		for child in get_children():
			if child != modal:
				child.visible = not screenshot_mode
		queue_redraw()
		return
	if event.is_action_pressed("toggle_overlay"):
		debug_enabled = not debug_enabled
		_update_hud()
		return
	if event.is_action_pressed("cast_prepared"):
		_cast_first_spell()
		return
	if event.is_action_pressed("ranged_attack"):
		_ranged_attack()
		return
	if event.is_action_pressed("quick_item"):
		_use_first_consumable()
		return
	var direction := Vector2i.ZERO
	if event.is_action_pressed("move_north"): direction = Vector2i(0, -1)
	elif event.is_action_pressed("move_south"): direction = Vector2i(0, 1)
	elif event.is_action_pressed("move_west"): direction = Vector2i(-1, 0)
	elif event.is_action_pressed("move_east"): direction = Vector2i(1, 0)
	elif event.is_action_pressed("move_northwest"): direction = Vector2i(-1, -1)
	elif event.is_action_pressed("move_northeast"): direction = Vector2i(1, -1)
	elif event.is_action_pressed("move_southwest"): direction = Vector2i(-1, 1)
	elif event.is_action_pressed("move_southeast"): direction = Vector2i(1, 1)
	elif event.is_action_pressed("wait_turn"):
		_finish_player_action(0)
		return
	if direction != Vector2i.ZERO:
		_try_move(direction)


func _adjust_world_zoom(delta: float) -> void:
	camera_model.set_zoom(camera_model.zoom + delta)
	SettingsService.set_value("world_zoom", camera_model.zoom)
	camera_model.focus_grid(player.position)
	_update_hud()
	queue_redraw()


func _try_move(direction: Vector2i) -> void:
	if not bool(player.alive):
		return
	var target: Vector2i = player.position + direction
	if direction.x != 0 and direction.y != 0:
		if not GridPathfinder.is_walkable(level.tiles, player.position + Vector2i(direction.x, 0)) or not GridPathfinder.is_walkable(level.tiles, player.position + Vector2i(0, direction.y)):
			_log("The corner is too tight to pass.")
			return
	var enemy_index := _enemy_at(target)
	if enemy_index >= 0:
		_melee_attack(enemy_index)
		return
	if not GridPathfinder.is_walkable(level.tiles, target):
		_log("Follow the marked streets or take a bridge." if level.has("settlement") else "Stone and old mortar bar the way.")
		return
	if level.has("settlement"):
		DistrictPlan.pass_resident(level, player.position, target)
	player_direction = _direction_name(direction)
	_start_player_animation("walk")
	player.position = target
	camera_model.focus_grid(player.position)
	var terrain: String = level.tiles[target.y][target.x]
	var noise := 3 if terrain == "water" else (2 if terrain == "bridge" else 1)
	for object: Dictionary in level.objects:
		if object.position == target and object.type == "trap" and bool(object.hidden) and not bool(object.disarmed):
			var trap_damage := 3 + depth
			player.health = maxi(0, int(player.health) - trap_damage)
			player.alive = int(player.health) > 0
			object.hidden = false
			_log("[color=#e88768]A hidden trap deals %d damage![/color]" % trap_damage)
			noise = 3
	if target == level.exit:
		_log(TownLife.prompt(self) if level.has("settlement") else "Gold stair. Press %s to continue." % SettingsService.primary_binding_text("interact"))
	else:
		for site: Dictionary in level.objects:
			if site.type in ["echo", "landmark"] and not site.opened and site.position.distance_squared_to(target) <= 2:
				_log("[color=#9ed8e3]%s: %s[/color]" % [SettingsService.primary_binding_text("interact"), chapter[site.type]])
				break
	_finish_player_action(noise)


func _melee_attack(enemy_index: int) -> void:
	player_direction = _direction_name(enemies[enemy_index].position - player.position)
	_start_player_animation("melee_attack")
	var weapon: Dictionary = item_catalog.get(_equipped_weapon_id(), item_catalog.get("weapon_club", {"damage": [1, 4], "damage_type": "crush"}))
	var result := CombatRules.attack(player, enemies[enemy_index], weapon, _next_seed())
	AudioDirector.play_sfx("res://assets/sounds/weapons/blade_hit.wav" if result.hit else "res://assets/sounds/weapons/blade_swing.wav")
	if result.hit:
		enemies[enemy_index] = CombatRules.apply_damage(enemies[enemy_index], result)
		_log("You hit %s for [color=#f1c574]%d %s[/color]%s." % [
			enemies[enemy_index].name, int(result.damage), result.damage_type,
			" — critical!" if result.critical else ""
		])
		if not bool(enemies[enemy_index].alive):
			_log("[color=#a8d49d]%s falls.[/color]" % enemies[enemy_index].name)
			_gain_xp(8 + depth * 3)
	else:
		_log("You miss %s (%d%% chance)." % [enemies[enemy_index].name, int(result.accuracy)])
	_finish_player_action(4)


func _cast_first_spell() -> void:
	var known: Array = GameSession.state.known_spells
	if known.is_empty():
		_log("You know no working yet.")
		return
	var spell: Dictionary = spell_catalog.get(known[0], {})
	if spell.is_empty():
		return
	if int(player.mana) < int(spell.mana_cost):
		_log("You lack the focus for %s." % spell.name)
		return
	var target_index := _nearest_visible_enemy(int(spell.range))
	if target_index < 0:
		_log("No hostile lies within %s's reach." % spell.name)
		return
	player_direction = _direction_name(enemies[target_index].position - player.position)
	_start_player_animation("cast")
	player.mana = int(player.mana) - int(spell.mana_cost)
	var result := CombatRules.spell_damage(player, enemies[target_index], spell, _next_seed())
	AudioDirector.play_sfx(spell.sfx)
	effect_state = {
		"texture": _texture(spell.vfx), "position": enemies[target_index].position,
		"frame": 0, "started": Time.get_ticks_msec()
	}
	enemies[target_index] = CombatRules.apply_damage(enemies[target_index], result)
	_log("[color=#9ed8e3]%s[/color] strikes %s for %d %s." % [spell.name, enemies[target_index].name, int(result.damage), result.damage_type])
	if not bool(enemies[target_index].alive):
		_log("[color=#a8d49d]%s dissolves into the vault's quiet.[/color]" % enemies[target_index].name)
		_gain_xp(10 + depth * 3)
	_finish_player_action(5)


func _ranged_attack() -> void:
	var weapon: Dictionary = item_catalog.get(_equipped_item_id("ranged"), {})
	if int(weapon.get("range", 1)) <= 1:
		_log("Equip a ranged weapon before making a ranged attack.")
		return
	var target_index := _nearest_visible_enemy(int(weapon.range))
	if target_index < 0:
		_log("No hostile is within the weapon's range.")
		return
	player_direction = _direction_name(enemies[target_index].position - player.position)
	_start_player_animation("ranged_attack")
	var result := CombatRules.attack(player, enemies[target_index], weapon, _next_seed())
	AudioDirector.play_sfx("res://assets/sounds/weapons/bow_hit.wav" if result.hit else "res://assets/sounds/weapons/bow_swing.wav")
	if result.hit:
		enemies[target_index] = CombatRules.apply_damage(enemies[target_index], result)
		_log("Your shot hits %s for %d %s." % [enemies[target_index].name, int(result.damage), result.damage_type])
		if not bool(enemies[target_index].alive):
			_gain_xp(8 + depth * 3)
	else:
		_log("Your shot misses %s." % enemies[target_index].name)
	_finish_player_action(4)


func _use_first_consumable() -> void:
	for index in range(GameSession.state.inventory.size()):
		var definition: Dictionary = item_catalog.get(GameSession.state.inventory[index].id, {})
		if definition.get("category") == "consumable":
			_use_item(index)
			return
	_log("No consumable is ready.")


func _start_player_animation(animation: String) -> void:
	player_animation = animation
	player_animation_started = Time.get_ticks_msec()


func _direction_name(direction: Vector2i) -> String:
	var normalized := Vector2i(signi(direction.x), signi(direction.y))
	return {
		Vector2i(0, 1): "s", Vector2i(-1, 1): "sw", Vector2i(-1, 0): "w", Vector2i(-1, -1): "nw",
		Vector2i(0, -1): "n", Vector2i(1, -1): "ne", Vector2i(1, 0): "e", Vector2i(1, 1): "se",
	}.get(normalized, player_direction)


func _finish_player_action(noise: int) -> void:
	GameSession.state.world.turn = int(GameSession.state.world.turn) + 1
	WebBridge.set_value("turn", int(GameSession.state.world.turn))
	if level.has("settlement"):
		DistrictPlan.advance(level, player.position, int(GameSession.state.world.turn))
	_run_enemy_turns(noise)
	_recalculate_visibility()
	_update_hud()
	queue_redraw()
	if not bool(player.alive):
		_show_game_over()


func _run_enemy_turns(noise: int) -> void:
	for index in range(enemies.size()):
		if not bool(enemies[index].alive):
			continue
		enemies[index] = AIPlanner.update_awareness(enemies[index], player.position, level.tiles, noise)
		var occupied: Dictionary = {}
		for other: Dictionary in enemies:
			if bool(other.alive) and other.id != enemies[index].id:
				occupied[other.position] = true
		var action := AIPlanner.choose_action(enemies[index], player, level.tiles, occupied)
		match action.type:
			"idle":
				enemies[index].state = "idle"
			"move", "retreat":
				if not occupied.has(action.target) and action.target != player.position:
					enemies[index]["direction"] = _direction_name(action.target - enemies[index].position)
					enemies[index]["animation"] = "move"
					enemies[index]["animation_started"] = Time.get_ticks_msec()
					enemies[index].position = action.target
			"attack":
				enemies[index]["direction"] = _direction_name(player.position - enemies[index].position)
				enemies[index]["animation"] = "attack"
				enemies[index]["animation_started"] = Time.get_ticks_msec()
				var claw := {"damage": [2 + depth / 3, 5 + depth / 2], "damage_type": "crush"}
				var result := CombatRules.attack(enemies[index], player, claw, _next_seed())
				if result.hit:
					AudioDirector.play_sfx("res://assets/sounds/armor/impact_leather.wav", 0.92 + index * 0.015)
					var adjusted := result.duplicate(true)
					if GameSession.state.difficulty == "story":
						adjusted.damage = maxi(1, int(result.damage * 0.72))
					elif GameSession.state.difficulty == "grim":
						adjusted.damage = maxi(1, int(ceil(result.damage * 1.18)))
					player = CombatRules.apply_damage(player, adjusted)
					_log("[color=#e88768]%s hits you for %d.[/color]" % [enemies[index].name, int(adjusted.damage)])
				else:
					_log("%s's attack passes wide." % enemies[index].name)
			"ability":
				enemies[index]["direction"] = _direction_name(player.position - enemies[index].position)
				enemies[index]["animation"] = "special"
				enemies[index]["animation_started"] = Time.get_ticks_msec()
				var damage := 2 + depth / 2
				player.health = maxi(0, int(player.health) - damage)
				player.alive = int(player.health) > 0
				_log("[color=#d894db]%s uses a ranged working for %d.[/color]" % [enemies[index].name, damage])


func _search() -> void:
	if level.has("settlement"):
		_log("Street directions: " + TownLife.route_tip(self))
		_finish_player_action(0)
		return
	var found := 0
	for object: Dictionary in level.objects:
		if object.position.distance_squared_to(player.position) <= 9 and bool(object.get("hidden", false)):
			object.hidden = false
			found += 1
	if found:
		_log("[color=#a8d49d]You reveal %d hidden danger%s.[/color]" % [found, "" if found == 1 else "s"])
	else:
		_log("You notice dust, drafts, and nothing eager to be found.")
	_finish_player_action(1)


func _interact() -> void:
	if not player.alive:
		_show_game_over()
		return
	if level.has("settlement"):
		TownLife.interact(self)
		return
	if player.position == level.exit:
		if GameSession.state.flags.get("campaign_complete", false):
			_show_epilogue(GameSession.state.flags.ending)
		elif depth == 5 or depth == 11:
			TownLife.welcome(self, "highwater" if depth == 5 else "crownkeep")
		else:
			_enter_depth(depth + 1)
		return
	for visitor in landing_visitors:
		if visitor.has("position") and visitor.position == player.position:
			_show_visitor(visitor)
			return
	if not npc.is_empty() and npc.position.distance_squared_to(player.position) <= 2:
		_show_witness()
		return
	# Prefer the object underfoot, then a choice, then the nearest supply.
	var nearby: Array[Dictionary] = []
	for object: Dictionary in level.objects:
		if object.position.distance_squared_to(player.position) > 2 or not visible_tiles.has(object.position):
			continue
		if object.get("hidden", false) or object.get("opened", false) or object.get("taken", false):
			continue
		if object.type == "trap" or (object.type == "locked_door" and not object.locked):
			continue
		if object.position == player.position:
			nearby.push_front(object)
		else:
			nearby.append(object)
	if nearby.is_empty():
		for visitor in landing_visitors:
			if visitor.has("position") and visible_tiles.has(visitor.position) and player.position.distance_squared_to(visitor.position) <= 2:
				_show_visitor(visitor)
				return
		_log("Nothing nearby answers your hand.")
		return
	var target := nearby.front() as Dictionary
	match target.type:
		"echo":
			_show_echo()
			return
		"landmark":
			_read_landmark(target)
			return
		"chest":
			var pool := ContentDB.all("items").filter(func(item: Dictionary) -> bool: return item.category != "quest")
			var item: Dictionary = pool[posmod(int(level.seed) + target.position.x * 37 + target.position.y * 113, pool.size())]
			if GameSession.state.inventory.size() >= InventoryRules.MAX_SLOTS:
				_log("No room in your pack. Make a space before opening the chest.")
				return
			GameSession.state.inventory = InventoryRules.add_item(GameSession.state.inventory, item.id, 1, item_catalog)
			target.opened = true
			AudioDirector.play_sfx("res://assets/sounds/environment/chest_open.wav")
			_log("[color=#e0bd76]Chest opened: %s.[/color]" % item.name)
		"key":
			target.taken = true
			GameSession.state.flags["has_floor_key_%d" % depth] = true
			_log("You take the floor's iron key.")
		"locked_door":
			if not GameSession.state.flags.get("has_floor_key_%d" % depth, false):
				_log("The strongbox is locked. Its key must be somewhere on this floor.")
				return
			target.locked = false
			player.silver = int(player.silver) + 20 + depth
			_log("[color=#a8d49d]The lock yields: %d silver.[/color]" % (20 + depth))
			AudioDirector.play_sfx("res://assets/sounds/environment/door_open.wav")
		"secret_door":
			target.opened = true
			player.silver = int(player.silver) + 12
			_log("[color=#a8d49d]An old tithe of 12 silver waits behind the seam.[/color]")
	_finish_player_action(2 if target.type == "chest" else 1)


func _capture_checkpoint() -> void:
	GameSession.state.player = _serializable_player()
	GameSession.state.world.checkpoint = FloorCheckpoint.capture(level, player, enemies, discovered, turn_seed)


func _save() -> void:
	_capture_checkpoint()
	var error := SaveService.save_slot(0, GameSession.serialize())
	AudioDirector.play_sfx("res://assets/sounds/ui/save.wav")
	_log("[color=#a8d49d]Journey saved atomically.[/color]" if error == OK else "[color=#e88768]Save failed: %s[/color]" % error_string(error))
	WebBridge.set_value("save_ok", error == OK)
	_update_hud()


func _load() -> void:
	var loaded := SaveService.load_slot(0)
	if loaded.is_empty():
		_log("No valid autosave or backup was found.")
		return
	GameSession.restore(loaded)
	AudioDirector.play_sfx("res://assets/sounds/ui/load.wav")
	_restore_or_start()
	_resume_location()
	_log("[color=#a8d49d]Journey restored.[/color]")


func _serializable_player() -> Dictionary:
	var saved := player.duplicate(true)
	saved.erase("position")
	return saved


func _equipped_weapon_id() -> String:
	return _equipped_item_id("main_hand", "weapon_club")


func _equipped_item_id(slot: String, fallback: String = "") -> String:
	var equipped: Variant = GameSession.state.equipment.get(slot, {})
	if equipped is Dictionary:
		return String(equipped.get("id", fallback))
	return String(equipped) if not String(equipped).is_empty() else fallback


func _apply_equipment_stats() -> void:
	var armor := int(player.get("base_armor", 1))
	for slot: String in GameSession.state.equipment:
		var equipped: Variant = GameSession.state.equipment[slot]
		var item_id := String(equipped.get("id", "")) if equipped is Dictionary else String(equipped)
		armor += int(item_catalog.get(item_id, {}).get("armor", 0))
	player["armor"] = maxi(0, armor)


func _gain_xp(amount: int) -> void:
	player.xp = int(player.get("xp", 0)) + amount
	var threshold := int(player.get("level", 1)) * 40
	if int(player.xp) >= threshold:
		player.xp = int(player.xp) - threshold
		player.level = int(player.level) + 1
		player.max_health = int(player.max_health) + 5
		player.health = int(player.max_health)
		player.max_mana = int(player.max_mana) + 3
		player.mana = int(player.max_mana)
		player.might = int(player.might) + (1 if int(player.level) % 2 == 0 else 0)
		_log("[color=#e0bd76][b]Level %d![/b] Your road grows wider.[/color]" % int(player.level))


func _enemy_at(position: Vector2i) -> int:
	for i in range(enemies.size()):
		if bool(enemies[i].alive) and enemies[i].position == position:
			return i
	return -1


func _nearest_visible_enemy(max_range: int) -> int:
	var best := -1
	var best_distance := 999
	for i in range(enemies.size()):
		if not bool(enemies[i].alive) or not visible_tiles.has(enemies[i].position):
			continue
		var distance := maxi(absi(enemies[i].position.x - player.position.x), absi(enemies[i].position.y - player.position.y))
		if distance <= max_range and distance < best_distance:
			best = i
			best_distance = distance
	return best


func _recalculate_visibility() -> void:
	visible_tiles.clear()
	if level.has("settlement"):
		# Maps are posted in the square. No dungeon fog of war in the streets.
		for y in range(int(level.height)):
			for x in range(int(level.width)):
				if level.tiles[y][x] != "void":
					visible_tiles[Vector2i(x, y)] = true
					discovered[Vector2i(x, y)] = true
		return
	for y in range(maxi(0, player.position.y - 8), mini(int(level.height), player.position.y + 9)):
		for x in range(maxi(0, player.position.x - 8), mini(int(level.width), player.position.x + 9)):
			var position := Vector2i(x, y)
			if player.position.distance_squared_to(position) <= 64 and GridPathfinder.line_of_sight(level.tiles, player.position, position):
				visible_tiles[position] = true
				discovered[position] = true


func _next_seed() -> int:
	turn_seed += 1
	return int(GameSession.state.seed) + int(GameSession.state.world.turn) * 1009 + turn_seed


func _log(message: String) -> void:
	combat_log.append(message)
	if combat_log.size() > 14:
		combat_log.remove_at(0)
	if log_label:
		log_label.text = "[b]EVENTS[/b]\n\n" + "\n".join(combat_log)


func _objective() -> String:
	if GameSession.state.flags.get("campaign_complete", false):
		return "The Bell has your answer."
	if level.has("settlement"):
		return TownLife.route_tip(self)
	if player.position == level.exit:
		var target := "Crownkeep Castle" if depth == 11 else ("Highwater" if depth == 5 else "descend the gold stair")
		return "%s: %s." % [SettingsService.primary_binding_text("interact"), target]
	if not GameSession.state.flags.has("met_" + String(npc.definition_id)):
		return "%s: ask %s for a route." % [SettingsService.primary_binding_text("interact"), npc.name]
	if BellChronicle.picked(GameSession.state.flags, chapter).is_empty():
		return "Seek the cyan echo. %s: chart." % SettingsService.primary_binding_text("map")
	return "Reach the gold stair. %s: chart." % SettingsService.primary_binding_text("map")


func _update_hud() -> void:
	if hud_label == null:
		return
	var quest := ContentDB.get_entry("quests", chapter.quest)
	var echoes := 0
	for key: String in GameSession.state.flags:
		if key.begins_with("echo_"):
			echoes += 1
	WebBridge.set_value("echo_count", echoes)
	if level.has("settlement"):
		var local_goal := "Wake both fires" if level.settlement == "crownkeep" else "Onward route"
		if level.settlement == "crownkeep" and DistrictPlan.next_fire(level, GameSession.state.flags, player.position).is_empty():
			local_goal = "Answer the Bell"
		hud_label.text = (
			"[font_size=25][color=#f1e3c4]%s[/color][/font_size]\n[color=#aebcc0]Level %d   •   %d silver[/color]\n\n" +
			"[color=#e7796b]Health[/color]  %d / %d     [color=#79c8e3]Focus[/color]  %d / %d\n\n" +
			"[color=#e0bd76][b]%s[/b][/color]\n%s\n%s\n\n[color=#a8d49d]%s[/color]"
		) % [player.name, int(player.level), int(player.silver), int(player.health), int(player.max_health),
			int(player.mana), int(player.max_mana), local_goal, _objective(),
			SettingsService.primary_binding_text("map") + "  •  District map", TownLife.game_log(self)]
		WebBridge.set_value("district_position", [player.position.x, player.position.y])
		return
	hud_label.text = (
		"[font_size=25][color=#f1e3c4]%s[/color][/font_size]\n[color=#aebcc0]%s • level %d[/color]\n\n" +
		"[color=#e7796b][b]HEALTH[/b][/color]  %d / %d\n[color=#79c8e3][b]FOCUS[/b][/color]   %d / %d\n" +
		"Armor %d  •  Evasion %d\nMight %d  •  Finesse %d  •  Resolve %d\n\n" +
		"[color=#e0bd76][b]%s[/b][/color]\n[color=#bdc8c8]%s[/color]\n\n" +
		"Depth %d / 12  •  Turn %d\nSilver %d  •  Echoes %d / 12\nWorld zoom %d%%"
	) % [
		player.get("name", "Wayfarer"), player.get("background", "Returned Apprentice"), int(player.get("level", 1)),
		int(player.health), int(player.max_health), int(player.mana), int(player.max_mana),
		int(player.armor), int(player.evasion), int(player.might), int(player.finesse), int(player.resolve),
		quest.name, _objective(),
		depth + 1, int(GameSession.state.world.turn), int(player.get("silver", 0)), echoes, roundi(camera_model.zoom * 100.0),
	]
	if debug_enabled:
		hud_label.text += "\n\n[color=#9ed8e3][b]DEVELOPER OVERLAY[/b][/color]\nFPS %d • actors %d\nVisible %d • discovered %d\nMap attempt %d • objects %d\nDraw calls %d\nTile (%d, %d) • iso (%.0f, %.0f)\nCamera (%.0f, %.0f) • zoom %.2f" % [
			Engine.get_frames_per_second(), enemies.size() + 2, visible_tiles.size(), discovered.size(),
			int(level.get("attempt", 0)), level.get("objects", []).size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			int(player.position.x), int(player.position.y), IsometricCamera.project_grid(player.position).x, IsometricCamera.project_grid(player.position).y,
			camera_model.current_position.x, camera_model.current_position.y, camera_model.zoom,
		]


func _show_inventory() -> void:
	WebBridge.set_screen("inventory")
	WebBridge.publish_inventory(GameSession.state.inventory, GameSession.state.equipment)
	var weight := InventoryRules.total_carried_weight(GameSession.state.inventory, GameSession.state.equipment, item_catalog)
	_show_modal("Inventory & Equipment", "Carried weight: %.2f / %d  •  Drag items to move, merge, swap, equip, or unequip. Right-click a stack to split it." % [weight, 22 + int(player.might) * 4])
	modal_body.custom_minimum_size = Vector2(700, 52)
	modal_body.fit_content = true
	inventory_slot_controls.clear()
	inventory_focus_source.clear()
	var columns := HBoxContainer.new()
	columns.name = "InventoryDragSurface"
	columns.add_theme_constant_override("separation", 14)
	modal_actions.add_child(columns)
	var carried_box := VBoxContainer.new()
	carried_box.custom_minimum_size.x = 445
	columns.add_child(carried_box)
	var carried_title := Label.new()
	carried_title.text = "CARRIED — %d/%d SLOTS" % [GameSession.state.inventory.size(), InventoryRules.MAX_SLOTS]
	carried_title.add_theme_color_override("font_color", Color("#e0bd76"))
	carried_box.add_child(carried_title)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	carried_box.add_child(grid)
	for slot_index in range(InventoryRules.MAX_SLOTS):
		var stack: Dictionary = GameSession.state.inventory[slot_index] if slot_index < GameSession.state.inventory.size() else {}
		var item: Dictionary = item_catalog.get(stack.get("id", ""), {})
		var source := {"kind": "inventory", "index": slot_index} if not stack.is_empty() else {}
		var destination := {"kind": "inventory", "index": slot_index, "label": "Empty %d" % (slot_index + 1)}
		var slot_control := _create_inventory_slot("InventorySlot_%02d" % slot_index, source, destination, stack, item)
		grid.add_child(slot_control)
	var equipment_box := VBoxContainer.new()
	equipment_box.custom_minimum_size.x = 232
	columns.add_child(equipment_box)
	var equipment_title := Label.new()
	equipment_title.text = "EQUIPPED"
	equipment_title.add_theme_color_override("font_color", Color("#e0bd76"))
	equipment_box.add_child(equipment_title)
	var equipment_grid := GridContainer.new()
	equipment_grid.columns = 2
	equipment_grid.add_theme_constant_override("h_separation", 4)
	equipment_grid.add_theme_constant_override("v_separation", 4)
	equipment_box.add_child(equipment_grid)
	for equipment_slot: String in InventoryRules.EQUIPMENT_SLOTS:
		var equipped_stack: Dictionary = GameSession.state.equipment.get(equipment_slot, {})
		var equipped_item: Dictionary = item_catalog.get(equipped_stack.get("id", ""), {})
		var source := {"kind": "equipment", "slot": equipment_slot} if not equipped_stack.is_empty() else {}
		var destination := {"kind": "equipment", "slot": equipment_slot, "label": equipment_slot.replace("_", " ").capitalize()}
		var slot_control := _create_inventory_slot("EquipmentSlot_%s" % equipment_slot, source, destination, equipped_stack, equipped_item)
		equipment_grid.add_child(slot_control)
	var keyboard_help := Label.new()
	keyboard_help.text = "Keyboard/controller: focus a slot and press Accept to equip, use, or unequip. %s closes without changing items." % SettingsService.primary_binding_text("ui_cancel")
	keyboard_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keyboard_help.add_theme_font_size_override("font_size", 13)
	modal_actions.add_child(keyboard_help)
	if not inventory_slot_controls.is_empty():
		inventory_slot_controls[0].grab_focus()


func _create_inventory_slot(node_name: String, source: Dictionary, destination: Dictionary, stack: Dictionary, item: Dictionary) -> InventorySlot:
	var slot_control := InventorySlot.new()
	slot_control.name = node_name
	slot_control.configure(source, destination, stack, item, _validate_inventory_destination)
	slot_control.drop_requested.connect(_on_inventory_drop)
	slot_control.split_requested.connect(_show_split_selector)
	slot_control.activated.connect(_on_inventory_slot_activated)
	slot_control.drag_started.connect(_on_inventory_drag_started)
	slot_control.focus_entered.connect(func() -> void: inventory_focus_source = source.duplicate(true))
	inventory_slot_controls.append(slot_control)
	return slot_control


func _validate_inventory_destination(source: Dictionary, destination: Dictionary) -> Dictionary:
	return InventoryRules.validate_destination(
		GameSession.state.inventory, GameSession.state.equipment, source, destination,
		player, item_catalog, InventoryRules.MAX_SLOTS
	)


func _on_inventory_drag_started(source: Dictionary) -> void:
	inventory_drag_active = true
	for slot_control: InventorySlot in inventory_slot_controls:
		var validation := _validate_inventory_destination(source, slot_control.destination)
		slot_control.self_modulate = Color(0.62, 1.0, 0.68, 0.9) if bool(validation.ok) else Color(1.0, 0.48, 0.48, 0.75)


func _on_inventory_drop(source: Dictionary, destination: Dictionary) -> void:
	var result := _perform_inventory_operation(source, destination)
	if result.ok:
		GameSession.state.inventory = result.inventory
		GameSession.state.equipment = result.equipment
		_apply_equipment_stats()
		AudioDirector.play_sfx("res://assets/sounds/ui/equip.wav" if String(result.operation).contains("equip") else "res://assets/sounds/ui/drop.wav")
		_log("[color=#a8d49d]%s.[/color]" % String(result.operation).replace("_", " ").capitalize())
		WebBridge.publish_inventory(GameSession.state.inventory, GameSession.state.equipment)
	else:
		_log("[color=#e88768]%s[/color]" % result.reason)
	inventory_drag_active = false
	call_deferred("_show_inventory")


func _perform_inventory_operation(source: Dictionary, destination: Dictionary) -> Dictionary:
	var source_kind: String = source.get("kind", "")
	var destination_kind: String = destination.get("kind", "")
	if source_kind == "inventory" and destination_kind == "inventory":
		var moved := InventoryRules.move(GameSession.state.inventory, int(source.get("index", -1)), int(destination.get("index", -1)), item_catalog)
		return {"ok": moved.ok, "inventory": moved.inventory, "equipment": GameSession.state.equipment.duplicate(true), "reason": moved.reason, "operation": moved.operation}
	if source_kind == "inventory" and destination_kind == "equipment":
		return InventoryRules.equip(GameSession.state.inventory, GameSession.state.equipment, int(source.get("index", -1)), String(destination.get("slot", "")), player, item_catalog)
	if source_kind == "equipment" and destination_kind == "inventory":
		return InventoryRules.unequip(GameSession.state.inventory, GameSession.state.equipment, String(source.get("slot", "")), int(destination.get("index", -1)), player, item_catalog)
	if source_kind == "equipment" and destination_kind == "equipment":
		var equipped := InventoryRules.move_equipped(GameSession.state.equipment, String(source.get("slot", "")), String(destination.get("slot", "")), player, item_catalog)
		return {"ok": equipped.ok, "inventory": GameSession.state.inventory.duplicate(true), "equipment": equipped.equipment, "reason": equipped.reason, "operation": equipped.operation}
	return {"ok": false, "inventory": GameSession.state.inventory.duplicate(true), "equipment": GameSession.state.equipment.duplicate(true), "reason": "Unsupported destination.", "operation": ""}


func _on_inventory_slot_activated(source: Dictionary) -> void:
	if source.get("kind") == "equipment":
		var result := InventoryRules.unequip(GameSession.state.inventory, GameSession.state.equipment, String(source.get("slot", "")), -1, player, item_catalog)
		if result.ok:
			GameSession.state.inventory = result.inventory
			GameSession.state.equipment = result.equipment
			_apply_equipment_stats()
			_show_inventory()
		else:
			_log(result.reason)
		return
	var index := int(source.get("index", -1))
	if index < 0 or index >= GameSession.state.inventory.size():
		return
	var definition: Dictionary = item_catalog.get(GameSession.state.inventory[index].get("id", ""), {})
	if not String(definition.get("slot", "")).is_empty():
		_equip_item(index)
	elif definition.get("category") == "consumable":
		_use_item(index)


func _show_split_selector(stack_index: int) -> void:
	if stack_index < 0 or stack_index >= GameSession.state.inventory.size():
		return
	var stack: Dictionary = GameSession.state.inventory[stack_index]
	var definition: Dictionary = item_catalog.get(stack.get("id", ""), {})
	if int(definition.get("stack_limit", 1)) <= 1 or int(stack.get("count", 1)) <= 1:
		_log("That item cannot be split.")
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Split %s" % definition.get("name", stack.get("id", "Stack"))
	dialog.dialog_text = "Choose how many items to move into a new stack."
	var amount := SpinBox.new()
	amount.name = "SplitAmount"
	amount.min_value = 1
	amount.max_value = int(stack.get("count", 1)) - 1
	amount.step = 1
	amount.value = maxi(1, int(stack.get("count", 1)) / 2)
	dialog.add_child(amount)
	dialog.confirmed.connect(func() -> void:
		var result := InventoryRules.split(GameSession.state.inventory, stack_index, int(amount.value), item_catalog)
		if result.ok:
			GameSession.state.inventory = result.inventory
			_log("Split %s into a stack of %d." % [definition.get("name", "stack"), int(amount.value)])
		else:
			_log(result.reason)
		_show_inventory()
		dialog.queue_free()
	)
	dialog.canceled.connect(func() -> void: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered(Vector2i(430, 210))


func _show_character_sheet() -> void:
	var equipped_names := PackedStringArray()
	for slot: String in GameSession.state.equipment:
		var item_id := _equipped_item_id(slot)
		var definition: Dictionary = item_catalog.get(item_id, {})
		if not definition.is_empty():
			equipped_names.append("%s: %s" % [slot.replace("_", " ").capitalize(), definition.name])
	_show_modal("%s — Returned Adventurer" % player.get("name", "Wayfarer"), (
		"[color=#d96f62]Health[/color] %d / %d    [color=#78b8d8]Focus[/color] %d / %d\n" +
		"Level %d    Armor %d    Evasion %d\nMight %d    Finesse %d    Resolve %d\n\n" +
		"[color=#e0bd76]Equipment[/color]\n%s"
	) % [
		int(player.health), int(player.max_health), int(player.mana), int(player.max_mana),
		int(player.level), int(player.armor), int(player.evasion), int(player.might), int(player.finesse), int(player.resolve),
		"\n".join(equipped_names) if not equipped_names.is_empty() else "Nothing equipped",
	])


func _show_spellbook() -> void:
	var lines := PackedStringArray()
	for spell_id: String in GameSession.state.known_spells:
		var spell: Dictionary = spell_catalog.get(spell_id, {})
		if not spell.is_empty():
			lines.append("[color=#9ed8e3]%s[/color] — %s\nFocus %d • range %d • %s • power %d" % [spell.name, spell.discipline.capitalize(), int(spell.mana_cost), int(spell.range), spell.shape, int(spell.power)])
	_show_modal("The Eight Practices", "\n\n".join(lines) + "\n\nPress %s in the world to cast the first prepared working." % SettingsService.primary_binding_text("cast_prepared"))
	modal_body.custom_minimum_size.y = maxf(175.0, 445.0 - lines.size() * 40.0)
	for spell_id: String in GameSession.state.known_spells:
		var spell: Dictionary = spell_catalog.get(spell_id, {})
		if not spell.is_empty():
			_add_modal_action("Prepare %s" % spell.name, func() -> void: _prepare_spell(spell_id))


func _prepare_spell(spell_id: String) -> void:
	var known: Array = GameSession.state.known_spells
	var index := known.find(spell_id)
	if index >= 0:
		known.remove_at(index)
		known.push_front(spell_id)
		AudioDirector.play_sfx("res://assets/sounds/ui/confirm.wav")
		_log("Prepared %s." % spell_catalog[spell_id].name)
	modal.visible = false


func _show_journal() -> void:
	WebBridge.set_screen("journal")
	var lines := PackedStringArray(["[color=#9ed8e3]NOW  •  %s[/color]" % _objective()])
	var post := TownLife.game_log(self)
	if not post.is_empty():
		lines.append("[color=#a8d49d]%s[/color]" % post)
	for i in range(-1 if level.get("settlement", "") == "greywake" else depth, -1, -1):
		var theme: Dictionary = ContentDB.all("themes")[i]
		var entry := ContentDB.get_entry("chapters", theme.id)
		var quest := ContentDB.get_entry("quests", entry.quest)
		var witness := ContentDB.get_entry("npcs", entry.witness)
		lines.append("[color=#e0bd76][b]%02d   %s[/b]   /   %s[/color]" % [i + 1, theme.name, quest.name])
		lines.append(quest.summary)
		if GameSession.state.flags.get("met_" + String(entry.witness), false):
			lines.append("[color=#9ed8e3]%s[/color]   %s" % [witness.name, entry.opening])
		var picked := BellChronicle.picked(GameSession.state.flags, entry)
		if not picked.is_empty():
			var heading: String = ContentDB.get_entry("quests", entry.side).name if entry.has("side") else entry.echo
			lines.append("[color=#a8d49d]%s[/color]   %s %s" % [heading, picked.label, picked.result])
		var note: String = GameSession.state.flags.get("note_" + String(entry.id), "")
		if not note.is_empty():
			lines.append("[color=#efc685]%s[/color]   %s" % [entry.landmark, note])
		lines.append("")
	_show_modal("The Bell Below   /   Journal", "\n".join(lines))


func _show_map_help() -> void:
	WebBridge.set_screen("chart")
	if level.has("settlement"):
		TownLife.chart(self)
		return
	var chart := VaultChart.new()
	chart.name = "VaultChart"
	chart.level = level
	chart.seen = discovered
	chart.traveler = player.position
	chart.host = npc.position
	chart.host_marked = GameSession.state.flags.get("met_" + String(npc.definition_id), false)
	chart.surveyed = GameSession.state.flags.has("note_" + String(chapter.id))
	for enemy in enemies:
		if enemy.alive and visible_tiles.has(enemy.position):
			chart.threats.append(enemy.position)
	var legend := "[b]White[/b]  You     [color=#98da8f]Green[/color]  %s     [color=#fa7761]Red[/color]  Threat     [color=#e0bd76]Gold steps[/color]  Exit\n" % npc.name
	legend += "[color=#7ae4ef]Cyan ring[/color]  %s     [color=#ffae51]Amber ring[/color]  %s\n" % [chapter.echo, chapter.landmark]
	legend += "Gold line: a route to the stair. Watch for traps." if chart.host_marked or chart.surveyed else "Talk to %s for a route. Visit the amber shrine for a full survey." % npc.name
	_show_modal("Chart   /   " + ContentDB.get_entry("themes", level.theme).name, legend)
	modal_body.custom_minimum_size = Vector2(700, 92)
	modal_actions.add_child(chart)


func _show_modal(title_text: String, body_text: String) -> void:
	for child in modal_actions.get_children():
		modal_actions.remove_child(child)
		child.queue_free()
	modal_title.text = title_text
	modal_body.text = body_text
	modal_body.scroll_to_line(0)
	modal_body.custom_minimum_size = Vector2(700, 430)
	modal_body.fit_content = false
	modal.visible = true


func _close_modal() -> void:
	inventory_drag_active = false
	inventory_slot_controls.clear()
	inventory_focus_source.clear()
	modal.visible = false
	WebBridge.set_screen("gameplay")


func _add_modal_action(text_value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size.y = 34
	button.pressed.connect(callback)
	modal_actions.add_child(button)


func _equip_item(stack_index: int) -> void:
	if stack_index < 0 or stack_index >= GameSession.state.inventory.size():
		return
	var stack: Dictionary = GameSession.state.inventory[stack_index]
	var definition: Dictionary = item_catalog.get(stack.id, {})
	var result := InventoryRules.equip(GameSession.state.inventory, GameSession.state.equipment, stack_index, String(definition.get("slot", "")), player, item_catalog)
	if not result.ok:
		_log(result.reason)
		return
	GameSession.state.inventory = result.inventory
	GameSession.state.equipment = result.equipment
	_apply_equipment_stats()
	AudioDirector.play_sfx("res://assets/sounds/ui/equip.wav")
	_log("[color=#a8d49d]Equipped %s.[/color]" % definition.name)
	_show_inventory()


func _use_item(stack_index: int) -> void:
	if stack_index < 0 or stack_index >= GameSession.state.inventory.size():
		return
	var stack: Dictionary = GameSession.state.inventory[stack_index]
	var definition: Dictionary = item_catalog.get(stack.id, {})
	var effect: Dictionary = definition.get("effect", {})
	match effect.get("type", ""):
		"heal":
			player.health = mini(int(player.max_health), int(player.health) + int(effect.get("amount", 0)))
		"mana":
			player.mana = mini(int(player.max_mana), int(player.mana) + int(effect.get("amount", 0)))
		_:
			player.statuses.append({"id": effect.get("type", "nourished"), "duration": 5, "amount": effect.get("amount", 1)})
	GameSession.state.inventory = InventoryRules.remove_item(GameSession.state.inventory, definition.id, 1)
	AudioDirector.play_sfx("res://assets/sounds/environment/potion.wav")
	_log("Used %s." % definition.name)
	modal.visible = false
	_finish_player_action(1)


func _place_landing_visitors(witness_position: Vector2i) -> void:
	landing_visitors.clear()
	var roster := ContentDB.get_entry("visitors", chapter.id)
	var room: Rect2i = level.rooms.front()
	var origin: Vector2i = level.start
	var reserved: Dictionary = {origin: true, witness_position: true}
	for object: Dictionary in level.objects:
		reserved[object.position] = true
	var spots: Array[Vector2i] = []
	# Place to either side of the entrance, not on the player, witness or props.
	for offset: Vector2i in [Vector2i(2, 0), Vector2i(0, -2), Vector2i(-2, 0),
			Vector2i(0, 2), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, 1)]:
		var spot := origin + offset
		if room.has_point(spot) and not reserved.has(spot) and level.tiles[spot.y][spot.x] == "floor" and _enemy_at(spot) < 0:
			spots.append(spot)
	for entry: Dictionary in roster.get("visitors", []):
		var definition := ContentDB.get_entry("npcs", entry.npc)
		var visitor := {"definition": definition, "line": entry.line}
		# Conversations remain available through the witness even if a map has
		# no free place to stand. This never changes paths, RNG or saves.
		if not spots.is_empty():
			visitor.position = spots.pop_front()
			visitor.direction = _direction_name(origin - visitor.position)
		landing_visitors.append(visitor)


func _speaker_header(definition: Dictionary) -> String:
	return "[img=96x120]%s[/img]\n[color=#e0bd76]%s[/color]\n\n" % [
		definition.portrait, String(definition.role).capitalize()]


func _show_witness() -> void:
	WebBridge.set_screen("witness")
	var definition := ContentDB.get_entry("npcs", npc.definition_id)
	WebBridge.set_value("speaker", npc.definition_id)
	GameSession.state.flags["met_" + String(npc.definition_id)] = true
	var carry := ""
	if depth > 0:
		var prior := ContentDB.get_entry("chapters", ContentDB.all("themes")[depth - 1].id)
		var decision := BellChronicle.picked(GameSession.state.flags, prior)
		if not decision.is_empty():
			carry = "[color=#e0bd76]%s[/color]\n\n" % decision.carry
	_show_modal(npc.name, _speaker_header(definition) + "%s%s\n\n[color=#9ed8e3]Route marked on your chart. Look for the cyan ring: %s.[/color]" % [
		carry, chapter.opening, chapter.echo])
	modal_body.custom_minimum_size.y = 310
	_add_modal_action(chapter.question, func() -> void:
		_show_modal(npc.name, _speaker_header(definition) + "[color=#9ed8e3]%s[/color]\n\n%s" % [chapter.question, chapter.answer])
		modal_body.custom_minimum_size.y = 290
		_add_modal_action("Back", _show_witness)
	)
	_add_modal_action("See the route", _show_map_help)
	if not definition.services.is_empty():
		_add_modal_action("Ask about services", func() -> void: _show_merchant(definition))
	if not landing_visitors.is_empty():
		_add_modal_action("Talk to others on this landing", _show_landing_cast)
	_update_hud()


func _show_landing_cast() -> void:
	WebBridge.set_screen("landing_cast")
	_show_modal("On this landing", "A few voices carry farther than the Bell.")
	modal_body.custom_minimum_size.y = 90
	for visitor in landing_visitors:
		var definition: Dictionary = visitor.definition
		_add_modal_action("%s  /  %s" % [definition.name, String(definition.role).capitalize()],
			func() -> void: _show_visitor(visitor))
	_add_modal_action("Back to %s" % npc.name, _show_witness)


func _show_visitor(visitor: Dictionary) -> void:
	var definition: Dictionary = visitor.definition
	WebBridge.set_screen("visitor")
	WebBridge.set_value("speaker", definition.id)
	_show_modal(definition.name, _speaker_header(definition) + "“%s”" % visitor.line)
	modal_body.custom_minimum_size.y = 265
	_add_modal_action("Other voices", _show_landing_cast)


func _show_echo() -> void:
	WebBridge.set_screen("echo")
	_show_modal(chapter.echo, "[color=#9ed8e3]THE GLASS REMEMBERS[/color]\n\n%s\n\n[i]Choose a response, or close to decide later.[/i]" % chapter.dilemma)
	modal_body.custom_minimum_size.y = 260
	for choice: Dictionary in chapter.choices:
		_add_modal_action("%s    /    %s" % [choice.label, BellChronicle.BOONS[choice.faction]], func() -> void:
			_resolve_echo(choice)
		)


func _resolve_echo(choice: Dictionary) -> void:
	if not BellChronicle.decide(GameSession.state, chapter, choice, player, level.objects):
		return
	_gain_xp(20 + depth * 4)
	_log("[color=#9ed8e3]%s   •   %s[/color]" % [chapter.echo, BellChronicle.BOONS[choice.faction]])
	var outcome := "%s\n\n[color=#a8d49d]%s   •   %d XP[/color]" % [choice.result, BellChronicle.BOONS[choice.faction], 20 + depth * 4]
	if chapter.has("side"):
		outcome += "\n\nCompleted: %s" % ContentDB.get_entry("quests", chapter.side).name
	_show_modal(chapter.echo, outcome)
	_update_hud()
	queue_redraw()


func _read_landmark(site: Dictionary) -> void:
	site.opened = true
	var note: String = chapter.notes[posmod(int(level.seed) ^ (int(level.seed) >> 5), chapter.notes.size())]
	GameSession.state.flags["note_" + String(chapter.id)] = note
	player.health = int(player.max_health)
	player.mana = int(player.max_mana)
	_log("[color=#e0bd76]%s: chart filled in, health and focus restored.[/color]" % chapter.landmark)
	_show_modal(chapter.landmark, "%s\n\n[color=#e0bd76]The shrine restores your health and focus. A rubbing reveals the whole floor.[/color]" % note)
	_add_modal_action("See the full chart", _show_map_help)
	_update_hud()
	queue_redraw()


func _show_merchant(definition: Dictionary) -> void:
	var stock: Array[Dictionary] = []
	for offset in range(6):
		stock.append(ContentDB.all("items")[(depth * 13 + offset * 17) % ContentDB.all("items").size()])
	var lines := PackedStringArray(["%s has arranged a small, useful stock. Your silver: %d" % [definition.name, int(player.silver)]])
	for item: Dictionary in stock:
		lines.append("[img=40x40]%s[/img] [color=#e0bd76]%s[/color] — %d silver" % [item.icon, item.name, InventoryRules.merchant_price(item, 0, true)])
	_show_modal("Trade — %s" % definition.name, "\n\n".join(lines))
	modal_body.custom_minimum_size.y = 180
	for item: Dictionary in stock:
		var price := InventoryRules.merchant_price(item, 0, true)
		_add_modal_action("Buy %s — %d silver" % [item.name, price], func() -> void:
			if int(player.silver) < price:
				_log("You cannot afford %s." % item.name)
				return
			var purchase := InventoryRules.add(GameSession.state.inventory, item.id, 1, item_catalog)
			if not purchase.ok:
				_log(purchase.reason)
				return
			player.silver = int(player.silver) - price
			GameSession.state.inventory = purchase.inventory
			_update_hud()
			AudioDirector.play_sfx("res://assets/sounds/ui/coins.wav")
			_log("Bought %s for %d silver." % [item.name, price])
			_show_merchant(definition)
		)
	for stack_index in range(GameSession.state.inventory.size()):
		var stack: Dictionary = GameSession.state.inventory[stack_index]
		var owned: Dictionary = item_catalog.get(stack.id, {})
		if owned.get("rarity") not in ["quest", "artifact"]:
			var sell_price := InventoryRules.merchant_price(owned, 0, false)
			_add_modal_action("Sell %s — %d silver" % [owned.name, sell_price], func() -> void:
				GameSession.state.inventory = InventoryRules.remove_item(GameSession.state.inventory, owned.id, 1)
				player.silver = int(player.silver) + sell_price
				_update_hud()
				AudioDirector.play_sfx("res://assets/sounds/ui/coins.wav")
				_log("Sold %s for %d silver." % [owned.name, sell_price])
				_show_merchant(definition)
			)
			break
	if level.has("settlement") and modal_actions.get_child_count() > 0:
		modal_actions.get_child(0).grab_focus()


func _show_pause() -> void:
	_show_modal("Journey Paused", "The tactical world waits without advancing a turn.\n\nSlot 1 is the quick save. Use slots 2–5 to keep a separate checkpoint.")
	modal_body.custom_minimum_size.y = 180
	for slot in range(SaveService.SLOT_COUNT):
		_add_modal_action("Save to slot %d" % (slot + 1), func() -> void:
			_capture_checkpoint()
			var error := SaveService.save_slot(slot, GameSession.serialize())
			_log("Saved to slot %d." % (slot + 1) if error == OK else "Save failed.")
			modal.visible = false
		)
	_add_modal_action("Return to title", func() -> void:
		AudioDirector.play_music("res://assets/music/theme_00.wav")
		return_to_menu.emit()
	)


func _advance_campaign_for_depth(restored: bool) -> void:
	for quest: Dictionary in ContentDB.all("quests"):
		if quest.type != "main":
			continue
		GameSession.state.quests = QuestEngine.start(GameSession.state.quests, quest.id)
		if quest.id == chapter.quest:
			break
		var state: Dictionary = GameSession.state.quests[quest.id]
		state.state = "complete"
		state.stage = quest.stages.size()
	if restored:
		return
	if depth == 4:
		_show_modal("ACT II   /   Winter Owes a Debt", "Senn catches a flake of snow between his finger and thumb. Where it should melt, it grows a tiny root. Another root reaches down through the ice. Far below, something is tapping out three syllables.")
	elif depth == 8:
		_show_modal("ACT III   /   The Counterweight Road", "Mine. Yours. Enough. The words catch in the brasswork, one by one. A chain as wide as a house starts to rise through the dark. Someone on the far side of the chasm is shouting for help.")


func _unlock_practice_spell() -> void:
	var practice: String = player.get("practice", "cinderweave")
	var practice_spells: Array = ContentDB.all("spells").filter(func(spell: Dictionary) -> bool: return spell.discipline == practice)
	practice_spells.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.rank) < int(b.rank))
	var unlocked_rank := mini(6, 1 + depth / 2)
	for spell: Dictionary in practice_spells:
		if int(spell.rank) <= unlocked_rank and not GameSession.state.known_spells.has(spell.id):
			GameSession.state.known_spells.append(spell.id)
			_log("[color=#9ed8e3]You understand a new working: %s.[/color]" % spell.name)


func _scheduled_activity(definition: Dictionary) -> String:
	var hour := int(GameSession.state.world.turn / 10) % 24
	var activity := "sleep"
	for entry: Dictionary in definition.schedule:
		if hour >= int(entry.start):
			activity = entry.activity
	return activity


func _show_game_over() -> void:
	_show_modal("The Road Ends Here", "The Bell continues beneath the snow. Load your last atomic save with %s after closing this panel, or pause with %s." % [SettingsService.primary_binding_text("quick_load"), SettingsService.primary_binding_text("ui_cancel")])


func _show_ending() -> void:
	if GameSession.state.flags.get("campaign_complete", false):
		_show_epilogue(GameSession.state.flags.ending)
		return
	var choice := BellChronicle.picked(GameSession.state.flags, chapter)
	var parting: String = choice.get("carry", "The Tallyman releases the counterweight.")
	_show_modal("THE BELL'S LAST QUESTION", "%s\n\nEvery borrowed grief rises around you as light.\n\nWhat should the Bell become?" % parting)
	modal_body.custom_minimum_size.y = 260
	_add_modal_action("Silence it and return every private grief", func() -> void: _finish_ending("quiet"))
	_add_modal_action("Retune it as a consensual shared archive", func() -> void: _finish_ending("archive"))
	_add_modal_action("Break its housing and free the Choir", func() -> void: _finish_ending("free"))


func _finish_ending(ending_id: String) -> void:
	GameSession.state.flags["campaign_complete"] = true
	GameSession.state.flags["ending"] = ending_id
	GameSession.state.world.location = "postgame_greywake"
	var final_quest: Dictionary = GameSession.state.quests[chapter.quest]
	final_quest.state = "complete"
	final_quest.stage = ContentDB.get_entry("quests", chapter.quest).stages.size()
	final_quest.choices.append(ending_id)
	_capture_checkpoint()
	_show_epilogue(ending_id)
	_update_hud()
	if SaveService.save_slot(0, GameSession.serialize()) != OK:
		_log("Could not save your ending. Pause and try a manual save.")


func _show_epilogue(ending_id: String) -> void:
	var endings := {
		"quiet": ["THE QUIET ENDING", "The Bell falls silent. Stolen sorrow returns to its owners as rain returns to a river. Maelin survives, but forgets the road that brought you both here."],
		"archive": ["THE SHARED ARCHIVE", "Every memory chooses its keeper. Little Ash hears rain without borrowing anyone else's ears. Greywake appoints witnesses instead of wardens."],
		"free": ["THE FREE CHOIR", "The housing breaks. A thousand voices depart into stone, storm, moth, and flame. Magic becomes stranger, but no mind below the mountain is property again."],
	}
	var ending: Array = endings[ending_id]
	if GameSession.state.flags.get("post_delivered", false):
		ending[1] += " From Highwater to the harbour, a chain of lamps guides the last travellers home."
	_show_modal(ending[0], "%s\n\n[color=#e0bd76]GREYWAKE   /   After the answer[/color]\n%s\n\nCAMPAIGN COMPLETE\nSeed %d • Turns %d" % [
		ending[1], BellChronicle.epilogue(GameSession.state, ContentDB.all("chapters")), int(GameSession.state.seed), int(GameSession.state.world.turn)])
	_add_modal_action("Return to title", func() -> void: return_to_menu.emit())
	AudioDirector.play_music("res://assets/music/theme_10.wav")


func grid_to_screen(grid: Vector2i) -> Vector2:
	return camera_model.grid_to_screen(grid)


func screen_to_grid(screen: Vector2) -> Vector2i:
	return camera_model.screen_to_grid(screen)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#050a10"))
	draw_texture_rect(_texture("res://assets/environments/ruins.png"), world_view_rect, false)
	if level.is_empty():
		return
	motion.set_level(level)
	environment.prepare(level, motion)
	environment.draw_horizon(self, camera_model)
	draw_rect(world_view_rect, Color("#42505a"), false, 1.0)
	var crossings := _texture("res://assets/tiles/crossings.png")
	var current := int(motion.elapsed / 0.35)
	var renderables: Array[Dictionary] = []
	for y in range(int(level.height)):
		for x in range(int(level.width)):
			var position := Vector2i(x, y)
			if not discovered.has(position):
				continue
			var tile: String = level.tiles[y][x]
			if tile == "wall" and not _wall_visible(position):
				continue
			var center := grid_to_screen(position)
			if not world_view_rect.grow(180.0).has_point(center):
				continue
			if tile == "wall":
				renderables.append({"kind": "wall", "position": position, "sort": _sort_key(position, 0)})
				continue
			if level.has("settlement") and tile in ["floor", "building"]:
				var stamp := hash(Vector3i(position.x, position.y, int(level.seed)))
				TownScape.ground(self, position, center, stamp)
				if tile == "floor" and visible_tiles.has(position):
					environment.draw_ground(self, center, tile, stamp, camera_model.zoom)
			else:
				_draw_ground(position, center, "water" if tile == "river" else tile, crossings, current)
			if position == hover_tile and visible_tiles.has(position):
				var dx := Vector2(TILE_WIDTH * 0.5, 0) * camera_model.zoom
				var dy := Vector2(0, TILE_HEIGHT * 0.5) * camera_model.zoom
				var outline := PackedVector2Array([center - dy, center + dx, center + dy, center - dx, center - dy])
				draw_polyline(outline, Color("#f1d58e"), 2.5)
	for object: Dictionary in level.objects:
		if not visible_tiles.has(object.position) or bool(object.get("hidden", false)) or bool(object.get("taken", false)):
			continue
		renderables.append({"kind": "object", "value": object, "position": object.position, "sort": _sort_key(object.position, 1)})
	if visible_tiles.has(player.position):
		renderables.append({"kind": "player", "position": player.position, "sort": _sort_key(player.position, 2)})
	for enemy: Dictionary in enemies:
		if bool(enemy.alive) and visible_tiles.has(enemy.position):
			renderables.append({"kind": "enemy", "value": enemy, "position": enemy.position, "sort": _sort_key(enemy.position, 2)})
	if not npc.is_empty() and visible_tiles.has(npc.position):
		renderables.append({"kind": "npc", "value": npc, "position": npc.position, "sort": _sort_key(npc.position, 2)})
	for visitor in landing_visitors:
		if visitor.has("position") and visible_tiles.has(visitor.position):
			renderables.append({"kind": "visitor", "value": visitor, "position": visitor.position, "sort": _sort_key(visitor.position, 1)})
	if level.has("settlement"):
		TownScape.queue_district(self, renderables)
	motion.pose_actors(renderables, visible_tiles)
	motion.draw_contacts(self, camera_model, visible_tiles)
	renderables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.sort) < float(b.sort))
	for renderable: Dictionary in renderables:
		_actor_pose = renderable.get("pose", {})
		match renderable.kind:
			"building":
				TownScape.site(self, renderable.value)
			"resident":
				var resident: Dictionary = renderable.value
				var animation := "walk" if Time.get_ticks_msec() - int(resident.animation_started) < 380 else "idle"
				_draw_actor_sprite(grid_to_screen(resident.position), resident.definition.sprite, NPC_ANIMATIONS, animation, resident.direction, true, false)
			"wall":
				_draw_wall(renderable.position)
			"object":
				_draw_world_object(renderable.value)
			"player":
				_draw_actor_sprite(grid_to_screen(player.position), "res://assets/sprites/player/player_%s.png" % player.get("portrait", "aurora"), PLAYER_ANIMATIONS, player_animation, player_direction, bool(player.alive), true)
			"enemy":
				var enemy: Dictionary = renderable.value
				var definition: Dictionary = ContentDB.get_entry("enemies", enemy.definition_id)
				var animation := String(enemy.get("animation", "idle"))
				if Time.get_ticks_msec() - int(enemy.get("animation_started", 0)) > 460:
					animation = "idle"
				_draw_actor_sprite(grid_to_screen(enemy.position), definition.get("sprite", ""), ENEMY_ANIMATIONS, animation, enemy.get("direction", "s"), true, false)
			"npc":
				var npc_value: Dictionary = renderable.value
				_draw_actor_sprite(grid_to_screen(npc_value.position), npc_value.sprite, NPC_ANIMATIONS, "idle", "s", true, false)
			"visitor":
				var visitor: Dictionary = renderable.value
				_draw_actor_sprite(grid_to_screen(visitor.position), visitor.definition.sprite, NPC_ANIMATIONS, "idle", visitor.direction, true, false)
	_actor_pose = {}
	environment.draw_air(self, camera_model)
	if not effect_state.is_empty():
		var effect_texture: Texture2D = effect_state.texture
		var effect_center := grid_to_screen(effect_state.position) - Vector2(0, 42) * camera_model.zoom
		var effect_size := Vector2(96, 96) * camera_model.zoom
		draw_circle(effect_center, 42.0 * camera_model.zoom, Color(0.28, 0.72, 0.88, 0.08))
		draw_texture_rect_region(effect_texture, Rect2(effect_center - effect_size * 0.5, effect_size), Rect2(int(effect_state.frame) * 64, 0, 64, 64))
	if level.has("settlement") and not screenshot_mode:
		TownScape.wayfinding(self)
	if debug_enabled:
		_draw_developer_overlay(renderables)


func _sort_key(position: Vector2i, layer: int) -> float:
	return float(position.x + position.y) * 1000.0 + float(position.x) * 2.0 + float(layer)


func _tile_light(position: Vector2i) -> float:
	if not visible_tiles.has(position):
		return 0.24
	var distance := sqrt(float(player.position.distance_squared_to(position)))
	return clampf(1.02 - distance * 0.045, 0.63, 1.0)


func _bridge_frame(position: Vector2i) -> int:
	# Use the long axis of a span; for a single boardwalk, cross the channel.
	var axis := 0
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var adjacent := position + direction
		if GridPathfinder.is_walkable(level.tiles, adjacent):
			var sign_x := 1 if direction.x != 0 else -1
			match level.tiles[adjacent.y][adjacent.x]:
				"bridge": axis += sign_x * 3
				"water", "river": axis -= sign_x
	return 6 if axis >= 0 else 7


func _draw_ground(position: Vector2i, center: Vector2, tile: String, crossings: Texture2D, current: int) -> void:
	# Cosmetic variation is stable across saves and never consumes gameplay RNG.
	var stamp := hash(Vector3i(position.x, position.y, int(level.seed)))
	var sheet := crossings
	var frame := 0
	match tile:
		"water": frame = posmod(stamp + current, 4)
		"ice": frame = 4 + posmod(stamp, 2)
		"bridge":
			frame = _bridge_frame(position)
			if visible_tiles.has(position):
				center.y += motion.bridge_drop(position) * camera_model.zoom
		"stairs": frame = 8
		_:
			sheet = floor_texture
			frame = posmod(stamp, 4)
	var light := _tile_light(position)
	var tile_size := Vector2(TILE_WIDTH, TILE_HEIGHT) * camera_model.zoom
	var src := Rect2(frame * TILE_WIDTH, 0, TILE_WIDTH, TILE_HEIGHT)
	draw_texture_rect_region(sheet, Rect2(center - tile_size * 0.5, tile_size), src, Color(light, light, light))
	if visible_tiles.has(position):
		environment.draw_ground(self, center, tile, stamp, camera_model.zoom)
	# A narrow contact shadow anchors the rear courses without darkening open floor.
	var top := center - Vector2(0, tile_size.y * 0.5)
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if not GridPathfinder.is_walkable(level.tiles, position + direction):
			var edge := center + Vector2(-0.5 if direction.x else 0.5, 0) * tile_size.x
			var shade := PackedVector2Array([top, edge, edge.lerp(center, 0.22), top.lerp(center, 0.22)])
			draw_colored_polygon(shade, Color(0.03, 0.04, 0.09, 0.32))


func _draw_wall(position: Vector2i) -> void:
	var stamp := hash(Vector3i(position.x, position.y, int(level.seed)))
	var variant := maxi(0, posmod(stamp, 7) - 3)
	# Cut away near-side courses where they would obscure a discovered corridor.
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		var behind := position + direction
		if discovered.has(behind) and GridPathfinder.is_walkable(level.tiles, behind):
			variant = 4 + posmod(stamp, 2)
			break
	var foot := grid_to_screen(position)
	var light := _tile_light(position)
	var dest := Rect2(foot - Vector2(48, 112) * camera_model.zoom, Vector2(96, 136) * camera_model.zoom)
	draw_texture_rect_region(wall_texture, dest, Rect2(variant * 96, 0, 96, 136), Color(light, light, light))
	if visible_tiles.has(position):
		environment.draw_wall(self, foot, variant, stamp, camera_model.zoom)


func _draw_world_object(object: Dictionary) -> void:
	var foot := grid_to_screen(object.position)
	var opened := bool(object.get("opened", false))
	if bool(object.get("disarmed", false)) or (object.type == "locked_door" and not bool(object.locked)):
		return
	if object.type == "key":
		draw_circle(foot - Vector2(0, 20) * camera_model.zoom, 8.0 * camera_model.zoom, Color("#e8c66f"), false, maxf(2.0, camera_model.zoom * 3.0))
		draw_line(foot + Vector2(5, -15) * camera_model.zoom, foot + Vector2(16, -4) * camera_model.zoom, Color("#e8c66f"), maxf(2.0, camera_model.zoom * 3.0))
		return
	var sprite_id := String(object.type)
	if sprite_id in ["locked_door", "secret_door"]:
		sprite_id = "door"
	if opened and sprite_id in ["chest", "door"]:
		return
	var path := "res://assets/sprites/objects/%s.png" % sprite_id
	if not ResourceLoader.exists(path):
		return
	var texture := _texture(path)
	var shrine := sprite_id in ["echo", "landmark"]
	var animated := not opened and (shrine or sprite_id in ["trap", "fire", "portal", "magic"])
	var frame := int(motion.elapsed / 0.17) % 4 if animated and not motion.steady else 0
	var tint := Color.WHITE
	if shrine and not opened:
		var glow := Color("#58f1ff") if sprite_id == "echo" else Color("#ffb450")
		var time := motion.elapsed
		var strength := 0.36 if motion.steady else 0.36 + sin(3.0 * time) * 0.06
		environment.halo(self, foot, Vector2(66, 33) * camera_model.zoom, Color(glow, strength))
		environment.halo(self, foot - Vector2(0, 40) * camera_model.zoom, Vector2(42, 49) * camera_model.zoom, Color(glow, strength * 0.71))
		for n in range(0 if motion.reduced else (1 if motion.sparse else 4)):
			var phase := fposmod(time * 0.55 + n * 0.25, 1.0)
			var point := Vector2(18.0 * sin(time + n * 2.4), -26.0 - phase * 44.0)
			draw_circle(foot + point * camera_model.zoom, 1.6 * camera_model.zoom, Color(glow, 0.6 if motion.steady else sin(PI * phase)))
	elif shrine:
		tint = Color(0.46, 0.50, 0.55, 0.84)
	var object_size := Vector2(64, 80) * camera_model.zoom
	draw_texture_rect_region(texture, Rect2(foot - Vector2(32, 68) * camera_model.zoom, object_size), Rect2(frame * 64, 0, 64, 80), tint)


func _draw_actor_sprite(foot: Vector2, path: String, animation_names: Array, animation: String, direction: String, alive: bool, is_player: bool) -> void:
	foot += Vector2(_actor_pose.get("offset", Vector2.ZERO)) * camera_model.zoom
	foot.y += motion.bridge_drop(screen_to_grid(foot)) * camera_model.zoom
	if animation in ["walk", "move"] and _actor_pose.is_empty():
		animation = "idle"
	if not alive or path.is_empty() or not ResourceLoader.exists(path):
		_draw_actor(foot, Color("#a7d5dc") if is_player else Color("#c8685c"), is_player, alive)
		return
	var texture := _texture(path)
	# Source cells and pivot must match the generator, independent of display size.
	var frame_width := 64
	var frame_height := 80
	var direction_count := maxi(1, texture.get_width() / (frame_width * 4))
	var directions: Array = ["s", "sw", "w", "nw", "n", "ne", "e", "se"] if direction_count == 8 else ["s", "w", "n", "e"]
	var resolved_direction := direction
	if direction_count == 4:
		resolved_direction = {"sw": "s", "se": "s", "nw": "n", "ne": "n"}.get(direction, direction)
	var direction_index := maxi(0, directions.find(resolved_direction))
	var animation_index := maxi(0, animation_names.find(animation))
	var frame_delay := 0.25 if animation == "idle" else 0.115
	var phase := posmod(hash(path), 4) if animation == "idle" else 0
	var frame := (int(motion.elapsed / frame_delay) + phase) % 4
	if not _actor_pose.is_empty():
		frame = _actor_pose.frame
	var source := Rect2((direction_index * 4 + frame) * frame_width, animation_index * frame_height, frame_width, frame_height)
	var scale_factor := 1.5 * camera_model.zoom
	var destination_size := Vector2(frame_width, frame_height) * scale_factor
	var ring := Color("#83f7ff") if is_player else Color("#ff9679")
	if animation_names == NPC_ANIMATIONS:
		ring = Color("#ffd78a")
	var contact := foot - Vector2(0, 3) * camera_model.zoom
	environment.halo(self, contact, Vector2(35, 15) * camera_model.zoom, Color("#050911", 0.76))
	_draw_flat_ellipse(contact, Vector2(25, 11) * camera_model.zoom, Color(ring, 0.85 if is_player else 0.55))
	_draw_flat_ellipse(contact, Vector2(23, 9) * camera_model.zoom, Color(0.04, 0.08, 0.14, 0.82))
	foot.y -= float(_actor_pose.get("lift", 0.0)) * camera_model.zoom
	draw_texture_rect_region(texture, Rect2(foot - Vector2(32, 68) * scale_factor, destination_size), source)


func _draw_developer_overlay(renderables: Array[Dictionary]) -> void:
	draw_rect(world_view_rect, Color("#60d6dd"), false, 2.0)
	draw_rect(camera_model.projected_map_screen_rect(), Color(0.91, 0.35, 0.35, 0.78), false, 2.0)
	for renderable: Dictionary in renderables:
		if renderable.kind in ["player", "enemy", "npc", "object"]:
			var pivot := grid_to_screen(renderable.position)
			draw_circle(pivot, 4.0, Color("#f2dc87"))
	var font := ThemeDB.fallback_font
	var label_position := world_view_rect.position + Vector2(12, 22)
	draw_string(font, label_position, "VIEWPORT %.0fx%.0f  CAMERA %.0f,%.0f  ZOOM %.2f" % [world_view_rect.size.x, world_view_rect.size.y, camera_model.current_position.x, camera_model.current_position.y, camera_model.zoom], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#8ee7eb"))


func _texture(path: String) -> Texture2D:
	if not texture_cache.has(path):
		texture_cache[path] = load(path)
	return texture_cache[path]


func _draw_actor(foot: Vector2, color: Color, is_player: bool, alive: bool) -> void:
	if not alive:
		_draw_flat_ellipse(foot - Vector2(0, 4), Vector2(13, 5), Color("#5c4750"))
		return
	_draw_flat_ellipse(foot + Vector2(2, 1), Vector2(11, 4), Color(0, 0, 0, 0.45))
	draw_colored_polygon(PackedVector2Array([
		foot + Vector2(-9, -4), foot + Vector2(-6, -24), foot + Vector2(0, -33),
		foot + Vector2(7, -24), foot + Vector2(10, -4), foot
	]), color)
	draw_circle(foot + Vector2(0, -34), 6, color.lightened(0.2))
	if is_player:
		draw_line(foot + Vector2(7, -24), foot + Vector2(14, -12), Color("#d7b36c"), 3)


func _draw_flat_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var angle := TAU * i / 20.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(points, color)


func _wall_visible(position: Vector2i) -> bool:
	for direction: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nearby: Vector2i = position + direction
		if discovered.has(nearby) and GridPathfinder.is_walkable(level.tiles, nearby):
			return true
	return false
