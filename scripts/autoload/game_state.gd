extends Node

signal constellation_unlocked(constellation_id: int, mask: int)
signal region_changed(region_index: int)
signal settings_changed()
signal save_loaded()

const SAVE_SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://save.json"
const REGIONS_DATA_PATH: String = "res://data/regions.json"
const LINES_DATA_PATH: String = "res://data/waystone_lines.json"
const REGION_COUNT: int = 7
const MAX_CONSTELLATION_MASK: int = 127

const DEFAULT_SETTINGS: Dictionary = {
	"master_vol": 0.85,
	"music_vol": 0.78,
	"ambience_vol": 0.55,
	"sfx_vol": 0.85,
	"mouse_sensitivity": 0.5,
	"subtitles_enabled": true,
	"invert_y": false,
	"reduce_motion": false,
	"gamma_brightness": 1.0,
}

var current_region_index: int = 0
var unlocked_constellations_mask: int = 0
var visited_echoes: Array[String] = []
var journey_completed: bool = false
var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)

var regions_data: Array = []
var regions_meta: Dictionary = {}
var waystone_lines: Dictionary = {}


func _ready() -> void:
	load_static_data()
	load_from_path(DEFAULT_SAVE_PATH)


func load_static_data() -> bool:
	var ok_regions: bool = _load_regions_file(REGIONS_DATA_PATH)
	var ok_lines: bool = _load_lines_file(LINES_DATA_PATH)
	return ok_regions and ok_lines


func _load_regions_file(path: String) -> bool:
	var parsed: Variant = _read_json_dict(path)
	if not (parsed is Dictionary):
		push_warning("GameState: Failed to load regions data from %s" % path)
		regions_data = []
		regions_meta = {}
		return false

	var dict: Dictionary = parsed
	regions_meta = dict
	var raw_regions: Variant = dict.get("regions", [])
	if raw_regions is Array:
		regions_data = raw_regions
	else:
		regions_data = []
		return false
	return true


func _load_lines_file(path: String) -> bool:
	var parsed: Variant = _read_json_dict(path)
	if not (parsed is Dictionary):
		push_warning("GameState: Failed to load waystone lines from %s" % path)
		waystone_lines = {}
		return false

	waystone_lines = parsed
	return true


