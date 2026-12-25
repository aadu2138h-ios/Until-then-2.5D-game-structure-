extends Node

## Procedural lo-fi music, ambient beds, dynamic anxiety warping, and SFX synthesizer.

const MIX_RATE: int = 22050
const TWO_PI: float = TAU

var _music_player: AudioStreamPlayer
var _ambient_players: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0

var _music_streams: Dictionary = {}
var _ambient_streams: Dictionary = {}
var _sfx_streams: Dictionary = {}

var current_music_name: String = ""
var _base_music_db: float = -4.0
var _silenced: bool = false
var _heartbeat_timer: float = 0.0
var _guitar_wobble_phase: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42019
	_setup_buses()
	_setup_players()
	_apply_volume_settings()
	if GameState:
		GameState.settings_changed.connect(_apply_volume_settings)


func _setup_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		var idx := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		var idx := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")


func _setup_players() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = "Music"
	add_child(_music_player)

	for bed_name in ["bazaar_crowd", "lamp_buzz", "crickets"]:
		var player := AudioStreamPlayer.new()
		player.name = "Ambient_" + bed_name
		player.bus = "SFX"
		add_child(player)
		_ambient_players[bed_name] = player

	for i in range(10):
		var sfx := AudioStreamPlayer.new()
		sfx.name = "SFX_%d" % i
		sfx.bus = "SFX"
		add_child(sfx)
		_sfx_pool.append(sfx)


func _apply_volume_settings() -> void:
	if not GameState:
		return
	var s: Dictionary = GameState.settings
	_set_bus_db("Master", float(s.get("master_db", 0.0)))
	_set_bus_db("Music", float(s.get("music_db", -2.0)))
	_set_bus_db("SFX", float(s.get("sfx_db", 0.0)))


func _set_bus_db(bus_name: String, db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, db)
		AudioServer.set_bus_mute(idx, db <= -39.5)


func _process(delta: float) -> void:
	if _silenced or not GameState:
		return

	var anx: float = GameState.anxiety

	# Dynamic pitch & wobble warp on warm lo-fi guitar as public anxiety climbs.
	if _music_player.playing and current_music_name in ["market_guitar", "market_guitar_bright"]:
		var target_pitch: float = 1.0
		if current_music_name == "market_guitar_bright":
			target_pitch = 1.02
		elif anx > 35.0:
			var t: float = clampf((anx - 35.0) / 65.0, 0.0, 1.0)
			target_pitch = lerpf(1.0, 0.74, t)
			_guitar_wobble_phase += delta * lerpf(1.5, 5.5, t)
			target_pitch += sin(_guitar_wobble_phase) * 0.015 * t
		_music_player.pitch_scale = lerpf(_music_player.pitch_scale, target_pitch, clampf(delta * 4.5, 0.0, 1.0))

	# Bazaar crowd hum swells and sharpens when anxiety rises.
	var crowd_player: AudioStreamPlayer = _ambient_players.get("bazaar_crowd")
	if crowd_player and crowd_player.playing:
		var crowd_t: float = clampf((anx - 30.0) / 70.0, 0.0, 1.0)
		crowd_player.pitch_scale = lerpf(0.95, 1.18, crowd_t)

	# Dynamic anxiety heartbeat above 55% (skipped when frozen at low or locked at 0).
	if anx >= 55.0 and not GameState.anxiety_locked_zero and not GameState.anxiety_frozen:
		var t_hb: float = clampf((anx - 55.0) / 45.0, 0.0, 1.0)
		var bpm: float = lerpf(72.0, 148.0, t_hb)
		var interval: float = 60.0 / bpm
		_heartbeat_timer += delta
		if _heartbeat_timer >= interval:
			_heartbeat_timer = 0.0
			var vol_db: float = lerpf(-14.0, -2.5, t_hb)
			play_sfx("heartbeat", 0.0, vol_db)
	else:
		_heartbeat_timer = 0.0


