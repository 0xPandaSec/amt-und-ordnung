extends CanvasLayer
## Bildschirm-Oberfläche im Comic-Stil: Banner (wer ist dran), Status, Log,
## Entscheidungsdialog mit optionalem Countdown, große Stempel, Hinweiszeile.
##
## Buttons melden sich über das Signal `pressed(value)`; ein abgelaufener
## Countdown meldet `pressed("timeout")`.

signal pressed(value)

const PAPER := Color("f4f1e8")
const INK := Color("1c1b18")
const RED := Color("a8322f")
const YELLOW := Color("e8d44d")
const LOG_LINES := 6

var title_font: FontFile
var body_font: FontFile

var banner: PanelContainer
var banner_title: Label
var banner_sub: Label
var status: Label
var log_box: VBoxContainer
var hint: Label
var prompt: PanelContainer
var prompt_title: Label
var prompt_text: Label
var prompt_images: HBoxContainer
var prompt_buttons: HFlowContainer
var prompt_bar: ProgressBar
var stamp: Label

var root: Control
var _timer := 0.0
var _timer_total := 0.0


func _ready() -> void:
	title_font = load("res://assets/fonts/Bangers-Regular.ttf")
	body_font = load("res://assets/fonts/ComicNeue-Bold.ttf")
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)

	# Banner oben mittig
	banner = _panel(YELLOW)
	banner.custom_minimum_size = Vector2(520, 0)
	root.add_child(banner)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", -4)
	banner.add_child(bv)
	banner_title = _title_label(38, INK)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(banner_title)
	banner_sub = Label.new()
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_font_size_override("font_size", 18)
	bv.add_child(banner_sub)
	banner.resized.connect(_layout)

	# Status oben links
	var sp := _panel(PAPER)
	sp.position = Vector2(18, 18)
	sp.visible = false
	root.add_child(sp)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 18)
	sp.add_child(status)

	# Log unten links
	var lp := _panel(Color(0.96, 0.95, 0.91, 0.92))
	lp.custom_minimum_size = Vector2(400, 0)
	lp.name = "LogPanel"
	lp.visible = false
	root.add_child(lp)
	lp.resized.connect(_layout)
	log_box = VBoxContainer.new()
	log_box.add_theme_constant_override("separation", 1)
	lp.add_child(log_box)

	# Hinweis unten rechts
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", PAPER)
	hint.add_theme_color_override("font_outline_color", INK)
	hint.add_theme_constant_override("outline_size", 6)
	root.add_child(hint)
	hint.resized.connect(_layout)

	# Entscheidungsdialog
	prompt = _panel(PAPER)
	prompt.custom_minimum_size = Vector2(560, 0)
	prompt.visible = false
	root.add_child(prompt)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	prompt.add_child(pv)
	prompt_title = _title_label(34, RED)
	pv.add_child(prompt_title)
	prompt_text = Label.new()
	prompt_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_text.custom_minimum_size = Vector2(520, 0)
	prompt_text.add_theme_font_size_override("font_size", 20)
	pv.add_child(prompt_text)
	prompt_images = HBoxContainer.new()
	prompt_images.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_images.add_theme_constant_override("separation", 14)
	pv.add_child(prompt_images)
	prompt_buttons = HFlowContainer.new()
	prompt_buttons.add_theme_constant_override("h_separation", 10)
	prompt_buttons.add_theme_constant_override("v_separation", 10)
	pv.add_child(prompt_buttons)
	prompt_bar = ProgressBar.new()
	prompt_bar.show_percentage = false
	prompt_bar.custom_minimum_size = Vector2(0, 12)
	pv.add_child(prompt_bar)
	prompt.resized.connect(_layout)

	# Stempel
	stamp = _title_label(110, RED)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.add_theme_constant_override("outline_size", 22)
	stamp.add_theme_constant_override("shadow_offset_x", 8)
	stamp.add_theme_constant_override("shadow_offset_y", 8)
	stamp.add_theme_color_override("font_shadow_color", INK)
	stamp.modulate.a = 0.0
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stamp)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()


func _process(delta: float) -> void:
	if _timer_total > 0.0 and prompt.visible:
		_timer -= delta
		prompt_bar.value = clampf(_timer / _timer_total, 0.0, 1.0) * 100.0
		if _timer <= 0.0:
			_timer_total = 0.0
			pressed.emit("timeout")


# --------------------------------------------------------------- Inhalte
func set_banner(title: String, sub: String = "", active: bool = false) -> void:
	banner_title.text = title
	banner_sub.text = sub
	banner_sub.visible = sub != ""
	var sb := banner.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	sb.bg_color = YELLOW if active else PAPER
	banner.add_theme_stylebox_override("panel", sb)


func set_status(text: String) -> void:
	status.text = text
	status.get_parent().visible = text != ""


func set_hint(text: String) -> void:
	hint.text = text
	hint.reset_size()
	_layout()


func log_line(text: String, important: bool = false) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	if important:
		l.add_theme_color_override("font_color", RED)
	log_box.add_child(l)
	log_box.get_parent().visible = true
	while log_box.get_child_count() > LOG_LINES:
		var old := log_box.get_child(0)
		log_box.remove_child(old)
		old.queue_free()
	for i in log_box.get_child_count():
		var age := log_box.get_child_count() - 1 - i
		(log_box.get_child(i) as Label).modulate.a = 1.0 - 0.11 * float(age)


