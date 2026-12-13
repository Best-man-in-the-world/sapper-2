extends Node3D

# Прототип «Тихая земля»: [1] Боковой свет, [2] Зеркало, [3] Кисточка (слой за слоем), [4] 3-шаговое обезвреживание
# Godot 4.8, строгая типизация
var world_refs: Dictionary = {}
var cam_iso: CameraIso
var hud: UiHud
var sound: SoundSynth

var player: CharacterBody3D
var player_mesh: MeshInstance3D
var flashlight: SpotLight3D
var mirror_stick: MeshInstance3D
var brush_mesh: MeshInstance3D
var mirror_rings: Array[MeshInstance3D] = []
var disarm_rings: Array[MeshInstance3D] = []

var current_tool: int = 1
var aim_point: Vector3 = Vector3.ZERO
var prev_mouse_pos: Vector2 = Vector2.ZERO
var mouse_speed: float = 0.0
var is_dead: bool = false
var dead_timer: float = 0.0
var t_clock: float = 0.0

# [2] Зеркало
var mirror_depth: float = 0.0
var mirror_scan_progress: float = 0.0
var mirror_danger: float = 0.0
var mirror_active_now: bool = false
var mirror_smooth_yaw: float = 0.0
var mirror_smooth_pitch: float = 0.0

# [3] Кисточка (слой за слоем)
var brush_pressure: float = 0.0
var dirt_particles: Array[Dictionary] = []

# [4] Крупный план обезвреживания (DisarmBoard)
var disarm_active: bool = false

# Сводка
var clues_found: int = 0
var mirror_found: int = 0
var disarmed_count: int = 0
var collected_keys: bool = false
var collected_docs: bool = false

func _ready() -> void:
	sound = SoundSynth.new()
	add_child(sound)

	world_refs = WorldBuilder.build_world(self)
	_build_player()
	_build_rings()

	cam_iso = CameraIso.new()
	add_child(cam_iso)
	cam_iso.target = player
	cam_iso.global_position = player.global_position

	hud = UiHud.new()
	add_child(hud)
	hud.mirror_viewport.world_3d = get_world_3d()
	hud.disarm_board.sound = sound
	hud.disarm_board.disarmed_success.connect(_on_board_disarmed_success)
	hud.disarm_board.exploded.connect(_on_board_exploded)
	hud.disarm_board.closed_cancelled.connect(_on_board_closed)
	hud.update_tool(current_tool)
	_update_summary()

func _make_ring(outer_r: float, thick: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(0.05, outer_r - thick)
	tm.outer_radius = outer_r
	tm.rings = 32
	tm.ring_segments = 12
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	return mi

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = world_refs["spawn_pos"]
	player.collision_layer = 2
	player.collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.65
	col.shape = cap
	col.position = Vector3(0.0, 0.85, 0.0)
	player.add_child(col)

	player_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.30
	cm.height = 1.60
	player_mesh.mesh = cm
	player_mesh.position = Vector3(0.0, 0.82, 0.0)
	player_mesh.material_override = WorldBuilder._make_mat(Color(0.28, 0.38, 0.30))
	player.add_child(player_mesh)

	var helmet := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.25
	hm.height = 0.36
	helmet.mesh = hm
	helmet.position = Vector3(0.0, 1.56, 0.0)
	helmet.material_override = WorldBuilder._make_mat(Color(0.22, 0.28, 0.22))
	player.add_child(helmet)

	# Фонарь [1]
	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.0, 1.15, 0.0)
	flashlight.light_color = Color(1.0, 0.95, 0.80)
	flashlight.light_energy = 6.0
	flashlight.spot_range = 10.5
	flashlight.spot_angle = 30.0
	flashlight.shadow_enabled = true
	player.add_child(flashlight)

	# Штанга зеркала [2]
	mirror_stick = MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.018
	sm.bottom_radius = 0.022
	sm.height = 1.35
	mirror_stick.mesh = sm
	mirror_stick.position = Vector3(0.24, 0.72, -0.78)
	mirror_stick.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mirror_stick.material_override = WorldBuilder._make_mat(Color(0.76, 0.78, 0.80), 0.3)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.12
	dm.bottom_radius = 0.12
	dm.height = 0.02
	disc.mesh = dm
	disc.position = Vector3(0.0, -0.68, 0.0)
	disc.rotation_degrees = Vector3(35.0, 0.0, 0.0)
	disc.material_override = WorldBuilder._make_mat(Color(0.85, 0.92, 0.95), 0.08)
	mirror_stick.add_child(disc)
	mirror_stick.visible = false
	player.add_child(mirror_stick)

	# Кисточка [3]
	brush_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.05, 0.45)
	brush_mesh.mesh = bm
	brush_mesh.position = Vector3(0.22, 0.48, -0.58)
	brush_mesh.material_override = WorldBuilder._make_mat(Color(0.65, 0.48, 0.28))
	brush_mesh.visible = false
	player.add_child(brush_mesh)

	add_child(player)