func play_music(track_name: String, fade_sec: float = 0.6, volume_db: float = -4.0) -> void:
	_silenced = false
	var normalized: String = track_name.strip_edges().to_lower()
	if normalized.is_empty():
		stop_music(fade_sec)
		return

	if current_music_name == normalized and _music_player.playing:
		return

	var stream: AudioStreamWAV = _get_or_build_music(normalized)
	if stream == null:
		return

	current_music_name = normalized
	_base_music_db = volume_db
	_music_player.stream = stream
	_music_player.pitch_scale = 1.02 if normalized == "market_guitar_bright" else 1.0

	if fade_sec > 0.05:
		_music_player.volume_db = -34.0
		_music_player.play()
		var tw := create_tween()
		tw.tween_property(_music_player, "volume_db", volume_db, fade_sec)
	else:
		_music_player.volume_db = volume_db
		_music_player.play()


func stop_music(fade_sec: float = 0.4) -> void:
	current_music_name = ""
	if not _music_player.playing:
		return
	if fade_sec > 0.05:
		var tw := create_tween()
		tw.tween_property(_music_player, "volume_db", -40.0, fade_sec)
		tw.tween_callback(_music_player.stop)
	else:
		_music_player.stop()


func play_ambient(bed_name: String, volume_db: float = -12.0, fade_sec: float = 0.5) -> void:
	_silenced = false
	var key := _normalize_ambient_name(bed_name)
	if not _ambient_players.has(key):
		return
	var player: AudioStreamPlayer = _ambient_players[key]
	var stream: AudioStreamWAV = _get_or_build_ambient(key)
	if stream == null:
		return
	if player.stream != stream:
		player.stream = stream
	if not player.playing:
		if fade_sec > 0.05:
			player.volume_db = -36.0
			player.play()
			var tw := create_tween()
			tw.tween_property(player, "volume_db", volume_db, fade_sec)
		else:
			player.volume_db = volume_db
			player.play()
	else:
		var tw2 := create_tween()
		tw2.tween_property(player, "volume_db", volume_db, maxf(0.1, fade_sec))


func stop_ambient(bed_name: String = "", fade_sec: float = 0.35) -> void:
	if bed_name.is_empty():
		for key in _ambient_players.keys():
			_stop_single_ambient(_ambient_players[key], fade_sec)
		return
	var key := _normalize_ambient_name(bed_name)
	if _ambient_players.has(key):
		_stop_single_ambient(_ambient_players[key], fade_sec)


func _stop_single_ambient(player: AudioStreamPlayer, fade_sec: float) -> void:
	if not player or not player.playing:
		return
	if fade_sec > 0.05:
		var tw := create_tween()
		tw.tween_property(player, "volume_db", -40.0, fade_sec)
		tw.tween_callback(player.stop)
	else:
		player.stop()


func audio_silence(fade_sec: float = 0.0) -> void:
	_silenced = true
	stop_music(fade_sec)
	stop_ambient("", fade_sec)


func resume_audio_channels() -> void:
	_silenced = false


func set_lamp_buzz_spike(spike: bool) -> void:
	var buzz_player: AudioStreamPlayer = _ambient_players.get("lamp_buzz")
	if not buzz_player:
		return
	if spike:
		play_ambient("lamp_buzz", -6.0, 0.1)
		buzz_player.pitch_scale = 1.18
	else:
		buzz_player.pitch_scale = 1.0
		if buzz_player.playing:
			buzz_player.volume_db = -14.0


func play_sfx(sfx_name: String, pitch_jitter: float = 0.04, volume_db: float = -3.0) -> void:
	var key := sfx_name.strip_edges().to_lower()
	if key.is_empty():
		return
	var stream: AudioStreamWAV = _get_or_build_sfx(key)
	if stream == null:
		return
	var player: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	player.stream = stream
	player.volume_db = volume_db
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	else:
		player.pitch_scale = 1.0
	player.play()


func play_voice_chirp(speaker: String) -> void:
	var lower := speaker.strip_edges().to_lower()
	if "manali" in lower:
		play_sfx("voice_manali", 0.06, -9.0)
	elif "aadarsh" in lower:
		play_sfx("voice_aadarsh", 0.07, -9.0)
	elif "bystander" in lower or "teen" in lower:
		play_sfx("voice_bystander", 0.09, -10.0)
	else:
		play_sfx("voice_default", 0.05, -12.0)


