class_name TownLife
extends RefCounted

# No new slots or save files. Errands and favours are stable, one-time flags.
static func welcome(view: Variant, id: String) -> void:
	var district := ContentDB.get_entry("settlements", id)
	var theme: Dictionary = ContentDB.all("themes")[int(district.theme)]
	view.level = DistrictPlan.build(district, int(GameSession.state.seed), theme.id, ContentDB.by_id.npcs)
	view.depth = int(view.level.depth)
	view.chapter = ContentDB.get_entry("chapters", ContentDB.all("themes")[view.depth].id)
	view.floor_texture = load(theme.floor_tile)
	view.wall_texture = load(theme.wall_tile)
	AudioDirector.play_music(theme.ambient_track)
	view.enemies.clear()
	view.npc.clear()
	view.landing_visitors.clear()
	view.discovered.clear()
	view.effect_state.clear()
	view.player.position = view.level.start
	var world: Dictionary = GameSession.state.world
	world.district = id
	world.floor = view.depth
	if not GameSession.state.flags.get("campaign_complete", false):
		world.location = id
	var snapshot: Dictionary = world.get("checkpoint", {})
	if FloorCheckpoint.restore(snapshot, view.level, view.player, view.enemies, view.discovered):
		view.turn_seed = int(snapshot.turn_seed)
	else:
		world.erase("checkpoint")
	view.place_label.text = "%s  •  %s" % [String(district.name).to_upper(), district.subtitle]
	view._recalculate_visibility()
	view._log("[color=#e0bd76]%s[/color]   %s" % [district.name, district.welcome])
	if id == "highwater" and GameSession.state.flags.get("post_for_mara", false) and not GameSession.state.flags.get("post_delivered", false):
		view._log("[color=#a8d49d]Mara Quill is beside the lift office. You still have Tovi’s letter.[/color]")
	WebBridge.set_value("district", id)
	WebBridge.set_value("floor", int(district.next))
	WebBridge.set_value("turn", int(world.turn))
	view.camera_model.set_zoom(float(SettingsService.get_value("world_zoom")))
	view._layout_interface()
	view.camera_model.reset_pan(view.player.position, true)
	view._update_hud()
	view.queue_redraw()


static func gate_name(level: Dictionary) -> String:
	return level.definition.exit_name


static func busiest(view: Variant) -> Dictionary:
	return DistrictPlan.closest(view.level, view.player.position)


static func near_fire(view: Variant) -> Dictionary:
	var fire := DistrictPlan.next_fire(view.level, GameSession.state.flags, view.player.position)
	if not fire.is_empty() and fire.position.distance_squared_to(view.player.position) <= 2:
		return fire
	return {}


static func prompt(view: Variant) -> String:
	var key := SettingsService.primary_binding_text("interact")
	if not near_fire(view).is_empty():
		return "%s  •  Kindle %s" % [key, near_fire(view).name]
	if view.player.position == view.level.exit:
		if not DistrictPlan.next_fire(view.level, GameSession.state.flags, view.player.position).is_empty():
			return "Gate sealed   /   Light both watch fires"
		return "%s  •  %s" % [key, gate_name(view.level)]
	var resident := busiest(view)
	if not resident.is_empty():
		return "%s  •  Speak to %s" % [key, resident.definition.name]
	return "%s  •  Town chart" % SettingsService.primary_binding_text("map")


