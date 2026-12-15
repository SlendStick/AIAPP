extends Node2D
## Mortal Clash — main game controller.
## States: menu -> difficulty -> select -> intro -> fight -> round_end
##         -> (next round | finish -> fatality) -> match_end.
## Builds the whole UI in code; fighters/arena are drawn procedurally.

const VIEW_W := 1152.0
const VIEW_H := 648.0
const GROUND_Y := 556.0
const P1_START := Vector2(330.0, GROUND_Y)
const P2_START := Vector2(822.0, GROUND_Y)
const ROUNDS_TO_WIN := 2
const ROUND_TIME := 60.0
const FINISH_TIME := 8.0

const FIGHTER_CONFIGS: Array = [
	{
		"name": "KAEN", "title": "Пламя Ямы", "hp": 100, "speed": 238.0, "jump_power": 830.0,
		"punch": 6, "kick": 10, "sweep": 7, "special": 9, "proj_speed": 530.0, "proj_radius": 11.0,
		"accent": Color(1.0, 0.62, 0.12), "suit": Color(0.15, 0.11, 0.09), "trim": Color(1.0, 0.86, 0.38),
		"proj_color": Color(1.0, 0.58, 0.14), "height_scale": 1.0,
		"desc": "Сбалансированный ниндзя легиона Теней.",
	},
	{
		"name": "HYO", "title": "Ледяной клинок", "hp": 96, "speed": 262.0, "jump_power": 870.0,
		"punch": 5, "kick": 8, "sweep": 6, "special": 8, "proj_speed": 650.0, "proj_radius": 10.0,
		"accent": Color(0.35, 0.76, 1.0), "suit": Color(0.08, 0.12, 0.18), "trim": Color(0.78, 0.93, 1.0),
		"proj_color": Color(0.55, 0.90, 1.0), "height_scale": 0.98,
		"desc": "Быстрые ледяные осколки и лёгкий шаг.",
	},
	{
		"name": "TITAN", "title": "Разрушитель", "hp": 124, "speed": 196.0, "jump_power": 760.0,
		"punch": 8, "kick": 13, "sweep": 9, "special": 12, "proj_speed": 420.0, "proj_radius": 15.0,
		"accent": Color(0.93, 0.26, 0.19), "suit": Color(0.17, 0.10, 0.08), "trim": Color(0.96, 0.72, 0.42),
		"proj_color": Color(1.0, 0.42, 0.20), "height_scale": 1.13,
		"desc": "Медленный, но бьёт как кувалда. Много HP.",
	},
	{
		"name": "VIPER", "title": "Яд и скорость", "hp": 92, "speed": 290.0, "jump_power": 910.0,
		"punch": 4, "kick": 7, "sweep": 6, "special": 7, "proj_speed": 770.0, "proj_radius": 9.0,
		"accent": Color(0.36, 0.95, 0.46), "suit": Color(0.07, 0.13, 0.09), "trim": Color(0.82, 1.0, 0.86),
		"proj_color": Color(0.45, 1.0, 0.5), "height_scale": 0.94,
		"desc": "Молниеносные удары и шипы, хилый корпус.",
	},
]

const TRACKED_KEYS: Array = [
	KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_M, KEY_H,
	KEY_1, KEY_2, KEY_3, KEY_A, KEY_D, KEY_W, KEY_S, KEY_F, KEY_G,
	KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_COMMA, KEY_KP_1, KEY_K,
]

var game_state: String = "menu"
var state_t: float = 0.0
var match_mode: int = 1
var difficulty: String = "normal"
var sel_idx: Array = [0, 1]
var sel_phase: int = 0  # 0=P1 pick, 1=P2 pick, 2=CPU roulette
var cpu_t: float = 0.0
var cpu_cycle_t: float = 0.0

var wins: Array = [0, 0]
var round_num: int = 1
var round_time: float = ROUND_TIME
var round_winner: int = -1
var round_by_ko: bool = true
var round_stage: int = 0
var match_winner: int = -1
var fatality_done: bool = false
var fatality_step: int = 0
var finish_t: float = 0.0
var cpu_fatality_at: float = -1.0

var combo_count: Array = [0, 0]
var combo_t: Array = [0.0, 0.0]
var projectiles: Array = []

var paused: bool = false
var help_open: bool = false
var muted: bool = false
var demo_mode: bool = false
var demo_start_msec: int = 0

var hitstop_until_msec: int = 0
var shake: float = 0.0
var hint_flash_t: float = 0.0

var _prev_k: Dictionary = {}
var _edges: Dictionary = {}

# nodes
var world: Node2D
var camera: Camera2D
var fx: ParticleBurst
var fighters: Array = []
var ui: CanvasLayer
var hud: Control
var p1_bar: HealthBar
var p2_bar: HealthBar
var p1_name_label: Label
var p2_name_label: Label
var timer_label: Label
var announcement_label: Label
var announce_settings: LabelSettings
var announce_tween: Tween = null
var hint_label: Label
var combo_labels: Array = []
var title_label: Label
var subtitle_label: Label
var menu_panel: Panel
var diff_panel: Panel
var select_panel: Panel
var help_panel: Panel
var matchend_panel: Panel
var pause_panel: Panel
var matchend_title: Label
var matchend_sub: Label
var p1_card_name: Label
var p1_card_stats: Label
var p2_card_name: Label
var p2_card_stats: Label
var select_prompt: Label
var select_confirm_btn: Button
var p2_prev_btn: Button
var p2_next_btn: Button
var mute_button: Button

var sounds: Dictionary = {}
var audio_pool: Array = []
var ambient_player: AudioStreamPlayer


# --------------------------------------------------------------- lifecycle

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	_check_demo_arg()

	world = Node2D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	var bg := ArenaBackground.new()
	world.add_child(bg)

	camera = Camera2D.new()
	camera.position = Vector2(VIEW_W * 0.5, VIEW_H * 0.5)
	world.add_child(camera)
	camera.make_current()

	for i in 2:
		var f := Fighter.new()
		world.add_child(f)
		fighters.append(f)
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	for i in 2:
		fighters[i].game = self
		fighters[i].setup(FIGHTER_CONFIGS[sel_idx[i]], i)
		fighters[i].position = P1_START if i == 0 else P2_START
		fighters[i].facing = 1 if i == 0 else -1

	fx = ParticleBurst.new()
	world.add_child(fx)

	_build_audio()
	_build_ui()
	_go_menu()

	if demo_mode:
		demo_start_msec = Time.get_ticks_msec()
		match_mode = 1
		difficulty = "hard"
		_start_match()


