extends Control
class_name DisarmBoard

signal disarmed_success(target_node: Node3D)
signal exploded(reason: String)
signal closed_cancelled()

# Типы сцен: "wire" (картина/дверь/холодильник), "plush" (мишка), "book" (книга), "jar" (банка)
var active: bool = false
var kind: String = "wire"
var target_node: Node3D = null
var title_text: String = ""
var sound: SoundSynth = null

# Выбранный инструмент внутри крупного плана
var selected_tool: String = ""
var tool_buttons: Array[Button] = []
var tool_bar: HBoxContainer
var header_lbl: Label
var info_lbl: Label
var canvas_ctrl: Control

# --- Состояние сцены "wire" (Булавка → Кусачки) ---
var wire_pinned: bool = false
var wire_cut: bool = false
var wire_dragging_pin: bool = false
var wire_pin_pos: Vector2 = Vector2(540, 110)

# --- Состояние сцены "plush" (Щуп → Скальпель по шву → Булавка) ---
var plush_lumps: Array = [] # {pos, r, revealed}
var plush_cut_pts: Array = []
var plush_cut_done: bool = false
var plush_cutting: bool = false
var plush_pinned: bool = false

# --- Состояние сцены "book" (Линейка в щель → Кирпич → Рука) ---
var book_ruler_x: float = 590.0 # старт справа, цель <= 355.0
var book_dragging_ruler: bool = false
var book_ruler_locked: bool = false
var book_brick_placed: bool = false
var book_lifted: bool = false

# --- Состояние сцены "jar" (Клин Л → Клин П → Пена → Рука) ---
var jar_wedge_l: bool = false
var jar_wedge_r: bool = false
var jar_foam_pts: Array = []
var jar_foam_done: bool = false
var jar_spraying: bool = false

var _mouse_local: Vector2 = Vector2.ZERO
var _prev_mouse_local: Vector2 = Vector2.ZERO
var _t: float = 0.0
var _finish_timer: float = 0.0
var _is_finishing: bool = false

const BOARD_W := 780.0
const BOARD_H := 520.0
const CANVAS_W := 740.0
const CANVAS_H := 360.0

func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Затемнение фона позади стола
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.04, 0.72)
	add_child(dim)

	# Центральная панель
	var panel := PanelContainer.new()
	panel.position = Vector2((1280.0 - BOARD_W) * 0.5, (720.0 - BOARD_H) * 0.5)
	panel.custom_minimum_size = Vector2(BOARD_W, BOARD_H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.11, 0.98)
	sb.border_color = Color(0.75, 0.65, 0.42, 0.95)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	# Заголовок + кнопка отойти
	var top_row := HBoxContainer.new()
	header_lbl = Label.new()
	header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_lbl.add_theme_font_size_override("font_size", 22)
	header_lbl.modulate = Color(1.0, 0.92, 0.62)
	top_row.add_child(header_lbl)

	var close_btn := Button.new()
	close_btn.text = "Отойти [ESC]"
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(close_board)
	top_row.add_child(close_btn)
	vb.add_child(top_row)

	info_lbl = Label.new()
	info_lbl.add_theme_font_size_override("font_size", 17)
	info_lbl.modulate = Color(0.88, 0.94, 0.88)
	vb.add_child(info_lbl)

	# Рабочий холст для рисования и взаимодействия мышью
	canvas_ctrl = Control.new()
	canvas_ctrl.custom_minimum_size = Vector2(CANVAS_W, CANVAS_H)
	canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_ctrl.draw.connect(_on_canvas_draw)
	canvas_ctrl.gui_input.connect(_on_canvas_input)
	vb.add_child(canvas_ctrl)

	# Панель инструментов внизу
	tool_bar = HBoxContainer.new()
	tool_bar.add_theme_constant_override("separation", 10)
	tool_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(tool_bar)

