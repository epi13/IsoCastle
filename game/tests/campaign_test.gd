extends SceneTree

# Use the real character creator, starting gear and turn rules. No teleports,
# privileged loadout, direct depth changes or synthetic turn increments.
const SEED := 424242
var game: Variant
var session: Node
var actions := 0


func _initialize() -> void:
	# Wait for GameSession and SaveService before creating or saving a run.
	await process_frame
	session = root.get_node("GameSession")
	var scene := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	scene._show_character_creation()
	await process_frame
	scene.seed_input.text = str(SEED)
	scene.difficulty_input.select(1)
	scene._create_character_and_start()
	await process_frame
	await process_frame
	game = scene.screen_root.get_children().back()
	var result := _walk_campaign()
	root.get_node("AudioDirector").stop_all()
	root.remove_child(scene)
	scene.free()
	game = null
	await process_frame
	if not result.is_empty():
		push_error(result)
		quit(1)
		return
	print("CAMPAIGN PASS: 12 distinct themes, Journey, %d turns, witnesses, choices, chart, checkpoint, quests, saved ending" % session.state.world.turn)
	quit(0)


func _walk_campaign() -> String:
	if session.state.seed != SEED or session.state.difficulty != "journey" or game.player.level != 1:
		return "Incorrect starter character, difficulty or seed"
	game._equip_item(0) # Wool undertunic from the standard Hearth Blade kit.
	var visited := {}
	var cast_seen := {}
	for depth in range(12):
		if depth in [0, 6]:
			var district := "greywake" if depth == 0 else "highwater"
			if not _cross_district(district):
				return "Could not complete a visit in " + district
		if game.depth != depth or game.level.is_empty() or visited.has(game.level.theme):
			return "Missing or repeated floor %d" % depth
		visited[game.level.theme] = true
		game._close_modal()
		game._interact()
		if not game.modal.visible or game.modal_title.text != game.npc.name:
			return "The landing witness is unreachable on floor %d" % depth
		cast_seen[game.npc.definition_id] = true
		if not game.modal_body.text.contains(game.npc.portrait):
			return "Witness portrait is absent on floor %d" % depth
		var visitors_button: Button = game.modal_actions.get_children().back()
		visitors_button.pressed.emit()
		if game.modal_title.text != "On this landing" or game.landing_visitors.is_empty():
			return "The landing cast menu is missing on floor %d" % depth
		var occupied: Array[Vector2i] = [game.level.start, game.npc.position]
		for index in game.landing_visitors.size():
			var visitor: Dictionary = game.landing_visitors[index]
			var definition: Dictionary = visitor.definition
			var prior_turn: int = session.state.world.turn
			if not visitor.has("position") or occupied.has(visitor.position):
				return "No separate walkable position for " + String(definition.id)
			occupied.append(visitor.position)
			if not ResourceLoader.exists(definition.sprite) or not ResourceLoader.exists(definition.portrait):
				return "Missing visitor art for " + String(definition.id)
			game.modal_actions.get_child(index).pressed.emit()
			if game.modal_title.text != definition.name or not game.modal_body.text.contains(visitor.line):
				return "Wrong visitor conversation for " + String(definition.id)
			if session.state.world.turn != prior_turn:
				return "Talking to a visitor advanced the game clock"
			cast_seen[definition.id] = true
			game.modal_actions.get_child(0).pressed.emit()
		game.modal_actions.get_children().back().pressed.emit()
		game._show_map_help()
		var chart: VaultChart = game.modal_actions.get_node("VaultChart")
		if chart.route.is_empty() or chart.route.back() != game.level.exit:
			return "Witness did not mark the route on floor %d" % depth
		game._close_modal()
		var spell_id: String = session.state.known_spells[0]
		for sid: String in session.state.known_spells:
			if game.spell_catalog[sid].rank > game.spell_catalog[spell_id].rank:
				spell_id = sid
		game._prepare_spell(spell_id)
		var echo: Dictionary = game.level.objects[0]
		if not _walk_to(echo.position):
			return "Could not reach the echo on floor %d (turn %d)" % [depth, session.state.world.turn]
		game._interact()
		if not game.modal.visible or game.modal_title.text != game.chapter.echo:
			return "Missing echo encounter on floor %d" % depth
		game.modal_actions.get_child(0).pressed.emit()
		if BellChronicle.picked(session.state.flags, game.chapter) != game.chapter.choices[0]:
			return "Echo button did not record its choice on floor %d" % depth
		game._show_journal()
		if not game.modal_body.text.contains(game.chapter.choices[0].result):
			return "Journal did not record the echo outcome"
		game._close_modal()
		if depth == 2 and not _round_trip():
			return "Reload changed the active floor, choices, actors, fog, RNG or resources"
		if not _walk_to(game.level.exit):
			return "Could not reach the stairs on floor %d (turn %d)" % [depth, session.state.world.turn]
		game._interact()
	if not _cross_district("crownkeep"):
		return "Could not kindle the two castle fires"
	if not game.modal.visible or game.modal_actions.get_child_count() != 3:
		return "Ending options are missing"
	if cast_seen.size() != root.get_node("ContentDB").all("npcs").size():
		return "The full named cast is not reachable in one campaign"
	game.modal_actions.get_child(1).pressed.emit()
	var saved: Dictionary = root.get_node("SaveService").load_slot(0)
	if int(saved.get("seed", 0)) != SEED or not saved.flags.get("campaign_complete", false):
		return "Ending checkpoint did not round-trip"
	if saved.flags.get("ending") != "archive" or saved.world.location != "postgame_greywake":
		return "Ending consequence or post-game state missing"
	for quest: Dictionary in root.get_node("ContentDB").all("quests"):
		if quest.type == "main" and saved.quests.get(quest.id, {}).get("state") != "complete":
			return "Unfinished main quest: " + String(quest.id)
	return ""