func _build_rings() -> void:
	for mt: Node3D in world_refs["mirror_targets"]:
		var r := _make_ring(0.72, 0.06, Color(0.35, 0.95, 0.55, 0.65))
		r.position = Vector3(mt.global_position.x, 0.06, mt.global_position.z)
		r.visible = false
		add_child(r)
		mirror_rings.append(r)

	for dt: Node3D in world_refs["disarm_targets"]:
		var dr := _make_ring(0.68, 0.07, Color(1.0, 0.62, 0.18, 0.85))
		dr.position = Vector3(dt.global_position.x, 0.07, dt.global_position.z)
		dr.visible = false
		add_child(dr)
		disarm_rings.append(dr)

func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if not disarm_active:
			match event.physical_keycode:
				KEY_1: _select_tool(1)
				KEY_2: _select_tool(2)
				KEY_3: _select_tool(3)
				KEY_4: _select_tool(4)
				KEY_E: _handle_interact_e()
				KEY_R: get_tree().reload_current_scene()
		elif event.physical_keycode == KEY_R:
			get_tree().reload_current_scene()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if mirror_active_now:
				mirror_depth = clampf(mirror_depth + 0.04, -0.15, 0.25)
			elif not disarm_active:
				cam_iso.zoom_step(-2.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mirror_active_now:
				mirror_depth = clampf(mirror_depth - 0.04, -0.15, 0.25)
			elif not disarm_active:
				cam_iso.zoom_step(2.0)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if current_tool == 4 and not disarm_active:
				_try_start_disarm()

func _select_tool(idx: int) -> void:
	current_tool = idx
	mirror_stick.visible = (idx == 2)
	brush_mesh.visible = (idx == 3)
	for r: MeshInstance3D in mirror_rings:
		r.visible = (idx == 2)
	hud.update_tool(idx)

func _physics_process(delta: float) -> void:
	if is_dead:
		dead_timer -= delta
		if dead_timer <= 0.0:
			get_tree().reload_current_scene()
		return

	t_clock += delta
	var cur_mouse: Vector2 = get_viewport().get_mouse_position()
	mouse_speed = cur_mouse.distance_to(prev_mouse_pos) / maxf(delta, 0.001)
	prev_mouse_pos = cur_mouse

	_update_aim_point()
	_handle_movement()
	_update_flashlight_angle(delta)
	_update_mirror(delta)
	_update_brush_digging(delta)
	_update_dirt_particles(delta)
	_update_disarm_rings()
	if current_tool == 4 and not disarm_active:
		hud.status_label.text = "Подойди к оранжевому кольцу обнаруженной ловушки и нажми ЛКМ!"
	_update_hover_hint()

func _update_aim_point() -> void:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var from: Vector3 = cam_iso.camera.project_ray_origin(mouse_pos)
	var dir: Vector3 = cam_iso.camera.project_ray_normal(mouse_pos)
	if absf(dir.y) > 0.001:
		var t: float = (0.25 - from.y) / dir.y
		if t > 0.0:
			aim_point = from + dir * t

func _handle_movement() -> void:
	var input_vec := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W): input_vec.y += 1.0
	if Input.is_physical_key_pressed(KEY_S): input_vec.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): input_vec.x += 1.0

	if mirror_active_now or disarm_active:
		player.velocity = Vector3.ZERO
		player.move_and_slide()
		return

	var basis_vecs: Dictionary = cam_iso.get_screen_basis_vectors()
	var fwd: Vector3 = basis_vecs["forward"]
	var right: Vector3 = basis_vecs["right"]
	var move_dir: Vector3 = fwd * input_vec.y + right * input_vec.x
	if move_dir.length() > 0.01:
		move_dir = move_dir.normalized()

	var low_light: bool = (current_tool == 1) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_SHIFT))
	var speed: float = 2.1 if low_light else 4.2
	player.velocity = move_dir * speed
	player.move_and_slide()

	var look_pos := Vector3(aim_point.x, player.global_position.y, aim_point.z)
	if player.global_position.distance_to(look_pos) > 0.15:
		player.look_at(look_pos, Vector3.UP)

