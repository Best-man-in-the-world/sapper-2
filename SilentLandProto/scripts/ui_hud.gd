extends CanvasLayer
class_name UiHud

var tool_label: Label
var hint_label: Label
var status_label: Label
var hover_label: Label
var toast_label: Label
var summary_label: Label

# [1] Боковой свет
var light_panel: PanelContainer
var angle_lbl: Label
var angle_bar: ProgressBar

# [2] Зеркало
var mirror_box: VBoxContainer
var mirror_rect: TextureRect
var mirror_caption: Label
var mirror_scan_bar: ProgressBar
var mirror_danger_bar: ProgressBar
var mirror_depth_lbl: Label
var mirror_viewport: SubViewport
var mirror_camera: Camera3D
var mirror_light: SpotLight3D

# [3] Кисточка (слой за слоем)
var brush_panel: PanelContainer
var brush_clean_bar: ProgressBar
var brush_press_bar: ProgressBar
var brush_lbl: Label

const DisarmBoardScript = preload("res://scripts/disarm_board.gd")

# [4] Предметный крупный план обезвреживания (без QTE!)
var disarm_board: Control

# Вспышка гибели
var flash_rect: ColorRect
var death_label: Label

var _toast_timer: float = 0.0

func _ready() -> void:
	layer = 10
	_build_top_bar()
	_build_light_panel()
	_build_brush_panel()
	_build_mirror_widget()
	_build_bottom_and_summary()
	disarm_board = DisarmBoardScript.new()
	add_child(disarm_board)
	_build_flash_overlay()

func _make_panel_style(bg: Color = Color(0.07, 0.08, 0.07, 0.90), border: Color = Color(0.48, 0.56, 0.44, 0.90)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 12)
	panel.custom_minimum_size = Vector2(860, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)

	tool_label = Label.new()
	tool_label.add_theme_font_size_override("font_size", 25)
	tool_label.modulate = Color(0.99, 0.96, 0.86)
	vb.add_child(tool_label)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.modulate = Color(0.86, 0.92, 0.86)
	vb.add_child(hint_label)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.modulate = Color(1.0, 0.86, 0.36)
	vb.add_child(status_label)

	panel.add_child(vb)
	add_child(panel)

func _build_light_panel() -> void:
	light_panel = PanelContainer.new()
	light_panel.position = Vector2(14, 148)
	light_panel.custom_minimum_size = Vector2(440, 0)
	light_panel.add_theme_stylebox_override("panel", _make_panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)

	angle_lbl = Label.new()
	angle_lbl.text = "Угол света: зажми ПКМ / Shift и зайди сбоку"
	angle_lbl.add_theme_font_size_override("font_size", 18)
	vb.add_child(angle_lbl)

	angle_bar = ProgressBar.new()
	angle_bar.max_value = 100.0
	angle_bar.custom_minimum_size = Vector2(400, 26)
	angle_bar.modulate = Color(1.0, 0.84, 0.35)
	vb.add_child(angle_bar)

	light_panel.add_child(vb)
	add_child(light_panel)

func _build_brush_panel() -> void:
	brush_panel = PanelContainer.new()
	brush_panel.position = Vector2(14, 148)
	brush_panel.custom_minimum_size = Vector2(440, 0)
	brush_panel.add_theme_stylebox_override("panel", _make_panel_style())
	brush_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)

	brush_lbl = Label.new()
	brush_lbl.text = "Расчистка слоёв: 0%"
	brush_lbl.add_theme_font_size_override("font_size", 18)
	vb.add_child(brush_lbl)

	brush_clean_bar = ProgressBar.new()
	brush_clean_bar.max_value = 100.0
	brush_clean_bar.custom_minimum_size = Vector2(400, 24)
	brush_clean_bar.modulate = Color(0.45, 0.95, 0.55)
	vb.add_child(brush_clean_bar)

	var p_lbl := Label.new()
	p_lbl.text = "Давление на грунт (не три слишком резко!):"
	p_lbl.add_theme_font_size_override("font_size", 17)
	vb.add_child(p_lbl)

	brush_press_bar = ProgressBar.new()
	brush_press_bar.max_value = 100.0
	brush_press_bar.custom_minimum_size = Vector2(400, 20)
	brush_press_bar.modulate = Color(1.0, 0.32, 0.22)
	vb.add_child(brush_press_bar)

	brush_panel.add_child(vb)
	add_child(brush_panel)