func open_board(node: Node3D, disarm_kind: String, title: String) -> void:
	target_node = node
	kind = disarm_kind
	title_text = title
	active = true
	visible = true
	_is_finishing = false
	_finish_timer = 0.0
	header_lbl.text = "Крупный план: " + title

	# Сброс состояний
	wire_pinned = false
	wire_cut = false
	wire_dragging_pin = false
	wire_pin_pos = Vector2(540, 105)

	plush_lumps = [
		{"pos": Vector2(335, 145), "r": 36.0, "revealed": false},
		{"pos": Vector2(405, 225), "r": 36.0, "revealed": false},
	]
	plush_cut_pts.clear()
	plush_cut_done = false
	plush_cutting = false
	plush_pinned = false

	book_ruler_x = 585.0
	book_dragging_ruler = false
	book_ruler_locked = false
	book_brick_placed = false
	book_lifted = false

	jar_wedge_l = false
	jar_wedge_r = false
	jar_foam_pts.clear()
	jar_foam_done = false
	jar_spraying = false

	_rebuild_tool_buttons()
	canvas_ctrl.queue_redraw()

func close_board() -> void:
	if not active:
		return
	active = false
	visible = false
	closed_cancelled.emit()

func _rebuild_tool_buttons() -> void:
	for c in tool_bar.get_children():
		c.queue_free()
	tool_buttons.clear()

	var defs: Array = []
	if kind == "wire":
		defs = [
			{"id": "pin", "label": "[1] Булавка-стопор"},
			{"id": "cutters", "label": "[2] Кусачки"},
		]
		info_lbl.text = "Нить туго натянута и держит пружинный язычок. Подумай, в каком порядке действовать!"
	elif kind == "plush":
		defs = [
			{"id": "probe", "label": "[1] Щуп (прощупать)"},
			{"id": "scalpel", "label": "[2] Скальпель (разрез)"},
			{"id": "pin", "label": "[3] Булавка-стопор"},
		]
		info_lbl.text = "Прощупай спинку игрушки (ищи твёрдые бугры), аккуратно разрежь шов в обход и застопори узел!"
	elif kind == "book":
		defs = [
			{"id": "ruler", "label": "[1] Металлическая линейка"},
			{"id": "brick", "label": "[2] Кирпич (груз)"},
			{"id": "hand", "label": "[3] Рука (снять книгу)"},
		]
		info_lbl.text = "Под книгой сжатая кнопка. Перехвати её линейкой, прижми край грузом и сними книгу!"
	elif kind == "jar":
		defs = [
			{"id": "wedge", "label": "[1] Деревянный клин"},
			{"id": "foam", "label": "[2] Фиксирующая пена"},
			{"id": "hand", "label": "[3] Рука (убрать банку)"},
		]
		info_lbl.text = "Крышка приоткрыта на пружине. Заклинь зазор С ДВУХ сторон, залей пеной и убери банку!"

	for d_raw in defs:
		var d: Dictionary = d_raw
		var btn := Button.new()
		btn.text = str(d["label"])
		btn.add_theme_font_size_override("font_size", 18)
		btn.custom_minimum_size = Vector2(210, 42)
		var tool_id: String = str(d["id"])
		btn.set_meta("tool_id", tool_id)
		btn.pressed.connect(func() -> void: _select_tool(tool_id))
		tool_bar.add_child(btn)
		tool_buttons.append(btn)

	if defs.size() > 0:
		_select_tool(str(defs[0]["id"]))

func _select_tool(tid: String) -> void:
	selected_tool = tid
	for btn in tool_buttons:
		var is_sel: bool = (str(btn.get_meta("tool_id")) == tid)
		btn.modulate = Color(1.0, 0.92, 0.45) if is_sel else Color(0.82, 0.85, 0.82)
	if sound:
		sound.play_click()
	canvas_ctrl.queue_redraw()

func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			close_board()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_1 and tool_buttons.size() >= 1:
			_select_tool(str(tool_buttons[0].get_meta("tool_id")))
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_2 and tool_buttons.size() >= 2:
			_select_tool(str(tool_buttons[1].get_meta("tool_id")))
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_3 and tool_buttons.size() >= 3:
			_select_tool(str(tool_buttons[2].get_meta("tool_id")))
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	if _is_finishing:
		_finish_timer -= delta
		if _finish_timer <= 0.0:
			active = false
			visible = false
			disarmed_success.emit(target_node)
	canvas_ctrl.queue_redraw()

func _trigger_success(msg: String) -> void:
	if _is_finishing:
		return
	_is_finishing = true
	_finish_timer = 0.85
	info_lbl.text = "ОБЕЗВРЕЖЕНО! " + msg
	if sound:
		sound.play_flag()