# --- [1] Боковой свет фонаря ---
func _update_flashlight_angle(delta: float) -> void:
	var low_mode: bool = (current_tool == 1) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_SHIFT))
	flashlight.visible = (current_tool == 1)
	if low_mode:
		flashlight.position.y = lerpf(flashlight.position.y, 0.42, delta * 10.0)
		flashlight.spot_angle = lerpf(flashlight.spot_angle, 18.0, delta * 10.0)
		flashlight.light_energy = 10.0
		player_mesh.scale.y = lerpf(player_mesh.scale.y, 0.78, delta * 10.0)
	else:
		flashlight.position.y = lerpf(flashlight.position.y, 1.25, delta * 10.0)
		flashlight.spot_angle = lerpf(flashlight.spot_angle, 34.0, delta * 10.0)
		flashlight.light_energy = 5.0
		player_mesh.scale.y = lerpf(player_mesh.scale.y, 1.0, delta * 10.0)

	var look_target := Vector3(aim_point.x, 0.42 if low_mode else 0.15, aim_point.z)
	if flashlight.global_position.distance_to(look_target) > 0.2:
		flashlight.look_at(look_target, Vector3.UP)

	var light_fwd: Vector3 = -flashlight.global_transform.basis.z.normalized()
	var light_flat := Vector3(light_fwd.x, 0.0, light_fwd.z).normalized()
	var best_angle_pct: float = 0.0
	var angle_status: String = "Зажми ПКМ/Shift и зайди СБОКУ от стола, картины, двери или книги"

	for clue: MeshInstance3D in world_refs["hidden_clues"]:
		var is_fixed: bool = bool(clue.get_meta("fixed", false))
		var to_clue: Vector3 = clue.global_position - flashlight.global_position
		var dist: float = to_clue.length()
		var revealed: float = float(clue.get_meta("revealed"))

		if low_mode and dist < 6.2 and light_fwd.dot(to_clue.normalized()) > 0.84:
			var ideal_dir: Vector3 = clue.get_meta("ideal_dir")
			var side_quality: float = absf(light_flat.dot(ideal_dir))
			var pct: float = side_quality * 100.0
			if pct > best_angle_pct:
				best_angle_pct = pct
				angle_status = ("СКОЛЬЗЯЩИЙ УГОЛ (%d%%) — держи луч!" % int(pct)) if side_quality > 0.65 else ("Светишь в лоб (%d%%) — обойди СБОКУ!" % int(pct))

			if side_quality > 0.65:
				revealed = minf(1.0, revealed + delta * 1.9)
				if revealed >= 0.98 and not is_fixed:
					clue.set_meta("fixed", true)
					clues_found += 1
					var linked: Node3D = clue.get_meta("linked_disarm")
					if linked:
						linked.set_meta("discovered", true)
					sound.play_flag()
					hud.show_toast("УЛИКА ЗАФИКСИРОВАНА: " + str(clue.get_meta("clue_hint")), 3.4)
					_update_summary()
			else:
				revealed = maxf(0.18 if not is_fixed else 0.75, revealed - delta * 0.8)
		elif not is_fixed:
			revealed = maxf(0.0, revealed - delta * 1.5)
		else:
			revealed = 0.75

		clue.set_meta("revealed", revealed)
		var mat: StandardMaterial3D = clue.material_override
		var col: Color = clue.get_meta("clue_color")
		mat.albedo_color = Color(col.r, col.g, col.b, revealed * 0.95)
		var lbl: Label3D = clue.get_meta("clue_label")
		if lbl:
			lbl.modulate = Color(1.0, 0.92, 0.48, revealed)

	if current_tool == 1:
		hud.update_light_angle(best_angle_pct, angle_status)
		hud.status_label.text = angle_status

