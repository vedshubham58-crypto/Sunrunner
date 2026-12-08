extends Node
## Sound effects, the engine hum and music. Every sound is made by tools/make_audio.py.

const SFX := ["shard", "laser", "boom", "crash", "glass", "flare", "skim", "gate", "click", "warn", "buy", "sunrise"]
var _sfx := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _engine: AudioStreamPlayer
var _music: AudioStreamPlayer
var _track := ""
var _duck := false


## Mixing: effects and music go to their own buses. The music bus is gently pushed
## down (a few dB, quickly back) whenever effects are loud, so explosions, gates and
## lasers sit on top of the music instead of clashing with it, and a limiter on the
## master bus stops loud moments from crackling on phone speakers.
func _make_buses() -> void:
	if AudioServer.get_bus_index("Music") != -1:
		return
	for b in ["SFX", "Music"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "Master")
	var music := AudioServer.get_bus_index("Music")
	var duckc := AudioEffectCompressor.new()
	duckc.sidechain = "SFX"
	duckc.threshold = -24.0
	duckc.ratio = 3.0
	duckc.attack_us = 4000.0
	duckc.release_ms = 260.0
	AudioServer.add_bus_effect(music, duckc)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for n in SFX:
		_sfx[n] = load("res://audio/%s.ogg" % n)
	for k in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_engine = AudioStreamPlayer.new()
	var es: AudioStreamOggVorbis = load("res://audio/engine.ogg")
	es.loop = true
	_engine.stream = es
	_engine.volume_db = -80
	_engine.bus = "SFX"
	add_child(_engine)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)


func play(n: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not Save.sound or not _sfx.has(n):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sfx[n]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


## Engine hum: [param level] 0 = off, 1 = full; pitch rises with speed.
func engine(level: float, pitch := 1.0) -> void:
	if not Save.sound or level <= 0.01 or _duck:
		if _engine.playing:
			_engine.stop()
		return
	if not _engine.playing:
		_engine.play()
	_engine.volume_db = linear_to_db(level) - 21.0  # a soft hum under the music
	_engine.pitch_scale = pitch


## "menu" or "run" (or "" for silence).
func music(track: String) -> void:
	if track == _track and _music.playing:
		return
	_track = track
	_music.stop()
	if track == "" or not Save.music:
		return
	var s: AudioStreamOggVorbis = load("res://audio/music_%s.ogg" % track)
	s.loop = true
	_music.stream = s
	_music.volume_db = -1.0 if track == "run" else -4.0
	_music.play()
	_music.stream_paused = _duck  # a fresh track must not inherit a stuck pause


## For the test readout: what the music is doing.
func music_state() -> String:
	if not Save.music:
		return "off"
	if _track == "":
		return "none"
	if _music.stream_paused:
		return "paused"
	return ("%s %d dB" % [_track, int(_music.volume_db)]) if _music.playing else "stopped"


func refresh() -> void:
	var t := _track
	_track = ""
	music(t)


## Quiet while an ad plays.
## Also stops drawing the game while an ad is on screen, so the phone isn't running
## the 3D world and the ad at the same time (heat and memory on low-end phones).
func duck(on: bool) -> void:
	_duck = on
	RenderingServer.render_loop_enabled = not on
	Engine.max_fps = 10 if on else 0
	_music.stream_paused = on
	if on:
		_engine.stop()