func _cross_district(id: String) -> bool:
	if game.level.get("settlement") != id or not game.enemies.is_empty():
		return false
	game._interact()
	if not game.modal.visible or game.modal_title.text != game.level.residents[0].definition.name:
		return false
	if id == "greywake":
		game.modal_actions.get_child(0).pressed.emit()
		if not session.state.flags.get("packed_supper", false):
			return false
		game._close_modal()
		if not _street(Vector2i(14, 14)):
			return false
		game._interact()
		if not game.modal.visible or game.modal_title.text != game.level.residents[3].definition.name:
			return false
		game.modal_actions.get_child(0).pressed.emit()
		if not session.state.flags.get("post_for_mara", false):
			return false
	elif id == "highwater":
		var silver: int = game.player.silver
		var focus: int = game.player.max_mana
		game.modal_actions.get_child(0).pressed.emit()
		if not session.state.flags.get("post_delivered", false) or game.player.silver != silver + 18 or game.player.max_mana != focus + 2:
			return false
		game._close_modal()
		game._interact()
		if game.modal_actions.get_child_count() != 1 or game.player.silver != silver + 18:
			return false
	game._close_modal()
	game._show_map_help()
	var map: VaultChart = game.modal_actions.get_node("VaultChart")
	if map.route.is_empty() or map.people.size() != game.level.residents.size():
		return false
	game._close_modal()
	if id == "crownkeep":
		# A visit to the Bell alone should not bypass the castle objective.
		if not _street(game.level.exit):
			return false
		game._interact()
		if not game.modal_title.text.begins_with("Chart"):
			return false
		game._close_modal()
		for fire: Dictionary in game.level.fires:
			if not _street(fire.position):
				return false
			game._interact()
			if not session.state.flags.get("fire_" + fire.id, false):
				return false
	if not _street(game.level.exit):
		return false
	game._save()
	var before := DistrictPlan.capture(game.level)
	game._load()
	if game.level.get("settlement") != id or game.player.position != game.level.exit:
		return false
	if JSON.stringify(before) != JSON.stringify(DistrictPlan.capture(game.level)):
		return false
	game._interact()
	return true


func _street(target: Vector2i) -> bool:
	var path := GridPathfinder.find_path(game.level.tiles, game.player.position, target)
	for index in range(1, path.size()):
		game._try_move(path[index] - game.player.position)
	return game.player.position == target


func _walk_to(target: Vector2i) -> bool:
	while game.player.position != target and game.player.alive and actions < 1000:
		actions += 1
		var path := GridPathfinder.find_path(game.level.tiles, game.player.position, target)
		if path.size() < 2:
			return false
		var i: int = game._nearest_visible_enemy(5)
		var spell: Dictionary = game.spell_catalog[session.state.known_spells[0]]
		var distance: int = game.player.position.distance_squared_to(game.enemies[i].position) if i >= 0 else 999
		if game.player.health < 10 and not session.state.inventory.is_empty():
			game._use_first_consumable()
		elif i >= 0 and game.player.mana >= spell.mana_cost and distance <= spell.range * spell.range:
			game._cast_first_spell()
		elif actions % 4 == 0 and i < 0:
			game._search()
		elif i >= 0 and distance <= 2:
			game._try_move(game.enemies[i].position - game.player.position)
		else:
			game._try_move(path[1] - game.player.position)
	return game.player.alive and game.player.position == target


func _round_trip() -> bool:
	game._save()
	var before: Dictionary = session.state.world.checkpoint.duplicate(true)
	var hp: int = game.player.health
	var focus: int = game.player.mana
	var silver: int = game.player.silver
	game._load()
	var after := FloorCheckpoint.capture(game.level, game.player, game.enemies, game.discovered, game.turn_seed)
	return (game.player.health == hp and game.player.mana == focus and game.player.silver == silver
			and game.level.objects[0].opened and not BellChronicle.picked(session.state.flags, game.chapter).is_empty()
			and JSON.stringify(before) == JSON.stringify(after))
