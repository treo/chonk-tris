extends Node
class_name TetrisAudio

## Sound effects are synthesized at runtime. The original music theme is a
## bundled 16-bit PCM asset, so playback has no external audio dependencies.

const SAMPLE_RATE := 22050
const MUSIC_DURATION := 32.0

var players: Dictionary = {}
var music_player: AudioStreamPlayer
var muted: bool = false
var _shutting_down: bool = false
var _music_elapsed: float = 0.0


func _ready() -> void:
	_make_sound("move", _tone(180.0, 260.0, 0.045, 0.18, "sine"))
	_make_sound("rotate", _tone(300.0, 540.0, 0.085, 0.22, "triangle"))
	_make_sound("lock", _tone(115.0, 65.0, 0.13, 0.34, "square"))
	_make_sound("drop", _tone(95.0, 42.0, 0.17, 0.42, "square"))
	_make_sound("clear", _tone(440.0, 880.0, 0.30, 0.30, "sine"))
	_make_sound("level", _tone(523.25, 1046.5, 0.42, 0.30, "triangle"))
	_make_sound("game_over", _tone(220.0, 55.0, 0.85, 0.38, "saw"))
	_make_sound("hold", _tone(260.0, 390.0, 0.11, 0.22, "sine"))
	_make_sound("pause", _tone(200.0, 100.0, 0.10, 0.18, "triangle"))
	# Headless runs synthesize every SFX but do not start music, keeping dummy
	# audio servers from retaining a playback at shutdown.
	if DisplayServer.get_name() != "headless":
		_make_music()
	get_tree().root.tree_exiting.connect(_shutdown)
	AudioServer.set_bus_mute(0, muted)


func play_sfx(sound_name: String) -> void:
	if muted:
		return
	var player = players.get(sound_name)
	if player != null:
		player.play()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)


func _make_sound(sound_name: String, stream: AudioStreamWAV) -> void:
	var player := AudioStreamPlayer.new()
	player.name = sound_name
	player.stream = stream
	player.volume_db = -7.0
	add_child(player)
	players[sound_name] = player


func _tone(start_frequency: float, end_frequency: float, duration: float, volume: float, wave: String) -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	for i in range(sample_count):
		var progress := float(i) / float(sample_count)
		var frequency := lerpf(start_frequency, end_frequency, progress)
		phase += TAU * frequency / SAMPLE_RATE
		var sample := 0.0
		match wave:
			"square":
				sample = 1.0 if sin(phase) >= 0.0 else -1.0
			"triangle":
				sample = asin(sin(phase)) * 2.0 / PI
			"saw":
				sample = 2.0 * fmod(phase / TAU, 1.0) - 1.0
			_:
				sample = sin(phase)
		var attack := minf(1.0, float(i) / 80.0)
		var envelope := attack * pow(1.0 - progress, 1.4)
		var value := int(clampf(sample * envelope * volume, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	return _wav_from_data(data)


func _make_music() -> void:
	# Original 32-second stereo theme: D-minor Art Deco music box, bass,
	# arpeggios, ambient pad, bells, and a soft cross-delay reverb.
	music_player = AudioStreamPlayer.new()
	music_player.name = "Music"
	music_player.stream = load("res://assets/art_deco_theme.wav")
	music_player.volume_db = -14.0
	add_child(music_player)
	music_player.play()


func _process(delta: float) -> void:
	# Restart the non-looping WAV without a finished-signal connection. This
	# avoids a Godot audio-server shutdown leak with that signal/playback pair.
	if music_player != null and not _shutting_down:
		_music_elapsed += delta
		if _music_elapsed >= MUSIC_DURATION:
			_music_elapsed = 0.0
			music_player.play()


func _shutdown() -> void:
	if _shutting_down:
		return
	_shutting_down = true
	# Stop active playbacks before the audio server shuts down. This also keeps
	# headless test runs free of leaked playback references.
	if music_player != null:
		music_player.stop()
		music_player.stream = null
	for player in players.values():
		player.stop()
		player.stream = null


func _exit_tree() -> void:
	_shutdown()


func _wav_from_data(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