# --- [2] Досмотровое зеркало ---
func _update_mirror(delta: float) -> void:
	if current_tool != 2:
		mirror_active_now = false
		hud.set_mirror_state(false, Vector3.ZERO, Vector3.ZERO, Vector2.ZERO)
		mirror_scan_progress = 0.0
		mirror_danger = 0.0
		return

	var near_mt: Node3D = null
	for mt: Node3D in world_refs["mirror_targets"]:
		if player.global_position.distance_to(mt.global_position) < 2.2:
			near_mt = mt
			break

	if near_mt and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		mirror_active_now = true
		var cam_base: Vector3 = near_mt.get_meta("cam_base")
		var look_base: Vector3 = near_mt.get_meta("look_base")
		var forward_dir: Vector3 = (look_base - cam_base).normalized()
		var cam_pos: Vector3 = cam_base + forward_dir * mirror_depth
		mirror_stick.position.z = -0.78 - mirror_depth

		var mpos: Vector2 = get_viewport().get_mouse_position()
		var target_yaw: float = (mpos.x / 1280.0 - 0.5) * 1.9
		var target_pitch: float = -(mpos.y / 720.0 - 0.5) * 1.1
		mirror_smooth_yaw = lerpf(mirror_smooth_yaw, target_yaw, clampf(delta * 9.0, 0.0, 1.0))
		mirror_smooth_pitch = lerpf(mirror_smooth_pitch, target_pitch, clampf(delta * 9.0, 0.0, 1.0))
		var side_vec: Vector3 = forward_dir.cross(Vector3.UP).normalized()
		var look_pt: Vector3 = look_base + side_vec * mirror_smooth_yaw + Vector3(0.0, mirror_smooth_pitch, 0.0)

		var target_pt: Vector3 = near_mt.get_meta("target_pt")
		var cam_dir: Vector3 = (look_pt - cam_pos).normalized()
		var to_target: Vector3 = (target_pt - cam_pos).normalized()
		var aligned: bool = cam_dir.dot(to_target) > 0.92

		var already_found: bool = bool(near_mt.get_meta("found", false))
		if aligned and not already_found:
			mirror_scan_progress = minf(100.0, mirror_scan_progress + delta * 125.0)
			if mirror_scan_progress >= 100.0:
				near_mt.set_meta("found", true)
				mirror_found += 1
				var linked: Node3D = near_mt.get_meta("linked_disarm")
				if linked:
					linked.set_meta("discovered", true)
				sound.play_flag()
				hud.show_toast(str(near_mt.get_meta("found_text")), 4.0)
				_update_summary()
		elif not already_found:
			mirror_scan_progress = maxf(0.0, mirror_scan_progress - delta * 45.0)
		else:
			mirror_scan_progress = 100.0

		if bool(near_mt.get_meta("has_wire", false)):
			var fast_move: bool = mouse_speed > 620.0
			var too_deep: bool = mirror_depth > 0.19
			if fast_move or too_deep:
				mirror_danger = minf(100.0, mirror_danger + delta * (110.0 if fast_move else 65.0))
				sound.play_click()
			else:
				mirror_danger = maxf(0.0, mirror_danger - delta * 40.0)
			if mirror_danger >= 100.0:
				_die("ЗЕРКАЛО ЗАДЕЛО НИТЬ В ЩЕЛИ!")
				return
		else:
			mirror_danger = 0.0

		var cap_txt: String = str(near_mt.get_meta("found_text")) if already_found else ("Осмотр: %s — ищи деталь перекрестием!" % str(near_mt.get_meta("title")))
		hud.set_mirror_state(true, cam_pos, look_pt, mpos, cap_txt, mirror_scan_progress, mirror_danger, mirror_depth)
		hud.status_label.text = cap_txt
	else:
		mirror_active_now = false
		mirror_depth = lerpf(mirror_depth, 0.0, delta * 8.0)
		mirror_stick.position.z = -0.78
		mirror_scan_progress = 0.0
		mirror_danger = maxf(0.0, mirror_danger - delta * 60.0)
		hud.set_mirror_state(false, Vector3.ZERO, Vector3.ZERO, Vector2.ZERO)
		if near_mt:
			hud.status_label.text = "Точка досмотра: %s — ДЕРЖИ ЛКМ и крути колёсико!" % str(near_mt.get_meta("title"))
		else:
			hud.status_label.text = "Подойди к зелёному кольцу (картина, дверь, холодильник, шкаф) и держи ЛКМ!"

