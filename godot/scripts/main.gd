extends Node
## Screens: story intro, menu, hangar, worlds, the HUD during a run, continue offer,
## score card and pause. The 3D world behind them all is one Run node.

var run: Run
var layer: CanvasLayer
var screen: Control          # the current screen (rebuilt on each change)
var hud := {}                # HUD controls, updated every frame
var _hangar_i := 0
var _score_doubled := false
var _banked := false
var _restore_ship := ""
var _radio_tw: Tween


func _ready() -> void:
	get_viewport().physics_object_picking = false
	Engine.max_fps = 0  # follow the screen's refresh (a 60 cap on top of vsync gives uneven frames)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if FileAccess.file_exists(TRACE):
		_last_crash = FileAccess.get_file_as_string(TRACE)
		DirAccess.remove_absolute(TRACE)
		if not _store_look():
			_last_crash += _last_log_errors()
	run = Run.new()
	add_child(run)
	run.ended.connect(_on_ended)
	run.radio.connect(_on_radio)
	run.popup.connect(_on_popup)
	run.gate_reached.connect(_on_gate)
	layer = CanvasLayer.new()
	add_child(layer)
	# loading cover while every shader is compiled once (see Run.warm_up)
	var cover := ColorRect.new()
	cover.color = Color("#07060c")
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	cl.add_child(cover)
	# the craft artwork (same picture as the app icon) while the game loads
	var art := TextureRect.new()
	art.texture = load("res://icon.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_CENTER)
	art.offset_left = -280
	art.offset_right = 280
	art.offset_top = -300
	art.offset_bottom = 260
	cover.add_child(art)
	var ll := UI.label("SUNRUNNER", 56, "title", UI.GOLD)
	ll.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ll.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ll.position.y = 260
	cover.add_child(ll)
	var ld := UI.label("LOADING...", 22, "head", UI.DIM)
	ld.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ld.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ld.position.y = 920
	cover.add_child(ld)
	await get_tree().process_frame
	await run.warm_up()
	await _warm_up_ui()
	cl.queue_free()
	_schedule_reminders()
	if Save.intro_seen and Save.intro_ver >= INTRO_VER:
		go_menu()
	else:
		go_intro()


func _clear() -> Control:
	if screen:
		screen.queue_free()
	hud = {}
	screen = Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	return screen


## Full-screen margin box for menu screens (leaves room for the banner at the bottom).
func _frame(top := 70, bottom := 130) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 36)
	m.add_theme_constant_override("margin_right", 36)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_bottom", bottom)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(m)
	var v := UI.vbox(16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	return v


func _shade(top := 0.0, bottom := 0.65) -> void:
	# a dark gradient behind the text so it reads over the bright sky
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0.04, top))
	g.set_color(1, Color(0, 0, 0.04, bottom))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	var r := TextureRect.new()
	r.texture = t
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(r)


func _logo(parent: Control, size := 76) -> void:
	var l := UI.label("SUNRUNNER", size, "title", UI.GOLD)
	l.add_theme_color_override("font_outline_color", Color("#4a1a08"))
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_shadow_color", Color(1, 0.5, 0.1, 0.45))
	l.add_theme_constant_override("shadow_offset_y", 4)
	parent.add_child(l)
	parent.add_child(UI.label("CHASE THE DUSK", 24, "head", Color("#ffe2b8")))


# ------------------------------------------------------------------ story intro

## The story film (Captain Ora's voice), first launch and from STORY on the menu.
const INTRO_VER := 2 ## bump when the intro film changes so everyone sees the new one once

func go_intro() -> void:
	run.show_mode("menu")
	Audio.music("")
	Ads.hide_banner()
	_clear()
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(bg)
	var vp := VideoStreamPlayer.new()
	vp.stream = load("res://video/intro.ogv")
	vp.expand = true
	vp.volume_db = 0.0 if Save.sound or Save.music else -80.0
	var vs := get_viewport().get_visible_rect().size
	var k := maxf(vs.x / 540.0, vs.y / 960.0)
	vp.size = Vector2(540, 960) * k
	vp.position = (vs - vp.size) / 2.0
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(vp)
	vp.finished.connect(_intro_done)
	vp.play()
	var skip := UI.button("SKIP", "normal", 22, 64)
	skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip.offset_left = -170
	skip.offset_right = -24
	skip.offset_top = 40
	skip.offset_bottom = 104
	skip.modulate.a = 0.8
	skip.pressed.connect(func():
		vp.stop()
		_intro_done())
	screen.add_child(skip)


func _intro_done() -> void:
	if not screen or screen.is_queued_for_deletion():
		return
	var first := not Save.intro_seen
	Save.intro_seen = true
	Save.intro_ver = INTRO_VER
	Save.save_game()
	if first and Save.runs == 0:
		start_run()
	else:
		go_menu()


# ------------------------------------------------------------------ menu