func _build_mirror_widget() -> void:
	mirror_viewport = SubViewport.new()
	mirror_viewport.size = Vector2i(320, 320)
	mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mirror_camera = Camera3D.new()
	mirror_camera.fov = 54.0
	mirror_light = SpotLight3D.new()
	mirror_light.light_color = Color(1.0, 0.96, 0.86)
	mirror_light.light_energy = 8.5
	mirror_light.spot_range = 4.5
	mirror_light.spot_angle = 26.0
	mirror_camera.add_child(mirror_light)
	mirror_viewport.add_child(mirror_camera)
	add_child(mirror_viewport)

	mirror_box = VBoxContainer.new()
	mirror_box.visible = false
	mirror_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mirror_box.add_theme_constant_override("separation", 6)

	mirror_rect = TextureRect.new()
	mirror_rect.custom_minimum_size = Vector2(300, 300)
	mirror_rect.texture = mirror_viewport.get_texture()
	mirror_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	float d = distance(UV, vec2(0.5));
	if (d > 0.49) discard;
	vec4 tex = texture(TEXTURE, UV);
	float vig = smoothstep(0.49, 0.25, d);
	float border = smoothstep(0.458, 0.488, d);
	float cross = max(step(abs(UV.x - 0.5), 0.004) * step(abs(UV.y - 0.5), 0.045),
	                  step(abs(UV.y - 0.5), 0.004) * step(abs(UV.x - 0.5), 0.045));
	vec3 col = tex.rgb * mix(0.45, 1.0, vig);
	col = mix(col, vec3(0.95, 0.92, 0.70), cross * 0.55);
	COLOR = vec4(mix(col, vec3(0.88, 0.90, 0.84), border), 1.0);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	mirror_rect.material = sm
	mirror_box.add_child(mirror_rect)

	var cap_panel := PanelContainer.new()
	cap_panel.add_theme_stylebox_override("panel", _make_panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)

	mirror_caption = Label.new()
	mirror_caption.add_theme_font_size_override("font_size", 18)
	mirror_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(mirror_caption)

	mirror_depth_lbl = Label.new()
	mirror_depth_lbl.add_theme_font_size_override("font_size", 16)
	mirror_depth_lbl.modulate = Color(0.82, 0.90, 0.84)
	mirror_depth_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(mirror_depth_lbl)

	var l_scan := Label.new()
	l_scan.text = "Фиксация детали:"
	l_scan.add_theme_font_size_override("font_size", 16)
	vb.add_child(l_scan)
	mirror_scan_bar = ProgressBar.new()
	mirror_scan_bar.max_value = 100.0
	mirror_scan_bar.custom_minimum_size = Vector2(280, 20)
	mirror_scan_bar.modulate = Color(0.42, 0.95, 0.52)
	vb.add_child(mirror_scan_bar)

	var l_dang := Label.new()
	l_dang.text = "Риск зацепить нить:"
	l_dang.add_theme_font_size_override("font_size", 16)
	vb.add_child(l_dang)
	mirror_danger_bar = ProgressBar.new()
	mirror_danger_bar.max_value = 100.0
	mirror_danger_bar.custom_minimum_size = Vector2(280, 18)
	mirror_danger_bar.modulate = Color(1.0, 0.30, 0.22)
	vb.add_child(mirror_danger_bar)

	cap_panel.add_child(vb)
	mirror_box.add_child(cap_panel)
	add_child(mirror_box)