static func route_tip(view: Variant) -> String:
	var level: Dictionary = view.level
	var dest := DistrictPlan.destination(level, GameSession.state.flags, view.player.position)
	var path := GridPathfinder.find_path(level.tiles, view.player.position, dest)
	if path.size() <= 1:
		return prompt(view)
	var step := path[1] - path[0]
	var binding: String = {
		Vector2i.RIGHT: "move_east", Vector2i.LEFT: "move_west", Vector2i.UP: "move_north", Vector2i.DOWN: "move_south",
		Vector2i(1, 1): "move_southeast", Vector2i(-1, -1): "move_northwest",
		Vector2i(1, -1): "move_northeast", Vector2i(-1, 1): "move_southwest"
	}[step]
	var count := 1
	while count < path.size() - 1 and path[count + 1] - path[count] == step:
		count += 1
	var target := gate_name(level)
	if dest != level.exit:
		target = DistrictPlan.next_fire(level, GameSession.state.flags, view.player.position).name
	return "%s  •  %s × %d%s" % [target, SettingsService.primary_binding_text(binding), count,
		"  then " + SettingsService.primary_binding_text("interact") if count == path.size() - 1 else "  …"]


static func journal(flags: Dictionary) -> String:
	if flags.get("post_delivered", false):
		return "Highwater post  /  Delivered to Mara. The lamps are lit, all the way up the pass."
	if flags.get("post_for_mara", false):
		return "Highwater post  /  Carry Tovi’s letter to Mara at the upper lift, after six depths."
	if flags.get("packed_supper", false):
		return "Highwater post  /  Find Tovi by the quay before you leave Greywake."
	return ""


static func game_log(view: Variant) -> String:
	var flags: Dictionary = GameSession.state.flags
	if flags.get("post_delivered", false) or view.level.get("settlement", "") == "greywake":
		return journal(flags)
	if flags.get("post_for_mara", false) and int(view.depth) <= 5:
		return journal(flags)
	return ""


static func interact(view: Variant) -> void:
	var fire := near_fire(view)
	if not fire.is_empty():
		GameSession.state.flags["fire_" + fire.id] = true
		view._log("[color=#e0bd76]%s[/color]" % fire.line)
		AudioDirector.play_sfx("res://assets/sounds/ui/confirm.wav")
		if DistrictPlan.next_fire(view.level, GameSession.state.flags, view.player.position).is_empty():
			view._log("The last gate opens. The Great Bell waits across the bridge.")
		view._update_hud()
		view.queue_redraw()
		return
	if view.player.position == view.level.exit:
		if view.level.settlement == "crownkeep":
			if not DistrictPlan.next_fire(view.level, GameSession.state.flags, view.player.position).is_empty():
				view._log("The seal needs both watch fires. Your chart leads to the unlit tower.")
				view._show_map_help()
				return
			view._show_ending()
		else:
			AudioDirector.play_sfx("res://assets/sounds/environment/door_open.wav")
			view._enter_depth(int(view.level.definition.next))
		return
	var actor := busiest(view)
	if actor.is_empty():
		view._show_map_help()
		return
	converse(view, actor)