func _trigger_boom(reason: String) -> void:
	active = false
	visible = false
	exploded.emit(reason)

func _on_canvas_input(event: InputEvent) -> void:
	if not active or _is_finishing:
		return
	if event is InputEventMouseMotion:
		_prev_mouse_local = _mouse_local
		_mouse_local = event.position
		_handle_drag(_mouse_local, _prev_mouse_local)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_local = event.position
		if event.pressed:
			_handle_click_down(_mouse_local)
		else:
			_handle_click_up()

func _handle_click_down(pos: Vector2) -> void:
	if kind == "wire":
		var hole_pos := Vector2(540, 185)
		if selected_tool == "pin" and not wire_pinned:
			if pos.distance_to(hole_pos) < 42.0 or pos.distance_to(wire_pin_pos) < 45.0:
				wire_dragging_pin = true
		elif selected_tool == "cutters":
			# Клик по натянутой нити (x: 150..505, y ≈ 185)
			if pos.x >= 145.0 and pos.x <= 510.0 and absf(pos.y - 185.0) < 28.0:
				if not wire_pinned:
					_trigger_boom("ТЫ ПЕРЕКУСИЛ НАТЯНУТУЮ НИТЬ БЕЗ БУЛАВКИ-СТОПОРА! Пружина сработала!")
				else:
					wire_cut = true
					_trigger_success("Язычок застопорен булавкой, нить безопасно перекушена!")

	elif kind == "plush":
		if selected_tool == "scalpel" and not plush_cut_done:
			# Начинаем разрез в верхней точке шва (370, 75)
			if pos.distance_to(Vector2(370, 75)) < 38.0:
				plush_cutting = true
				plush_cut_pts = [Vector2(370, 75)]
				if sound: sound.play_click()
			else:
				info_lbl.text = "Начинай разрез скальпелем от ВЕРХНЕЙ точки шва (зелёный кружок)!"
		elif selected_tool == "pin" and plush_cut_done and not plush_pinned:
			if pos.distance_to(Vector2(370, 185)) < 34.0:
				plush_pinned = true
				_trigger_success("Шов вскрыт в обход бугров, внутренний фиксатор застопорен!")

	elif kind == "book":
		if selected_tool == "ruler" and not book_ruler_locked:
			if pos.x >= book_ruler_x - 30.0 and pos.x <= book_ruler_x + 250.0 and absf(pos.y - 246.0) < 38.0:
				book_dragging_ruler = true
		elif selected_tool == "brick" and not book_brick_placed:
			if not book_ruler_locked:
				info_lbl.text = "Сначала просунь металлическую линейку в щель под книгой!"
			elif pos.x >= 470.0 and pos.x <= 630.0 and pos.y >= 170.0 and pos.y <= 265.0:
				book_brick_placed = true
				if sound: sound.play_flag()
				info_lbl.text = "Кирпич прижал край линейки! Теперь выбери [3] Руку и сними книгу!"
		elif selected_tool == "hand":
			if pos.x >= 210.0 and pos.x <= 490.0 and pos.y >= 165.0 and pos.y <= 245.0:
				if not book_ruler_locked or not book_brick_placed:
					_trigger_boom("ТЫ ПОДНЯЛ КНИГУ, НЕ ЗАФИКСИРОВАВ КНОПКУ ЛИНЕЙКОЙ И КИРПИЧОМ!")
				else:
					book_lifted = true
					_trigger_success("Кнопка надёжно прижата линейкой и кирпичом — книга безопасно снята!")

	elif kind == "jar":
		if selected_tool == "wedge":
			var left_gap := Vector2(280, 142)
			var right_gap := Vector2(460, 142)
			if pos.distance_to(left_gap) < 42.0 and not jar_wedge_l:
				jar_wedge_l = true
				if sound: sound.play_flag()
				info_lbl.text = "Левый клин вставлен! Теперь вставь второй клин СПРАВА для равновесия!" if not jar_wedge_r else "Оба клина на месте! Теперь залей щель [2] Фиксирующей пеной!"
			elif pos.distance_to(right_gap) < 42.0 and not jar_wedge_r:
				jar_wedge_r = true
				if sound: sound.play_flag()
				info_lbl.text = "Правый клин вставлен! Теперь вставь второй клин СЛЕВА!" if not jar_wedge_l else "Оба клина на месте! Теперь залей щель [2] Фиксирующей пеной!"
		elif selected_tool == "foam":
			if not (jar_wedge_l and jar_wedge_r):
				info_lbl.text = "Сначала вставь клинья С ОБЕИХ сторон крышки, иначе пена перекосит её!"
			else:
				jar_spraying = true
		elif selected_tool == "hand":
			if pos.x >= 270.0 and pos.x <= 470.0 and pos.y >= 110.0 and pos.y <= 300.0:
				if not (jar_wedge_l and jar_wedge_r and jar_foam_done):
					_trigger_boom("КРЫШКА БАНКИ ОТСКОЧИЛА! Нужно заклинить с двух сторон и залить пеной!")
				else:
					_trigger_success("Крышка намертво заклинена и залита пеной — банка безопасно убрана!")