# --- [3] Кисточка и совок: расчистка слой за слоем ---
func _update_brush_digging(delta: float) -> void:
	if current_tool != 3:
		brush_pressure = 0.0
		return

	var near_pile: Node3D = null
	for p: Node3D in world_refs["dig_piles"]:
		if not bool(p.get_meta("cleaned")) and player.global_position.distance_to(p.global_position) < 2.2:
			near_pile = p
			break

	if near_pile and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		brush_mesh.position.x = 0.22 + sin(t_clock * 16.0) * 0.08
		var pct: float = float(near_pile.get_meta("clean_pct"))
		if mouse_speed > 680.0:
			# Слишком резкое движение — давление на грунт!
			brush_pressure = minf(100.0, brush_pressure + delta * 120.0)
			sound.play_click()
			if brush_pressure >= 100.0 and bool(near_pile.get_meta("is_mine")):
				_die("ТЫ НАДАВИЛ НА ГРУНТ СЛИШКОМ РЕЗКО! (Мина под грязью сработала!)")
				return
		elif mouse_speed > 35.0:
			# Плавное смахивание слоёв грязи!
			brush_pressure = maxf(0.0, brush_pressure - delta * 35.0)
			pct = minf(100.0, pct + delta * 32.0)
			near_pile.set_meta("clean_pct", pct)
			_apply_pile_layers_visual(near_pile, pct)
			if randf() < 0.35:
				_spawn_dirt_puff(near_pile.global_position + Vector3(0.0, 0.16, 0.0))
			if int(pct) % 12 == 0:
				sound.play_tone(240.0, 0.03, 0.14, 0.75)

		if pct >= 100.0:
			near_pile.set_meta("cleaned", true)
			sound.play_flag()
			if bool(near_pile.get_meta("is_mine")):
				near_pile.set_meta("discovered", true)
				hud.show_toast("РАСЧИЩЕНО! Под грязью корпус мины! Теперь обезвредь на [4]!", 4.0)
			else:
				hud.show_toast("РАСЧИЩЕНО! Обычная старая консервная банка — мусор, безопасно!", 3.5)
			_update_summary()

		hud.update_brush_ui(pct, brush_pressure)
		hud.status_label.text = "КИСТОЧКА: плавно води мышью из стороны в сторону, не дави резко!"
	else:
		brush_mesh.position.x = 0.22
		brush_pressure = maxf(0.0, brush_pressure - delta * 55.0)
		var pct_show: float = float(near_pile.get_meta("clean_pct")) if near_pile else 0.0
		hud.update_brush_ui(pct_show, brush_pressure)
		if near_pile:
			hud.status_label.text = "Рядом куча грязи/листвы — ДЕРЖИ ЛКМ и плавно смахивай слои мышью!"
		else:
			hud.status_label.text = "Подойди к куче листвы или насыпи грязи справа в комнате и держи ЛКМ!"

func _apply_pile_layers_visual(pile: Node3D, pct: float) -> void:
	var layers: Array = pile.get_meta("layers")
	# 4 слоя исчезают по очереди: 0..25%, 25..50%, 50..75%, 75..100%
	for i in range(layers.size()):
		var layer_idx_top: int = layers.size() - 1 - i
		var mi: MeshInstance3D = layers[layer_idx_top]
		var start_p: float = i * 25.0
		var local_t: float = clampf((pct - start_p) / 25.0, 0.0, 1.0)
		var sc: float = 1.0 - local_t
		mi.visible = sc > 0.05
		mi.scale = Vector3(maxf(0.05, sc), maxf(0.05, sc), maxf(0.05, sc))

func _spawn_dirt_puff(origin: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.07)
	mi.mesh = bm
	mi.position = origin + Vector3(randf_range(-0.22, 0.22), 0.0, randf_range(-0.22, 0.22))
	mi.material_override = WorldBuilder._make_mat(Color(0.42, 0.29, 0.16))
	add_child(mi)
	var vel := Vector3(randf_range(-1.1, 1.1), randf_range(0.7, 1.4), randf_range(-1.1, 1.1))
	dirt_particles.append({"node": mi, "vel": vel, "life": 0.45})

func _update_dirt_particles(delta: float) -> void:
	var i: int = dirt_particles.size() - 1
	while i >= 0:
		var p: Dictionary = dirt_particles[i]
		var life: float = float(p["life"]) - delta
		var mi: MeshInstance3D = p["node"]
		if life <= 0.0:
			mi.queue_free()
			dirt_particles.remove_at(i)
		else:
			var vel: Vector3 = p["vel"]
			vel.y -= 4.2 * delta
			mi.position += vel * delta
			mi.scale = Vector3.ONE * clampf(life / 0.45, 0.1, 1.0)
			p["vel"] = vel
			p["life"] = life
		i -= 1

# --- [4] 3-шаговое обезвреживание обнаруженных ловушек ---
func _update_disarm_rings() -> void:
	for i in range(world_refs["disarm_targets"].size()):
		var dt: Node3D = world_refs["disarm_targets"][i]
		var r: MeshInstance3D = disarm_rings[i]
		var can_show: bool = (current_tool == 4) and bool(dt.get_meta("discovered")) and not bool(dt.get_meta("disarmed"))
		r.visible = can_show

