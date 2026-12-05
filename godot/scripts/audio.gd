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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in SFX:
		_sfx[n] = load("res://audio/%s.ogg" % n)
	for k in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_engine = AudioStreamPlayer.new()
	var es: AudioStreamOggVorbis = load("res://audio/engine.ogg")
	es.loop = true
	_engine.stream = es
	_engine.volume_db = -80
	add_child(_engine)
	_music = AudioStreamPlayer.new()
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
	_engine.volume_db = linear_to_db(level) - 14.0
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
	_music.volume_db = -9.0 if track == "run" else -7.0
	_music.play()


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
	Engine.max_fps = 10 if on else 60
	_music.stream_paused = on
	if on:
		_engine.stop()
