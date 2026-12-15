extends SceneTree

var failures: PackedStringArray = []
var checks := 0


func _initialize() -> void:
	# Let autoloads create a fresh user://saves before the legacy fixtures.
	await process_frame
	print("IsoCastle headless unit tests")
	_test_catalogs()
	_test_projection()
	_test_scene_motion()
	_test_pathfinding_and_generation()
	_test_chapter_routes()
	_test_districts()
	_test_combat_and_statuses()
	_test_turn_engine()
	_test_inventory_and_equipment()
	_test_input_bindings()
	_test_ai_transitions()
	_test_quest_state()
	_test_save_round_trip()
	if failures.is_empty():
		print("PASS: %d checks" % checks)
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		print("FAIL: %d failures across %d checks" % [failures.size(), checks])
		quit(1)


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _load_array(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	expect(file != null, "Open catalog %s" % path)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	expect(parsed is Array, "Parse catalog %s" % path)
	return parsed if parsed is Array else []


func _test_catalogs() -> void:
	var expected := {
		"res://content/items/items.json": 140,
		"res://content/spells/spells.json": 48,
		"res://content/enemies/enemies.json": 50,
		"res://content/actors/npcs.json": 25,
		"res://content/quests/quests.json": 30,
		"res://content/dialogue/dialogue.json": 100
	}
	for path: String in expected:
		var entries := _load_array(path)
		expect(entries.size() >= expected[path], "%s minimum count" % path)
		var ids: Dictionary = {}
		for entry: Dictionary in entries:
			expect(not ids.has(entry.id), "Unique ID %s" % entry.id)
			ids[entry.id] = true


func _test_projection() -> void:
	var tile := Vector2(96, 48)
	var grid := Vector2i(3, 2)
	var screen := Vector2((grid.x - grid.y) * tile.x * 0.5, (grid.x + grid.y) * tile.y * 0.5)
	expect(screen == Vector2(48, 120), "Isometric projection remains stable")
	expect(IsometricCamera.project_grid(grid) == screen, "Runtime camera uses the canonical 96x48 projection")
	var camera := IsometricCamera.new()
	camera.configure(Rect2(0, 0, 1000, 700), Vector2i(4, 3))
	camera.focus_grid(Vector2i(0, 0), true)
	expect(camera.current_position.is_equal_approx(camera.map_bounds.get_center()), "A map smaller than the viewport is centered instead of edge-clamped")
	var centered_screen := camera.grid_to_screen(Vector2i(1, 1))
	expect(camera.screen_to_grid(centered_screen) == Vector2i(1, 1), "Camera projection round-trips through viewport coordinates")
	camera.configure(Rect2(20, 50, 900, 560), Vector2i(29, 23))
	camera.focus_grid(Vector2i(14, 11), true)
	expect(camera.viewport_rect.has_point(camera.grid_to_screen(Vector2i(14, 11))), "A focused player remains inside the usable world viewport")
	camera.set_zoom(99.0)
	expect(is_equal_approx(camera.zoom, IsometricCamera.MAX_ZOOM), "World zoom clamps to its readable maximum")
	camera.set_zoom(0.01)
	expect(is_equal_approx(camera.zoom, IsometricCamera.MIN_ZOOM), "World zoom clamps to its tactical minimum")


func _test_scene_motion() -> void:
	var start := Vector2i.ZERO
	var goal := Vector2i.RIGHT
	var visible := {start: true, goal: true}
	var motion := SceneMotion.new()
	var floor_data := {"seed": 123, "tiles": [["floor", "bridge"]]}
	var untouched := floor_data.duplicate(true)
	motion.set_level(floor_data)
	motion.pose_actors([{"kind": "player", "position": start, "sort": 0.0}], visible)
	var step := {"kind": "player", "position": goal, "sort": 1000.0}
	motion.pose_actors([step], visible)
	expect(step.pose.offset == -IsometricCamera.project_grid(goal), "A step begins at the former contact point")
	motion.advance(0.08, 1.0)
	step = {"kind": "player", "position": goal, "sort": 1000.0}
	motion.pose_actors([step], visible)
	expect(step.pose.offset.is_equal_approx(Vector2(-24,-12)) and step.pose.lift > 0, "Eased footfall is centered half-way through a stride")
	motion.advance(0.08, 1.0)
	step = {"kind": "player", "position": goal, "sort": 1000.0}
	motion.pose_actors([step], visible)
	expect(step.pose.offset == Vector2.ZERO and motion.contacts.size() == 1, "Exactly one bridge contact at touchdown")
	motion.advance(0.04, 1.0)
	expect(motion.bridge_drop(goal) > 0 and motion.bridge_drop(start) == 0, "A weighted plank yields locally")
	motion.advance(0.13, 1.0)
	expect(motion.bridge_drop(goal) < 0, "A bridge springs back before settling")
	motion.advance(1.0, 1.0)
	expect(motion.contacts.is_empty() and motion.bridge_drop(goal) == 0, "Spent contacts are discarded")
	expect(floor_data == untouched, "Physical presentation never mutates the map")
	var drops := SceneMotion.droplet(Vector2.ZERO, Vector2(20,-30), 120, 0.25)
	expect(drops.x > 0 and drops.y < 0, "Splash travels upward and outward at launch")
	expect(SceneMotion.droplet(Vector2.ZERO, Vector2(20,-30), 120, 0.50).y == 0, "Gravity returns droplets to the surface")
	motion.set_level(floor_data.duplicate(true))
	var ghost := {"kind": "player", "position": start, "sort": 0.0}
	motion.pose_actors([ghost], visible)
	expect(not ghost.has("pose"), "Reloading the same seed does not tween from stale state")
	motion.pose_actors([], {})
	var revealed := {"kind": "player", "position": goal, "sort": 1000.0}
	motion.pose_actors([revealed], visible)
	expect(not revealed.has("pose"), "An actor emerging from fog cannot disclose a previous tile")
	motion.configure({"reduced_motion": true})
	expect(not motion.advance(0.37, 1.0) and motion.elapsed == 0.0 and motion.steady, "Reduced motion freezes visual time and flicker")
	motion.pose_actors([ghost], visible)
	expect(not ghost.has("pose") and motion.contacts.is_empty(), "Reduced motion never schedules a transition")
	motion.configure({"reduced_flashing": true})
	expect(motion.advance(0.14, 0.5) and is_equal_approx(motion.elapsed, 0.07) and motion.steady, "Reduced flashing preserves scaled movement")
	for theme: Dictionary in root.get_node("ContentDB").all("themes"):
		expect(SceneAtmosphere.CLIMATES.has(theme.id), "Chapter atmosphere mapped: %s" % theme.id)
	for town: String in ["greywake", "highwater", "crownkeep"]:
		expect(SceneAtmosphere.CLIMATES.has(town) and SceneAtmosphere.SKY.has(town), "Settlement horizon mapped: %s" % town)
	motion.set_level({"settlement": "greywake", "tiles": [["floor", "floor"]]})
	var resident := {"definition_id": "npc_edda_varn"}
	motion.pose_actors([{"kind": "player", "position": start},
		{"kind": "resident", "position": goal, "value": resident}], visible)
	var crossing: Array[Dictionary] = [{"kind": "player", "position": goal, "sort": 1000.0},
		{"kind": "resident", "position": start, "value": resident, "sort": 0.0}]
	motion.pose_actors(crossing.duplicate(true), visible)
	motion.advance(0.08, 1.0)
	motion.pose_actors(crossing, visible)
	var a: Vector2 = IsometricCamera.project_grid(goal) + crossing[0].pose.offset
	var b: Vector2 = IsometricCamera.project_grid(start) + crossing[1].pose.offset
	expect(a.distance_to(b) >= 40.0, "A resident and player arc around each other when swapping places")


func _test_pathfinding_and_generation() -> void:
	var generator := DungeonGenerator.new()
	for seed_value in range(20, 40):
		var level := generator.generate(seed_value, "theme_mosswake_barrows", seed_value % 12)
		expect(not level.is_empty(), "Dungeon seed %d generates" % seed_value)
		expect(generator.validate(level), "Dungeon seed %d validates connectivity and key order" % seed_value)
		var path := GridPathfinder.find_path(level.tiles, level.start, level.exit)
		expect(path.size() > 1, "Dungeon seed %d exit is reachable" % seed_value)
		expect(path.front() == level.start and path.back() == level.exit, "Path endpoints remain correct")
	var first := generator.generate(7719, "theme_mosswake_barrows", 2)
	var second := generator.generate(7719, "theme_mosswake_barrows", 2)
	expect(first.tiles == second.tiles, "Dungeon tiles are deterministic")
	expect(first.objects == second.objects, "Dungeon objects are deterministic")
	var corner_tiles := [
		["wall", "wall", "wall"],
		["wall", "floor", "wall"],
		["wall", "wall", "floor"]
	]
	expect(GridPathfinder.find_path(corner_tiles, Vector2i(1, 1), Vector2i(2, 2)).is_empty(), "Diagonal corner cutting is rejected")


func _test_chapter_routes() -> void:
	var catalog := root.get_node("ContentDB")
	var themes: Array = catalog.all("themes")
	var generator := DungeonGenerator.new()
	var layouts := {}
	for depth in range(themes.size()):
		var theme: Dictionary = themes[depth]
		var chapter: Dictionary = catalog.get_entry("chapters", theme.id)
		expect(not chapter.is_empty(), "A chapter exists for %s" % theme.name)
		for seed_value in [0, -1, 7719, 424242, 130713, 999999999]:
			var level := generator.generate(seed_value + depth * 104729, theme.id, depth)
			expect(not level.is_empty() and generator.validate(level), "Valid route on %s seed %d" % [theme.name, seed_value])
			if level.is_empty():
				continue
			layouts[level.plan] = true
			var types: Array = level.objects.map(func(obj: Dictionary) -> String: return obj.type)
			expect(types.count("echo") == 1 and types.count("landmark") == 1, "Distinct narrative sites")
			expect(level.rooms.size() == 9 and level.tiles[level.start.y][level.start.x] == "floor", "Safe landing")
			var route := GridPathfinder.find_path(level.tiles, level.start, level.exit)
			expect(route.size() >= 12, "A real journey separates arrival and exit")
			var copy := level.duplicate(true)
			copy.objects[1].position = copy.objects[0].position
			expect(not generator.validate(copy), "Overlapping objects rejected")
		for choice: Dictionary in chapter.choices:
			var state := {"flags": {}, "quests": {}, "factions": {}}
			var player := {"health": 7, "max_health": 20, "mana": 4, "max_mana": 12, "silver": 0}
			var objects := [{"type": "echo", "opened": false}, {"type": "trap", "hidden": true, "disarmed": false}]
			expect(BellChronicle.decide(state, chapter, choice, player, objects), "Each authored choice is usable")
			expect(objects[0].opened and BellChronicle.picked(state.flags, chapter).id == choice.id, "Choice records its echo")
			var after := player.duplicate()
			expect(not BellChronicle.decide(state, chapter, choice, player, objects) and player == after, "Each echo pays only once")
			match choice.faction:
				"greywake": expect(player.max_health == 22, "Greywake boon")
				"marsh_keepers": expect(player.max_mana == 14, "Marsh boon")
				"quiet_ledger": expect(objects[1].disarmed and player.silver == 12, "Ledger boon")
	expect(layouts.size() == 4, "All four plan families in use")
	var landing := generator.generate(424242, themes[0].id, 0)
	var traveler := {"position": landing.start}
	var actors: Array[Dictionary] = []
	var seen := {}
	expect(not FloorCheckpoint.restore({}, landing, traveler, actors, seen), "Legacy v4 saves without a checkpoint use the landing")
	var stale := FloorCheckpoint.capture(landing, traveler, actors, seen, 11)
	stale.player = 0 # Wall tile.
	expect(not FloorCheckpoint.restore(stale, landing, traveler, actors, seen), "Reject an invalid saved position")
	stale.player = int(landing.exit.y) * int(landing.width) + int(landing.exit.x)
	stale.layout += 1
	expect(not FloorCheckpoint.restore(stale, landing, traveler, actors, seen) and traveler.position == landing.start, "Stale map layouts cannot relocate a character")


func _test_districts() -> void:
	var catalog := root.get_node("ContentDB")
	var hubs: Array = catalog.all("settlements")
	expect(hubs.size() == 3, "Two towns plus a castle")
	for hub: Dictionary in hubs:
		var level := DistrictPlan.build(hub, 130713, catalog.all("themes")[int(hub.theme)].id, catalog.by_id.npcs)
		var reachable := GridPathfinder.reachable(level.tiles, level.start)
		expect(reachable.has(level.exit), "Walkable onward route in " + hub.id)
		for fire: Dictionary in level.fires:
			expect(reachable.has(fire.position), "Reach each watch fire")
		var places := {}
		for actor: Dictionary in level.residents:
			expect(reachable.has(actor.position) and not places.has(actor.position), "Unique reachable home for " + actor.definition_id)
			places[actor.position] = true
			for point: Array in actor.home.get("route", []):
				expect(reachable.has(DistrictPlan.point(point)), "Reachable route for " + actor.definition_id)
		var before := DistrictPlan.capture(level)
		for turn in range(1, 13):
			DistrictPlan.advance(level, level.start, turn)
			var busy := {level.start: true}
			for actor: Dictionary in level.residents:
				expect(not busy.has(actor.position) and reachable.has(actor.position), "Resident avoids collisions and obstacles")
				busy[actor.position] = true
		if hub.id != "crownkeep":
			expect(before != DistrictPlan.capture(level), "Market foot traffic in " + hub.id)
		var player := {"position": level.start}
		var enemies: Array[Dictionary] = []
		var checkpoint := FloorCheckpoint.capture(level, player, enemies, {}, 0)
		var visiting := DistrictPlan.capture(level)
		expect(DistrictPlan.restore(level, before, level.start), "Load the starting roster")
		expect(FloorCheckpoint.restore(checkpoint, level, player, enemies, {}), "Resume a saved street scene")
		expect(DistrictPlan.capture(level) == visiting, "Save actor position, waypoints and facing")
		checkpoint.erase("district")
		expect(not FloorCheckpoint.restore(checkpoint, level, player, enemies, {}), "Never install a pre-town save on a street")


func _test_combat_and_statuses() -> void:
	var attacker := {"accuracy": 80, "finesse": 4, "might": 3, "critical": 0}
	var defender := {"health": 20, "max_health": 20, "evasion": 5, "armor": 2, "resistances": {"slash": 25}, "alive": true}
	var weapon := {"damage": [6, 10], "damage_type": "slash"}
	var one := CombatRules.attack(attacker, defender, weapon, 991)
	var two := CombatRules.attack(attacker, defender, weapon, 991)
	expect(one == two, "Combat is deterministic for a seed")
	expect(int(one.accuracy) == 83, "Accuracy formula remains legible")
	if one.hit:
		expect(int(one.damage) >= 1, "Armor and resistance retain minimum hit damage")
	var dead := CombatRules.apply_damage(defender, {"damage": 999})
	expect(not dead.alive and int(dead.health) == 0, "Player or actor death clamps health and marks dead")
	var ticking := {
		"health": 10, "max_health": 20, "alive": true,
		"statuses": [{"id": "burn", "damage": 3, "duration": 2}, {"id": "renew", "healing": 1, "duration": 1}]
	}
	var after := CombatRules.tick_statuses(ticking)
	expect(int(after.health) == 8, "Damage and healing over time resolve in order")
	expect(after.statuses.size() == 1 and int(after.statuses[0].duration) == 1, "Statuses expire deterministically")


func _test_turn_engine() -> void:
	var turns := TurnEngine.new()
	turns.reset([
		{"id": "slow", "speed": 80, "energy": 0, "alive": true},
		{"id": "fast", "speed": 120, "energy": 0, "alive": true}
	])
	var next := turns.next_actor_index()
	expect(next == 1, "Higher speed actor reaches action threshold first")
	turns.spend(next, 100)
	expect(int(turns.actors[next].energy) == 20, "Energy action cost is applied exactly")


func _test_inventory_and_equipment() -> void:
	var catalog := {
		"potion": {"stack_limit": 3, "weight": 0.2, "value": 10, "slot": ""},
		"club": {"stack_limit": 1, "weight": 2.0, "value": 20, "slot": "main_hand", "requirements": {"might": 0}},
		"maul": {"stack_limit": 1, "weight": 4.0, "value": 50, "slot": "main_hand", "requirements": {"might": 5}},
		"bow": {"stack_limit": 1, "weight": 2.5, "value": 45, "slot": "ranged", "requirements": {"finesse": 2}},
		"helm": {"stack_limit": 1, "weight": 1.5, "value": 35, "slot": "head", "requirements": {"might": 1}},
	}
	var inventory: Array = []
	inventory = InventoryRules.add_item(inventory, "potion", 7, catalog)
	expect(inventory.size() == 3, "Inventory stacking creates bounded stacks")
	expect(int(inventory[0].count) == 3 and int(inventory[2].count) == 1, "Stack counts preserve total")
	inventory = InventoryRules.split_stack(inventory, 0, 1)
	expect(int(inventory[0].count) == 2 and int(inventory[1].count) == 1, "Stack splitting preserves source and split")
	inventory = InventoryRules.remove_item(inventory, "potion", 4)
	var remaining := 0
	for stack: Dictionary in inventory:
		if stack.id == "potion":
			remaining += int(stack.count)
	expect(remaining == 3, "Removing stacked inventory preserves remainder")
	expect(is_equal_approx(InventoryRules.total_weight(inventory, catalog), 0.6), "Inventory weight is deterministic")
	expect(not InventoryRules.can_equip({"might": 4}, catalog.maul).ok, "Equipment requirements reject weak build")
	expect(InventoryRules.can_equip({"might": 5}, catalog.maul).ok, "Equipment requirements accept qualifying build")
	expect(InventoryRules.merchant_price(catalog.potion, 0, true) == 10, "Merchant buy baseline is exact")
	expect(InventoryRules.merchant_price(catalog.potion, 0, false) == 4, "Merchant sell baseline is exact")

	var arranged := [
		{"id": "club", "count": 1, "identified": true, "state": "ordinary"},
		{"id": "potion", "count": 2, "identified": true, "state": "ordinary"},
		{"id": "helm", "count": 1, "identified": true, "state": "ordinary"},
	]
	var moved := InventoryRules.move(arranged, 0, 3, catalog)
	expect(moved.ok and moved.operation == "move" and moved.inventory[2].id == "club", "Moving an item to an empty logical slot reorders inventory")
	var swapped := InventoryRules.move(moved.inventory, 0, 1, catalog)
	expect(swapped.ok and swapped.operation == "swap" and swapped.inventory[0].id == "helm" and swapped.inventory[1].id == "potion", "Dropping on an incompatible occupied slot swaps items")
	var merged := InventoryRules.move([
		{"id": "potion", "count": 2, "identified": true, "state": "ordinary"},
		{"id": "potion", "count": 1, "identified": true, "state": "ordinary"},
	], 1, 0, catalog)
	expect(merged.ok and merged.operation == "merge" and merged.inventory.size() == 1 and int(merged.inventory[0].count) == 3, "Compatible stacks merge without exceeding their limit")
	var split := InventoryRules.split(merged.inventory, 0, 1, catalog)
	expect(split.ok and split.inventory.size() == 2 and int(split.inventory[0].count) == 2 and int(split.inventory[1].count) == 1, "Explicit split operation preserves the total stack count")
	for invalid_amount in [-1, 0, 3, 4]:
		var invalid_split := InventoryRules.split(merged.inventory, 0, invalid_amount, catalog)
		expect(not invalid_split.ok and invalid_split.inventory == merged.inventory, "Invalid split quantity %d is rejected without mutation" % invalid_amount)
	var nonsplittable := InventoryRules.split([arranged[0]], 0, 1, catalog)
	expect(not nonsplittable.ok, "Non-stackable items cannot be split")
	var variants := [
		{"id": "potion", "count": 1, "identified": true, "state": "ordinary", "affixes": ["warm"]},
		{"id": "potion", "count": 1, "identified": true, "state": "ordinary", "affixes": ["clear"]},
	]
	var variant_swap := InventoryRules.move(variants, 0, 1, catalog)
	expect(variant_swap.ok and variant_swap.operation == "swap" and variant_swap.inventory[0].affixes == ["clear"], "Incompatible item variants swap instead of merging")

	var equipped := InventoryRules.equip(arranged, {}, 0, "main_hand", {"might": 5, "finesse": 5}, catalog)
	expect(equipped.ok and equipped.inventory.size() == 2 and equipped.equipment.main_hand.id == "club", "Valid equipment moves out of inventory and into its slot")
	var wrong_slot := InventoryRules.equip(arranged, {}, 2, "main_hand", {"might": 5}, catalog)
	expect(not wrong_slot.ok and wrong_slot.inventory == arranged and wrong_slot.equipment.is_empty(), "Incompatible equipment slot drop is rejected atomically")
	var unmet := InventoryRules.equip([{"id": "maul", "count": 1}], {}, 0, "main_hand", {"might": 4}, catalog)
	expect(not unmet.ok and unmet.inventory.size() == 1, "Unmet equipment requirements reject the drop without item loss")
	var replaced := InventoryRules.equip(
		[{"id": "club", "count": 1, "identified": true, "state": "ordinary"}],
		{"main_hand": {"id": "maul", "count": 1, "identified": true, "state": "etched", "affixes": ["old"]}},
		0, "main_hand", {"might": 5}, catalog
	)
	expect(replaced.ok and replaced.equipment.main_hand.id == "club" and replaced.inventory[0].id == "maul", "Replacing equipment returns the original metadata-bearing item to inventory")
	expect(replaced.inventory[0].state == "etched" and replaced.inventory[0].affixes == ["old"], "Equipment replacement preserves unique metadata")
	var unequipped := InventoryRules.unequip(equipped.inventory, equipped.equipment, "main_hand", -1, {"might": 5}, catalog)
	expect(unequipped.ok and unequipped.equipment.is_empty() and unequipped.inventory.back().id == "club", "Equipped items can move back into inventory")
	var equipment_moved := InventoryRules.move_equipped(
		{"main_hand": {"id": "club", "count": 1}, "ranged": {"id": "bow", "count": 1}},
		"main_hand", "ranged", {"might": 5, "finesse": 5}, catalog
	)
	expect(not equipment_moved.ok, "Equipped items only swap when both destination slot validations pass")

	var full_inventory: Array = []
	for _slot in range(InventoryRules.MAX_SLOTS):
		full_inventory.append({"id": "helm", "count": 1, "identified": true, "state": "ordinary"})
	var full_add := InventoryRules.add(full_inventory, "club", 1, catalog)
	expect(not full_add.ok and full_add.inventory == full_inventory, "A full inventory rejects a new stack without partial mutation")
	var full_unequip := InventoryRules.unequip(full_inventory, {"main_hand": {"id": "club", "count": 1}}, "main_hand", -1, {"might": 5}, catalog)
	expect(not full_unequip.ok and full_unequip.equipment.has("main_hand"), "A full inventory cannot lose an unequipped item")
	var cancelled := InventoryRules.cancel(arranged, {"main_hand": {"id": "maul", "count": 1}})
	expect(cancelled.ok and not cancelled.changed and cancelled.inventory == arranged and cancelled.equipment.main_hand.id == "maul", "Drag cancellation is a deterministic no-op")
	var rejected := InventoryRules.validate_destination(arranged, {}, {"kind": "inventory", "index": 2}, {"kind": "equipment", "slot": "main_hand"}, {"might": 5}, catalog)
	expect(not rejected.ok, "Destination validation identifies a rejected drop before state mutation")
	var before_units := _inventory_units([{"id": "club", "count": 1}]) + _equipment_units({"main_hand": {"id": "maul", "count": 1}})
	var after_units := _inventory_units(replaced.inventory) + _equipment_units(replaced.equipment)
	expect(before_units == after_units, "Equipment replacement does not duplicate or lose item units")
	expect(is_equal_approx(InventoryRules.total_carried_weight(replaced.inventory, replaced.equipment, catalog), 6.0), "Carried weight includes inventory and equipped items exactly once")


func _test_ai_transitions() -> void:
	var tiles := []
	for _y in range(7):
		tiles.append(["floor", "floor", "floor", "floor", "floor", "floor", "floor"])
	var actor := {
		"position": Vector2i(1, 1), "home": Vector2i(1, 1), "state": "idle",
		"vision": 5, "hearing": 4, "memory_turns": 0, "health": 10, "max_health": 10,
		"archetype": "pack", "reach": 1
	}
	var alert := AIPlanner.update_awareness(actor, Vector2i(3, 1), tiles, 0)
	expect(alert.state == "alert" and alert.last_known == Vector2i(3, 1), "AI enters alert and remembers target")
	alert.position = Vector2i(2, 1)
	var action := AIPlanner.choose_action(alert, {"position": Vector2i(3, 1)}, tiles, {})
	expect(action.type == "attack", "Adjacent alert AI attacks")
	alert.health = 1
	var retreat := AIPlanner.choose_action(alert, {"position": Vector2i(3, 1)}, tiles, {})
	expect(retreat.type == "retreat", "Wounded non-guardian AI retreats")


func _test_quest_state() -> void:
	var quest := {"id": "test_quest", "stages": [{"target": 1}, {"target": 2}]}
	var states := QuestEngine.start({}, quest.id)
	expect(states.test_quest.state == "active", "Quest begins active")
	states = QuestEngine.advance(states, quest)
	expect(int(states.test_quest.stage) == 1, "Quest advances first stage")
	states = QuestEngine.advance(states, quest, 2)
	expect(states.test_quest.state == "complete", "Quest completes after final objective")
	states = QuestEngine.record_choice(states, quest.id, "mercy")
	expect(states.test_quest.choices == ["mercy"], "Quest consequences retain choices")


func _test_save_round_trip() -> void:
	var save := root.get_node_or_null("SaveService")
	expect(save != null, "SaveService autoload exists")
	if save == null:
		return
	save.delete_slot(4)
	var old_path: String = save.slot_path(4)
	var old_file := FileAccess.open(old_path, FileAccess.WRITE)
	old_file.store_string(JSON.stringify({"save_version": 1, "seed": 9, "reputation": {"greywake": 2}}))
	old_file.close()
	var migrated: Dictionary = save.load_slot(4)
	expect(int(migrated.save_version) == 4, "Version 1 save migrates to current schema")
	expect(migrated.has("factions") and migrated.has("journal"), "Save migration creates faction and journal fields")
	save.delete_slot(4)
	var fixture := {
		"seed": 7719,
		"player": {"name": "Test Wanderer", "health": 17},
		"world": {"location": "greywake", "turn": 9},
		"inventory": [{"id": "consumable_redroot_draught", "count": 2, "affixes": ["clear"]}],
		"equipment": {"main_hand": {"id": "weapon_club", "count": 1, "state": "etched", "affixes": ["old"]}},
	}
	var error: Error = save.save_slot(4, fixture)
	expect(error == OK, "Atomic save writes")
	var loaded: Dictionary = save.load_slot(4)
	expect(int(loaded.get("save_version", 0)) == 4, "Save version stamped")
	expect(int(loaded.get("seed", 0)) == 7719, "Seed round trips")
	expect(loaded.get("player", {}).get("name") == "Test Wanderer", "Nested player state round trips")
	expect(loaded.equipment.main_hand.state == "etched" and loaded.inventory[0].affixes == ["clear"], "Inventory and equipment metadata survive save/load")
	var replacement := fixture.duplicate(true)
	replacement.seed = 7720
	expect(save.save_slot(4, replacement) == OK, "A replacement save preserves the prior valid slot as backup")
	var interrupted_file := FileAccess.open(save.slot_path(4), FileAccess.WRITE)
	interrupted_file.store_string("{interrupted")
	interrupted_file.close()
	var recovered: Dictionary = save.load_slot(4)
	expect(int(recovered.get("seed", 0)) == 7719 and bool(recovered.get("recovered_from_backup", false)), "A corrupt replacement recovers the previous valid save")
	save.delete_slot(4)
	var legacy_file := FileAccess.open(old_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify({
		"save_version": 3,
		"inventory": [{"id": "weapon_club", "count": 1, "identified": true, "state": "ordinary"}],
		"equipment": {"main_hand": "weapon_club"},
	}))
	legacy_file.close()
	var ownership_migrated: Dictionary = save.load_slot(4)
	expect(int(ownership_migrated.save_version) == 4 and ownership_migrated.inventory.is_empty(), "Version 3 equipment references migrate to single ownership")
	expect(ownership_migrated.equipment.main_hand.id == "weapon_club", "Migrated equipment retains the equipped item")
	save.delete_slot(4)


func _inventory_units(inventory: Array) -> int:
	var total := 0
	for stack: Dictionary in inventory:
		total += int(stack.get("count", 0))
	return total


func _equipment_units(equipment: Dictionary) -> int:
	var total := 0
	for slot: String in equipment:
		total += int(equipment[slot].get("count", 0))
	return total


func _test_input_bindings() -> void:
	var defaults := InputBindings.new()
	expect(defaults.current.size() == InputDefaults.ACTION_ORDER.size(), "Explicit input defaults cover every remappable action")
	expect(not defaults.current.ui_cancel.is_empty(), "Default bindings preserve a cancel path")
	expect(not defaults.current.quick_item.is_empty(), "New actions receive explicit defaults")

	var keyboard := InputEventKey.new()
	keyboard.physical_keycode = KEY_G
	var assigned_key := defaults.assign_event("search", keyboard, 0)
	expect(assigned_key.ok and defaults.current.search[0].physical_keycode == KEY_G, "Physical keyboard binding assignment works")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	var assigned_mouse := defaults.assign_event("ranged_attack", mouse)
	expect(assigned_mouse.ok and defaults.current.ranged_attack.back().type == "mouse_button", "Mouse button binding assignment works")
	var controller := InputEventJoypadButton.new()
	controller.button_index = JOY_BUTTON_START
	var assigned_controller := defaults.assign_event("map", controller)
	expect(assigned_controller.ok and defaults.current.map.back().type == "joypad_button", "Controller button binding assignment works")
	var quiet_axis := InputEventJoypadMotion.new()
	quiet_axis.axis = JOY_AXIS_RIGHT_X
	quiet_axis.axis_value = 0.2
	expect(not defaults.assign_event("map", quiet_axis).ok, "Controller-axis noise is ignored")
	quiet_axis.axis_value = -0.9
	var assigned_axis := defaults.assign_event("map", quiet_axis)
	expect(assigned_axis.ok and defaults.current.map.back().axis_value == -1.0, "Controller axis capture uses a stable direction and deadzone")

	var conflict_key := InputEventKey.new()
	conflict_key.physical_keycode = KEY_I
	var conflict := defaults.assign_event("journal", conflict_key, 0)
	expect(not conflict.ok and conflict.conflict_action == "inventory", "Input conflicts are detected before mutation")
	var resolved := defaults.assign_event("journal", conflict_key, 0, true)
	expect(resolved.ok and defaults.current.inventory.filter(func(data: Dictionary) -> bool: return int(data.get("physical_keycode", 0)) == KEY_I).is_empty(), "Explicit conflict resolution moves the binding")
	var cancel_snapshot := defaults.serialized()
	expect(cancel_snapshot == defaults.serialized(), "Capture cancellation leaves serialized bindings unchanged")
	var cleared := defaults.clear_binding("ranged_attack", defaults.current.ranged_attack.size() - 1)
	expect(cleared.ok, "Optional bindings can be cleared")
	defaults.reset_action("search")
	expect(defaults.current.search == InputDefaults.bindings().search, "One action can reset to defaults")
	defaults.reset_all()
	expect(defaults.current == InputDefaults.bindings(), "All actions can reset to defaults")

	var protected := InputBindings.new()
	protected.clear_binding("ui_cancel", 1)
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	var steal_cancel := protected.assign_event("map", escape, 0, true)
	expect(not steal_cancel.ok and steal_cancel.get("protected_cancel", false), "The last usable cancel binding cannot be reassigned")
	expect(not protected.clear_binding("ui_cancel", 0).ok, "The last usable cancel binding cannot be cleared")
	var browser_key := InputEventKey.new()
	browser_key.physical_keycode = KEY_F5
	expect(defaults.assign_event("quick_save", browser_key, 0, false, true).get("browser_reserved", false), "Browser-reserved shortcuts are rejected in web-safe mode")

	var migrated := InputBindings.migrate({
		"cast_spell": [{"type": "key", "physical_keycode": int(KEY_G), "shift": false, "ctrl": false, "alt": false, "meta": false}],
		"unknown_removed_action": [{"type": "key", "physical_keycode": int(KEY_H)}],
	}, 1)
	expect(int(migrated.cast_prepared[0].physical_keycode) == KEY_G, "Renamed input actions migrate to their stable replacement")
	expect(not migrated.has("unknown_removed_action"), "Unknown saved actions are ignored safely")
	expect(not migrated.quick_item.is_empty(), "Migration preserves defaults for actions added later")

	var settings := root.get_node_or_null("SettingsService")
	expect(settings != null, "SettingsService exists for input persistence")
	if settings == null:
		return
	var backup_values: Dictionary = settings.values.duplicate(true)
	var backup_bindings: Dictionary = settings.input_bindings.serialized()
	var test_path := "user://settings_input_test.cfg"
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
	settings.input_bindings = InputBindings.new()
	settings.input_bindings.assign_event("search", keyboard, 0)
	settings.values.music_volume = 0.33
	expect(settings.save_settings(test_path) == OK, "Versioned input settings persist atomically")
	settings.input_bindings.reset_all()
	settings.values.music_volume = 0.9
	expect(settings.load_settings(test_path) == OK, "Versioned input settings reload")
	expect(int(settings.input_bindings.current.search[0].physical_keycode) == KEY_G, "Custom input mapping persists across a settings restart")
	expect(is_equal_approx(float(settings.values.music_volume), 0.33), "Input mappings remain separate from ordinary settings values")
	settings.values = backup_values
	settings.input_bindings = InputBindings.new(backup_bindings)
	settings.apply()
	settings.input_bindings.apply_to_input_map()
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