func _handle_click_up() -> void:
	wire_dragging_pin = false
	plush_cutting = false
	book_dragging_ruler = false
	jar_spraying = false

func _handle_drag(pos: Vector2, prev: Vector2) -> void:
	if kind == "wire" and wire_dragging_pin and not wire_pinned:
		wire_pin_pos = pos
		if pos.distance_to(Vector2(540, 185)) < 20.0:
			wire_pinned = true
			wire_dragging_pin = false
			wire_pin_pos = Vector2(540, 185)
			if sound: sound.play_flag()
			info_lbl.text = "Язычок надёжно застопорен булавкой! Теперь перекуси нить [2] Кусачками!"

	elif kind == "plush":
		if selected_tool == "probe" and not plush_cut_done:
			for l_raw in plush_lumps:
				var l: Dictionary = l_raw
				var lp: Vector2 = l["pos"]
				var lr: float = float(l["r"])
				if pos.distance_to(lp) < lr + 14.0 and not bool(l["revealed"]):
					l["revealed"] = true
					if sound: sound.play_click()
					info_lbl.text = "Щуп нащупал твёрдый бугор под тканью! Обходи его скальпелем!"
		elif selected_tool == "scalpel" and plush_cutting and not plush_cut_done:
			if plush_cut_pts.is_empty() or (plush_cut_pts[plush_cut_pts.size() - 1] as Vector2).distance_to(pos) > 7.0:
				plush_cut_pts.append(pos)
			# Проверка: задел ли скальпель опасный твёрдый бугор!
			for l_raw2 in plush_lumps:
				var l2: Dictionary = l_raw2
				var lp2: Vector2 = l2["pos"]
				var lr2: float = float(l2["r"])
				if pos.distance_to(lp2) < lr2 - 4.0:
					_trigger_boom("СКАЛЬПЕЛЬ ЗАДЕЛ ТВЁРДЫЙ БУГОР ПОД ТКАНЬЮ! Сначала прощупывай Щупом [1]!")
					return
			# Дошли до нижней точки шва (370, 295)
			if pos.distance_to(Vector2(370, 295)) < 32.0:
				plush_cut_done = true
				plush_cutting = false
				if sound: sound.play_flag()
				info_lbl.text = "Ткань раскрыта! Вставь [3] Булавку-стопор в отверстие фиксатора!"

	elif kind == "book" and book_dragging_ruler and not book_ruler_locked:
		var dy: float = absf(pos.y - 246.0)
		if dy > 36.0:
			_trigger_boom("ЛИНЕЙКА ПЕРЕКОСИЛА И КАЧНУЛА КНИГУ! Веди строго горизонтально в щель!")
			return
		var dx: float = pos.x - prev.x
		if dx < 0.0:
			book_ruler_x = clampf(book_ruler_x + dx, 330.0, 585.0)
			if book_ruler_x <= 345.0:
				book_ruler_locked = true
				book_dragging_ruler = false
				if sound: sound.play_flag()
				info_lbl.text = "Линейка накрыла кнопку! Теперь поставь [2] Кирпич на правый край линейки!"

	elif kind == "jar" and jar_spraying and not jar_foam_done:
		if pos.x >= 290.0 and pos.x <= 450.0 and absf(pos.y - 142.0) < 22.0:
			if jar_foam_pts.is_empty() or (jar_foam_pts[jar_foam_pts.size() - 1] as Vector2).distance_to(pos) > 10.0:
				jar_foam_pts.append(pos)
				if sound: sound.play_tone(180.0, 0.03, 0.12, 0.85)
			if jar_foam_pts.size() >= 10:
				jar_foam_done = true
				jar_spraying = false
				if sound: sound.play_flag()
				info_lbl.text = "Пена застыла! Теперь выбери [3] Руку и спокойно убери банку!"