func _normalize_ambient_name(bed_name: String) -> String:
	var lower := bed_name.strip_edges().to_lower()
	if "crowd" in lower or "bazaar" in lower or "market" in lower:
		return "bazaar_crowd"
	if "lamp" in lower or "buzz" in lower or "electric" in lower:
		return "lamp_buzz"
	if "cricket" in lower or "night" in lower or "wind" in lower:
		return "crickets"
	return lower


# ---------------------------------------------------------------------------
# Procedural Audio Synthesis Builders (cached on first use)
# ---------------------------------------------------------------------------

func _get_or_build_music(track_name: String) -> AudioStreamWAV:
	if _music_streams.has(track_name):
		return _music_streams[track_name]

	var stream: AudioStreamWAV = null
	match track_name:
		"market_guitar", "market_guitar_bright":
			stream = _synth_market_guitar(track_name == "market_guitar_bright")
		"quiet_piano":
			stream = _synth_quiet_piano()
		_:
			stream = _synth_market_guitar(false)

	if stream:
		_music_streams[track_name] = stream
	return stream


func _get_or_build_ambient(key: String) -> AudioStreamWAV:
	if _ambient_streams.has(key):
		return _ambient_streams[key]

	var stream: AudioStreamWAV = null
	match key:
		"bazaar_crowd":
			stream = _synth_bazaar_crowd()
		"lamp_buzz":
			stream = _synth_lamp_buzz()
		"crickets":
			stream = _synth_night_crickets()
		_:
			stream = _synth_night_crickets()

	if stream:
		_ambient_streams[key] = stream
	return stream


func _get_or_build_sfx(key: String) -> AudioStreamWAV:
	if _sfx_streams.has(key):
		return _sfx_streams[key]

	var stream: AudioStreamWAV = null
	match key:
		"footstep", "footstep_stone", "footstep_asphalt":
			stream = _synth_footstep(key == "footstep_asphalt")
		"heartbeat":
			stream = _synth_heartbeat()
		"ear_ring":
			stream = _synth_ear_ring()
		"peanut_crunch":
			stream = _synth_peanut_crunch()
		"deadbolt_snap":
			stream = _synth_deadbolt_snap()
		"static_crackle":
			stream = _synth_static_crackle()
		"crowd_bump":
			stream = _synth_crowd_bump()
		"ui_blip":
			stream = _synth_ui_blip(620.0, 0.045)
		"ui_confirm":
			stream = _synth_ui_blip(780.0, 0.065)
		"ui_back":
			stream = _synth_ui_blip(420.0, 0.055)
		"phone_chime":
			stream = _synth_phone_chime()
		"keepsake_chime":
			stream = _synth_keepsake_chime()
		"voice_aadarsh":
			stream = _synth_voice_chirp(225.0, 0.048, 0.35)
		"voice_manali":
			stream = _synth_voice_chirp(182.0, 0.042, 0.20)
		"voice_bystander":
			stream = _synth_voice_chirp(268.0, 0.046, 0.45)
		"voice_default":
			stream = _synth_voice_chirp(205.0, 0.036, 0.25)
		_:
			stream = _synth_ui_blip(540.0, 0.045)

	if stream:
		_sfx_streams[key] = stream
	return stream


