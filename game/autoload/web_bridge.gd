extends Node

var snapshot: Dictionary = {"screen": "boot", "ready": false}
var _storage_revision := 0

# Godot 4.7 Web IDBFS ignores a sync request if another one is running.
# Queue the newest revision behind the engine's own asynchronous flush.
# Keep the documented forced-sync fallback for other export templates.
const QUEUE_SAVE_FLUSH := """
((revision) => {
	if (typeof GodotFS === "undefined" || typeof GodotFS.sync !== "function") return false;
	const queue = window.IsoCastleStorageQueue ??= { pending: 0, running: false };
	queue.pending = revision;
	if (queue.running) return true;
	queue.running = true;
	(async () => {
		let completed = 0;
		while (completed < queue.pending) {
			const start = Date.now();
			while (GodotFS._syncing) {
				if (Date.now() - start > 12000) throw new Error("Timed out waiting to flush browser storage.");
				await new Promise(resolve => setTimeout(resolve, 40));
			}
			const batch = queue.pending;
			const error = await GodotFS.sync();
			if (error) throw error;
			completed = batch;
			window.IsoCastleTest.storage_committed = completed;
		}
	})().catch(error => {
		window.IsoCastleTest.storage_flush_error = String(error);
	}).finally(() => { queue.running = false; });
	return true;
})(%s)
"""


func _ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.IsoCastleTest = {screen:'boot', ready:false};")
	set_value("platform", "web" if OS.has_feature("web") else OS.get_name().to_lower())
	call_deferred("_publish_startup_state")


func _publish_startup_state() -> void:
	var settings := get_node_or_null("/root/SettingsService")
	if settings != null:
		set_value("bindings", settings.input_bindings.serialized())
		for key: String in ["master_volume", "music_volume", "effects_volume", "fullscreen"]:
			set_value("setting_%s" % key, settings.get_value(key))
	var saves := get_node_or_null("/root/SaveService")
	if saves != null:
		set_value("has_save", saves.has_slot(0))


func set_screen(screen_id: String) -> void:
	set_value("screen", screen_id)
	set_value("ready", true)


func set_value(key: String, value: Variant) -> void:
	snapshot[key] = value
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.IsoCastleTest[%s] = %s;" % [JSON.stringify(key), JSON.stringify(value)])


func request_storage_flush() -> void:
	if not OS.has_feature("web"):
		return
	var persistent := OS.is_userfs_persistent()
	set_value("storage_persistent", persistent)
	if not persistent:
		return
	_storage_revision += 1
	set_value("storage_requested", _storage_revision)
	var queued: Variant = JavaScriptBridge.eval(QUEUE_SAVE_FLUSH % _storage_revision)
	if queued != true:
		JavaScriptBridge.force_fs_sync()


func publish_inventory(inventory: Array, equipment: Dictionary) -> void:
	var inventory_units := 0
	var ids := PackedStringArray()
	for stack: Dictionary in inventory:
		inventory_units += int(stack.get("count", 0))
		ids.append("%s:%d" % [stack.get("id", ""), int(stack.get("count", 0))])
	var equipment_units := 0
	var equipped_ids: Dictionary = {}
	for slot: String in equipment:
		var stack: Dictionary = equipment[slot]
		equipment_units += int(stack.get("count", 0))
		equipped_ids[slot] = stack.get("id", "")
	set_value("inventory_units", inventory_units)
	set_value("equipment_units", equipment_units)
	set_value("inventory", Array(ids))
	set_value("equipment", equipped_ids)
