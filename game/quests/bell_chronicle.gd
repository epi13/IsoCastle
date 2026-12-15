class_name BellChronicle
extends RefCounted

# Definitions stay in chapters.json. Flags use stable IDs, not choice indices.
const BOONS := {
	"greywake": "+2 max health, heal 8",
	"marsh_keepers": "+2 max focus, recover 6",
	"quiet_ledger": "Disable traps here, +12 silver",
}


static func picked(flags: Dictionary, chapter: Dictionary) -> Dictionary:
	var id: String = flags.get("echo_" + String(chapter.id), "")
	for choice: Dictionary in chapter.choices:
		if choice.id == id:
			return choice
	return {}


static func decide(state: Dictionary, chapter: Dictionary, choice: Dictionary, player: Dictionary, objects: Array) -> bool:
	if not picked(state.flags, chapter).is_empty() or not chapter.choices.has(choice):
		return false
	state.flags["echo_" + String(chapter.id)] = choice.id
	state.factions[choice.faction] = int(state.factions.get(choice.faction, 0)) + 1
	state.quests = QuestEngine.start(state.quests, chapter.quest)
	state.quests = QuestEngine.record_choice(state.quests, chapter.quest, choice.id)
	if chapter.has("side"):
		state.quests[chapter.side] = {"state": "complete", "stage": 3, "progress": 0, "choices": [choice.id]}
	match choice.faction:
		"greywake":
			player.max_health = int(player.max_health) + 2
			player.health = mini(int(player.max_health), int(player.health) + 8)
		"marsh_keepers":
			player.max_mana = int(player.max_mana) + 2
			player.mana = mini(int(player.max_mana), int(player.mana) + 6)
		"quiet_ledger":
			player.silver = int(player.silver) + 12
			for object: Dictionary in objects:
				if object.type == "trap":
					object.hidden = false
					object.disarmed = true
	for object: Dictionary in objects:
		if object.type == "echo":
			object.opened = true
	return true


static func epilogue(state: Dictionary, chapters: Array) -> String:
	var lines := PackedStringArray()
	for chapter: Dictionary in chapters:
		var choice := picked(state.flags, chapter)
		if choice.has("epilogue"):
			lines.append(choice.epilogue)
	if lines.is_empty():
		lines.append("No one in Greywake knows what you saw on the road. For now, you let them guess.")
	lines.append("Greywake %d   •   Marsh keepers %d   •   Quiet Ledger %d" % [
		int(state.factions.get("greywake", 0)), int(state.factions.get("marsh_keepers", 0)), int(state.factions.get("quiet_ledger", 0))
	])
	return "\n".join(lines)