func _synth_market_guitar(bright: bool) -> AudioStreamWAV:
	# 8-second seamless loop (4 bars at 120 BPM eighth-notes -> 2.0s per chord: Dmaj7, Bm7, Gmaj7, A6)
	var duration: float = 8.0
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	# Frequencies in Hz for warm fingerstyle pattern
	var chords: Array = [
		[146.83, 220.00, 277.18, 369.99, 277.18, 220.00, 329.63, 277.18], # Dmaj7
		[123.47, 185.00, 220.00, 293.66, 220.00, 185.00, 293.66, 220.00], # Bm7
		[98.00,  196.00, 246.94, 369.99, 246.94, 196.00, 293.66, 246.94], # Gmaj7
		[110.00, 164.81, 220.00, 277.18, 220.00, 164.81, 329.63, 277.18]  # A6
	]

	var note_step: float = 0.25
	var note_len_sec: float = 1.45
	var note_len_samples: int = int(note_len_sec * MIX_RATE)
	var bright_gain: float = 0.22 if bright else 0.11

	for c_idx in range(chords.size()):
		var notes: Array = chords[c_idx]
		for n_idx in range(notes.size()):
			var freq: float = float(notes[n_idx])
			var start_sec: float = c_idx * 2.0 + n_idx * note_step
			var start_idx: int = int(start_sec * MIX_RATE)
			var is_bass: bool = (n_idx == 0)
			var amp_base: float = 0.26 if is_bass else 0.16
			var decay_rate: float = 3.2 if is_bass else 4.5

			for k in range(note_len_samples):
				var t: float = float(k) / float(MIX_RATE)
				var attack: float = minf(1.0, t / 0.009)
				var env: float = attack * exp(-t * decay_rate)
				var h2: float = exp(-t * (decay_rate * 1.6)) * 0.35
				var h3: float = exp(-t * (decay_rate * 2.5)) * bright_gain
				var wave: float = (
					sin(TWO_PI * freq * t)
					+ h2 * sin(TWO_PI * freq * 2.0 * t)
					+ h3 * sin(TWO_PI * freq * 3.0 * t)
				)
				var pos: int = (start_idx + k) % total
				buf[pos] += wave * env * amp_base

	return _floats_to_wav(buf, MIX_RATE, true)


func _synth_quiet_piano() -> AudioStreamWAV:
	# 8-second gentle felt-piano progression (Cmaj7 -> Am9 -> Fmaj7 -> G6)
	var duration: float = 8.0
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var chords: Array = [
		[130.81, 246.94, 329.63, 392.00], # Cmaj7
		[110.00, 220.00, 246.94, 329.63], # Am9
		[87.31,  174.61, 220.00, 329.63], # Fmaj7
		[98.00,  196.00, 246.94, 329.63]  # G6
	]

	var note_len_samples: int = int(2.4 * MIX_RATE)
	for c_idx in range(chords.size()):
		var notes: Array = chords[c_idx]
		for n_idx in range(notes.size()):
			var freq: float = float(notes[n_idx])
			var start_sec: float = c_idx * 2.0 + n_idx * 0.38
			var start_idx: int = int(start_sec * MIX_RATE)
			for k in range(note_len_samples):
				var t: float = float(k) / float(MIX_RATE)
				var attack: float = minf(1.0, t / 0.025)
				var env: float = attack * exp(-t * 2.1)
				var wave: float = (
					sin(TWO_PI * freq * t)
					+ 0.22 * exp(-t * 4.0) * sin(TWO_PI * freq * 2.0 * t)
				)
				var pos: int = (start_idx + k) % total
				buf[pos] += wave * env * 0.18

	return _floats_to_wav(buf, MIX_RATE, true)


func _synth_bazaar_crowd() -> AudioStreamWAV:
	# Warm muffled crowd murmur (4s seamless loop via lowpass filtered noise + syllable modulation)
	var duration: float = 4.0
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = _rng.randf_range(-1.0, 1.0)
		lp1 = lp1 * 0.88 + white * 0.12
		lp2 = lp2 * 0.94 + lp1 * 0.06
		# Seamless periodic murmur swell (frequencies are integer multiples of 1/4Hz = 0.25Hz)
		var swell: float = 0.65 + 0.22 * sin(TWO_PI * 0.5 * t) + 0.13 * sin(TWO_PI * 1.25 * t + 1.1)
		buf[i] = lp2 * swell * 1.45

	# Tiny distant rickshaw bell at 1.4s and 3.1s
	for bell_sec in [1.4, 3.1]:
		var b_start: int = int(bell_sec * MIX_RATE)
		var b_len: int = int(0.35 * MIX_RATE)
		for k in range(b_len):
			var t: float = float(k) / float(MIX_RATE)
			var env: float = minf(1.0, t / 0.003) * exp(-t * 14.0)
			var bell: float = sin(TWO_PI * 1840.0 * t) + 0.4 * sin(TWO_PI * 2760.0 * t)
			buf[(b_start + k) % total] += bell * env * 0.05

	return _floats_to_wav(buf, MIX_RATE, true)


