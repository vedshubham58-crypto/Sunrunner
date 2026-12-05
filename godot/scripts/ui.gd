class_name UI
## Look of the menus: dark glass panels with cut corners, Orbitron titles, Rajdhani text.

const GOLD := Color("#ffc24a")
const AMBER := Color("#ff8a2e")
const CYAN := Color("#8ff8ff")
const TEXT := Color("#f6eedf")
const DIM := Color("#b3a9c4")
const RED := Color("#ff5a5a")
const GLASS := Color(0.04, 0.04, 0.09, 0.74)

static var _fonts := {}


static func font(kind := "body") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"title":
			var v := FontVariation.new()
			v.base_font = load("res://fonts/Orbitron.ttf")
			v.variation_opentype = {"wght": 800}
			f = v
		"head":
			var v := FontVariation.new()
			v.base_font = load("res://fonts/Orbitron.ttf")
			v.variation_opentype = {"wght": 600}
			f = v
		"bold":
			f = load("res://fonts/Rajdhani-Bold.ttf")
		_:
			f = load("res://fonts/Rajdhani-SemiBold.ttf")
	_fonts[kind] = f
	return f


## A panel with chamfered (cut) corners.
static func box(bg := GLASS, border := Color(1, 0.76, 0.3, 0.45), cut := 16, bw := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(cut)
	s.corner_detail = 1
	s.set_content_margin_all(18)
	s.anti_aliasing = true
	return s


static func panel(bg := GLASS, border := Color(1, 0.76, 0.3, 0.45)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, border))
	return p


static func label(text: String, size := 26, kind := "body", col := TEXT, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func wrap(text: String, size := 26, kind := "body", col := TEXT, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := label(text, size, kind, col, align)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	return l


## style: "primary" (gold), "normal" (glass), "ad" (cyan outline, for reward videos), "danger"
static func button(text: String, style := "normal", size := 28, h := 84) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_override("font", font("head"))
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	var bg := GLASS
	var border := Color(1, 1, 1, 0.25)
	var fg := TEXT
	match style:
		"primary":
			bg = Color("#ffb53a")
			border = Color("#fff0c0")
			fg = Color("#2a1406")
		"ad":
			bg = Color(0.03, 0.12, 0.16, 0.85)
			border = CYAN
			fg = CYAN
		"danger":
			border = RED
	var n := box(bg, border, 14, 2)
	var hv := box(bg.lightened(0.12), border, 14, 2)
	var pr := box(bg.darkened(0.2), border, 14, 3)
	var ds := box(Color(0.1, 0.1, 0.14, 0.6), Color(1, 1, 1, 0.1), 14, 2)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("disabled", ds)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.pressed.connect(func(): Audio.play("click", -6.0))
	return b


## A horizontal meter (sunlight, heat, stats).
static func meter(fill: Color, h := 16, bg := Color(0, 0, 0, 0.45)) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.min_value = 0
	p.max_value = 1
	p.step = 0.001
	p.custom_minimum_size = Vector2(0, h)
	var b := box(bg, Color(1, 1, 1, 0.18), 6, 1)
	b.set_content_margin_all(0)
	var f := box(fill, Color(0, 0, 0, 0), 6, 0)
	f.set_content_margin_all(0)
	p.add_theme_stylebox_override("background", b)
	p.add_theme_stylebox_override("fill", f)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func vbox(sep := 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 14) -> HBoxContainer:
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer(h := 0, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