# --- ВЕКТОРНАЯ ОТРИСОВКА ВСЕХ 4 СЦЕН КРУПНЫМ ПЛАНОМ ---
func _on_canvas_draw() -> void:
	# Фон рабочего стола
	canvas_ctrl.draw_rect(Rect2(Vector2.ZERO, Vector2(CANVAS_W, CANVAS_H)), Color(0.14, 0.15, 0.14))
	canvas_ctrl.draw_rect(Rect2(Vector2(2, 2), Vector2(CANVAS_W - 4, CANVAS_H - 4)), Color(0.32, 0.36, 0.30), false, 2.0)

	if kind == "wire":
		_draw_wire_scene()
	elif kind == "plush":
		_draw_plush_scene()
	elif kind == "book":
		_draw_book_scene()
	elif kind == "jar":
		_draw_jar_scene()

	# Иконка активного инструмента на курсоре
	_draw_tool_cursor()

func _draw_wire_scene() -> void:
	# Рама/дверца слева
	canvas_ctrl.draw_rect(Rect2(45, 55, 110, 250), Color(0.42, 0.30, 0.20))
	canvas_ctrl.draw_rect(Rect2(45, 55, 110, 250), Color(0.24, 0.17, 0.11), false, 3.0)
	# Крючок на раме
	canvas_ctrl.draw_circle(Vector2(155, 185), 9.0, Color(0.75, 0.72, 0.65))

	# Корпус пружинного узла справа
	canvas_ctrl.draw_rect(Rect2(505, 125, 165, 120), Color(0.26, 0.30, 0.26))
	canvas_ctrl.draw_rect(Rect2(505, 125, 165, 120), Color(0.50, 0.55, 0.48), false, 2.5)
	# Сжатая пружина (слегка дрожит, пока не вставлена булавка!)
	var vib: float = 0.0 if wire_pinned else sin(_t * 28.0) * 2.5
	for i in range(6):
		var sx: float = 570.0 + i * 14.0
		canvas_ctrl.draw_line(Vector2(sx, 160 + vib), Vector2(sx + 7, 210 + vib), Color(0.78, 0.80, 0.82), 3.0)
	# Подпружиненный язычок с отверстием под булавку!
	canvas_ctrl.draw_rect(Rect2(512, 165 + vib, 56, 40), Color(0.62, 0.64, 0.60))
	canvas_ctrl.draw_circle(Vector2(540, 185 + vib), 11.0, Color(0.10, 0.11, 0.10))
	canvas_ctrl.draw_arc(Vector2(540, 185 + vib), 12.0, 0.0, TAU, 24, Color(1.0, 0.88, 0.35), 2.5)

	# Натянутая красная нить (или 2 обвисших конца после перекусывания)
	if not wire_cut:
		canvas_ctrl.draw_line(Vector2(155, 185), Vector2(512, 185 + vib), Color(0.96, 0.22, 0.18), 4.0)
	else:
		canvas_ctrl.draw_line(Vector2(155, 185), Vector2(245, 255), Color(0.75, 0.22, 0.18), 3.0)
		canvas_ctrl.draw_line(Vector2(512, 185), Vector2(440, 245), Color(0.75, 0.22, 0.18), 3.0)

	# Булавка-стопор (либо висит сверху, либо вставлена в отверстие!)
	var p: Vector2 = wire_pin_pos
	canvas_ctrl.draw_line(p + Vector2(0, -34), p + Vector2(0, 22), Color(0.95, 0.88, 0.35), 5.0)
	canvas_ctrl.draw_arc(p + Vector2(0, -40), 10.0, 0.0, TAU, 20, Color(0.95, 0.88, 0.35), 3.0)