func _check_demo_arg() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--demo" or a == "demo" or a == "--autofight":
			demo_mode = true


func _build_audio() -> void:
	var names := ["punch", "kick", "whoosh", "block", "fireball", "proj_hit", "boom", "bell", "drum", "click", "sweep", "jump", "fatality"]
	for n in names:
		sounds[n] = load("res://audio/" + n + ".wav")
	# ambient loop player (created after ui exists? use own node)
	ambient_player = AudioStreamPlayer.new()
	var amb := load("res://audio/ambient.wav") as AudioStreamWAV
	if amb != null:
		amb.loop_mode = AudioStreamWAV.LOOP_FORWARD
		amb.loop_begin = 0
		amb.loop_end = int(max(1, amb.data.size() / 2))
	ambient_player.stream = amb
	ambient_player.volume_db = -27.0
	add_child(ambient_player)
	ambient_player.play()


func play_sfx(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if muted:
		return
	var stream = sounds.get(sname)
	if stream == null:
		return
	# lazy pool creation (ui may not exist on very first calls)
	while audio_pool.size() < 10:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		audio_pool.append(p)
	for p in audio_pool:
		var pl: AudioStreamPlayer = p
		if not pl.playing:
			pl.stream = stream
			pl.volume_db = vol_db
			pl.pitch_scale = pitch
			pl.play()
			return


# --------------------------------------------------------------- UI helpers

func _mk_label(text: String, size_px: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = align
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var s := LabelSettings.new()
	s.font_size = size_px
	s.font_color = color
	s.outline_size = maxi(2, size_px / 8)
	s.outline_color = Color(0, 0, 0, 0.85)
	lab.label_settings = s
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


func _set_label_color(lab: Label, color: Color) -> void:
	if lab.label_settings != null:
		lab.label_settings.font_color = color
	else:
		lab.add_theme_color_override("font_color", color)


func _mk_button(text: String, font_size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(0.96, 0.90, 0.78))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.45))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.7, 0.3))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.42, 0.4))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.06, 0.07, 0.95)
	normal.border_color = Color(0.85, 0.62, 0.25)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.38, 0.10, 0.10, 0.98)
	hover.border_color = Color(1.0, 0.8, 0.35)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.55, 0.16, 0.12, 1.0)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.10, 0.09, 0.10, 0.9)
	disabled.border_color = Color(0.35, 0.32, 0.3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.pressed.connect(func() -> void: play_sfx("click", -10.0, 1.0))
	return b


func _mk_panel(parent: Node, rect: Rect2, alpha: float = 0.92) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.03, 0.05, alpha)
	sb.border_color = Color(0.85, 0.62, 0.25, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _add_label(parent: Node, text: String, rect: Rect2, size_px: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lab := _mk_label(text, size_px, color, align)
	lab.position = rect.position
	lab.size = rect.size
	parent.add_child(lab)
	return lab


func _add_button(parent: Node, text: String, rect: Rect2, font_size: int = 22) -> Button:
	var b := _mk_button(text, font_size)
	b.position = rect.position
	b.size = rect.size
	parent.add_child(b)
	return b


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)

	# --- HUD ---
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	p1_name_label = _add_label(hud, "KAEN", Rect2(36, 10, 430, 32), 25, Color(1, 0.8, 0.4))
	p1_bar = HealthBar.new()
	p1_bar.position = Vector2(36, 44)
	p1_bar.size = Vector2(430, 24)
	p1_bar.mirrored = false
	p1_bar.fill_color = Color(0.95, 0.78, 0.15)
	hud.add_child(p1_bar)

	p2_name_label = _add_label(hud, "HYO", Rect2(686, 10, 430, 32), 25, Color(0.6, 0.85, 1), HORIZONTAL_ALIGNMENT_RIGHT)
	p2_bar = HealthBar.new()
	p2_bar.position = Vector2(686, 44)
	p2_bar.size = Vector2(430, 24)
	p2_bar.mirrored = true
	p2_bar.fill_color = Color(0.55, 0.85, 1)
	hud.add_child(p2_bar)

	var timer_panel := _mk_panel(hud, Rect2(521, 8, 110, 58), 0.85)
	timer_label = _add_label(timer_panel, "60", Rect2(0, 2, 110, 54), 38, Color(0.96, 0.92, 0.85), HORIZONTAL_ALIGNMENT_CENTER)

	var c1 := _add_label(hud, "", Rect2(48, 118, 420, 48), 36, Color(1, 0.72, 0.25), HORIZONTAL_ALIGNMENT_LEFT)
	var c2 := _add_label(hud, "", Rect2(684, 118, 420, 48), 36, Color(1, 0.72, 0.25), HORIZONTAL_ALIGNMENT_RIGHT)
	c1.visible = false
	c2.visible = false
	combo_labels = [c1, c2]

	# --- Title (menu) ---
	title_label = _add_label(ui, "MORTAL CLASH", Rect2(0, 58, VIEW_W, 96), 88, Color(0.96, 0.28, 0.16), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle_label = _add_label(ui, "Б И Т В А   В   Я М Е", Rect2(0, 158, VIEW_W, 34), 21, Color(0.95, 0.78, 0.38), HORIZONTAL_ALIGNMENT_CENTER)

	# --- Menu panel ---
	menu_panel = _mk_panel(ui, Rect2(376, 224, 400, 268))
	_add_button(menu_panel, "1 ИГРОК  ( против CPU )", Rect2(36, 22, 328, 54)).pressed.connect(_on_menu_1p)
	_add_button(menu_panel, "2 ИГРОКА  ( один экран )", Rect2(36, 90, 328, 54)).pressed.connect(_on_menu_2p)
	_add_button(menu_panel, "КАК ИГРАТЬ", Rect2(36, 158, 328, 48)).pressed.connect(func() -> void: _set_help(true))
	_add_label(menu_panel, "Клавиши: 1 / 2 / H   •   Enter — старт   •   M — звук", Rect2(16, 218, 368, 26), 14, Color(0.75, 0.70, 0.62), HORIZONTAL_ALIGNMENT_CENTER)

	# --- Difficulty panel ---
	diff_panel = _mk_panel(ui, Rect2(326, 220, 500, 296))
	_add_label(diff_panel, "СЛОЖНОСТЬ CPU", Rect2(0, 16, 500, 40), 30, Color(0.96, 0.80, 0.40), HORIZONTAL_ALIGNMENT_CENTER)
	_add_button(diff_panel, "ЛЕГКО", Rect2(60, 72, 380, 50)).pressed.connect(func() -> void: _on_difficulty("easy"))
	_add_button(diff_panel, "СРЕДНЕ", Rect2(60, 134, 380, 50)).pressed.connect(func() -> void: _on_difficulty("normal"))
	_add_button(diff_panel, "СЛОЖНО", Rect2(60, 196, 380, 50)).pressed.connect(func() -> void: _on_difficulty("hard"))
	_add_label(diff_panel, "Esc — назад", Rect2(0, 256, 500, 24), 14, Color(0.7, 0.65, 0.58), HORIZONTAL_ALIGNMENT_CENTER)

	_build_select_panel()
	_build_help_panel()
	_build_matchend_panel()
	_build_pause_panel()

	# --- announcement (always on top) ---
	announcement_label = _add_label(ui, "", Rect2(0, 176, VIEW_W, 130), 92, Color(0.95, 0.3, 0.18), HORIZONTAL_ALIGNMENT_CENTER)
	announce_settings = announcement_label.label_settings
	announcement_label.modulate = Color(1, 1, 1, 0)
	announcement_label.set_pivot_offset(Vector2(VIEW_W * 0.5, 65))

	hint_label = _add_label(ui, "", Rect2(0, 612, VIEW_W, 28), 16, Color(0.92, 0.88, 0.78, 0.9), HORIZONTAL_ALIGNMENT_CENTER)

	mute_button = _add_button(ui, "ЗВУК: ВКЛ", Rect2(1024, 86, 112, 32), 14)
	mute_button.pressed.connect(_toggle_mute)


func _build_select_panel() -> void:
	select_panel = _mk_panel(ui, Rect2(26, 486, 1100, 154), 0.78)
	_add_label(select_panel, "ВЫБОР БОЙЦА", Rect2(0, 5, 1100, 28), 22, Color(0.96, 0.80, 0.40), HORIZONTAL_ALIGNMENT_CENTER)

	# P1 card
	_add_label(select_panel, "ИГРОК 1", Rect2(20, 34, 330, 22), 15, Color(0.9, 0.75, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	p1_card_name = _add_label(select_panel, "KAEN", Rect2(64, 54, 242, 34), 27, Color(1, 0.75, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	p1_card_stats = _add_label(select_panel, "", Rect2(20, 90, 330, 56), 14, Color(0.88, 0.85, 0.78), HORIZONTAL_ALIGNMENT_CENTER)
	p1_card_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_button(select_panel, "<", Rect2(20, 54, 38, 38), 24).pressed.connect(func() -> void: _on_cycle(0, -1))
	_add_button(select_panel, ">", Rect2(312, 54, 38, 38), 24).pressed.connect(func() -> void: _on_cycle(0, 1))

	# confirm in the middle
	select_confirm_btn = _add_button(select_panel, "P1 ГОТОВ (F)", Rect2(436, 58, 280, 54), 21)
	select_confirm_btn.pressed.connect(_on_confirm_select)
	select_prompt = _add_label(select_panel, "", Rect2(386, 118, 380, 26), 15, Color(0.9, 0.85, 0.7), HORIZONTAL_ALIGNMENT_CENTER)

	# P2 card
	_add_label(select_panel, "ИГРОК 2", Rect2(750, 34, 330, 22), 15, Color(0.55, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	p2_card_name = _add_label(select_panel, "HYO", Rect2(794, 54, 242, 34), 27, Color(0.55, 0.85, 1), HORIZONTAL_ALIGNMENT_CENTER)
	p2_card_stats = _add_label(select_panel, "", Rect2(750, 90, 330, 56), 14, Color(0.88, 0.85, 0.78), HORIZONTAL_ALIGNMENT_CENTER)
	p2_card_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p2_prev_btn = _add_button(select_panel, "<", Rect2(750, 54, 38, 38), 24)
	p2_prev_btn.pressed.connect(func() -> void: _on_cycle(1, -1))
	p2_next_btn = _add_button(select_panel, ">", Rect2(1042, 54, 38, 38), 24)
	p2_next_btn.pressed.connect(func() -> void: _on_cycle(1, 1))


func _build_help_panel() -> void:
	help_panel = _mk_panel(ui, Rect2(146, 64, 860, 520))
	_add_label(help_panel, "КАК ИГРАТЬ", Rect2(0, 14, 860, 42), 32, Color(0.96, 0.80, 0.40), HORIZONTAL_ALIGNMENT_CENTER)
	var body := _add_label(help_panel, "", Rect2(36, 64, 788, 384), 17, Color(0.92, 0.89, 0.82))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.add_theme_constant_override("line_spacing", 5)
	body.text = ("ИГРОК 1:   A / D — движение,  W — прыжок,  S (удерживать) — блок\n                  F — удар рукой,  G — удар ногой,  H — спецприём\nИГРОК 2:   Стрелки — движение / прыжок / блок\n                  , — удар,  . — нога,  / — спецприём  (или KP1/KP2/KP3)\n\n" +
	"ПРИЁМЫ:\n• Удар рукой — быстрый, держит комбо. Удар ногой — дальше и больнее.\n• Подсечка: блок + удар рукой — сбивает с ног и пробивает блок.\n• Спецприём — снаряд бойца: огненный шар, ледяной осколок, шип или волна.\n• В прыжке можно бить рукой и ногой. Блок почти полностью гасит урон.\n• Серия быстрых попаданий подряд растит счётчик «HIT COMBO»!\n\n" +
	"МАТЧ:  выиграйте 2 раунда. После финального нокаута — FINISH HIM!\nПодойдите вплотную и введите:  ВНИЗ, ВНИЗ, УДАР  (P1: S S F • P2: Вниз Вниз ,)\nСделаете FATALITY — или просто добейте врага, выйдя из комбо... шучу, он встанет. Почти.\n\nEsc — пауза / назад • M — звук вкл/выкл")
	_add_button(help_panel, "ЗАКРЫТЬ  (Esc)", Rect2(290, 458, 280, 46)).pressed.connect(func() -> void: _set_help(false))


func _build_matchend_panel() -> void:
	matchend_panel = _mk_panel(ui, Rect2(266, 196, 620, 264))
	matchend_title = _add_label(matchend_panel, "KAEN ПОБЕДИЛ!", Rect2(0, 22, 620, 52), 38, Color(0.96, 0.62, 0.25), HORIZONTAL_ALIGNMENT_CENTER)
	matchend_sub = _add_label(matchend_panel, "", Rect2(0, 84, 620, 34), 19, Color(0.9, 0.87, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_add_button(matchend_panel, "РЕВАНШ  (Enter)", Rect2(44, 156, 256, 56)).pressed.connect(_on_rematch)
	_add_button(matchend_panel, "В МЕНЮ  (Esc)", Rect2(320, 156, 256, 56)).pressed.connect(_go_menu)


func _build_pause_panel() -> void:
	pause_panel = _mk_panel(ui, Rect2(376, 224, 400, 216))
	_add_label(pause_panel, "ПАУЗА", Rect2(0, 18, 400, 44), 34, Color(0.96, 0.80, 0.40), HORIZONTAL_ALIGNMENT_CENTER)
	_add_button(pause_panel, "ПРОДОЛЖИТЬ  (Esc)", Rect2(40, 76, 320, 50)).pressed.connect(func() -> void: _set_paused(false))
	_add_button(pause_panel, "В МЕНЮ", Rect2(40, 138, 320, 48)).pressed.connect(_go_menu)


# --------------------------------------------------------------- UI state

func _apply_ui_visibility() -> void:
	var fighting := game_state in ["intro", "fight", "round_end", "finish", "fatality", "match_end"]
	hud.visible = fighting
	menu_panel.visible = game_state == "menu"
	diff_panel.visible = game_state == "difficulty"
	title_label.visible = game_state in ["menu", "difficulty"]
	subtitle_label.visible = title_label.visible
	select_panel.visible = game_state == "select"
	help_panel.visible = help_open
	matchend_panel.visible = game_state == "match_end"
	pause_panel.visible = paused


func _set_help(open_it: bool) -> void:
	help_open = open_it
	help_panel.visible = help_open


func _set_state(s: String) -> void:
	game_state = s
	state_t = 0.0
	_apply_ui_visibility()


func _set_hint(text: String) -> void:
	hint_label.text = text
	hint_label.visible = text != ""


func _show_announcement(text: String, color: Color, size_px: int = 92, dur: float = 1.15) -> void:
	announcement_label.text = text
	if announce_settings:
		announce_settings.font_color = color
		announce_settings.font_size = size_px
		announce_settings.outline_size = maxi(4, size_px / 9)
		announce_settings.outline_color = Color(0, 0, 0, 0.88)
	announcement_label.modulate = Color(1, 1, 1, 1)
	announcement_label.scale = Vector2(0.55, 0.55)
	if announce_tween and announce_tween.is_valid():
		announce_tween.kill()
	announce_tween = create_tween()
	announce_tween.tween_property(announcement_label, "scale", Vector2(1.12, 1.12), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	announce_tween.tween_property(announcement_label, "scale", Vector2.ONE, 0.14)
	if dur > 0.0:
		announce_tween.tween_interval(maxf(0.05, dur - 0.35))
		announce_tween.tween_property(announcement_label, "modulate:a", 0.0, 0.30)


func _hide_announcement() -> void:
	if announce_tween and announce_tween.is_valid():
		announce_tween.kill()
	announcement_label.modulate = Color(1, 1, 1, 0)


# --------------------------------------------------------------- flow

func _go_menu() -> void:
	get_tree().paused = false
	paused = false
	_reset_timescale()
	_clear_projectiles()
	_hide_announcement()
	wins = [0, 0]
	round_num = 1
	sel_phase = 0
	for i in 2:
		var f = fighters[i]
		f.ai = null
		f.setup(FIGHTER_CONFIGS[sel_idx[i]], i)
		f.opponent = fighters[1 - i]
		f.position = P1_START if i == 0 else P2_START
		f.facing = 1 if i == 0 else -1
	_set_state("menu")
	help_open = false
	help_panel.visible = false
	combo_labels[0].visible = false
	combo_labels[1].visible = false
	_set_hint("P1: A/D — движение • F — удар • G — нога • H — спецприём • S — блок      P2: стрелки + , . /")


func _on_menu_1p() -> void:
	match_mode = 1
	_set_state("difficulty")
	_set_hint("Выберите сложность CPU (1 / 2 / 3)")


func _on_menu_2p() -> void:
	match_mode = 2
	_begin_select()


func _on_difficulty(d: String) -> void:
	difficulty = d
	_begin_select()


func _begin_select() -> void:
	sel_idx = [0, 1]
	sel_phase = 0
	_set_state("select")
	for i in 2:
		var f = fighters[i]
		f.setup(FIGHTER_CONFIGS[sel_idx[i]], i)
		f.position = P1_START if i == 0 else P2_START
		f.facing = 1 if i == 0 else -1
	_update_select_ui()
	_set_hint("")


func _card_text(cfg: Dictionary) -> String:
	return "HP %d • РУКА %d • НОГА %d • СПЕЦ %d\n%s" % [
		int(cfg["hp"]), int(cfg["punch"]), int(cfg["kick"]), int(cfg["special"]), str(cfg["desc"]),
	]


func _update_select_ui() -> void:
	var c0: Dictionary = FIGHTER_CONFIGS[sel_idx[0]]
	var c1: Dictionary = FIGHTER_CONFIGS[sel_idx[1]]
	p1_card_name.text = str(c0["name"]) + " — " + str(c0["title"])
	_set_label_color(p1_card_name, c0["accent"])
	p1_card_stats.text = _card_text(c0)
	p2_card_name.text = str(c1["name"]) + " — " + str(c1["title"])
	_set_label_color(p2_card_name, c1["accent"])
	p2_card_stats.text = _card_text(c1)
	var p2_cpu := match_mode == 1
	p2_prev_btn.disabled = p2_cpu
	p2_next_btn.disabled = p2_cpu
	match sel_phase:
		0:
			select_confirm_btn.text = "P1 ГОТОВ (F)"
			select_confirm_btn.disabled = false
			select_prompt.text = "Игрок 1 выбирает бойца" + ("  •  CPU подберёт соперника" if p2_cpu else "  •  потом ходит Игрок 2")
		1:
			select_confirm_btn.text = "БОЙ! (Enter)"
			select_confirm_btn.disabled = false
			select_prompt.text = "Игрок 2: стрелки — выбор, , / Enter — бой"
		2:
			select_confirm_btn.text = "CPU ВЫБИРАЕТ..."
			select_confirm_btn.disabled = true
			select_prompt.text = "Компьютер подбирает соперника..."


func _on_cycle(side: int, dir: int) -> void:
	if game_state != "select":
		return
	if side == 0 and sel_phase != 0:
		return
	if side == 1 and (match_mode == 1 or sel_phase != 1):
		return
	var n: int = maxi(1, FIGHTER_CONFIGS.size())
	sel_idx[side] = wrapi(int(sel_idx[side]) + dir, 0, n)
	var f = fighters[side]
	f.setup(FIGHTER_CONFIGS[sel_idx[side]], side)
	f.position = P1_START if side == 0 else P2_START
	f.facing = 1 if side == 0 else -1
	play_sfx("click", -6.0, 1.25)
	_update_select_ui()


func _on_confirm_select() -> void:
	if game_state != "select":
		return
	if sel_phase == 0:
		sel_phase = 1
		play_sfx("drum", -2.0, 1.0)
		if match_mode == 1:
			sel_phase = 2
			cpu_t = 1.1
			cpu_cycle_t = 0.0
		_update_select_ui()
	elif sel_phase == 1 and match_mode == 2:
		_start_match()


func _start_match() -> void:
	wins = [0, 0]
	round_num = 1
	match_winner = -1
	fatality_done = false
	_assign_ai()
	_start_round()


func _assign_ai() -> void:
	if demo_mode:
		fighters[0].ai = _make_ai(difficulty)
		fighters[1].ai = _make_ai(difficulty)
	else:
		fighters[0].ai = null
		fighters[1].ai = _make_ai(difficulty) if match_mode == 1 else null


func _make_ai(diff: String) -> AIController:
	var a := AIController.new()
	a.difficulty = diff
	return a


func _start_round() -> void:
	_clear_projectiles()
	_reset_timescale()
	round_time = ROUND_TIME
	round_winner = -1
	round_stage = 0
	combo_count = [0, 0]
	combo_t = [0.0, 0.0]
	combo_labels[0].visible = false
	combo_labels[1].visible = false
	shake = 0.0
	for i in 2:
		var f = fighters[i]
		f.setup(FIGHTER_CONFIGS[sel_idx[i]], i)
		f.opponent = fighters[1 - i]
		f.reset_for_round(P1_START if i == 0 else P2_START, 1 if i == 0 else -1)
		var cfg: Dictionary = FIGHTER_CONFIGS[sel_idx[i]]
		var bar: HealthBar = p1_bar if i == 0 else p2_bar
		bar.max_value = f.max_hp
		bar.fill_color = (cfg["accent"] as Color).lightened(0.22)
		bar.wins = int(wins[i])
		bar.reset_bar()
		var nl: Label = p1_name_label if i == 0 else p2_name_label
		nl.text = str(cfg["name"])
		_set_label_color(nl, cfg["accent"])
	_set_state("intro")
	timer_label.text = str(int(ROUND_TIME))
	_show_announcement("РАУНД %d" % round_num, Color(0.96, 0.85, 0.55), 92, 1.05)
	play_sfx("drum", -2.0, 1.0)
	_set_hint("")


func _clear_projectiles() -> void:
	for p in projectiles:
		if is_instance_valid(p):
			p.queue_free()
	projectiles.clear()


func _begin_round_end(winner_side: int, by_ko: bool, headline: String) -> void:
	if game_state != "fight":
		return
	round_winner = winner_side
	round_by_ko = by_ko
	round_stage = 0
	_clear_projectiles()
	_set_state("round_end")
	_show_announcement(headline, Color(0.96, 0.30, 0.16), 112, 1.15)
	if by_ko:
		play_sfx("boom", -1.0, 1.0)
	else:
		play_sfx("bell", -4.0, 1.0)
	_set_hint("")


func _begin_finish() -> void:
	fatality_step = 0
	fatality_done = false
	finish_t = FINISH_TIME
	var loser_side := 1 - match_winner
	var loser = fighters[loser_side]
	loser.enter_dazed()
	var winner_f = fighters[match_winner]
	winner_f.state = "idle"
	winner_f.velocity.x = 0.0
	winner_f.facing = 1 if loser.position.x >= winner_f.position.x else -1
	cpu_fatality_at = randf_range(1.6, 4.2) if winner_f.ai != null else -1.0
	_set_state("finish")
	_show_announcement("FINISH HIM!", Color(0.96, 0.24, 0.14), 96, 0.0)
	_update_finish_hint()


func _update_finish_hint() -> void:
	if game_state != "finish":
		return
	var who := "Игрок 1" if match_winner == 0 else "Игрок 2"
	var keys_txt := "S, S, F" if match_winner == 0 else "Вниз, Вниз, Запятая (,)"
	_set_hint("ФИНАЛЬНЫЙ ПРИЁМ! %s: подойди вплотную и нажми %s   •   [%d/3]   •   %.0f с" % [
		who, keys_txt, fatality_step, maxf(0.0, finish_t),
	])


func _try_fatality_input() -> void:
	if game_state != "finish":
		return
	var loser = fighters[1 - match_winner]
	var winner_f = fighters[match_winner]
	var block_edge := false
	var punch_edge := false
	if match_winner == 0:
		block_edge = _e(KEY_S)
		punch_edge = _e(KEY_F)
	else:
		block_edge = _e(KEY_DOWN)
		punch_edge = _e(KEY_COMMA) or _e(KEY_KP_1) or _e(KEY_K)
	if block_edge and fatality_step < 2:
		fatality_step += 1
		play_sfx("click", -8.0, 0.8 + 0.25 * float(fatality_step))
	elif punch_edge:
		if fatality_step == 2:
			var dist := absf(winner_f.position.x - loser.position.x)
			if dist < 155.0:
				_trigger_fatality()
			else:
				fatality_step = 0
				_flash_hint("СЛИШКОМ ДАЛЕКО! Подойди вплотную к врагу.")
				play_sfx("block", -6.0, 0.6)
				return
		else:
			fatality_step = 0
	_update_finish_hint()


func _flash_hint(text: String) -> void:
	_set_hint(text)
	hint_flash_t = 1.4


func _trigger_fatality() -> void:
	fatality_done = true
	var loser_side := 1 - match_winner
	var loser = fighters[loser_side]
	var winner_f = fighters[match_winner]
	var dir := 1 if loser.position.x >= winner_f.position.x else -1
	loser.begin_final_fall(dir)
	var chest: Vector2 = loser.position + Vector2(float(dir) * 10.0, -90.0)
	fx.burst(chest, Color(0.75, 0.08, 0.06), 90, 520.0, 1.1, 5.0, 1000.0)
	fx.burst(chest, Color(1.0, 0.75, 0.25), 40, 420.0, 0.7, 4.0, 700.0)
	fx.burst(loser.position + Vector2(0, -140), Color(0.9, 0.15, 0.1), 50, 380.0, 1.3, 6.0, 1100.0)
	shake = 16.0
	_hitstop(0.12)
	play_sfx("fatality", 0.0, 1.0)
	_show_announcement("FATALITY", Color(0.92, 0.16, 0.12), 122, 2.4)
	_set_hint("")
	_set_state("fatality")


func _enter_match_end() -> void:
	var wf = fighters[match_winner]
	wf.set_victory()
	var loser = fighters[1 - match_winner]
	if loser.state == "dazed":
		loser.begin_final_fall(1 if loser.position.x >= wf.position.x else -1)
	var cfg: Dictionary = FIGHTER_CONFIGS[sel_idx[match_winner]]
	matchend_title.text = "%s ПОБЕДИЛ!" % str(cfg["name"])
	_set_label_color(matchend_title, cfg["accent"])
	var tail := "FATALITY!" if fatality_done else "Победа нокаутом"
	matchend_sub.text = "Счёт раундов:  %d — %d      •      %s" % [int(wins[0]), int(wins[1]), tail]
	_hide_announcement()
	_set_state("match_end")
	_set_hint("Enter — реванш • Esc — в меню (победитель празднует на арене)")


func _on_rematch() -> void:
	play_sfx("drum", -2.0, 1.0)
	_start_match()


# --------------------------------------------------------------- flow queries (used by Fighter)

func is_fight_active() -> bool:
	return game_state == "fight"


func is_roam(f) -> bool:
	return game_state == "finish" and match_winner >= 0 and f == fighters[match_winner]


func is_preview_state() -> bool:
	return game_state in ["menu", "difficulty", "select", "match_end"]


# --------------------------------------------------------------- combat resolution

func add_projectile(proj) -> void:
	world.add_child(proj)
	projectiles.append(proj)
	play_sfx("fireball", -4.0, randf_range(0.95, 1.1))


func on_projectile_moved(proj) -> void:
	if proj.dead:
		return
	# clash with enemy projectile
	for q in projectiles.duplicate():
		if q == proj or q.dead or not is_instance_valid(q):
			continue
		if q.source == proj.source:
			continue
		if proj.position.distance_to(q.position) < proj.radius + q.radius + 6.0:
			var mid: Vector2 = (proj.position + q.position) * 0.5
			fx.burst(mid, Color(1, 0.85, 0.4), 26, 380.0, 0.5, 4.0, 500.0)
			fx.burst(mid, proj.color, 18, 300.0, 0.6, 5.0, 600.0)
			play_sfx("block", -2.0, 1.3)
			shake = maxf(shake, 5.0)
			proj.kill()
			q.kill()
			return
	if game_state != "fight":
		return
	var target = fighters[1 - int(proj.source.player_index)]
	# warn AI about incoming projectile
	var dx: float = proj.position.x - target.position.x
	if absf(dx) < 280.0 and signf(dx) == float(-proj.dir) * -1.0:
		target.ai_threat = true
	if target.dead:
		return
	var rect: Rect2 = target.get_body_rect()
	var closest := Vector2(clampf(proj.position.x, rect.position.x, rect.position.x + rect.size.x),
		clampf(proj.position.y, rect.position.y, rect.position.y + rect.size.y))
	if closest.distance_to(proj.position) <= proj.radius:
		var dmg := _scaled_damage(proj.source, int(proj.damage))
		_apply_hit(proj.source, target, "special", dmg, int(proj.dir), proj.position)
		proj.kill()


func on_projectile_despawn(proj) -> void:
	projectiles.erase(proj)


func _scaled_damage(attacker, base: int) -> int:
	var dmg := float(base)
	if attacker != null and attacker.ai != null and not demo_mode:
		dmg *= float(attacker.ai.params().get("dmg_mult", 1.0))
	return maxi(1, int(round(dmg)))


func resolve_hit(attacker, defender, kind: String) -> bool:
	if game_state != "fight":
		return false
	var base := 5
	match kind:
		"punch":
			base = int(attacker.cfg.get("punch", 6))
		"kick":
			base = int(attacker.cfg.get("kick", 10))
		"sweep":
			base = int(attacker.cfg.get("sweep", 7))
		"special":
			base = int(attacker.cfg.get("special", 8))
	var dmg := _scaled_damage(attacker, base)
	var hit_pos: Vector2 = defender.position + Vector2(float(attacker.facing) * 18.0, -125.0 * defender.height_scale())
	var result := _apply_hit(attacker, defender, kind, dmg, int(attacker.facing), hit_pos)
	return result != ""


func _apply_hit(attacker, defender, kind: String, dmg: int, dir: int, hit_pos: Vector2) -> String:
	if game_state != "fight":
		return ""
	var defender_side := int(defender.player_index)
	var result: String = defender.apply_damage(dmg, dir, kind)
	_sync_bars()
	if result == "blocked":
		fx.burst(hit_pos, Color(0.62, 0.86, 1.0), 10, 280.0, 0.32, 3.5, 500.0, PI * 0.9, 0.0 if dir > 0 else PI)
		play_sfx("block", -3.0, randf_range(0.95, 1.08))
		shake = maxf(shake, 2.5)
		return result
	# clean hit / KO
	var blood := Color(0.72, 0.08, 0.06)
	var spark_c := Color(1.0, 0.88, 0.5)
	fx.burst(hit_pos, spark_c, 10, 340.0, 0.4, 3.5, 700.0, PI * 0.9, 0.0 if dir > 0 else PI)
	fx.burst(hit_pos, blood, 9, 300.0, 0.55, 4.0, 1000.0, PI * 0.8, 0.0 if dir > 0 else PI)
	match kind:
		"punch":
			play_sfx("punch", -2.0, randf_range(0.94, 1.1))
			_hitstop(0.045)
			shake = maxf(shake, 3.0)
		"kick":
			play_sfx("kick", -2.0, randf_range(0.92, 1.05))
			_hitstop(0.085)
			shake = maxf(shake, 6.0)
		"sweep":
			play_sfx("sweep", -2.0, 1.0)
			_hitstop(0.07)
			shake = maxf(shake, 5.0)
		"special":
			play_sfx("proj_hit", -2.0, randf_range(0.94, 1.06))
			_hitstop(0.11)
			shake = maxf(shake, 8.0)
	_spawn_floater(hit_pos + Vector2(randf_range(-8, 8), -18), str(dmg), _kind_color(kind))
	# combo tracking (attacker side)
	if attacker != null:
		var aside := int(attacker.player_index)
		if float(combo_t[aside]) > 0.0:
			combo_count[aside] = int(combo_count[aside]) + 1
		else:
			combo_count[aside] = 1
		combo_t[aside] = 1.35
		_update_combo_label(aside)
	if result == "ko":
		_hitstop(0.18)
		shake = maxf(shake, 10.0)
		_begin_round_end(1 - defender_side, true, "K.O.!")
	return result


func _kind_color(kind: String) -> Color:
	match kind:
		"kick":
			return Color(1.0, 0.65, 0.25)
		"sweep":
			return Color(1.0, 0.85, 0.35)
		"special":
			return Color(1.0, 0.55, 0.35)
		_:
			return Color(0.96, 0.94, 0.9)


func _update_combo_label(side: int) -> void:
	var lab: Label = combo_labels[side]
	var n := int(combo_count[side])
	if n >= 2:
		lab.text = "%d HIT COMBO!" % n
		lab.visible = true
		lab.set_pivot_offset(lab.size * 0.5)
		lab.scale = Vector2(1.35, 1.35)
		var tw := create_tween()
		tw.tween_property(lab, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		lab.visible = false


func _spawn_floater(pos: Vector2, text: String, color: Color) -> void:
	var lab := _mk_label(text, 27, color, HORIZONTAL_ALIGNMENT_CENTER)
	lab.position = pos - Vector2(40, 14)
	lab.size = Vector2(80, 36)
	ui.add_child(lab)
	var tw := create_tween()
	_animate_floater(tw, lab)


func _animate_floater(tw: Tween, lab: Label) -> void:
	tw.set_parallel(true)
	tw.tween_property(lab, "position:y", lab.position.y - 52.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lab, "modulate:a", 0.0, 0.75).set_delay(0.1)
	tw.set_parallel(false)
	tw.tween_callback(lab.queue_free)


func _sync_bars() -> void:
	if p1_bar == null:
		return
	p1_bar.value = fighters[0].hp
	p2_bar.value = fighters[1].hp
	p1_bar.wins = int(wins[0])
	p2_bar.wins = int(wins[1])


func _hitstop(dur_sec: float) -> void:
	Engine.time_scale = 0.05
	hitstop_until_msec = Time.get_ticks_msec() + int(dur_sec * 1000.0)


func _reset_timescale() -> void:
	Engine.time_scale = 1.0
	hitstop_until_msec = 0


# --------------------------------------------------------------- pause / mute

func _set_paused(on: bool) -> void:
	if on and game_state not in ["fight", "intro", "finish", "round_end", "fatality"]:
		return
	paused = on
	get_tree().paused = on
	pause_panel.visible = on


func _toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	if mute_button:
		mute_button.text = "ЗВУК: ВЫКЛ" if muted else "ЗВУК: ВКЛ"


# --------------------------------------------------------------- per-frame

func _compute_edges() -> void:
	_edges.clear()
	for k in TRACKED_KEYS:
		var down_now := Input.is_physical_key_pressed(k)
		_edges[k] = down_now and not bool(_prev_k.get(k, false))
		_prev_k[k] = down_now


func _e(code: int) -> bool:
	return bool(_edges.get(code, false))


func _process(delta: float) -> void:
	_compute_edges()

	if demo_mode and Time.get_ticks_msec() - demo_start_msec > 30000:
		print("DEMO_RESULT state=", game_state, " p1hp=", fighters[0].hp, " p2hp=", fighters[1].hp,
			" wins=", wins, " round=", round_num)
		get_tree().quit()
		return

	if _e(KEY_M):
		_toggle_mute()

	# hitstop restore (real time)
	if hitstop_until_msec > 0 and Time.get_ticks_msec() >= hitstop_until_msec:
		_reset_timescale()

	# hint flash expiry
	if hint_flash_t > 0.0:
		hint_flash_t -= delta
		if hint_flash_t <= 0.0:
			if game_state == "finish":
				_update_finish_hint()
			elif game_state in ["fight", "intro"]:
				_set_hint("")

	if paused:
		if _e(KEY_ESCAPE):
			_set_paused(false)
		return

	# camera shake
	if shake > 0.15:
		camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
		var real_delta := delta / maxf(Engine.time_scale, 0.05)
		shake = maxf(0.0, shake - real_delta * 46.0)
	elif camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO

	if help_open:
		if _e(KEY_ESCAPE) or _e(KEY_H):
			_set_help(false)
		return

	if _e(KEY_ESCAPE):
		match game_state:
			"fight", "intro", "round_end", "finish", "fatality":
				_set_paused(true)
				return
			"difficulty", "select", "match_end":
				_go_menu()
				return

	match game_state:
		"menu":
			_menu_keys()
		"difficulty":
			if _e(KEY_1):
				_on_difficulty("easy")
			elif _e(KEY_2):
				_on_difficulty("normal")
			elif _e(KEY_3):
				_on_difficulty("hard")
		"select":
			_select_keys(delta)
		"intro":
			state_t += delta
			if state_t >= 1.05:
				_set_state("fight")
				_show_announcement("FIGHT!", Color(0.96, 0.42, 0.18), 104, 0.85)
				play_sfx("bell", -3.0, 1.0)
				_flash_hint(_controls_hint())
		"fight":
			_fight_tick(delta)
		"round_end":
			_round_end_tick(delta)
		"finish":
			state_t += delta
			finish_t -= delta
			_try_fatality_input()
			if cpu_fatality_at > 0.0 and state_t >= cpu_fatality_at and game_state == "finish":
				var wf2 = fighters[match_winner]
				var lf2 = fighters[1 - match_winner]
				if absf(wf2.position.x - lf2.position.x) < 155.0:
					_trigger_fatality()
			if hint_flash_t <= 0.0:
				_update_finish_hint()
			if finish_t <= 0.0 and game_state == "finish":
				var loser = fighters[1 - match_winner]
				var wf = fighters[match_winner]
				loser.begin_final_fall(1 if loser.position.x >= wf.position.x else -1)
				fx.burst(loser.position + Vector2(0, -60), Color(0.75, 0.1, 0.08), 30, 320.0, 0.8, 4.5, 1000.0)
				play_sfx("boom", -4.0, 0.8)
				_show_announcement("", Color.WHITE, 10, 0.0)
				_hide_announcement()
				_set_hint("")
				_set_state("fatality")
				state_t = 0.0
		"fatality":
			state_t += delta
			if state_t >= 2.3:
				_enter_match_end()
		"match_end":
			if _e(KEY_ENTER) or _e(KEY_KP_ENTER) or _e(KEY_F):
				_on_rematch()

	if game_state in ["intro", "fight", "round_end", "finish", "fatality", "match_end"]:
		_sync_bars()
		if game_state == "fight":
			timer_label.text = str(int(ceil(maxf(0.0, round_time))))


func _menu_keys() -> void:
	if _e(KEY_1):
		_on_menu_1p()
	elif _e(KEY_2):
		_on_menu_2p()
	elif _e(KEY_H):
		_set_help(true)
	elif _e(KEY_ENTER) or _e(KEY_KP_ENTER):
		_on_menu_1p()


func _select_keys(delta: float) -> void:
	if sel_phase == 0:
		if _e(KEY_A) or _e(KEY_LEFT):
			_on_cycle(0, -1)
		elif _e(KEY_D) or _e(KEY_RIGHT):
			_on_cycle(0, 1)
		elif _e(KEY_F) or _e(KEY_ENTER) or _e(KEY_KP_ENTER):
			_on_confirm_select()
	elif sel_phase == 1:
		if match_mode == 2:
			if _e(KEY_LEFT):
				_on_cycle(1, -1)
			elif _e(KEY_RIGHT):
				_on_cycle(1, 1)
			elif _e(KEY_COMMA) or _e(KEY_KP_1) or _e(KEY_ENTER) or _e(KEY_KP_ENTER):
				_on_confirm_select()
	elif sel_phase == 2:
		cpu_t -= delta
		cpu_cycle_t -= delta
		if cpu_cycle_t <= 0.0:
			cpu_cycle_t = 0.09
			sel_idx[1] = randi() % FIGHTER_CONFIGS.size()
			var f = fighters[1]
			f.setup(FIGHTER_CONFIGS[sel_idx[1]], 1)
			f.position = P2_START
			f.facing = -1
			_update_select_ui()
		if cpu_t <= 0.0:
			sel_phase = 3
			_start_match()


func _controls_hint() -> String:
	if match_mode == 2:
		return "P1: A/D движение • W прыжок • S блок • F удар • G нога • H спец      P2: стрелки • , . /"
	return "A/D движение • W прыжок • S блок • F удар • G нога • H спецприём"


func _fight_tick(delta: float) -> void:
	round_time -= delta
	# combo timers
	for side in 2:
		if float(combo_t[side]) > 0.0:
			combo_t[side] = float(combo_t[side]) - delta
			if float(combo_t[side]) <= 0.0:
				combo_count[side] = 0
				combo_labels[side].visible = false
	if round_time <= 0.0:
		round_time = 0.0
		var h0: float = fighters[0].hp
		var h1: float = fighters[1].hp
		if is_equal_approx(h0, h1):
			_begin_round_end(-1, false, "НИЧЬЯ!")
		elif h0 > h1:
			_begin_round_end(0, false, "TIME UP!")
		else:
			_begin_round_end(1, false, "TIME UP!")


func _round_end_tick(delta: float) -> void:
	state_t += delta
	if round_stage == 0 and state_t >= 0.95:
		round_stage = 1
		if round_winner >= 0:
			var wf = fighters[round_winner]
			wf.set_victory()
			var cfg: Dictionary = FIGHTER_CONFIGS[sel_idx[round_winner]]
			_show_announcement("%s  БЕРЁТ РАУНД!" % str(cfg["name"]), Color(0.96, 0.82, 0.45), 64, 1.0)
		else:
			_show_announcement("РАУНД ПЕРЕИГРАЕТСЯ", Color(0.9, 0.9, 0.85), 56, 1.0)
	elif round_stage == 1 and state_t >= 1.95:
		round_stage = 2
		if round_winner >= 0:
			wins[round_winner] = int(wins[round_winner]) + 1
			_sync_bars()
			if int(wins[round_winner]) >= ROUNDS_TO_WIN:
				match_winner = round_winner
				_begin_finish()
				return
		if round_winner >= 0:
			round_num += 1
		_start_round()