func _try_start_disarm() -> void:
	for dt: Node3D in world_refs["disarm_targets"]:
		if not bool(dt.get_meta("disarmed")) and player.global_position.distance_to(dt.global_position) < 2.6:
			if not bool(dt.get_meta("discovered")):
				hud.show_toast("Сначала ОБНАРУЖЬ ловушку Фонарём [1], Зеркалом [2] или Кисточкой [3]!", 3.2)
				return
			disarm_active = true
			cam_iso.set_focus_zoom(true)
			var kind_str: String = str(dt.get_meta("trap_type", "wire"))
			var title_str: String = str(dt.get_meta("disarm_title", "Ловушка"))
			hud.disarm_board.open_board(dt, kind_str, title_str)
			return
	hud.show_toast("Подойди к оранжевому кольцу обнаруженной ловушки и нажми ЛКМ!")

func _on_board_closed() -> void:
	disarm_active = false
	cam_iso.set_focus_zoom(false)
	hud.show_toast("Ты отошёл от предмета.")

func _on_board_exploded(reason: String) -> void:
	disarm_active = false
	cam_iso.set_focus_zoom(false)
	_die(reason)

func _on_board_disarmed_success(dt: Node3D) -> void:
	disarm_active = false
	cam_iso.set_focus_zoom(false)
	if dt == null:
		return
	dt.set_meta("disarmed", true)
	dt.set_meta("is_trap", false)
	disarmed_count += 1
	var title: String = str(dt.get_meta("disarm_title"))
	WorldBuilder._add_label(dt, Vector3(0.0, 0.58, 0.0), "ОБЕЗВРЕЖЕНО", Color(0.45, 1.0, 0.55), 20)
	hud.show_toast("ОБЕЗВРЕЖЕНО: %s! Теперь можно безопасно поправить/взять на [E]!" % title, 4.0)
	_update_summary()

# --- Бытовое действие на [E] (соблазн поправить картину / закрыть холодильник / поднять книгу!) ---
func _update_hover_hint() -> void:
	for item: StaticBody3D in world_refs["collectibles"]:
		if is_instance_valid(item) and not bool(item.get_meta("collected")) and player.global_position.distance_to(item.global_position) < 2.2:
			var act: String = str(item.get_meta("habit_action", "Взять [E]"))
			hud.hover_label.text = "Бытовое действие: %s — %s" % [str(item.get_meta("title")), act]
			return
	hud.hover_label.text = "[1] Фонарь  |  [2] Зеркало  |  [3] Кисточка (слой за слоем)  |  [4] Обезвредить  |  [R] Рестарт"

func _handle_interact_e() -> void:
	for item: StaticBody3D in world_refs["collectibles"]:
		if is_instance_valid(item) and not bool(item.get_meta("collected")) and player.global_position.distance_to(item.global_position) < 2.2:
			if bool(item.get_meta("is_trap", false)):
				_die("СРАБОТАЛА ЛОВУШКА НА ПРИВЫЧКУ! (%s — нужно было сначала проверить и обезвредить [4]!)" % str(item.get_meta("title")))
				return
			var title: String = str(item.get_meta("title", ""))
			if bool(item.get_meta("is_picture", false)):
				item.rotation_degrees = Vector3.ZERO # Кривая картина красиво выравнивается!
				item.set_meta("collected", true)
				sound.play_flag()
				hud.show_toast("Картина безопасно поправлена!")
				return
			if "Ключ" in title: collected_keys = true
			if "Документ" in title: collected_docs = true
			item.set_meta("collected", true)
			if "Ключ" in title or "Документ" in title or "книга" in title or "Банка" in title:
				item.visible = false
			sound.play_flag()
			hud.show_toast("Выполнено безопасно: " + title)
			_update_summary()
			return

func _die(reason: String) -> void:
	is_dead = true
	dead_timer = 1.8
	sound.play_explosion()
	hud.trigger_white_flash(reason)

func _update_summary() -> void:
	var total_traps: int = world_refs["disarm_targets"].size()
	hud.summary_label.text = "ЖУРНАЛ КОМНАТЫ:\n• Обезврежено ловушек: %d / %d\n• Улик фонарём: %d | Зеркалом: %d\n• Ключи: %s | Документы: %s" % [
		disarmed_count, total_traps,
		clues_found, mirror_found,
		"ДА" if collected_keys else "нет",
		"ДА" if collected_docs else "нет",
	]