func _build_bottom_and_summary() -> void:
	var bot_panel := PanelContainer.new()
	bot_panel.position = Vector2(120, 610)
	bot_panel.custom_minimum_size = Vector2(1040, 96)
	bot_panel.add_theme_stylebox_override("panel", _make_panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)

	hover_label = Label.new()
	hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_label.add_theme_font_size_override("font_size", 19)
	hover_label.modulate = Color(0.88, 0.95, 0.88)
	vb.add_child(hover_label)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 22)
	toast_label.modulate = Color(1.0, 0.90, 0.45)
	vb.add_child(toast_label)

	bot_panel.add_child(vb)
	add_child(bot_panel)

	var sum_panel := PanelContainer.new()
	sum_panel.position = Vector2(890, 12)
	sum_panel.custom_minimum_size = Vector2(376, 0)
	sum_panel.add_theme_stylebox_override("panel", _make_panel_style())
	summary_label = Label.new()
	summary_label.add_theme_font_size_override("font_size", 18)
	summary_label.modulate = Color(0.94, 0.96, 0.92)
	sum_panel.add_child(summary_label)
	add_child(sum_panel)

func _build_flash_overlay() -> void:
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash_rect)

	death_label = Label.new()
	death_label.set_anchors_preset(Control.PRESET_CENTER)
	death_label.position = Vector2(-380, -45)
	death_label.size = Vector2(760, 90)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.add_theme_font_size_override("font_size", 30)
	death_label.modulate = Color(0.10, 0.10, 0.10, 0.0)
	add_child(death_label)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""

func show_toast(msg: String, duration: float = 3.2) -> void:
	toast_label.text = msg
	_toast_timer = duration

func update_tool(idx: int) -> void:
	var names := {
		1: "[1] Боковой свет фонаря",
		2: "[2] Досмотровое зеркало",
		3: "[3] Кисточка (слой за слоем)",
		4: "[4] Обезвреживание ловушек",
	}
	var hints := {
		1: "Держи ПКМ/Shift и зайди СБОКУ от объекта | E — бытовое действие",
		2: "У зелёного кольца держи ЛКМ, води мышью + Колёсико (глубина)",
		3: "У кучи листвы/грязи держи ЛКМ и плавно смахивай слои мышью",
		4: "У оранжевого кольца нажми ЛКМ — откроется крупный план (булавка, кусачки, скальпель, линейка, клинья)",
	}
	tool_label.text = "%s   (1–4)" % names.get(idx, "")
	hint_label.text = hints.get(idx, "")
	light_panel.visible = (idx == 1)
	brush_panel.visible = (idx == 3)

func update_light_angle(pct: float, txt: String) -> void:
	angle_bar.value = pct
	angle_lbl.text = txt

func update_brush_ui(clean_pct: float, press_pct: float) -> void:
	brush_clean_bar.value = clean_pct
	brush_lbl.text = "Расчистка слоёв (плавно води мышью): %d%%" % int(round(clean_pct))
	brush_press_bar.value = press_pct

func set_mirror_state(active: bool, cam_pos: Vector3, look_target: Vector3, mouse_pos: Vector2, caption: String = "", scan_pct: float = 0.0, danger_pct: float = 0.0, depth_m: float = 0.0) -> void:
	mirror_box.visible = active
	if active:
		mirror_camera.global_position = cam_pos
		mirror_camera.look_at(look_target, Vector3.UP)
		mirror_caption.text = caption
		mirror_depth_lbl.text = "Глубина штанги (Колёсико): %d см" % int(round(depth_m * 100.0))
		mirror_scan_bar.value = scan_pct
		mirror_danger_bar.value = danger_pct
		mirror_box.position = Vector2(clampf(mouse_pos.x + 28.0, 20.0, 910.0), clampf(mouse_pos.y - 210.0, 60.0, 175.0))

func trigger_white_flash(reason: String) -> void:
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.96)
	death_label.text = "%s\n(Перезапуск через 1.8 сек...)" % reason
	death_label.modulate = Color(0.10, 0.10, 0.10, 1.0)
