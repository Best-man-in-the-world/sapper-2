extends Node
class_name WorldBuilder

# Детализированный интерьер осеннего дома (14x12 м) с честными коллизиями и аккуратными 3D-подписями
static func build_world(root: Node3D) -> Dictionary:
	var refs := {
		"hidden_clues": [],
		"mirror_targets": [],
		"dig_piles": [],
		"disarm_targets": [],
		"collectibles": [],
		"spawn_pos": Vector3(0.0, 0.0, 3.8),
	}

	_setup_lighting(root)
	_build_room_shell(root)
	_build_table_zone(root, refs)
	_build_picture_zone(root, refs)
	_build_shed_door_zone(root, refs)
	_build_cabinet_and_fridge(root, refs)
	_build_dig_piles_and_book(root, refs)

	return refs

static func _make_noise_mat(base_col: Color, roughness: float = 0.88, scale_freq: float = 0.08, emission: Color = Color.BLACK, transparent: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = base_col
	m.roughness = roughness
	var ntex := NoiseTexture2D.new()
	ntex.width = 128
	ntex.height = 128
	var noise := FastNoiseLite.new()
	noise.frequency = scale_freq
	ntex.noise = noise
	var grad := Gradient.new()
	grad.set_color(0, Color(0.82, 0.82, 0.82))
	grad.set_color(1, Color(1.0, 1.0, 1.0))
	ntex.color_ramp = grad
	m.albedo_texture = ntex
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.6
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func _make_mat(color: Color, roughness: float = 0.85, emission: Color = Color.BLACK, transparent: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.6
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func _bm(sz: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = sz
	return m

static func _cm(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m

static func _add_part(parent: Node3D, mesh_res: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_res
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_solid(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, name_str: String = "Solid") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name_str
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	_add_part(body, _bm(size), Vector3.ZERO, mat)
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)
	parent.add_child(body)
	return body

# Компактные, аккуратные 3D-подписи (не захламляют экран!)
static func _add_label(parent: Node3D, pos: Vector3, text: String, color: Color = Color(0.92, 0.90, 0.84), fsize: int = 22) -> Label3D:
	var lbl := Label3D.new()
	lbl.position = pos
	lbl.text = text
	lbl.font_size = fsize
	lbl.pixel_size = 0.0062
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = color
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.05, 0.04, 0.92)
	parent.add_child(lbl)
	return lbl

static func _add_clue(parent: Node3D, pos: Vector3, size: Vector3, color: Color, hint: String, ideal_dir: Vector3, linked_disarm: Node3D, refs: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _bm(size)
	mi.position = pos
	var mat := _make_mat(Color(color.r, color.g, color.b, 0.0), 0.3, color, true)
	mat.emission_energy_multiplier = 2.0
	mi.material_override = mat
	mi.set_meta("clue_color", color)
	mi.set_meta("clue_hint", hint)
	mi.set_meta("ideal_dir", ideal_dir.normalized())
	mi.set_meta("revealed", 0.0)
	mi.set_meta("fixed", false)
	mi.set_meta("linked_disarm", linked_disarm)
	var lbl := _add_label(mi, Vector3(0.0, 0.38, 0.0), hint, Color(1.0, 0.90, 0.45, 0.0), 20)
	mi.set_meta("clue_label", lbl)
	parent.add_child(mi)
	refs["hidden_clues"].append(mi)
	return mi

static func _register_disarm_target(node: Node3D, title: String, trap_type: String, refs: Dictionary) -> void:
	node.set_meta("disarm_title", title)
	node.set_meta("trap_type", trap_type)
	node.set_meta("discovered", false)
	node.set_meta("disarmed", false)
	refs["disarm_targets"].append(node)

static func _setup_lighting(root: Node3D) -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.29, 0.31)
	env.ambient_light_energy = 0.52
	env_node.environment = env
	root.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, 38.0, 0.0)
	sun.light_color = Color(0.80, 0.76, 0.70)
	sun.light_energy = 0.48
	sun.shadow_enabled = true
	root.add_child(sun)

static func _build_room_shell(root: Node3D) -> void:
	var floor_m := _make_noise_mat(Color(0.26, 0.21, 0.16), 0.92, 0.09)
	var seam_m := _make_mat(Color(0.16, 0.13, 0.10), 0.95)
	var wall_m := _make_noise_mat(Color(0.38, 0.37, 0.34), 0.92, 0.06)
	var trim_m := _make_noise_mat(Color(0.24, 0.19, 0.14), 0.88)

	_add_solid(root, Vector3(0.0, -0.25, 0.0), Vector3(14.0, 0.5, 12.0), floor_m, "Floor")
	# Половицы (декоративные швы досок пола)
	for i in range(-6, 7):
		_add_part(root, _bm(Vector3(13.6, 0.008, 0.03)), Vector3(0.0, 0.005, i * 0.9), seam_m)

	# 4 стены с плинтусами
	_add_solid(root, Vector3(0.0, 1.35, -5.8), Vector3(14.0, 2.7, 0.4), wall_m, "WallNorth")
	_add_solid(root, Vector3(-6.8, 1.35, 0.0), Vector3(0.4, 2.7, 12.0), wall_m, "WallWest")
	_add_solid(root, Vector3(6.8, 1.35, 0.0), Vector3(0.4, 2.7, 12.0), wall_m, "WallEast")
	_add_solid(root, Vector3(0.0, 0.32, 5.8), Vector3(14.0, 0.64, 0.4), trim_m, "WallSouthLow")
	# Плинтусы
	_add_part(root, _bm(Vector3(13.6, 0.14, 0.06)), Vector3(0.0, 0.07, -5.58), trim_m)
	_add_part(root, _bm(Vector3(0.06, 0.14, 11.4)), Vector3(-6.58, 0.07, 0.0), trim_m)
	_add_part(root, _bm(Vector3(0.06, 0.14, 11.4)), Vector3(6.58, 0.07, 0.0), trim_m)

	# Оконная рама на западной стене (источник осеннего света)
	_add_part(root, _bm(Vector3(0.10, 1.3, 1.8)), Vector3(-6.58, 1.45, -1.5), _make_mat(Color(0.42, 0.54, 0.62), 0.2, Color(0.18, 0.24, 0.28)))
	_add_part(root, _bm(Vector3(0.14, 0.08, 1.9)), Vector3(-6.56, 2.10, -1.5), _make_mat(Color(0.86, 0.85, 0.82)))
	_add_part(root, _bm(Vector3(0.14, 0.08, 1.9)), Vector3(-6.56, 0.80, -1.5), _make_mat(Color(0.86, 0.85, 0.82)))

	# Узорный коврик в центре
	_add_part(root, _bm(Vector3(4.2, 0.02, 2.8)), Vector3(0.0, 0.012, 0.6), _make_noise_mat(Color(0.44, 0.24, 0.20), 0.95, 0.14))
	_add_part(root, _bm(Vector3(3.6, 0.024, 2.2)), Vector3(0.0, 0.014, 0.6), _make_noise_mat(Color(0.56, 0.36, 0.24), 0.95, 0.14))

# --- ЗОНА 1: Обеденный стол (детализированный: 4 ножки, скатерть, кружка, ключи, банка) ---
static func _build_table_zone(root: Node3D, refs: Dictionary) -> void:
	var wood := _make_noise_mat(Color(0.38, 0.27, 0.19), 0.85)
	# Единый невидимый коллайдер стола + детализированная 3D-мебель
	var tbl := StaticBody3D.new()
	tbl.name = "KitchenTable"
	tbl.position = Vector3(-3.8, 0.0, 0.2)
	tbl.collision_layer = 1
	var tc := CollisionShape3D.new()
	var tsh := BoxShape3D.new()
	tsh.size = Vector3(2.8, 0.86, 1.3)
	tc.shape = tsh
	tc.position = Vector3(0, 0.43, 0)
	tbl.add_child(tc)
	_add_part(tbl, _bm(Vector3(2.8, 0.09, 1.3)), Vector3(0, 0.80, 0), wood) # столешница
	_add_part(tbl, _bm(Vector3(2.1, 0.015, 0.95)), Vector3(0, 0.852, 0), _make_noise_mat(Color(0.76, 0.73, 0.66), 0.95, 0.18)) # скатерть
	for lx in [-1.25, 1.25]:
		for lz in [-0.52, 0.52]:
			_add_part(tbl, _bm(Vector3(0.11, 0.78, 0.11)), Vector3(lx, 0.39, lz), wood)
	root.add_child(tbl)
	_add_label(root, Vector3(-3.8, 1.65, 0.2), "Стол")

	# Ключи хозяйки
	var keys := StaticBody3D.new()
	keys.name = "Keys"
	keys.position = Vector3(-4.65, 0.88, 0.2)
	keys.collision_layer = 4
	var kc := CollisionShape3D.new()
	var ksh := BoxShape3D.new()
	ksh.size = Vector3(0.35, 0.15, 0.25)
	kc.shape = ksh
	keys.add_child(kc)
	var gold := _make_mat(Color(0.94, 0.80, 0.30), 0.25)
	_add_part(keys, _cm(0.055, 0.025), Vector3(-0.07, 0, 0), gold)
	_add_part(keys, _bm(Vector3(0.17, 0.022, 0.035)), Vector3(0.05, 0, 0.03), gold, Vector3(0, 18, 0))
	_add_part(keys, _bm(Vector3(0.15, 0.022, 0.035)), Vector3(0.05, 0, -0.03), gold, Vector3(0, -14, 0))
	keys.set_meta("title", "Ключи хозяйки")
	keys.set_meta("habit_action", "Взять ключи [E]")
	keys.set_meta("is_trap", false)
	keys.set_meta("collected", false)
	_add_label(keys, Vector3(0, 0.22, 0), "Ключи", Color(1.0, 0.92, 0.55), 18)
	root.add_child(keys)
	refs["collectibles"].append(keys)

	# Кружка + тарелка
	_add_part(root, _cm(0.18, 0.02), Vector3(-3.8, 0.87, 0.15), _make_mat(Color(0.86, 0.86, 0.84), 0.3))
	_add_part(root, _cm(0.07, 0.15), Vector3(-3.62, 0.94, -0.08), _make_mat(Color(0.72, 0.78, 0.82), 0.4))

	# Банка на столе (приманка)
	var jar := StaticBody3D.new()
	jar.name = "TrappedJar"
	jar.position = Vector3(-2.95, 1.00, 0.2)
	jar.collision_layer = 4
	var jc := CollisionShape3D.new()
	var jsh := BoxShape3D.new()
	jsh.size = Vector3(0.34, 0.38, 0.34)
	jc.shape = jsh
	jar.add_child(jc)
	_add_part(jar, _cm(0.115, 0.28), Vector3.ZERO, _make_mat(Color(0.54, 0.30, 0.14), 0.3))
	_add_part(jar, _cm(0.120, 0.10), Vector3(0, 0.02, 0), _make_mat(Color(0.92, 0.72, 0.18), 0.4))
	_add_part(jar, _cm(0.105, 0.025), Vector3(0, 0.15, 0), _make_mat(Color(0.84, 0.84, 0.82), 0.25))
	jar.set_meta("title", "Банка на столе")
	jar.set_meta("habit_action", "Взять банку [E]")
	jar.set_meta("is_trap", true)
	jar.set_meta("collected", false)
	_add_label(jar, Vector3(0, 0.32, 0), "Банка", Color(1.0, 0.78, 0.50), 18)
	root.add_child(jar)
	refs["collectibles"].append(jar)
	_register_disarm_target(jar, "Банка на столе", "jar", refs)
	_add_clue(root, Vector3(-2.95, 0.862, 0.2), Vector3(0.48, 0.012, 0.44), Color(1.0, 0.42, 0.22), "Сбитая пыль!", Vector3(1, 0, 0), jar, refs)

# --- ЗОНА 2: Кривая картина (детальная рама + пейзаж + свёрток в щели) ---
static func _build_picture_zone(root: Node3D, refs: Dictionary) -> void:
	var frame_m := _make_noise_mat(Color(0.45, 0.30, 0.16), 0.75)
	var pic := StaticBody3D.new()
	pic.name = "CrookedPicture"
	pic.position = Vector3(-3.8, 1.55, -5.46)
	pic.rotation_degrees = Vector3(0.0, 0.0, 10.0)
	pic.collision_layer = 4
	var pc := CollisionShape3D.new()
	var psh := BoxShape3D.new()
	psh.size = Vector3(1.18, 0.88, 0.16)
	pc.shape = psh
	pic.add_child(pc)
	_add_part(pic, _bm(Vector3(1.16, 0.86, 0.07)), Vector3.ZERO, frame_m)
	_add_part(pic, _bm(Vector3(0.96, 0.66, 0.08)), Vector3(0, 0, 0.008), _make_mat(Color(0.48, 0.60, 0.68), 0.9)) # небо
	_add_part(pic, _bm(Vector3(0.96, 0.26, 0.085)), Vector3(0, -0.20, 0.01), _make_noise_mat(Color(0.32, 0.44, 0.26), 0.95)) # поле
	pic.set_meta("title", "Кривая картина")
	pic.set_meta("habit_action", "Поправить картину [E]")
	pic.set_meta("is_trap", true)
	pic.set_meta("is_picture", true)
	pic.set_meta("collected", false)
	root.add_child(pic)
	refs["collectibles"].append(pic)
	_register_disarm_target(pic, "Ловушка за кривой картиной", "wire", refs)
	_add_label(root, Vector3(-3.8, 2.22, -5.3), "Картина")

	# Свёрток и нить за картиной (чётко видны в зеркало!)
	_add_part(root, _bm(Vector3(0.24, 0.16, 0.07)), Vector3(-3.65, 1.48, -5.56), _make_mat(Color(0.90, 0.16, 0.14), 0.35))
	_add_part(root, _bm(Vector3(0.03, 0.45, 0.03)), Vector3(-3.65, 1.30, -5.55), _make_mat(Color(0.98, 0.86, 0.22), 0.2))
	_add_clue(root, Vector3(-3.16, 1.48, -5.58), Vector3(0.30, 0.05, 0.015), Color(1.0, 0.84, 0.35), "Царапины за рамой!", Vector3(1, 0, 0), pic, refs)

	var pt := Node3D.new()
	pt.position = Vector3(-3.8, 1.35, -5.05)
	pt.set_meta("title", "Щель за картиной")
	pt.set_meta("has_wire", true)
	pt.set_meta("cam_base", Vector3(-3.10, 1.50, -5.48))
	pt.set_meta("look_base", Vector3(-3.95, 1.48, -5.56))
	pt.set_meta("target_pt", Vector3(-3.65, 1.48, -5.56))
	pt.set_meta("found_text", "ЛОВУШКА ЗА КАРТИНОЙ! Обезвредь на [4]!")
	pt.set_meta("found", false)
	pt.set_meta("linked_disarm", pic)
	root.add_child(pt)
	refs["mirror_targets"].append(pt)

# --- ЗОНА 3: Приоткрытая дверь с настоящей дверной коробкой и косяком ---
static func _build_shed_door_zone(root: Node3D, refs: Dictionary) -> void:
	var door_m := _make_noise_mat(Color(0.46, 0.34, 0.22), 0.88)
	var jamb_m := _make_noise_mat(Color(0.28, 0.21, 0.15), 0.90)
	# Косяк вокруг двери
	_add_solid(root, Vector3(-0.48, 1.12, -5.18), Vector3(0.14, 2.24, 0.24), jamb_m, "DoorJambL")
	_add_solid(root, Vector3(0.88, 1.12, -5.18), Vector3(0.14, 2.24, 0.24), jamb_m, "DoorJambR")
	_add_solid(root, Vector3(0.20, 2.22, -5.18), Vector3(1.50, 0.14, 0.24), jamb_m, "DoorJambT")
	# Полотно двери с филёнками и ручкой
	var door := _add_solid(root, Vector3(0.15, 1.08, -5.12), Vector3(1.12, 2.10, 0.10), door_m, "PantryDoor")
	_add_part(door, _bm(Vector3(0.72, 0.72, 0.12)), Vector3(0, 0.45, 0), _make_noise_mat(Color(0.40, 0.29, 0.18), 0.9))
	_add_part(door, _bm(Vector3(0.72, 0.72, 0.12)), Vector3(0, -0.45, 0), _make_noise_mat(Color(0.40, 0.29, 0.18), 0.9))
	_add_part(door, _bm(Vector3(0.16, 0.045, 0.18)), Vector3(0.42, -0.02, 0.02), _make_mat(Color(0.82, 0.78, 0.66), 0.25))
	_add_label(root, Vector3(0.2, 2.48, -5.0), "Дверь")
	_register_disarm_target(door, "Растяжка за дверью", "wire", refs)

	# Натянутая красная нить за дверью
	_add_part(root, _bm(Vector3(1.18, 0.04, 0.04)), Vector3(0.2, 0.78, -5.42), _make_mat(Color(0.95, 0.12, 0.12), 0.3))
	_add_clue(root, Vector3(0.2, 0.78, -5.01), Vector3(1.05, 0.02, 0.02), Color(0.92, 0.96, 1.0), "Блик нити!", Vector3(1, 0, 0), door, refs)

	var pt := Node3D.new()
	pt.position = Vector3(0.2, 1.0, -4.55)
	pt.set_meta("title", "Щель двери")
	pt.set_meta("has_wire", true)
	pt.set_meta("cam_base", Vector3(0.78, 0.92, -5.36))
	pt.set_meta("look_base", Vector3(-0.25, 0.78, -5.42))
	pt.set_meta("target_pt", Vector3(0.2, 0.78, -5.42))
	pt.set_meta("found_text", "РАСТЯЖКА ЗА ДВЕРЬЮ! Обезвредь на [4]!")
	pt.set_meta("found", false)
	pt.set_meta("linked_disarm", door)
	root.add_child(pt)
	refs["mirror_targets"].append(pt)

# --- ЗОНА 4: Советский холодильник + Шкаф с полками ---
static func _build_cabinet_and_fridge(root: Node3D, refs: Dictionary) -> void:
	var fridge_m := _make_noise_mat(Color(0.84, 0.88, 0.86), 0.40)
	var fridge := _add_solid(root, Vector3(2.4, 1.0, -5.15), Vector3(0.95, 2.0, 0.82), fridge_m, "OldFridge")
	_add_part(fridge, _bm(Vector3(0.92, 1.92, 0.07)), Vector3(-0.12, 0.0, 0.48), fridge_m, Vector3(0, -24, 0))
	_add_part(fridge, _bm(Vector3(0.05, 0.36, 0.06)), Vector3(0.26, 0.25, 0.68), _make_mat(Color(0.72, 0.74, 0.76), 0.2), Vector3(0, -24, 0)) # ручка
	var fl := OmniLight3D.new()
	fl.position = Vector3(2.45, 1.25, -4.65)
	fl.light_color = Color(1.0, 0.92, 0.65)
	fl.light_energy = 1.6
	fl.omni_range = 2.0
	root.add_child(fl)
	fridge.set_meta("title", "Холодильник")
	fridge.set_meta("habit_action", "Закрыть дверцу холодильника [E]")
	fridge.set_meta("is_trap", true)
	fridge.set_meta("collected", false)
	refs["collectibles"].append(fridge)
	_register_disarm_target(fridge, "Ловушка в холодильнике", "wire", refs)
	_add_label(root, Vector3(2.4, 2.28, -4.9), "Холодильник")

	_add_part(root, _bm(Vector3(0.24, 0.16, 0.20)), Vector3(2.38, 1.15, -4.68), _make_mat(Color(0.92, 0.14, 0.14), 0.3))
	var pt_fr := Node3D.new()
	pt_fr.position = Vector3(2.4, 1.0, -4.05)
	pt_fr.set_meta("title", "Щель холодильника")
	pt_fr.set_meta("has_wire", true)
	pt_fr.set_meta("cam_base", Vector3(2.82, 1.18, -4.52))
	pt_fr.set_meta("look_base", Vector3(2.35, 1.15, -4.72))
	pt_fr.set_meta("target_pt", Vector3(2.38, 1.15, -4.68))
	pt_fr.set_meta("found_text", "ЛОВУШКА В ХОЛОДИЛЬНИКЕ! Обезвредь на [4]!")
	pt_fr.set_meta("found", false)
	pt_fr.set_meta("linked_disarm", fridge)
	root.add_child(pt_fr)
	refs["mirror_targets"].append(pt_fr)

	# Шкаф хозяйки с полками и зелёной папкой
	var cab_m := _make_noise_mat(Color(0.42, 0.31, 0.22), 0.88)
	_add_solid(root, Vector3(4.6, 1.05, -5.35), Vector3(1.4, 2.1, 0.18), cab_m, "CabBack")
	_add_solid(root, Vector3(3.95, 1.05, -4.85), Vector3(0.14, 2.1, 0.95), cab_m, "CabLeft")
	_add_solid(root, Vector3(5.25, 1.05, -4.85), Vector3(0.14, 2.1, 0.95), cab_m, "CabRight")
	_add_solid(root, Vector3(4.6, 2.04, -4.85), Vector3(1.42, 0.14, 0.95), cab_m, "CabTop")
	_add_solid(root, Vector3(4.32, 1.05, -4.40), Vector3(0.75, 2.0, 0.10), cab_m, "CabDoorL")
	_add_part(root, _bm(Vector3(1.2, 0.06, 0.78)), Vector3(4.6, 0.86, -4.90), cab_m) # полка
	_add_part(root, _bm(Vector3(0.40, 0.20, 0.35)), Vector3(4.92, 0.99, -5.0), _make_mat(Color(0.78, 0.74, 0.68), 0.95)) # стопка белья
	_add_label(root, Vector3(4.6, 2.32, -4.7), "Шкаф")

	var docs := StaticBody3D.new()
	docs.name = "Docs"
	docs.position = Vector3(4.42, 1.04, -4.95)
	docs.collision_layer = 4
	var dc := CollisionShape3D.new()
	var dsh := BoxShape3D.new()
	dsh.size = Vector3(0.5, 0.4, 0.4)
	dc.shape = dsh
	docs.add_child(dc)
	_add_part(docs, _bm(Vector3(0.44, 0.28, 0.26)), Vector3.ZERO, _make_mat(Color(0.22, 0.85, 0.36), 0.4))
	_add_part(docs, _bm(Vector3(0.22, 0.08, 0.27)), Vector3(0, 0.04, 0), _make_mat(Color(0.95, 0.95, 0.92), 0.5)) # белая этикетка
	docs.set_meta("title", "Документы хозяйки")
	docs.set_meta("habit_action", "Забрать документы [E]")
	docs.set_meta("is_trap", false)
	docs.set_meta("collected", false)
	root.add_child(docs)
	refs["collectibles"].append(docs)

	var pt_cab := Node3D.new()
	pt_cab.position = Vector3(4.6, 1.0, -3.8)
	pt_cab.set_meta("title", "Шкаф хозяйки")
	pt_cab.set_meta("has_wire", false)
	pt_cab.set_meta("cam_base", Vector3(4.92, 1.12, -4.35))
	pt_cab.set_meta("look_base", Vector3(4.42, 1.04, -4.98))
	pt_cab.set_meta("target_pt", Vector3(4.42, 1.04, -4.95))
	pt_cab.set_meta("found_text", "В ШКАФУ ЧИСТО! Зелёная папка документов — бери на [E]!")
	pt_cab.set_meta("found", false)
	pt_cab.set_meta("linked_disarm", null)
	root.add_child(pt_cab)
	refs["mirror_targets"].append(pt_cab)

# --- ЗОНА 5: Кучи листвы/грязи (Кисточка [3]) + Упавшая книга ---
static func _build_dig_piles_and_book(root: Node3D, refs: Dictionary) -> void:
	_build_one_pile(root, Vector3(3.8, 0.0, 2.2), false, "Листва", refs)
	_build_one_pile(root, Vector3(4.8, 0.0, -0.5), true, "Грязь", refs)

	var book := StaticBody3D.new()
	book.name = "FallenBook"
	book.position = Vector3(0.2, 0.05, 0.8)
	book.collision_layer = 4
	var bc := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(0.45, 0.14, 0.36)
	bc.shape = bsh
	book.add_child(bc)
	_add_part(book, _bm(Vector3(0.36, 0.06, 0.28)), Vector3.ZERO, _make_noise_mat(Color(0.22, 0.34, 0.56), 0.7), Vector3(0, 22, 0))
	_add_part(book, _bm(Vector3(0.34, 0.04, 0.26)), Vector3(0.015, 0.0, 0.0), _make_mat(Color(0.92, 0.88, 0.78)), Vector3(0, 22, 0)) # страницы
	book.set_meta("title", "Упавшая книга")
	book.set_meta("habit_action", "Поднять книгу [E]")
	book.set_meta("is_trap", true)
	book.set_meta("collected", false)
	_add_label(book, Vector3(0, 0.26, 0), "Книга", Color(0.84, 0.90, 1.0), 18)
	root.add_child(book)
	refs["collectibles"].append(book)
	_register_disarm_target(book, "Упавшая книга на полу", "book", refs)
	_add_clue(root, Vector3(0.2, 0.03, 0.8), Vector3(0.48, 0.012, 0.40), Color(1.0, 0.45, 0.22), "Датчик под книгой!", Vector3(0, 0, 1), book, refs)

	# Плюшевый мишка на табуретке (разрез по шву в обход бугров — тип "plush"!)
	var stool_m := _make_noise_mat(Color(0.42, 0.30, 0.20), 0.88)
	_add_solid(root, Vector3(-3.8, 0.28, 3.3), Vector3(0.62, 0.56, 0.62), stool_m, "Stool")
	var toy := StaticBody3D.new()
	toy.name = "PlushBear"
	toy.position = Vector3(-3.8, 0.72, 3.3)
	toy.collision_layer = 4
	var tc := CollisionShape3D.new()
	var tsh := BoxShape3D.new()
	tsh.size = Vector3(0.42, 0.48, 0.40)
	tc.shape = tsh
	toy.add_child(tc)
	var fur := _make_noise_mat(Color(0.76, 0.47, 0.26), 0.95, 0.15)
	var sm_body := SphereMesh.new(); sm_body.radius = 0.15; sm_body.height = 0.30
	var sm_head := SphereMesh.new(); sm_head.radius = 0.11; sm_head.height = 0.22
	var sm_ear := SphereMesh.new(); sm_ear.radius = 0.045; sm_ear.height = 0.09
	_add_part(toy, sm_body, Vector3(0.0, -0.02, 0.0), fur)
	_add_part(toy, sm_head, Vector3(0.0, 0.19, 0.0), fur)
	_add_part(toy, sm_ear, Vector3(-0.08, 0.28, 0.0), fur)
	_add_part(toy, sm_ear, Vector3(0.08, 0.28, 0.0), fur)
	_add_part(toy, _bm(Vector3(0.11, 0.045, 0.04)), Vector3(0.0, 0.10, 0.11), _make_mat(Color(0.86, 0.16, 0.16)))
	toy.set_meta("title", "Плюшевый мишка")
	toy.set_meta("habit_action", "Взять мишку [E]")
	toy.set_meta("is_trap", true)
	toy.set_meta("collected", false)
	_add_label(toy, Vector3(0, 0.44, 0), "Мишка", Color(1.0, 0.84, 0.60), 18)
	root.add_child(toy)
	refs["collectibles"].append(toy)
	_register_disarm_target(toy, "Плюшевый мишка (шов на спинке)", "plush", refs)
	_add_clue(root, Vector3(-3.8, 0.58, 3.3), Vector3(0.46, 0.015, 0.46), Color(1.0, 0.55, 0.22), "Свежий шов и следы у мишки!", Vector3(0, 0, 1), toy, refs)

static func _build_one_pile(root: Node3D, pos: Vector3, is_mine: bool, label_txt: String, refs: Dictionary) -> void:
	var pile := Node3D.new()
	pile.position = pos
	_add_label(pile, Vector3(0, 0.58, 0), label_txt, Color(0.95, 0.88, 0.68), 20)

	var inner := Node3D.new()
	inner.position = Vector3(0, 0.08, 0)
	if is_mine:
		_add_part(inner, _cm(0.22, 0.14), Vector3.ZERO, _make_mat(Color(0.24, 0.34, 0.20), 0.65))
		_add_part(inner, _cm(0.09, 0.05), Vector3(0, 0.08, 0), _make_mat(Color(0.94, 0.18, 0.14), 0.25))
		_register_disarm_target(pile, "Корпус мины под грязью", "wire", refs)
	else:
		_add_part(inner, _cm(0.11, 0.22), Vector3.ZERO, _make_noise_mat(Color(0.58, 0.38, 0.26), 0.5, 0.18), Vector3(0, 0, 78))
	pile.add_child(inner)

	var layers: Array[MeshInstance3D] = []
	var dirt_cols := [Color(0.32, 0.24, 0.15), Color(0.42, 0.28, 0.14), Color(0.28, 0.22, 0.14), Color(0.48, 0.32, 0.16)]
	for i in range(4):
		var l_rad: float = 0.42 + (3 - i) * 0.07
		var l_h: float = 0.07 + i * 0.04
		var layer_m := _add_part(pile, _cm(l_rad, 0.08), Vector3(0, l_h, 0), _make_noise_mat(dirt_cols[i], 0.96, 0.15))
		layers.append(layer_m)

	pile.set_meta("is_mine", is_mine)
	pile.set_meta("layers", layers)
	pile.set_meta("clean_pct", 0.0)
	pile.set_meta("cleaned", false)
	root.add_child(pile)
	refs["dig_piles"].append(pile)