func _draw_plush_scene() -> void:
	# Силуэт спинки плюшевого мишки
	canvas_ctrl.draw_rect(Rect2(200, 35, 340, 290), Color(0.62, 0.38, 0.22))
	canvas_ctrl.draw_rect(Rect2(200, 35, 340, 290), Color(0.40, 0.24, 0.14), false, 4.0)

	# Вертикальный шов по центру
	for y in range(75, 295, 16):
		canvas_ctrl.draw_line(Vector2(370, y), Vector2(370, y + 9), Color(0.92, 0.86, 0.72), 2.5)
	# Точки старта и финиша шва
	canvas_ctrl.draw_circle(Vector2(370, 75), 11.0, Color(0.35, 0.95, 0.45))
	canvas_ctrl.draw_circle(Vector2(370, 295), 11.0, Color(0.35, 0.95, 0.45))

	# Скрытые твёрдые бугры (видны ТОЛЬКО после прощупывания щупом!)
	for l_raw in plush_lumps:
		var l: Dictionary = l_raw
		if bool(l["revealed"]):
			var lp: Vector2 = l["pos"]
			var lr: float = float(l["r"])
			canvas_ctrl.draw_circle(lp, lr, Color(0.85, 0.20, 0.18, 0.45))
			canvas_ctrl.draw_arc(lp, lr, 0.0, TAU, 28, Color(1.0, 0.32, 0.25), 2.5)

	# Линия разреза скальпелем
	if plush_cut_pts.size() >= 2:
		for i in range(plush_cut_pts.size() - 1):
			var p1: Vector2 = plush_cut_pts[i]
			var p2: Vector2 = plush_cut_pts[i + 1]
			canvas_ctrl.draw_line(p1, p2, Color(0.16, 0.10, 0.08), 6.0)

	# Когда разрез закончен — раскрывается внутренний фиксатор!
	if plush_cut_done:
		canvas_ctrl.draw_rect(Rect2(315, 130, 110, 110), Color(0.18, 0.20, 0.18))
		canvas_ctrl.draw_rect(Rect2(335, 155, 70, 60), Color(0.55, 0.58, 0.52))
		canvas_ctrl.draw_circle(Vector2(370, 185), 14.0, Color(0.10, 0.10, 0.10))
		canvas_ctrl.draw_arc(Vector2(370, 185), 15.0, 0.0, TAU, 24, Color(1.0, 0.90, 0.35), 3.0)
		if plush_pinned:
			canvas_ctrl.draw_circle(Vector2(370, 185), 11.0, Color(0.35, 0.98, 0.48))

func _draw_book_scene() -> void:
	# Пол (вид сбоку вразрез!)
	canvas_ctrl.draw_rect(Rect2(30, 260, 680, 70), Color(0.30, 0.23, 0.17))
	canvas_ctrl.draw_line(Vector2(30, 260), Vector2(710, 260), Color(0.55, 0.44, 0.32), 3.0)

	# Сжатая кнопка-язычок под книгой
	var btn_h: float = 16.0 if not book_lifted else 16.0
	canvas_ctrl.draw_rect(Rect2(325, 260 - btn_h, 52, btn_h), Color(0.92, 0.22, 0.18))

	# Сама книга (поднимается вверх, если безопасно сняли!)
	var book_y: float = 175.0 if not book_lifted else 65.0
	canvas_ctrl.draw_rect(Rect2(215, book_y, 270, 66), Color(0.22, 0.34, 0.58))
	canvas_ctrl.draw_rect(Rect2(223, book_y + 8, 254, 50), Color(0.92, 0.88, 0.78))
	canvas_ctrl.draw_rect(Rect2(215, book_y, 270, 66), Color(0.12, 0.18, 0.32), false, 3.0)

	# Узкая щель-коридор для линейки
	canvas_ctrl.draw_line(Vector2(210, 246), Vector2(640, 246), Color(0.95, 0.88, 0.40, 0.35), 2.0)

	# Металлическая линейка (тащится влево в щель!)
	var r_col := Color(0.35, 0.95, 0.50) if book_ruler_locked else Color(0.76, 0.82, 0.86)
	canvas_ctrl.draw_rect(Rect2(book_ruler_x, 241, 240, 12), r_col)
	canvas_ctrl.draw_rect(Rect2(book_ruler_x, 241, 240, 12), Color(0.20, 0.24, 0.26), false, 2.0)

	# Кирпич-груз на правом краю линейки
	if book_brick_placed:
		canvas_ctrl.draw_rect(Rect2(500, 188, 96, 53), Color(0.74, 0.30, 0.20))
		canvas_ctrl.draw_rect(Rect2(500, 188, 96, 53), Color(0.42, 0.16, 0.10), false, 3.0)
	elif book_ruler_locked:
		# Пунктирная зона для кирпича
		canvas_ctrl.draw_rect(Rect2(500, 188, 96, 53), Color(1.0, 0.85, 0.35, 0.45), false, 2.5)