static func converse(view: Variant, actor: Dictionary) -> void:
	var flags: Dictionary = GameSession.state.flags
	var person: Dictionary = actor.definition
	var home: Dictionary = actor.home
	var marker: String = "spoke_" + String(view.level.settlement) + "_" + String(person.id)
	var words: String = home.returning if flags.get(marker, false) else home.greeting
	flags[marker] = true
	actor.direction = DistrictPlan.face_delta(view.player.position - actor.position)
	WebBridge.set_screen("resident")
	WebBridge.set_value("speaker", person.id)
	WebBridge.set_value("post_delivered", bool(flags.get("post_delivered", false)))
	view._show_modal(person.name, view._speaker_header(person) + "“%s”" % words)
	view.modal_body.custom_minimum_size.y = 305
	match home.get("service", ""):
		"supper":
			if not flags.get("packed_supper", false):
				view._add_modal_action("Take supper to Tovi at the quay", func() -> void:
					flags.packed_supper = true
					_acknowledge(view, "A bowl wrapped in cloth", "Tovi is by the water, south of the inn. Look for a green cap and a letter."))
			else:
				view.modal_body.text += "\n\n" + journal(flags)
		"carry":
			if not flags.get("packed_supper", false):
				view.modal_body.text += "\n\n[color=#9ed8e3]Speak to Edda at the inn first.[/color]"
			elif not flags.get("post_for_mara", false):
				view._add_modal_action("Hand over the bowl and take the Highwater post", func() -> void:
					flags.post_for_mara = true
					_acknowledge(view, "The lower harbour post", "Tovi trades supper for a folded chart. Deliver it to Mara in Highwater, after the sixth descent."))
			else:
				view.modal_body.text += "\n\n" + journal(flags)
		"post":
			if flags.get("post_for_mara", false) and not flags.get("post_delivered", false):
				view._add_modal_action("Deliver Tovi’s chart to Mara", func() -> void:
					flags.post_delivered = true
					view.player.silver = int(view.player.silver) + 18
					view.player.max_mana = int(view.player.max_mana) + 2
					view.player.mana = int(view.player.max_mana)
					WebBridge.set_value("post_delivered", true)
					_acknowledge(view, "Lamps along the pass", "Mara signals the lampkeepers with a mirror. Warm light jumps from bridge to bridge.\n\n18 silver  •  +2 maximum focus  •  Focus restored"))
			elif flags.get("post_delivered", false):
				view.modal_body.text += "\n\n" + journal(flags)
		"trade":
			view._add_modal_action("Trade  /  %d silver" % int(view.player.silver), func() -> void: view._show_merchant(person))
		"rest":
			if not flags.get("stayed_at_highwater", false):
				view._add_modal_action("Rest by the infirmary fire   /   Free once", func() -> void:
					flags.stayed_at_highwater = true
					view.player.health = int(view.player.max_health)
					view.player.mana = int(view.player.max_mana)
					_acknowledge(view, "A brief rest", "Your health and focus are restored. Snow settles around the lift."))
		"lining":
			if not flags.get("fitted_lining", false) and int(view.player.silver) >= 12:
				view._add_modal_action("Fit a wool lining  /  12 silver  /  +1 armor", func() -> void:
					flags.fitted_lining = true
					view.player.silver = int(view.player.silver) - 12
					view.player.base_armor = int(view.player.base_armor) + 1
					view._apply_equipment_stats()
					_acknowledge(view, "Fitted for the road", "The lining stays with you when you change equipment.\n\n+1 armor"))
			elif flags.get("fitted_lining", false):
				view.modal_body.text += "\n\nYour lining is still in good repair."
	view._add_modal_action("Show me the route", view._show_map_help)
	view.modal_actions.get_child(0).grab_focus()
	view._update_hud()


static func _acknowledge(view: Variant, title: String, text: String) -> void:
	AudioDirector.play_sfx("res://assets/sounds/ui/confirm.wav")
	view._show_modal(title, text)
	view.modal_body.custom_minimum_size.y = 230
	view._add_modal_action("Back to the street", view._close_modal)
	view.modal_actions.get_child(0).grab_focus()
	view._log("[color=#a8d49d]%s[/color]" % title)
	view._update_hud()
	view.queue_redraw()


static func chart(view: Variant) -> void:
	var map := VaultChart.new()
	map.name = "VaultChart"
	map.level = view.level.duplicate()
	map.level.exit = DistrictPlan.destination(view.level, GameSession.state.flags, view.player.position)
	map.seen = view.discovered
	map.traveler = view.player.position
	map.host_marked = true
	map.surveyed = true
	var legend := PackedStringArray()
	for actor: Dictionary in view.level.residents:
		legend.append("%d  %s" % [legend.size() + 1, actor.home.name])
		map.people.append(actor.position)
	var text := "[color=#e0bd76]Gold route   /   %s[/color]    •    White: you    •    Green: townsfolk\n%s" % [route_tip(view), "      ".join(legend)]
	view._show_modal("Chart   /   " + String(view.level.definition.name), text)
	view.modal_body.custom_minimum_size = Vector2(700, 92)
	view.modal_actions.add_child(map)