## Dialog zeigen. options: Array von [Beschriftung, Wert]. images: Texturen (Akteneinsicht).
func ask(title: String, text: String, options: Array, timeout: float = 0.0,
		images: Array = []) -> void:
	prompt_title.text = title
	prompt_text.text = text
	prompt_text.visible = text != ""
	for c in prompt_images.get_children():
		c.queue_free()
	for tex in images:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(190, 266)
		prompt_images.add_child(tr)
	prompt_images.visible = not images.is_empty()
	for c in prompt_buttons.get_children():
		c.queue_free()
	for o in options:
		var b := Button.new()
		b.text = str(o[0])
		var v = o[1]
		b.pressed.connect(func(): pressed.emit(v))
		prompt_buttons.add_child(b)
	_timer_total = timeout
	_timer = timeout
	prompt_bar.visible = timeout > 0.0
	prompt_bar.value = 100.0
	prompt.visible = true
	prompt.reset_size()
	_layout()


func close_prompt() -> void:
	prompt.visible = false
	_timer_total = 0.0


## Feste Positionen im logischen 1600x900-Raum (Stretch-Modus canvas_items).
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	banner.position = Vector2((vp.x - banner.size.x) * 0.5, 14)
	var lp: Control = log_box.get_parent()
	lp.position = Vector2(18, vp.y - 18 - lp.size.y)
	hint.position = Vector2(vp.x - 20 - hint.size.x, vp.y - 16 - hint.size.y)
	prompt.position = Vector2((vp.x - prompt.size.x) * 0.5, maxf(90.0, vp.y * 0.36 - prompt.size.y * 0.5))


## Bausteine für weitere Oberflächen (Lobby) im selben Stil
func make_panel(bg: Color) -> PanelContainer:
	return _panel(bg)


func make_title(size: int, color: Color, text: String = "") -> Label:
	var l := _title_label(size, color)
	l.text = text
	return l


## Namensschild für einen Mitspieler (wird von game_view über dem Kopf positioniert).
## Liegt unter Dialog und Stempel.
func make_tag() -> Dictionary:
	var p := PanelContainer.new()
	var sb := _box(PAPER, 3, 4, 6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var name_l := Label.new()
	name_l.add_theme_font_override("font", title_font)
	name_l.add_theme_font_size_override("font_size", 26)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var info_l := Label.new()
	info_l.add_theme_font_size_override("font_size", 15)
	info_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info_l)
	root.add_child(p)
	root.move_child(p, 0)
	return {"panel": p, "name": name_l, "info": info_l, "box": sb}


## Großer Stempel in der Bildmitte (FORMFEHLER!, RAUS! ...).
func show_stamp(text: String, color: Color = RED, hold: float = 0.7) -> void:
	stamp.text = text
	stamp.add_theme_color_override("font_color", color)
	stamp.reset_size()
	var vp := get_viewport().get_visible_rect().size
	stamp.position = Vector2(vp.x * 0.5, vp.y * 0.30) - stamp.size * 0.5
	stamp.pivot_offset = stamp.size * 0.5
	stamp.rotation_degrees = -7.0
	stamp.scale = Vector2.ONE * 2.4
	stamp.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(stamp, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(stamp, "modulate:a", 1.0, 0.1)
	tw.chain().tween_interval(hold)
	tw.chain().tween_property(stamp, "modulate:a", 0.0, 0.25)


# ----------------------------------------------------------------- Stil
func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", PAPER)
	t.set_color("font_focus_color", "Button", INK)
	t.set_font("font", "Button", title_font)
	t.set_font_size("font_size", "Button", 24)
	t.set_stylebox("normal", "Button", _box(PAPER, 3, 4))
	t.set_stylebox("hover", "Button", _box(YELLOW, 3, 4))
	t.set_stylebox("pressed", "Button", _box(RED, 3, 1))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", _box(Color("cfc9ba"), 3, 0))
	t.set_color("font_disabled_color", "Button", Color(0.11, 0.1, 0.09, 0.45))
	var field := _box(Color("fffdf6"), 2, 0, 4)
	field.content_margin_top = 6
	field.content_margin_bottom = 6
	t.set_stylebox("normal", "LineEdit", field)
	var field_focus := _box(Color("fffdf6"), 3, 0, 4)
	field_focus.border_color = RED
	field_focus.content_margin_top = 6
	field_focus.content_margin_bottom = 6
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.11, 0.1, 0.09, 0.42))
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color(0.91, 0.83, 0.3, 0.6))
	t.set_font_size("font_size", "LineEdit", 21)
	t.set_stylebox("background", "ProgressBar", _box(PAPER, 2, 0, 3))
	t.set_stylebox("fill", "ProgressBar", _box(RED, 2, 0, 3))
	return t


func _box(bg: Color, border: int, shadow: int, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = INK
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if shadow > 0:
		s.shadow_color = INK
		s.shadow_size = 1
		s.shadow_offset = Vector2(shadow, shadow)
	return s


func _panel(bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(bg, 4, 6, 8)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _title_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", title_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 4 if color == INK else 8)
	return l