func _synth_lamp_buzz() -> AudioStreamWAV:
	# 2-second seamless 60Hz/120Hz electrical transformer hum + micro crackle
	var duration: float = 2.0
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var lp: float = 0.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var hum: float = (
			0.35 * sin(TWO_PI * 60.0 * t)
			+ 0.45 * sin(TWO_PI * 120.0 * t)
			+ 0.20 * sin(TWO_PI * 240.0 * t)
			+ 0.10 * sin(TWO_PI * 360.0 * t)
		)
		var jitter: float = 0.85 + 0.15 * sin(TWO_PI * 3.5 * t)
		var noise: float = _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.65 + noise * 0.35
		var pop: float = noise * 0.12 if _rng.randf() < 0.002 else 0.0
		buf[i] = (hum * jitter * 0.25) + lp * 0.06 + pop

	return _floats_to_wav(buf, MIX_RATE, true)


func _synth_night_crickets() -> AudioStreamWAV:
	# 4-second gentle night wind + sparse high cricket chirps
	var duration: float = 4.0
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var wind_lp: float = 0.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var n: float = _rng.randf_range(-1.0, 1.0)
		wind_lp = wind_lp * 0.97 + n * 0.03
		buf[i] = wind_lp * (0.25 + 0.1 * sin(TWO_PI * 0.25 * t))

	for chirp_sec in [0.4, 0.62, 2.1, 2.32]:
		var start_idx: int = int(chirp_sec * MIX_RATE)
		var c_len: int = int(0.14 * MIX_RATE)
		for k in range(c_len):
			var t: float = float(k) / float(MIX_RATE)
			var pulse: float = maxf(0.0, sin(TWO_PI * 28.0 * t))
			var env: float = sin(PI * (float(k) / float(c_len))) * pulse
			var tone: float = sin(TWO_PI * 3950.0 * t)
			buf[(start_idx + k) % total] += tone * env * 0.04

	return _floats_to_wav(buf, MIX_RATE, true)