func _draw_jar_scene() -> void:
	# Стол
	canvas_ctrl.draw_rect(Rect2(30, 295, 680, 45), Color(0.34, 0.24, 0.17))
	# Корпус банки
	canvas_ctrl.draw_rect(Rect2(275, 152, 190, 143), Color(0.56, 0.32, 0.14))
	canvas_ctrl.draw_rect(Rect2(275, 195, 190, 62), Color(0.92, 0.74, 0.20)) # этикетка кваса
	canvas_ctrl.draw_rect(Rect2(275, 152, 190, 143), Color(0.28, 0.16, 0.08), false, 3.0)

	# Упругая пружинная пластина в зазоре
	canvas_ctrl.draw_line(Vector2(310, 152), Vector2(370, 134), Color(0.95, 0.25, 0.20), 4.0)
	canvas_ctrl.draw_line(Vector2(430, 152), Vector2(370, 134), Color(0.95, 0.25, 0.20), 4.0)

	# Приоткрытая металлическая крышка (слегка дрожит, пока нет обоих клиньев!)
	var tilt: float = 0.0 if (jar_wedge_l and jar_wedge_r) else sin(_t * 16.0) * 3.0
	canvas_ctrl.draw_rect(Rect2(265, 108 + tilt, 210, 24), Color(0.80, 0.82, 0.84))
	canvas_ctrl.draw_rect(Rect2(265, 108 + tilt, 210, 24), Color(0.35, 0.38, 0.40), false, 2.5)

	# Зоны для клиньев слева и справа
	if jar_wedge_l:
		canvas_ctrl.draw_colored_polygon(PackedVector2Array([Vector2(262, 132), Vector2(305, 138), Vector2(262, 152)]), Color(0.82, 0.64, 0.32))
	else:
		canvas_ctrl.draw_arc(Vector2(280, 142), 18.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.35, 0.7), 2.5)

	if jar_wedge_r:
		canvas_ctrl.draw_colored_polygon(PackedVector2Array([Vector2(478, 132), Vector2(435, 138), Vector2(478, 152)]), Color(0.82, 0.64, 0.32))
	else:
		canvas_ctrl.draw_arc(Vector2(460, 142), 18.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.35, 0.7), 2.5)

	# Фиксирующая пена в зазоре!
	for fp_raw in jar_foam_pts:
		var fp: Vector2 = fp_raw
		canvas_ctrl.draw_circle(fp, 11.0, Color(0.96, 0.92, 0.76))

func _draw_tool_cursor() -> void:
	var m: Vector2 = _mouse_local
	if m.x <= 2.0 or m.y <= 2.0 or m.x >= CANVAS_W - 2.0 or m.y >= CANVAS_H - 2.0:
		return
	var col := Color(1.0, 0.92, 0.45)
	if selected_tool == "cutters" or selected_tool == "scalpel":
		col = Color(1.0, 0.45, 0.35)
	elif selected_tool == "probe" or selected_tool == "ruler":
		col = Color(0.45, 0.90, 1.0)
	elif selected_tool == "foam":
		col = Color(0.96, 0.92, 0.72)
	canvas_ctrl.draw_arc(m, 11.0, 0.0, TAU, 20, col, 2.5)
	canvas_ctrl.draw_line(m + Vector2(-6, 0), m + Vector2(6, 0), col, 2.0)
	canvas_ctrl.draw_line(m + Vector2(0, -6), m + Vector2(0, 6), col, 2.0)