func _read_json_dict(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		return null
	if not (json.data is Dictionary):
		return null
	return json.data


func get_region_data(index: int) -> Dictionary:
	if index < 0 or index >= regions_data.size():
		return {}
	var item: Variant = regions_data[index]
	return item if item is Dictionary else {}


func get_cairn_line(cairn_id: String) -> Dictionary:
	var cairns: Variant = waystone_lines.get("cairns", [])
	if cairns is Array:
		for item in cairns:
			if item is Dictionary and String(item.get("id", "")) == cairn_id:
				return item
	return {}


func get_echo_line(echo_id: String) -> Dictionary:
	var echoes: Variant = waystone_lines.get("echoes", [])
	if echoes is Array:
		for item in echoes:
			if item is Dictionary and String(item.get("id", "")) == echo_id:
				return item
	return {}


func unlock_constellation(constellation_id: int) -> bool:
	if constellation_id < 1 or constellation_id > REGION_COUNT:
		push_warning("GameState: Invalid constellation_id %d" % constellation_id)
		return false

	var bit: int = 1 << (constellation_id - 1)
	if (unlocked_constellations_mask & bit) != 0:
		return false

	unlocked_constellations_mask = (unlocked_constellations_mask | bit) & MAX_CONSTELLATION_MASK
	constellation_unlocked.emit(constellation_id, unlocked_constellations_mask)
	return true


func is_constellation_unlocked(constellation_id: int) -> bool:
	if constellation_id < 1 or constellation_id > REGION_COUNT:
		return false
	var bit: int = 1 << (constellation_id - 1)
	return (unlocked_constellations_mask & bit) != 0


func get_unlocked_constellation_count() -> int:
	var count: int = 0
	for i in range(REGION_COUNT):
		if (unlocked_constellations_mask & (1 << i)) != 0:
			count += 1
	return count


func mark_echo_visited(echo_id: String) -> bool:
	if echo_id.is_empty() or visited_echoes.has(echo_id):
		return false
	visited_echoes.append(echo_id)
	return true


func set_current_region(idx: int, autosave: bool = true) -> void:
	var clamped: int = clampi(idx, 0, REGION_COUNT - 1)
	if clamped != current_region_index:
		current_region_index = clamped
		region_changed.emit(current_region_index)
	if autosave:
		save_to_path(DEFAULT_SAVE_PATH)


func update_setting(key: String, value: Variant) -> void:
	if not DEFAULT_SETTINGS.has(key):
		push_warning("GameState: Unknown setting key '%s'" % key)
		return
	settings[key] = _sanitize_setting(key, value)
	settings_changed.emit()


func reset_journey(preserve_settings: bool = true) -> void:
	current_region_index = 0
	unlocked_constellations_mask = 0
	visited_echoes.clear()
	journey_completed = false
	if not preserve_settings:
		settings = DEFAULT_SETTINGS.duplicate(true)


func has_save(path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


func save_to_path(path: String = DEFAULT_SAVE_PATH) -> Error:
	var payload: Dictionary = {
		"schema_version": SAVE_SCHEMA_VERSION,
		"current_region_index": current_region_index,
		"unlocked_constellations_mask": unlocked_constellations_mask,
		"visited_echoes": visited_echoes.duplicate(),
		"journey_completed": journey_completed,
		"settings": settings.duplicate(true),
	}

	var serialized: String = JSON.stringify(payload, "\t")
	var tmp_path: String = "%s.tmp" % path
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		push_warning("GameState: Unable to open temp save file %s (err %d)" % [tmp_path, open_err])
		return open_err

	file.store_string(serialized)
	file.flush()
	file.close()

	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_target: String = ProjectSettings.globalize_path(path)
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		push_warning("GameState: Failed atomic rename %s -> %s (err %d)" % [abs_tmp, abs_target, rename_err])
		DirAccess.remove_absolute(abs_tmp)
		return rename_err
	return OK


func load_from_path(path: String = DEFAULT_SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		reset_journey(true)
		return false

	var parsed: Variant = _read_json_dict(path)
	if not (parsed is Dictionary):
		push_warning("GameState: Corrupted or unreadable save at %s; resetting to defaults" % path)
		reset_journey(false)
		return false

	var dict: Dictionary = parsed
	var version: int = int(dict.get("schema_version", -1))
	if version != SAVE_SCHEMA_VERSION:
		push_warning("GameState: Incompatible save schema version %d (expected %d); resetting" % [version, SAVE_SCHEMA_VERSION])
		reset_journey(false)
		return false

	current_region_index = clampi(int(dict.get("current_region_index", 0)), 0, REGION_COUNT - 1)
	unlocked_constellations_mask = int(dict.get("unlocked_constellations_mask", 0)) & MAX_CONSTELLATION_MASK
	journey_completed = bool(dict.get("journey_completed", false))

	visited_echoes.clear()
	var raw_echoes: Variant = dict.get("visited_echoes", [])
	if raw_echoes is Array:
		for entry in raw_echoes:
			if entry is String and not entry.is_empty() and not visited_echoes.has(entry):
				visited_echoes.append(entry)

	settings = DEFAULT_SETTINGS.duplicate(true)
	var raw_settings: Variant = dict.get("settings", {})
	if raw_settings is Dictionary:
		for key in DEFAULT_SETTINGS.keys():
			if raw_settings.has(key):
				settings[key] = _sanitize_setting(key, raw_settings[key])

	save_loaded.emit()
	return true


func _sanitize_setting(key: String, value: Variant) -> Variant:
	match key:
		"master_vol", "music_vol", "ambience_vol", "sfx_vol":
			return clampf(float(value), 0.0, 1.0)
		"mouse_sensitivity":
			return clampf(float(value), 0.1, 2.0)
		"gamma_brightness":
			return clampf(float(value), 0.6, 1.8)
		"subtitles_enabled", "invert_y", "reduce_motion":
			return bool(value)
		_:
			return value
