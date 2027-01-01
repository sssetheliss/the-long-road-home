extends Node

const REGION_AMBIENCE: Dictionary = {
	0: "res://audio/ambience/wind_moor.ogg",
	1: "res://audio/ambience/wind_pines.ogg",
	2: "res://audio/ambience/wind_moor.ogg",
	3: "res://audio/ambience/wind_hamlet.ogg",
	4: "res://audio/ambience/wind_mire.ogg",
	5: "res://audio/ambience/wind_ridge.ogg",
	6: "res://audio/ambience/wind_dawn.ogg",
}

const REGION_MOTIF: Dictionary = {
	0: "res://audio/music/lyre_motif_wanderer.ogg",
	1: "res://audio/music/lyre_motif_wanderer.ogg",
	2: "res://audio/music/lyre_motif_starlight.ogg",
	3: "res://audio/music/lyre_motif_wanderer.ogg",
	4: "res://audio/music/lyre_motif_starlight.ogg",
	5: "res://audio/music/ridge_frame_drum.ogg",
	6: "res://audio/music/threshold_dawn_chord.ogg",
}

const DRONE_PATH: String = "res://audio/music/tagelharpa_drone_d.ogg"
const STARLIGHT_PATH: String = "res://audio/music/lyre_motif_starlight.ogg"
const CAIRN_CHIME_PATH: String = "res://audio/music/cairn_awakening_chime.ogg"
const DAWN_CHORD_PATH: String = "res://audio/music/threshold_dawn_chord.ogg"
const HAMLET_BELL_PATH: String = "res://audio/sfx/hamlet_bell_toll.wav"
const WIND_CHIME_PATH: String = "res://audio/sfx/wind_chime_bone.wav"

const RAVEN_PATHS: Array[String] = [
	"res://audio/sfx/raven_call_01.wav",
	"res://audio/sfx/raven_call_02.wav",
]

const FOOTSTEP_MAP: Dictionary = {
	"earth": ["res://audio/sfx/step_earth_01.wav", "res://audio/sfx/step_earth_02.wav"],
	"stone": ["res://audio/sfx/step_stone_01.wav", "res://audio/sfx/step_stone_02.wav"],
	"wood_plank": ["res://audio/sfx/step_wood_01.wav", "res://audio/sfx/step_wood_02.wav"],
	"puddle": ["res://audio/sfx/step_puddle_01.wav", "res://audio/sfx/step_puddle_02.wav"],
}

const SFX_POOL_SIZE: int = 6

var current_region_index: int = 0
var stargaze_focus: float = 0.0

var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _amb_active_is_a: bool = true
var _drone_player: AudioStreamPlayer = null
var _motif_player: AudioStreamPlayer = null
var _stargaze_player: AudioStreamPlayer = null
var _oneshot_music_player: AudioStreamPlayer = null
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _step_toggle: int = 0
var _raven_toggle: int = 0
var _missing_warned: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_create_players()

	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		if gs.settings is Dictionary:
			sync_volumes_from_settings(gs.settings)
		if gs.has_signal("settings_changed"):
			gs.settings_changed.connect(func() -> void: sync_volumes_from_settings(gs.settings))
		if gs.has_signal("region_changed"):
			gs.region_changed.connect(set_region)
		if gs.has_signal("constellation_unlocked"):
			gs.constellation_unlocked.connect(func(_id: int, _mask: int) -> void: play_cairn_awakening())
		set_region(int(gs.current_region_index))
	else:
		set_region(0)

	_start_loop(_drone_player, DRONE_PATH, -19.0)
	_start_loop(_stargaze_player, STARLIGHT_PATH, -48.0)


func _exit_tree() -> void:
	for p in [_amb_a, _amb_b, _drone_player, _motif_player, _stargaze_player, _oneshot_music_player]:
		if p != null:
			p.stop()
			p.stream = null
	for sfx in _sfx_pool:
		if sfx != null:
			sfx.stop()
			sfx.stream = null


func _create_players() -> void:
	_amb_a = _make_player("AmbienceA", "Ambience")
	_amb_b = _make_player("AmbienceB", "Ambience")
	_drone_player = _make_player("DronePlayer", "Music")
	_motif_player = _make_player("MotifPlayer", "Music")
	_stargaze_player = _make_player("StargazePlayer", "Music")
	_oneshot_music_player = _make_player("OneshotMusicPlayer", "Music")
	for i in range(SFX_POOL_SIZE):
		_sfx_pool.append(_make_player("SFX_%d" % i, "SFX"))