func go_menu() -> void:
	if _restore_ship != "":
		run.set_ship(_restore_ship)
		_restore_ship = ""
	if run.ship_id != Save.ship:
		run.set_ship(Save.ship)
	run.show_mode("menu")
	_trace_clear()
	Audio.duck(false)
	Audio.music("menu")
	Ads.show_banner()
	_clear()
	_shade(0.15, 0.8)
	var v := _frame(110, 140)
	_logo(v)
	v.add_child(UI.spacer(0, true))
	# Haven meter
	var hp := UI.panel()
	v.add_child(hp)
	var hv := UI.vbox(8)
	hp.add_child(hv)
	var pct := Rules.haven_percent(Save.total, Save.worlds_done)
	var top := UI.hbox()
	hv.add_child(top)
	var hl := UI.label("HAVEN RESTORED", 22, "head", UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(hl)
	top.add_child(UI.label("%d%%" % pct, 26, "head", UI.GOLD))
	var m := UI.meter(UI.GOLD, 14)
	m.value = pct / 100.0
	hv.add_child(m)
	var stats := UI.hbox(10)
	hv.add_child(stats)
	for s in [["BEST", "%s m" % UI.fmt(Save.best)], ["SHARDS", UI.fmt(Save.shards)], ["WORLD", Rules.WORLDS[Rules.world_index(Save.world)].name]]:
		var c := UI.vbox(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(UI.label(s[0], 18, "body", UI.DIM))
		c.add_child(UI.label(s[1], 24, "bold"))
		stats.add_child(c)
	var fly := UI.button("FLY", "primary", 40, 110)
	fly.pressed.connect(start_run)
	v.add_child(fly)
	var row := UI.hbox()
	v.add_child(row)
	for b in [["HANGAR", go_hangar], ["WORLDS", go_worlds], ["PRACTICE", func(): start_run(false, "", true)]]:
		var btn := UI.button(b[0], "normal", 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(b[1])
		row.add_child(btn)
		if b[0] == "HANGAR" and not _upgrade_hint().is_empty():
			_badge(btn)
	var setb := UI.button("SETTINGS", "normal", 22, 70)
	setb.pressed.connect(go_settings)
	v.add_child(setb)
	if not _store_look() and _last_crash != "":
		v.add_child(UI.wrap("Last flight closed unexpectedly: " + _last_crash, 18, "body", Color("#ff9a8a")))


## Everything that isn't flying lives here, so the menu stays clean.
func go_settings() -> void:
	run.show_mode("menu")
	Ads.show_banner()
	_clear()
	_shade(0.0, 0.85)
	var v := _frame(110, 140)
	v.add_child(UI.label("SETTINGS", 44, "title", UI.GOLD))
	v.add_child(UI.spacer(0, true))
	var p := UI.panel()
	v.add_child(p)
	var pv := UI.vbox(14)
	p.add_child(pv)
	var gl := run.gfx_level()
	var rows := [
		["SOUND", "ON" if Save.sound else "OFF", func():
			Save.sound = not Save.sound],
		["MUSIC", "ON" if Save.music else "OFF", func():
			Save.music = not Save.music
			Audio.refresh()],
		["CONTROLS", "TILT" if Save.tilt else "DRAG", func():
			Save.tilt = not Save.tilt],
		["GRAPHICS", ["LOW", "MEDIUM", "HIGH"][gl], func():
			Save.graphics = (gl + 1) % 3
			run.apply_gfx()],
	]
	for r in rows:
		var row := UI.hbox()
		pv.add_child(row)
		var l := UI.label(r[0], 24, "head", UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := UI.button(r[1], "normal", 22, 64)
		b.custom_minimum_size.x = 220
		var f: Callable = r[2]
		b.pressed.connect(func():
			f.call()
			Save.save_game()
			go_settings())
		row.add_child(b)
	var row2 := UI.hbox()
	v.add_child(row2)
	var story := UI.button("WATCH STORY", "normal", 22, 70)
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story.pressed.connect(go_intro)
	row2.add_child(story)
	var rate := UI.button("RATE US", "normal", 22, 70)
	rate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rate.pressed.connect(func(): OS.shell_open("market://details?id=com.vedshubham.sunrunner"))
	row2.add_child(rate)
	if Ads.privacy_options_required():
		var pr := UI.button("PRIVACY CHOICES", "normal", 20, 64)
		pr.pressed.connect(Ads.show_privacy_options)
		v.add_child(pr)
	if not _store_look():
		v.add_child(UI.label("Test build  |  ads: %s" % Ads.status(), 16, "body", UI.DIM))
		var pt := UI.button("SPEED TEST (40 s)", "normal", 18, 56)
		pt.pressed.connect(perf_test)
		v.add_child(pt)
	var back := UI.button("BACK", "primary", 28, 90)
	back.pressed.connect(go_menu)
	v.add_child(back)


# ------------------------------------------------------------------ hangar

var _hangar_bought := false ## upgraded or bought something this Hangar visit

func go_hangar(i := -1) -> void:
	if i < 0:
		i = Ships.index_of(Save.ship)
	_hangar_i = posmod(i, Ships.LIST.size())
	var cfg: Dictionary = Ships.LIST[_hangar_i]
	if run.ship_id != cfg.id:
		run.set_ship(cfg.id)
	if run.mode != "hangar":
		run.show_mode("hangar")
	Ads.show_banner()
	_clear()
	_shade(0.5, 0.85)
	var v := _frame(50, 130)
	var top := UI.hbox()
	v.add_child(top)
	var back := UI.button("BACK", "normal", 22, 64)
	back.custom_minimum_size.x = 150
	back.pressed.connect(func():
		if _hangar_bought:
			_hangar_bought = false
			Ads.after_upgrade(go_menu)
		else:
			go_menu())
	top.add_child(back)
	var t := UI.label("HANGAR", 34, "title", UI.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var sh := UI.label(UI.fmt(Save.shards), 26, "bold", UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	sh.custom_minimum_size.x = 150
	top.add_child(sh)
	# ship name with arrows; the craft turns in the space under it
	var nav := UI.hbox()
	v.add_child(nav)
	var prev := UI.button("<", "normal", 34, 90)
	prev.custom_minimum_size.x = 90
	prev.pressed.connect(func(): go_hangar(_hangar_i - 1))
	nav.add_child(prev)
	if _ship_affordable(posmod(_hangar_i - 1, Ships.LIST.size())):
		_badge(prev)
	var nm := UI.vbox(0)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_child(UI.label(cfg.name, 40, "title"))
	nm.add_child(UI.label("%s  |  %s" % [cfg.rarity, cfg.cls.to_upper()], 22, "head", Color(Ships.RARITY_COL[cfg.rarity])))
	nav.add_child(nm)
	var nxt := UI.button(">", "normal", 34, 90)
	nxt.custom_minimum_size.x = 90
	nxt.pressed.connect(func(): go_hangar(_hangar_i + 1))
	nav.add_child(nxt)
	if _ship_affordable(posmod(_hangar_i + 1, Ships.LIST.size())):
		_badge(nxt)
	v.add_child(UI.spacer(0, true))
	var p := UI.panel()
	v.add_child(p)
	var pv := UI.vbox(10)
	p.add_child(pv)
	pv.add_child(UI.wrap(cfg.blurb, 24, "body", UI.DIM))
	var owned: bool = Save.owned.has(cfg.id)
	var lv := Save.levels(cfg.id)
	for k in 4:
		var row := UI.hbox(10)
		pv.add_child(row)
		var nl := UI.label(Rules.STAT_NAMES[k], 20, "head", UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		nl.custom_minimum_size.x = 150
		row.add_child(nl)
		var mbox := UI.vbox(2)
		mbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbox.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(mbox)
		var m := UI.meter(UI.CYAN if k != 2 else UI.GOLD, 14)
		m.value = Rules.stat(cfg.stats[k], lv[k]) / 7.5
		mbox.add_child(m)
		var pips := UI.label("LV %d / %d" % [lv[k], Rules.MAX_LEVEL], 16, "body", UI.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		mbox.add_child(pips)
		if owned:
			var cost := Rules.upgrade_cost(lv[k])
			var can := cost >= 0 and Save.shards >= cost
			var ub := UI.button("MAX" if cost < 0 else "+ %s" % UI.fmt(cost), "primary" if can else "normal", 18, 60)
			ub.custom_minimum_size.x = 150
			ub.disabled = cost < 0 or Save.shards < cost
			var kk := k
			ub.pressed.connect(func():
				if Save.upgrade(cfg.id, kk):
					_hangar_bought = true
					Audio.play("buy")
					go_hangar(_hangar_i))
			row.add_child(ub)
	if owned:
		if Save.free_upgrade_ready() and _lowest_stat(cfg.id) >= 0:
			var fb := UI.button("FREE DAILY UPGRADE  (WATCH AD)", "ad", 20, 70)
			_reward_button(fb)
			fb.pressed.connect(func(): Ads.show_rewarded(func():
				var k := _lowest_stat(cfg.id)
				if k >= 0 and Save.upgrade(cfg.id, k, true):
					Save.free_upgrade_day = Save.day_key()
					Save.save_game()
					Audio.play("buy")
				, func(): go_hangar(_hangar_i)))
			v.add_child(fb)
		var sel := UI.button("SELECTED" if Save.ship == cfg.id else "SELECT", "primary" if Save.ship != cfg.id else "normal", 30, 96)
		sel.disabled = Save.ship == cfg.id
		sel.pressed.connect(func():
			Save.ship = cfg.id
			Save.save_game()
			go_hangar(_hangar_i))
		v.add_child(sel)
	else:
		var row := UI.hbox()
		v.add_child(row)
		var test := UI.button("TEST FLY (AD)", "ad", 22, 96)
		test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_reward_button(test)
		test.pressed.connect(func(): Ads.show_rewarded(func(): start_run(true, cfg.id)))
		row.add_child(test)
		var buy := UI.button("BUY  %s" % UI.fmt(cfg.price), "primary", 26, 96)
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = Save.shards < cfg.price
		buy.pressed.connect(func():
			if Save.buy_ship(cfg.id):
				_hangar_bought = true
				Audio.play("buy")
				go_hangar(_hangar_i))
		row.add_child(buy)
		if Save.shards < cfg.price:
			v.add_child(UI.label("Collect %s more shards to buy" % UI.fmt(cfg.price - Save.shards), 20, "body", UI.DIM))


## What the player can afford right now, to point them at the Hangar:
## the cheapest upgrade of the selected craft, else a craft they can buy.
## {text, ship} or {} when nothing is affordable.
func _upgrade_hint() -> Dictionary:
	var lv := Save.levels(Save.ship)
	var best := -1
	for k in 4:
		var c := Rules.upgrade_cost(lv[k])
		if c >= 0 and c <= Save.shards and (best < 0 or c < Rules.upgrade_cost(lv[best])):
			best = k
	if best >= 0:
		return {"text": "%s  LV %d  for %s shards" % [Rules.STAT_NAMES[best], lv[best] + 1, UI.fmt(Rules.upgrade_cost(lv[best]))],
			"title": "UPGRADE READY", "ship": Ships.index_of(Save.ship)}
	for i in Ships.LIST.size():
		var cfg: Dictionary = Ships.LIST[i]
		if not Save.owned.has(cfg.id) and cfg.price <= Save.shards:
			return {"text": "%s  for %s shards" % [cfg.name, UI.fmt(cfg.price)], "title": "NEW CRAFT READY", "ship": i}
	return {}


## Can this craft be upgraded or bought with the shards the player has?
func _ship_affordable(i: int) -> bool:
	var cfg: Dictionary = Ships.LIST[i]
	if not Save.owned.has(cfg.id):
		return cfg.price <= Save.shards
	for l in Save.levels(cfg.id):
		var c := Rules.upgrade_cost(l)
		if c >= 0 and c <= Save.shards:
			return true
	return false


## A small pulsing gold dot on a button's top-right corner.
func _badge(b: Control) -> void:
	var d := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UI.GOLD
	sb.set_corner_radius_all(10)
	sb.border_color = Color("#3a1206")
	sb.set_border_width_all(2)
	d.add_theme_stylebox_override("panel", sb)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.size = Vector2(20, 20)
	d.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	d.position = Vector2(-26, 6)
	d.pivot_offset = Vector2(10, 10)
	b.add_child(d)
	var tw := d.create_tween().set_loops()
	tw.tween_property(d, "scale", Vector2(1.35, 1.35), 0.45)
	tw.tween_property(d, "scale", Vector2.ONE, 0.45)


func _lowest_stat(id: String) -> int:
	var lv := Save.levels(id)
	var best := -1
	for k in 4:
		if lv[k] < Rules.MAX_LEVEL and (best < 0 or lv[k] < lv[best]):
			best = k
	return best


# ------------------------------------------------------------------ worlds

## Fly in another world: its scenery is built and its shaders compiled behind a
## loading cover (so the first flight there never stutters), then [param after] runs.
func switch_world(id: String, after: Callable) -> void:
	Save.world = id
	if not Save.worlds_announced.has(id):
		Save.worlds_announced.append(id)
	Save.save_game()
	var cover := ColorRect.new()
	cover.color = Color("#07060c")
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	cl.add_child(cover)
	var w: Dictionary = Rules.WORLDS[Rules.world_index(id)]
	var ll := UI.label("CHAPTER %d\n%s" % [Rules.world_index(id) + 1, w.name], 44, "title", UI.GOLD)
	ll.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ll.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ll.grow_vertical = Control.GROW_DIRECTION_BOTH
	cover.add_child(ll)
	await get_tree().process_frame
	await get_tree().process_frame
	run.set_world(id)
	await run.warm_up()
	after.call()
	cl.queue_free()


func go_worlds() -> void:
	run.show_mode("menu")
	Ads.show_banner()
	_clear()
	_shade(0.55, 0.85)
	var v := _frame(50, 130)
	var top := UI.hbox()
	v.add_child(top)
	var back := UI.button("BACK", "normal", 22, 64)
	back.custom_minimum_size.x = 150
	back.pressed.connect(go_menu)
	top.add_child(back)
	var t := UI.label("WORLDS OF VEYRA", 30, "title", UI.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UI.spacer())
	v.add_child(UI.label("Shards collected so far: %s" % UI.fmt(Save.total), 22, "body", UI.DIM))
	for i in Rules.WORLDS.size():
		var w: Dictionary = Rules.WORLDS[i]
		var open := Rules.world_unlocked(i, Save.total, Save.worlds_done)
		var p := UI.panel(UI.GLASS, UI.GOLD if Save.world == w.id else Color(1, 1, 1, 0.18))
		v.add_child(p)
		var row := UI.hbox()
		p.add_child(row)
		var col := UI.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(UI.label("CHAPTER %d" % (i + 1), 16, "head", UI.DIM, HORIZONTAL_ALIGNMENT_LEFT))
		col.add_child(UI.label(w.name, 28, "head", UI.TEXT if open else UI.DIM, HORIZONTAL_ALIGNMENT_LEFT))
		var info := ""
		if Save.worlds_done.has(w.id):
			info = "Dawn Gate opened"
		elif open:
			info = "Reach the Dawn Gate at %s m" % UI.fmt(w.goal)
		else:
			var prev: Dictionary = Rules.WORLDS[i - 1]
			var need: Array = []
			if Save.total < w.need:
				need.append("%s shards in total" % UI.fmt(w.need))
			if not Save.worlds_done.has(prev.id):
				need.append("the %s Dawn Gate" % prev.name.capitalize())
			info = "To unlock: " + " and ".join(need)
		col.add_child(UI.wrap(info, 20, "body", UI.DIM, HORIZONTAL_ALIGNMENT_LEFT))
		if open and w.ready:
			var b := UI.button("PLAYING" if Save.world == w.id else "PLAY", "primary" if Save.world != w.id else "normal", 22, 70)
			b.custom_minimum_size.x = 150
			b.disabled = Save.world == w.id
			b.pressed.connect(func(): switch_world(w.id, go_worlds))
			row.add_child(b)
		elif open:
			row.add_child(UI.label("DOWNLOAD\nSOON", 18, "head", UI.CYAN))
		else:
			row.add_child(UI.label("LOCKED", 20, "head", UI.DIM))


# ------------------------------------------------------------------ the run

func start_run(test := false, ship := "", practise := false) -> void:
	_hangar_bought = false
	Ads.show_banner(true)  # small banner along the top edge while flying (over the sky, away from the buttons)
	if ship != "" and ship != Save.ship:
		_restore_ship = Save.ship
		run.set_ship(ship)
	elif run.ship_id != Save.ship:
		run.set_ship(Save.ship)
	_score_doubled = false
	_banked = false
	_victory = ""
	Audio.duck(false)  # never fly on with music or drawing left paused by an ad
	run.start(test, practise)
	Audio.music("run")
	_build_hud()
	if practise:
		var tag := UI.label("PRACTICE: no sunset, crashes don't end it", 18, "head", UI.CYAN)
		tag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
		tag.position.y = 300
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(tag)


func _build_hud() -> void:
	_clear()
	var top := MarginContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for k in ["left", "right"]:
		top.add_theme_constant_override("margin_" + k, 24)
	top.add_theme_constant_override("margin_top", 40 if Save.no_ads else _banner_room())
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(top)
	var tv := UI.vbox(8)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tv)
	var row := UI.hbox(12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(row)
	var pause := UI.button("II", "normal", 24, 64)
	pause.custom_minimum_size.x = 64
	pause.pressed.connect(_pause)
	row.add_child(pause)
	hud.pause = pause
	var sunv := UI.vbox(2)
	sunv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sunv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sunv)
	hud.sun_label = UI.label("SUNLIGHT", 16, "head", Color("#ffe2b8"), HORIZONTAL_ALIGNMENT_LEFT)
	sunv.add_child(hud.sun_label)
	hud.sun = UI.meter(UI.GOLD, 20)
	sunv.add_child(hud.sun)
	hud.hull = UI.label("", 16, "head", UI.CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	sunv.add_child(hud.hull)
	var shv := UI.vbox(0)
	shv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shv.custom_minimum_size.x = 120
	row.add_child(shv)
	shv.add_child(UI.label("SHARDS", 16, "head", UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT))
	hud.shards = UI.label("0", 34, "head", UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	shv.add_child(hud.shards)
	hud.dist = UI.label("0 m", 46, "title", UI.TEXT)
	hud.dist.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hud.dist.add_theme_constant_override("outline_size", 6)
	tv.add_child(hud.dist)
	hud.gate = UI.label("", 18, "head", Color("#ffe2b8"))
	tv.add_child(hud.gate)
	# middle: skim / smash popups
	hud.pop = UI.label("", 38, "title", UI.CYAN)
	hud.pop.set_anchors_preset(Control.PRESET_CENTER)
	hud.pop.position.y -= 200
	hud.pop.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hud.pop.add_theme_constant_override("outline_size", 8)
	screen.add_child(hud.pop)
	hud.pop.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hud.pop.offset_top = 470 + (0 if Save.no_ads else _banner_room() - 40)
	hud.pop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# radio line from Captain Ora
	var rp := UI.panel(Color(0.02, 0.05, 0.08, 0.8), Color(0.56, 0.97, 1.0, 0.6))
	rp.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	rp.offset_top = 230 + (0 if Save.no_ads else _banner_room() - 40)
	rp.custom_minimum_size.x = 620
	rp.offset_left = -310
	rp.offset_right = 310
	rp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rp.modulate.a = 0.0
	screen.add_child(rp)
	hud.radio = rp
	hud.radio_text = UI.wrap("", 22, "body", UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	rp.add_child(hud.radio_text)
	# drone warning tint
	var tint := ColorRect.new()
	tint.color = Color(1, 0, 0.1, 0.0)
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(tint)
	hud.tint = tint
	# bottom buttons: FLARE left, FIRE right (steer by dragging anywhere else)
	var flare := _round_button("FLARE", UI.GOLD)
	flare.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	flare.offset_left = 30
	flare.offset_top = -370
	flare.offset_right = 30 + 175
	flare.offset_bottom = -195
	flare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(flare)
	hud.flare = flare
	var fire := _round_button("FIRE", Color("#ff6a5a"))
	fire.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	fire.offset_left = -30 - 175
	fire.offset_top = -370
	fire.offset_right = -30
	fire.offset_bottom = -195
	fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(fire)
	hud.fire = fire
	hud.flare_m = UI.meter(UI.GOLD, 10)
	flare.add_child(hud.flare_m)
	hud.flare_m.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hud.flare_m.offset_left = 30
	hud.flare_m.offset_right = -30
	hud.flare_m.offset_top = -38
	hud.flare_m.offset_bottom = -26
	hud.heat_m = UI.meter(Color("#ff6a5a"), 10)
	fire.add_child(hud.heat_m)
	hud.heat_m.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hud.heat_m.offset_left = 30
	hud.heat_m.offset_right = -30
	hud.heat_m.offset_top = -38
	hud.heat_m.offset_bottom = -26
	# test builds: frame numbers, so a screenshot shows what is slow on a phone
	if not _store_look():
		hud.dbg = UI.label("", 16, "body", Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
		hud.dbg.position = Vector2(24, 175 + (0 if Save.no_ads else _banner_room() - 40))
		hud.dbg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		hud.dbg.add_theme_constant_override("outline_size", 4)
		screen.add_child(hud.dbg)
	hud.hint = UI.label(("TILT TO STEER" if Save.tilt else "DRAG TO STEER") + "  |  SWIPE UP TO HOP", 22, "head", Color(1, 1, 1, 0.9))
	hud.hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hud.hint.offset_top = -560
	hud.hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	screen.add_child(hud.hint)
	_pop_tw = null
	# guided first flight
	var tut := Control.new()
	tut.set_anchors_preset(Control.PRESET_FULL_RECT)
	tut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(tut)
	hud.tut = tut
	hud.tut_step = -1
	if run.tutorial:
		hud.hint.visible = false
		_tut_step(0)


## Steps of the guided first flight: steer, hop, fire, flare.
const TUT := [
	["lr", "STEER", "center"],
	["up", "FLICK UP TO SKY HOP", "center"],
	["down", "HOLD FIRE TO SHOOT", "fire"],
	["down", "WALL AHEAD! TAP FLARE TO SMASH IT", "flare"],
]
var _tut_min_x := 0.0
var _tut_max_x := 0.0


func _tut_step(i: int) -> void:
	var tut: Control = hud.tut
	for c in tut.get_children():
		c.queue_free()
	hud.tut_step = i
	if i >= TUT.size():
		var done := UI.wrap("FLARE DASH: charge it in the golden Sunbeam lanes and with shards, then smash through Prism walls.\nYOU'RE READY, SUNRUNNER!", 24, "head", UI.GOLD)
		done.custom_minimum_size.x = 600
		done.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		done.grow_horizontal = Control.GROW_DIRECTION_BOTH
		done.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		done.add_theme_constant_override("outline_size", 8)
		tut.add_child(done)
		Audio.play("gate", -8.0)
		run.end_tutorial()
		get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(done): done.queue_free())
		return
	var st: Array = TUT[i]
	if st[0] == "down" and st[2] == "flare":
		run.tutorial_wall()
	var box := UI.vbox(6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tut.add_child(box)
	var pill := UI.panel(Color(0.02, 0.03, 0.08, 0.78), Color(1, 1, 1, 0.25))
	var text: String = st[1]
	if text == "STEER":
		text = "TILT YOUR PHONE LEFT AND RIGHT" if Save.tilt else "SLIDE LEFT AND RIGHT TO STEER"
	var l := UI.label(text, 26, "head", UI.TEXT)
	pill.add_child(l)
	var arrow := TutArrow.new(st[0], UI.GOLD if st[2] == "flare" else (Color("#ff6a5a") if st[2] == "fire" else UI.CYAN))
	if st[2] == "center":
		box.add_child(pill)
		box.add_child(arrow)
		box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		box.grow_horizontal = Control.GROW_DIRECTION_BOTH
		box.grow_vertical = Control.GROW_DIRECTION_BOTH
		box.position.y += 120
	else:
		var b: Control = hud[st[2]]
		l.add_theme_font_size_override("font_size", 22)
		box.add_child(pill)
		var r := b.get_global_rect()
		var w := 400.0
		var x := clampf(r.get_center().x - w / 2.0, 10, get_viewport().get_visible_rect().size.x - w - 10)
		box.size = Vector2(w, 0)
		box.position = Vector2(x, r.position.y - 210)
		# chevrons right above the button
		arrow.custom_minimum_size = Vector2(120, 110)
		arrow.size = arrow.custom_minimum_size
		arrow.position = Vector2(r.get_center().x - 60, r.position.y - 125)
		tut.add_child(arrow)
	_tut_min_x = 0.0
	_tut_max_x = 0.0


func _tut_update() -> void:
	if not run.tutorial or hud.tut_step < 0:
		return
	match hud.tut_step:
		0:
			_tut_min_x = minf(_tut_min_x, run._target_x)
			_tut_max_x = maxf(_tut_max_x, run._target_x)
			if _tut_min_x < -4.0 and _tut_max_x > 4.0:
				_tut_step(1)
		1:
			if run.hops > 0:
				_tut_step(2)
		2:
			if run.shots_fired >= 6:
				_tut_step(3)
		3:
			if run.smashes > 0:
				_tut_step(4)


## Screen units to leave free at the top for a 50 dp banner (plus a gap).
func _banner_room() -> int:
	var px := 50.0 * DisplayServer.screen_get_scale() if OS.get_name() != "Android" else 50.0 * DisplayServer.screen_get_dpi() / 160.0
	var k := get_viewport().get_visible_rect().size.y / float(DisplayServer.window_get_size().y)
	return int(px * k) + 50


func _round_button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.font("head"))
	b.add_theme_font_size_override("font_size", 22)
	var n := UI.box(Color(0.03, 0.03, 0.08, 0.55), col, 95, 4)
	n.corner_detail = 12
	var pr := UI.box(Color(col.r, col.g, col.b, 0.45), col, 95, 5)
	pr.corner_detail = 12
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("hover_pressed", pr)
	b.add_theme_stylebox_override("disabled", n)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, col)
	return b


## Test builds only: flies for ~30 s and switches one graphics feature off at a time
## (never kept off), measuring fps for each, so a phone screenshot shows which
## part of the picture costs the most on that phone.
func perf_test() -> void:
	start_run()
	run.base_d = 0.0
	var w: World = run.world
	var vp := get_viewport()
	var scale0 := vp.scaling_3d_scale
	var steps := [
		["everything on", func(on): pass],
		["no glow", func(on): w._env.glow_enabled = on],
		["no shadows", func(on): w._sun.shadow_enabled = on],
		["no fog", func(on): w._env.fog_enabled = on],
		["no colour grade", func(on): w._env.adjustment_enabled = on],
		["half resolution", func(on): vp.scaling_3d_scale = scale0 if on else scale0 * 0.5],
		["no scenery", func(on):
			for c in w._chunks.values():
				for k in c.get_children():
					k.visible = on],
		["no sky (flat colour)", func(on): w._env.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR],
	]
	var res: Array = []
	for st in steps:
		st[1].call(false)
		var t0 := Time.get_ticks_msec()
		var frames := 0
		while Time.get_ticks_msec() - t0 < 4500:
			run._invuln = 99.0
			run.hull = maxi(run.hull, 1)
			run.sun = 1.0
			await get_tree().process_frame
			if run.state != "play":
				break
			if Time.get_ticks_msec() - t0 > 1500:  # skip the switch moment (a shader may recompile)
				frames += 1
		var secs := (Time.get_ticks_msec() - t0 - 1500) / 1000.0
		res.append("%s: %d fps" % [st[0], int(frames / maxf(secs, 0.1))])
		st[1].call(true)
		if run.state != "play":
			break
	run.reason = "quit"
	run.finish()
	_clear()
	_shade(0.4, 0.9)
	var v := _frame(80, 140)
	v.add_child(UI.label("SPEED TEST", 40, "title", UI.GOLD))
	v.add_child(UI.label("%s  |  %dx%d  |  %s" % [Rules.WORLDS[Rules.world_index(Save.world)].name, get_window().size.x, get_window().size.y,
		["LOW", "MED", "HIGH"][run.gfx_level()]], 20, "body", UI.DIM))
	var p := UI.panel()
	v.add_child(p)
	var pv := UI.vbox(8)
	p.add_child(pv)
	for r in res:
		pv.add_child(UI.label(r, 26, "head", UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(UI.wrap("Please send a screenshot of this screen.", 22, "body", UI.CYAN))
	var b := UI.button("MENU", "primary", 28, 90)
	b.pressed.connect(go_menu)
	v.add_child(b)


## Test builds: slow frames over the last 10 s (a hitch = a frame over 34 ms).
var _hitches := 0
var _worst_ms := 0.0
var _hitch_t := 0.0


## Test builds: a note of the run in progress, rewritten every 2 s while flying and
## cleared when the run ends normally. If the game is killed (crash), the note is
## still there at the next start and the menu shows it, so the tester can screenshot it.
const TRACE := "user://last_run.txt"
var _trace_t := 0.0
var _last_crash := ""


## Test builds: the engine's own log of the session that died (Godot keeps the last
## few in user://logs). Its last error lines usually name what went wrong.
func _last_log_errors() -> String:
	var d := DirAccess.open("user://logs")
	if d == null:
		return ""
	var files := Array(d.get_files()).filter(func(f): return f.ends_with(".log") and f != "godot.log")
	if files.is_empty():
		return ""
	files.sort()
	var text := FileAccess.get_file_as_string("user://logs/" + files[-1])
	var keep: Array = []
	for line in text.split("\n"):
		var l := line.strip_edges()
		if l.contains("ERROR") or l.contains("rror:") or l.contains("signal") or l.contains("crash") or l.contains("Out of memory") or l.contains("GL_"):
			keep.append(l.substr(0, 140))
	if keep.is_empty():
		return "\n(engine log: no errors; last line: %s)" % text.strip_edges().get_slice("\n", text.strip_edges().count("\n")).substr(0, 140)
	return "\nENGINE LOG:\n" + "\n".join(keep.slice(maxi(0, keep.size() - 5)))


func _trace(delta: float) -> void:
	_trace_t += delta
	if _trace_t < 2.0:
		return
	_trace_t = 0.0
	var f := FileAccess.open(TRACE, FileAccess.WRITE)
	if f:
		f.store_string("%s %d m | %d fps | 3d %d%% | %s | %s" % [Rules.WORLDS[Rules.world_index(Save.world)].name, int(run.dist),
			Engine.get_frames_per_second(), int(run.res_factor * 100), ["LOW", "MED", "HIGH"][run.gfx_level()],
			Time.get_datetime_string_from_system()])


## Test builds: what the game was doing, kept until the next screen (see TRACE).
func trace_note(what: String) -> void:
	var f := FileAccess.open(TRACE, FileAccess.WRITE)
	if f:
		f.store_string("%s | %s" % [what, Time.get_datetime_string_from_system()])


func _trace_clear() -> void:
	if FileAccess.file_exists(TRACE):
		DirAccess.remove_absolute(TRACE)


## Reward-video buttons stay greyed with "AD LOADING" until a video is ready, and
## switch on by themselves once it loads (they used to stay grey until the screen
## was opened again).
func _reward_button(b: Button) -> void:
	b.set_meta("label", b.text)
	b.add_to_group("reward_btn")
	_refresh_reward(b)


func _refresh_reward(b: Button) -> void:
	var ok := Ads.rewarded_ready()
	b.disabled = not ok
	b.text = b.get_meta("label") if ok else "%s  -  AD LOADING..." % b.get_meta("label").replace(" (AD)", "").replace("  (AD)", "").replace("  (WATCH AD)", "")


var _reward_t := 0.0


func _process(_delta: float) -> void:
	_reward_t += _delta
	if _reward_t > 0.5:
		_reward_t = 0.0
		for b in get_tree().get_nodes_in_group("reward_btn"):
			_refresh_reward(b)
	if run.state == "play" and not get_tree().paused and run.mode == "play":
		_trace(_delta)
	if run.state == "play" and not get_tree().paused:
		var ms := _delta * 1000.0
		if ms > 34.0:
			_hitches += 1
		_worst_ms = maxf(_worst_ms, ms)
		_hitch_t += _delta
		if _hitch_t > 10.0:
			_hitch_t = 0.0
			_hitches = 0
			_worst_ms = 0.0
	if hud.is_empty() or run.mode != "play":
		return
	hud.sun.value = run.sun
	var low := run.sun < 0.22
	var blink := low and int(Time.get_ticks_msec() / 250) % 2 == 0
	hud.sun_label.text = "SUNSET!" if low else ("SUNLIGHT  -  DRONE DRINKING YOUR LIGHT" if run.drained else ("SUNLIGHT  +  SUNBEAM" if run.in_beam else "SUNLIGHT"))
	hud.sun.modulate = Color(1, 0.4, 0.4) if blink else Color.WHITE
	hud.hull.text = "SHIELD %d/%d" % [run.hull, run.hull_max] if run.hull_max > 0 else ""
	hud.shards.text = UI.fmt(run.run_shards)
	hud.dist.text = "%s m" % UI.fmt(int(run.dist))
	var to_gate := int(run.next_gate - run.dist)
	hud.gate.text = "DAWN GATE IN %s m" % UI.fmt(to_gate) if to_gate < 1200 else ""
	hud.flare_m.value = run.flare if run.flare_t <= 0.0 else run.flare_t / Rules.FLARE_TIME
	hud.flare.modulate = Color(1.3, 1.2, 1.0) if run.flare >= 1.0 and int(Time.get_ticks_msec() / 300) % 2 == 0 else (Color.WHITE if run.flare >= 1.0 or run.flare_t > 0.0 else Color(1, 1, 1, 0.55))
	hud.heat_m.value = run.heat
	hud.fire.text = "HOT" if run.overheated else "FIRE"
	hud.flare.text = "DASH!" if run.flare_t > 0.0 else ("FLARE\nREADY" if run.flare >= 1.0 else "FLARE\n%d%%" % int(run.flare * 100))
	if run.flare_t > 0.0:
		hud.tint.color = Color(1, 0.75, 0.2, 0.07)
	else:
		hud.tint.color = Color(1, 0, 0.1, 0.12 if run.drained else (0.1 if blink else 0.0))
	hud.hint.visible = run.dist < 90 and Save.tutorial_done and run.base_d == 0.0
	_tut_update()
	if hud.has("dbg") and Engine.get_process_frames() % 20 == 0:
		var rid := get_viewport().get_viewport_rid()
		hud.dbg.text = "fps %d | code %.1f ms | draw %.1f ms | gpu %.1f ms | draws %d | %s %dx%d 3d %d%%" % [
			Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(rid),
			RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			["LOW", "MED", "HIGH"][run.gfx_level()], get_window().size.x, get_window().size.y, int(run.res_factor * 100)] + \
			"\nslow frames %d | worst %d ms (last 10 s) | music %s" % [_hitches, int(_worst_ms), Audio.music_state()]
	run.steer_block = [hud.flare.get_global_rect().grow(16), hud.fire.get_global_rect().grow(16), hud.pause.get_global_rect()]


var _pop_tw: Tween
var _fire_finger := -1


## FIRE and FLARE are read straight from touches, so they work with a second finger
## while the first one steers (Godot's buttons only see the first finger).
func _input(e: InputEvent) -> void:
	if not hud.has("fire") or run.mode != "play" or run.state != "play":
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if hud.fire.get_global_rect().grow(16).has_point(e.position):
				_fire_finger = e.index
				run.fire_held = true
				hud.fire.button_pressed = true
			elif hud.flare.get_global_rect().grow(16).has_point(e.position):
				if not run.use_flare():
					_on_popup("FLY GOLDEN LANES TO CHARGE", UI.GOLD)
				hud.flare.button_pressed = true
				get_tree().create_timer(0.15).timeout.connect(func(): if hud.has("flare"): hud.flare.button_pressed = false)
		elif e.index == _fire_finger:
			_fire_finger = -1
			run.fire_held = false
			hud.fire.button_pressed = false


func _on_popup(text: String, col: Color) -> void:
	if not hud.has("pop"):
		return
	var p: Label = hud.pop
	p.text = text
	p.add_theme_font_size_override("font_size", 38 if text.length() <= 14 else 28)
	p.add_theme_color_override("font_color", col)
	p.modulate.a = 1.0
	p.scale = Vector2.ONE
	if _pop_tw:
		_pop_tw.kill()
	_pop_tw = create_tween()
	_pop_tw.tween_interval(0.8)
	_pop_tw.tween_property(p, "modulate:a", 0.0, 0.4)


func _on_radio(text: String) -> void:
	if not hud.has("radio"):
		return
	hud.radio_text.text = text
	if _radio_tw:
		_radio_tw.kill()
	_radio_tw = create_tween()
	_radio_tw.tween_property(hud.radio, "modulate:a", 1.0, 0.25)
	_radio_tw.tween_interval(4.5)
	_radio_tw.tween_property(hud.radio, "modulate:a", 0.0, 0.5)


var _victory := ""  # world whose Dawn Gate was opened for the first time this run


func _on_gate(first: bool) -> void:
	_on_popup("DAWN GATE  +50", UI.GOLD)
	if not first:
		return
	_victory = Save.world
	# big moment mid-flight: chapter complete banner with gold sparks
	var i := Rules.world_index(Save.world)
	var w: Dictionary = Rules.WORLDS[i]
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.position.y = 520
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(box)
	for l in [UI.label("CHAPTER %d COMPLETE" % (i + 1), 40, "title", UI.GOLD), UI.label("%s of Haven relit" % w.district, 26, "head", UI.TEXT)]:
		l.add_theme_color_override("font_outline_color", Color("#3a1206"))
		l.add_theme_constant_override("outline_size", 10)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	_sparks(screen, Vector2(360, 560))
	box.modulate.a = 0.0
	box.scale = Vector2(0.7, 0.7)
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_property(box, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(box, "modulate:a", 0.0, 0.5)
	tw.tween_callback(box.queue_free)


## Burst of gold sparks for victories.
func _sparks(parent: Control, at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.amount = 90
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 1.8
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 180.0
	p.initial_velocity_max = 520.0
	p.gravity = Vector2(0, 420)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	var g := Gradient.new()
	g.set_color(0, Color("#fff2b0"))
	g.set_color(1, Color(1.0, 0.55, 0.15, 0.0))
	p.color_ramp = g
	parent.add_child(p)
	p.emitting = true
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)


func _pause() -> void:
	if run.state != "play":
		return
	get_tree().paused = true
	run.process_mode = Node.PROCESS_MODE_PAUSABLE
	Audio.engine(0)
	var ov := _overlay()
	var v: VBoxContainer = ov.get_meta("box")
	v.add_child(UI.label("PAUSED", 44, "title", UI.GOLD))
	var res := UI.button("RESUME", "primary", 30, 96)
	res.pressed.connect(func():
		get_tree().paused = false
		ov.queue_free())
	v.add_child(res)
	var quit := UI.button("END PRACTICE" if run.practice else "END RUN", "normal", 24, 80)
	quit.pressed.connect(func():
		get_tree().paused = false
		ov.queue_free()
		run.reason = "quit"
		run.finish()
		if run.practice:
			_practice_done()
		else:
			go_score())
	v.add_child(quit)


## Draws every screen once behind the loading cover. The first time a screen is drawn,
## its text has to be turned into font images and its panel shaders compiled; doing it
## mid-game (e.g. the first PAUSE) showed up as a stutter.
func _warm_up_ui() -> void:
	for f in [go_menu, go_hangar, go_worlds, _build_hud]:
		f.call()
		await get_tree().process_frame
	# pause and continue panels, with all their text sizes
	var ov := _overlay()
	var v: VBoxContainer = ov.get_meta("box")
	v.add_child(UI.label("PAUSED", 44, "title", UI.GOLD))
	v.add_child(UI.button("RESUME", "primary", 30, 96))
	v.add_child(UI.button("END RUN", "normal", 24, 80))
	v.add_child(UI.label("THE SUN HAS SET HULL BREACHED", 34, "title", UI.RED))
	v.add_child(UI.label("0123456789 m | shards", 26, "bold"))
	v.add_child(UI.button("CONTINUE - SUN +15 s (AD) AD LOADING...", "ad", 24, 100))
	v.add_child(UI.label("RUN COMPLETE NEW BEST! DISTANCE 0123456789", 40, "title", UI.GOLD))
	v.add_child(UI.label("0123456789 m", 60, "title"))
	v.add_child(UI.label("WALL! TAP FLARE SKY HOP WINGTIP SKIM x0123456789 OVER THE TOP GLOAM DOWN +", 38, "title", UI.CYAN))
	v.add_child(UI.label("FLARE READY USE FLARE NEXT TIME FLY GOLDEN LANES TO CHARGE PRISM SMASHED", 28, "title", UI.CYAN))
	for k in 3:
		await get_tree().process_frame
	ov.queue_free()
	hud = {}


func _overlay() -> Control:
	var ov := ColorRect.new()
	ov.color = Color(0, 0, 0.04, 0.6)
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.add_child(ov)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.add_child(c)
	var p := UI.panel()
	p.custom_minimum_size.x = 560
	c.add_child(p)
	var v := UI.vbox(18)
	p.add_child(v)
	ov.set_meta("box", v)
	return ov


# ------------------------------------------------------------------ continue + score

func _on_ended(why: String) -> void:
	if not run.continued:
		_offer_continue(why)
	else:
		await get_tree().create_timer(1.0).timeout
		go_score()


func _offer_continue(why: String) -> void:
	var ov := _overlay()
	var v: VBoxContainer = ov.get_meta("box")
	v.add_child(UI.label("THE SUN HAS SET" if why == "sunset" else "HULL BREACHED", 34, "title", UI.RED))
	v.add_child(UI.label("%s m  |  %s shards" % [UI.fmt(int(run.dist)), UI.fmt(run.run_shards)], 26, "bold"))
	var b := UI.button("CONTINUE  -  SUN +15 s  (AD)", "ad", 24, 100)
	v.add_child(b)
	if not Ads.rewarded_ready():
		b.disabled = true
		b.text = "AD LOADING..."
		var poll := Timer.new()
		poll.wait_time = 0.3
		poll.autostart = true
		poll.timeout.connect(func():
			if Ads.rewarded_ready():
				b.disabled = false
				b.text = "CONTINUE  -  SUN +15 s  (AD)"
				poll.queue_free())
		b.add_child(poll)
	var m := UI.meter(UI.CYAN, 8)
	m.value = 1.0
	v.add_child(m)
	var no := UI.button("NO THANKS", "normal", 22, 70)
	v.add_child(no)
	var tw := create_tween()
	tw.tween_property(m, "value", 0.0, 5.0)
	var done := func():
		if is_instance_valid(ov):
			ov.queue_free()
			go_score()
	tw.tween_callback(done)
	no.pressed.connect(func():
		tw.kill()
		done.call())
	b.pressed.connect(func():
		tw.kill()
		Ads.show_rewarded(func():
			if is_instance_valid(ov):
				ov.queue_free()
			run.continue_run()
			Audio.music("run")
			, func():
				if is_instance_valid(ov) and run.state != "play":
					ov.queue_free()
					go_score()))


func _bank() -> void:
	if _banked:
		return
	_banked = true
	Save.add_shards(run.run_shards)
	Save.best = maxi(Save.best, int(run.dist))
	Save.runs += 1
	Save.save_game()


var _new_best := false


## End of a practice flight: a short summary, nothing banked.
func _practice_done() -> void:
	_trace_clear()
	run.show_mode("showcase")
	Audio.music("menu")
	Ads.show_banner()
	_clear()
	_shade(0.2, 0.9)
	var v := _frame(120, 160)
	v.add_child(UI.label("PRACTICE DONE", 40, "title", UI.GOLD))
	v.add_child(UI.spacer(0, true))
	var p := UI.panel()
	v.add_child(p)
	var pv := UI.vbox(10)
	p.add_child(pv)
	for row in [["Distance", "%s m" % UI.fmt(int(run.dist))], ["Crashes", str(run.practice_crashes)], ["Gloam drones down", str(run.kills)],
			["Wingtip skims", str(run.skims)], ["Prism walls smashed", str(run.smashes)], ["Sky Hops", str(run.hops)]]:
		var h := UI.hbox()
		var a := UI.label(row[0], 24, "body", UI.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(UI.label(row[1], 26, "bold", UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
		pv.add_child(h)
	v.add_child(UI.wrap("Practice shards are not kept. Fly for real to light up Haven.", 20, "body", UI.DIM))
	var again := UI.button("PRACTISE AGAIN", "normal", 28, 90)
	again.pressed.connect(func(): start_run(false, "", true))
	v.add_child(again)
	var fly := UI.button("FLY FOR REAL", "primary", 32, 100)
	fly.pressed.connect(func(): start_run())
	v.add_child(fly)
	var menu := UI.button("MENU", "normal", 24, 76)
	menu.pressed.connect(go_menu)
	v.add_child(menu)


func go_score() -> void:
	trace_note("on the score screen after %s %d m" % [Rules.WORLDS[Rules.world_index(Save.world)].name, int(run.dist)])
	if not _banked:
		_new_best = int(run.dist) > Save.best and run.dist > 50
	var new_best := _new_best
	var first_bank := not _banked
	_bank()
	if first_bank and not run.test_fly:
		# Google's own star-rating card, only at happy moments (new best or a Dawn
		# Gate), after a few runs and not too often; Google also limits how often it shows.
		if (new_best or _victory != "") and Save.runs >= 5 and Save.runs - Save.review_run >= 8:
			Save.review_run = Save.runs
			Save.save_game()
			get_tree().create_timer(1.5).timeout.connect(Ads.request_review)
		# after the second flight, ask once if the game may send reminders
		if Save.runs >= 2 and not Save.notif_asked:
			Save.notif_asked = true
			Save.save_game()
			Ads.request_notification_permission()
	run.finish()
	run.show_mode("showcase")
	Audio.music("menu")
	Ads.show_banner()
	_clear()
	_shade(0.1, 0.92)
	var v := _frame(70, 140)
	var title := "RUN COMPLETE"
	if _victory != "":
		title = "VICTORY"
	else:
		match run.reason:
			"sunset":
				title = "THE SUN HAS SET"
			"crash":
				title = "HULL BREACHED"
	var tl := UI.label(title, 40, "title", UI.GOLD)
	tl.add_theme_color_override("font_outline_color", Color("#3a1206"))
	tl.add_theme_constant_override("outline_size", 10)
	v.add_child(tl)
	if _victory != "":
		var vi := Rules.world_index(_victory)
		var vw: Dictionary = Rules.WORLDS[vi]
		v.add_child(UI.label("CHAPTER %d COMPLETE: %s" % [vi + 1, vw.name], 24, "head", UI.TEXT))
		_sparks(screen, Vector2(360, 150))
	if run.test_fly:
		v.add_child(UI.label("TEST FLIGHT: %s" % Ships.LIST[Ships.index_of(run.ship_id)].name, 22, "head", UI.CYAN))
	v.add_child(UI.spacer(0, true))
	var p := UI.panel()
	v.add_child(p)
	var pv := UI.vbox(10)
	p.add_child(pv)
	pv.add_child(UI.label("DISTANCE", 20, "head", UI.DIM))
	pv.add_child(UI.label("%s m" % UI.fmt(int(run.dist)), 60, "title"))
	if new_best:
		pv.add_child(UI.label("NEW BEST!", 28, "head", UI.GOLD))
	else:
		pv.add_child(UI.label("BEST  %s m" % UI.fmt(Save.best), 22, "body", UI.DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	pv.add_child(grid)
	for row in [["Sun shards", UI.fmt(run.run_shards * (2 if _score_doubled else 1))], ["Gloam drones down", str(run.kills)],
			["Wingtip skims", str(run.skims)], ["Dawn Gates", str(run.gates)]]:
		var a := UI.label(row[0], 24, "body", UI.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(a)
		grid.add_child(UI.label(row[1], 26, "bold", UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
	if _victory != "":
		pv.add_child(UI.label("%s relit!" % Rules.WORLDS[Rules.world_index(_victory)].district, 26, "head", UI.GOLD))
	pv.add_child(UI.label("Haven restored: %d%%" % Rules.haven_percent(Save.total, Save.worlds_done), 22, "head", Color("#ffe2b8")))
	# a world that just opened: say so, with a button straight there
	var unlock_card := false
	for i in Rules.WORLDS.size():
		var nw: Dictionary = Rules.WORLDS[i]
		if nw.ready and not Save.worlds_announced.has(nw.id) and Rules.world_unlocked(i, Save.total, Save.worlds_done):
			Save.worlds_announced.append(nw.id)
			Save.save_game()
			Audio.play("buy")
			var np := UI.panel(UI.GLASS, UI.CYAN)
			v.add_child(np)
			var nv := UI.vbox(8)
			np.add_child(nv)
			nv.add_child(UI.label("NEW WORLD UNLOCKED", 22, "head", UI.CYAN))
			nv.add_child(UI.label("CHAPTER %d: %s" % [i + 1, nw.name], 30, "title", UI.TEXT))
			nv.add_child(UI.wrap("Haven can only be whole again when The Sunwell relights the Heartlight. The Dawn Gate's light points the way, across the %s." % nw.name.capitalize(), 18, "body", UI.DIM))
			var go := UI.button("FLY THERE", "primary", 26, 84)
			var id: String = nw.id
			go.pressed.connect(func(): switch_world(id, go_menu))
			nv.add_child(go)
			unlock_card = true
			break
	if not _score_doubled and run.run_shards > 0:
		var dbl := UI.button("DOUBLE SHARDS  (AD)", "ad", 24, 90)
		_reward_button(dbl)
		dbl.pressed.connect(func(): Ads.show_rewarded(func():
			_score_doubled = true
			Save.add_shards(run.run_shards)
			Save.save_game()
			Audio.play("buy")
			, func(): if run.mode == "play": go_score()))
		v.add_child(dbl)
	# point at the Hangar when the shards are enough for an upgrade or a new craft
	var hint := _upgrade_hint() if not run.test_fly and not unlock_card else {}
	if not hint.is_empty():
		var ub := UI.button("%s:  %s" % [hint.title, hint.text], "normal", 20, 76)
		ub.add_theme_color_override("font_color", UI.GOLD)
		var si: int = hint.ship
		ub.pressed.connect(func(): go_hangar(si))
		v.add_child(ub)
		_badge(ub)
		var tw := ub.create_tween().set_loops()
		tw.tween_property(ub, "modulate", Color(1.25, 1.15, 0.9), 0.6)
		tw.tween_property(ub, "modulate", Color.WHITE, 0.6)
	var again := UI.button("FLY AGAIN", "primary", 34, 104)
	again.pressed.connect(func(): Ads.between_runs(start_run))
	v.add_child(again)
	var row2 := UI.hbox()
	v.add_child(row2)
	for b in [["MENU", go_menu], ["HANGAR", go_hangar]]:
		var btn := UI.button(b[0], "normal", 24, 76)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var f: Callable = b[1]
		btn.pressed.connect(func(): Ads.between_runs(func(): f.call()))
		row2.add_child(btn)


## Come-back reminders, one a day for 4 days at about 7 pm, rewritten every time the
## game opens or goes to the background (so they stop by themselves after 4 quiet days).
func _schedule_reminders() -> void:
	var pct := Rules.haven_percent(Save.total, Save.worlds_done)
	Ads.schedule_reminders(
		PackedStringArray(["The sun is setting over Haven", "Your free upgrade is waiting",
			"Haven is %d%% lit" % pct, "The Gloam are gathering"]),
		PackedStringArray(["Captain Ora is calling, Sunrunner. Catch the last light before the Frost.",
			"Open the Hangar for today's free upgrade.",
			"Open the next Dawn Gate to light another district of Haven.",
			"Dark drones are drinking the sunlight. Fly out and stop them."]), 19)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_schedule_reminders()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if run and run.mode == "play" and run.state == "play" and not get_tree().paused:
			_pause()
		Save.save_game()


## Store build (or store screenshots: STORE_LOOK=1) hides the test-build readouts.
func _store_look() -> bool:
	return OS.has_feature("store") or OS.get_environment("STORE_LOOK") == "1"