func _synth_footstep(asphalt: bool) -> AudioStreamWAV:
	var duration: float = 0.09
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var lp: float = 0.0
	var base_freq: float = 115.0 if asphalt else 145.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.004) * exp(-t * 48.0)
		var n: float = _rng.randf_range(-1.0, 1.0)
		lp = lp * (0.65 if asphalt else 0.78) + n * (0.35 if asphalt else 0.22)
		var thud: float = sin(TWO_PI * base_freq * exp(-t * 14.0) * t)
		buf[i] = (thud * 0.35 + lp * 0.55) * env

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_heartbeat() -> AudioStreamWAV:
	var duration: float = 0.42
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	for beat_offset in [0.0, 0.16]:
		var start_idx: int = int(beat_offset * MIX_RATE)
		var b_len: int = int(0.14 * MIX_RATE)
		var gain: float = 0.75 if beat_offset == 0.0 else 0.52
		for k in range(b_len):
			var t: float = float(k) / float(MIX_RATE)
			var env: float = minf(1.0, t / 0.008) * exp(-t * 24.0)
			var freq: float = lerpf(64.0, 36.0, minf(1.0, t / 0.12))
			var pos: int = start_idx + k
			if pos < total:
				buf[pos] += sin(TWO_PI * freq * t) * env * gain

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_ear_ring() -> AudioStreamWAV:
	var duration: float = 1.65
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.08) * exp(-t * 2.1)
		var tone: float = 0.55 * sin(TWO_PI * 3180.0 * t) + 0.35 * sin(TWO_PI * 3205.0 * t)
		buf[i] = tone * env * 0.35

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_peanut_crunch() -> AudioStreamWAV:
	var duration: float = 0.18
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var prev: float = 0.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var n: float = _rng.randf_range(-1.0, 1.0)
		var hp: float = n - prev * 0.85
		prev = n
		var burst1: float = exp(-pow((t - 0.03) / 0.014, 2.0))
		var burst2: float = exp(-pow((t - 0.095) / 0.018, 2.0))
		buf[i] = hp * (burst1 * 0.6 + burst2 * 0.45)

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_deadbolt_snap() -> AudioStreamWAV:
	# Sharp metallic deadbolt SNAP click in dead silence
	var duration: float = 0.22
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var snap_env: float = exp(-t * 95.0)
		var metal: float = (
			sin(TWO_PI * 1950.0 * t)
			+ 0.8 * sin(TWO_PI * 3420.0 * t)
			+ 0.6 * sin(TWO_PI * 5180.0 * t)
			+ 0.5 * _rng.randf_range(-1.0, 1.0)
		)
		var clack: float = 0.0
		if t >= 0.022:
			var t2: float = t - 0.022
			clack = sin(TWO_PI * 290.0 * t2) * exp(-t2 * 60.0) * 0.7
		buf[i] = metal * snap_env * 0.42 + clack

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_static_crackle() -> AudioStreamWAV:
	var duration: float = 0.65
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	var hold: float = 0.0
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		if i % 3 == 0:
			hold = _rng.randf_range(-1.0, 1.0)
		var env: float = minf(1.0, t / 0.03) * exp(-t * 2.5)
		var spike: float = 1.6 if _rng.randf() < 0.04 else 0.35
		buf[i] = hold * spike * env * 0.45

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_crowd_bump() -> AudioStreamWAV:
	var duration: float = 0.28
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)

	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.004) * exp(-t * 18.0)
		var thump: float = sin(TWO_PI * lerpf(130.0, 48.0, minf(1.0, t / 0.18)) * t)
		var cloth: float = _rng.randf_range(-1.0, 1.0) * 0.25 * exp(-t * 30.0)
		buf[i] = (thump * 0.7 + cloth) * env

	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_ui_blip(freq: float, duration: float) -> AudioStreamWAV:
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.004) * exp(-t * 45.0)
		buf[i] = sin(TWO_PI * freq * t) * env * 0.28
	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_phone_chime() -> AudioStreamWAV:
	var duration: float = 0.42
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	var notes := [[0.0, 659.25], [0.11, 987.77]]
	for note in notes:
		var start_idx: int = int(float(note[0]) * MIX_RATE)
		var freq: float = float(note[1])
		for k in range(total - start_idx):
			var t: float = float(k) / float(MIX_RATE)
			var env: float = minf(1.0, t / 0.005) * exp(-t * 12.0)
			buf[start_idx + k] += (sin(TWO_PI * freq * t) + 0.25 * sin(TWO_PI * freq * 2.0 * t)) * env * 0.24
	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_keepsake_chime() -> AudioStreamWAV:
	var duration: float = 0.85
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	var notes := [[0.0, 392.0], [0.09, 493.88], [0.18, 587.33], [0.27, 739.99]]
	for note in notes:
		var start_idx: int = int(float(note[0]) * MIX_RATE)
		var freq: float = float(note[1])
		for k in range(total - start_idx):
			var t: float = float(k) / float(MIX_RATE)
			var env: float = minf(1.0, t / 0.01) * exp(-t * 5.2)
			buf[start_idx + k] += sin(TWO_PI * freq * t) * env * 0.22
	return _floats_to_wav(buf, MIX_RATE, false)


func _synth_voice_chirp(freq: float, duration: float, harmonics: float) -> AudioStreamWAV:
	var total: int = int(duration * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for i in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(PI * (float(i) / float(total)))
		var tone: float = sin(TWO_PI * freq * t) + harmonics * sin(TWO_PI * freq * 2.0 * t)
		buf[i] = tone * env * 0.25
	return _floats_to_wav(buf, MIX_RATE, false)


func _floats_to_wav(samples: PackedFloat32Array, mix_rate: int, loop: bool) -> AudioStreamWAV:
	var count: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		# Soft warm saturation prevents digital clipping
		var clamped: float = tanh(samples[i])
		var s16: int = clampi(int(round(clamped * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, s16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


func _exit_tree() -> void:
	if _music_player:
		_music_player.stop()
		_music_player.stream = null
	for p in _ambient_players.values():
		if p is AudioStreamPlayer:
			(p as AudioStreamPlayer).stop()
			(p as AudioStreamPlayer).stream = null
	for sfx in _sfx_pool:
		if sfx:
			sfx.stop()
			sfx.stream = null
	_music_streams.clear()
	_ambient_streams.clear()
	_sfx_streams.clear()