func _make_player(node_name: String, bus_name: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name if AudioServer.get_bus_index(bus_name) >= 0 else "Master"
	add_child(p)
	return p


static func linear_volume_to_db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return clampf(linear_to_db(linear), -60.0, 0.0)


static func compute_stargaze_mix(focus: float) -> Dictionary:
	var f: float = clampf(focus, 0.0, 1.0)
	return {
		"wind_duck_db": lerpf(-10.0, -15.5, f),
		"shimmer_db": lerpf(-48.0, -8.5, f),
	}


static func resolve_footstep_paths(surface_type: String) -> Array:
	if FOOTSTEP_MAP.has(surface_type):
		return FOOTSTEP_MAP[surface_type]
	return FOOTSTEP_MAP["earth"]


func sync_volumes_from_settings(settings: Dictionary) -> void:
	_set_bus_linear("Master", float(settings.get("master_vol", 0.85)))
	_set_bus_linear("Music", float(settings.get("music_vol", 0.78)))
	_set_bus_linear("Ambience", float(settings.get("ambience_vol", 0.55)))
	_set_bus_linear("SFX", float(settings.get("master_vol", 0.85)))


func _set_bus_linear(bus_name: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_volume_to_db(linear))


func set_region(region_index: int) -> void:
	current_region_index = clampi(region_index, 0, 6)
	var amb_path: String = String(REGION_AMBIENCE.get(current_region_index, ""))
	var motif_path: String = String(REGION_MOTIF.get(current_region_index, ""))
	if _amb_a != null and _amb_b != null and not amb_path.is_empty():
		var incoming: AudioStreamPlayer = _amb_b if _amb_active_is_a else _amb_a
		var outgoing: AudioStreamPlayer = _amb_a if _amb_active_is_a else _amb_b
		_amb_active_is_a = not _amb_active_is_a
		if _start_loop(incoming, amb_path, -24.0):
			var mix: Dictionary = compute_stargaze_mix(stargaze_focus)
			if is_inside_tree():
				var tw: Tween = create_tween()
				tw.set_parallel(true)
				tw.tween_property(incoming, "volume_db", float(mix["wind_duck_db"]), 1.8)
				if outgoing.playing:
					tw.tween_property(outgoing, "volume_db", -48.0, 1.8)
			else:
				incoming.volume_db = float(mix["wind_duck_db"])
	if _motif_player != null and not motif_path.is_empty():
		# Loop regional melodic folk music continuously everywhere except the R7 ending resolution
		var should_loop: bool = (current_region_index != 6)
		_play_music_player(_motif_player, motif_path, -8.5, should_loop)


func set_stargaze_focus(focus: float) -> void:
	stargaze_focus = clampf(focus, 0.0, 1.0)
	var mix: Dictionary = compute_stargaze_mix(stargaze_focus)
	var active_amb: AudioStreamPlayer = _amb_a if _amb_active_is_a else _amb_b
	if active_amb != null:
		active_amb.volume_db = float(mix["wind_duck_db"])
	if _stargaze_player != null:
		_stargaze_player.volume_db = float(mix["shimmer_db"])


func play_footstep(surface_type: String, _world_pos: Vector3 = Vector3.ZERO, is_brisk: bool = false) -> bool:
	var candidates: Array = resolve_footstep_paths(surface_type)
	if candidates.is_empty():
		return false
	var path: String = String(candidates[_step_toggle % candidates.size()])
	_step_toggle += 1
	var pitch: float = _rng.randf_range(0.92, 1.08) * (1.06 if is_brisk else 1.0)
	var vol_db: float = -10.0 if is_brisk else -13.0
	return _play_sfx_path(path, vol_db, pitch)


func play_raven_call(_world_pos: Vector3 = Vector3.ZERO) -> bool:
	var path: String = RAVEN_PATHS[_raven_toggle % RAVEN_PATHS.size()]
	_raven_toggle += 1
	return _play_sfx_path(path, -9.0, _rng.randf_range(0.95, 1.05))


func play_hamlet_bell(_world_pos: Vector3 = Vector3.ZERO) -> bool:
	return _play_sfx_path(HAMLET_BELL_PATH, -5.0, 1.0)


func play_wind_chime() -> bool:
	return _play_sfx_path(WIND_CHIME_PATH, -12.0, _rng.randf_range(0.94, 1.06))


func play_cairn_awakening() -> bool:
	return _play_music_oneshot(CAIRN_CHIME_PATH, -8.0)


func play_dawn_resolution() -> bool:
	return _play_music_oneshot(DAWN_CHORD_PATH, -6.0)


func _load_stream_safe(path: String) -> AudioStream:
	if path.is_empty() or not ResourceLoader.exists(path):
		if not _missing_warned.has(path):
			_missing_warned[path] = true
			push_warning("AudioDirector: Optional audio stream missing: %s" % path)
		return null
	var res: Resource = load(path)
	if res is AudioStream:
		return res as AudioStream
	return null


func _start_loop(player: AudioStreamPlayer, path: String, vol_db: float) -> bool:
	return _play_music_player(player, path, vol_db, true)


func _play_music_player(player: AudioStreamPlayer, path: String, vol_db: float, looping: bool) -> bool:
	if player == null:
		return false
	var stream: AudioStream = _load_stream_safe(path)
	if stream == null:
		return false
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	player.stream = stream
	player.volume_db = vol_db
	if is_inside_tree():
		player.play()
	return true


func _play_music_oneshot(path: String, vol_db: float) -> bool:
	# Dedicated oneshot player ensures cairn chimes NEVER kill or interrupt active regional music!
	if _oneshot_music_player == null:
		return _load_stream_safe(path) != null
	return _play_music_player(_oneshot_music_player, path, vol_db, false)


func _play_sfx_path(path: String, vol_db: float, pitch_scale: float) -> bool:
	var stream: AudioStream = _load_stream_safe(path)
	if stream == null:
		return false
	if _sfx_pool.is_empty():
		return true
	var p: AudioStreamPlayer = _sfx_pool[_sfx_cursor % _sfx_pool.size()]
	_sfx_cursor += 1
	p.stream = stream
	p.volume_db = vol_db
	p.pitch_scale = pitch_scale
	if is_inside_tree():
		p.play()
	return true
