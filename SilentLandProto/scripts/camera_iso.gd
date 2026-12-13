extends Node3D
class_name CameraIso

var camera: Camera3D
var target: Node3D
var base_fov: float = 28.0
var target_fov: float = 28.0
var follow_speed: float = 6.5

func _ready() -> void:
	rotation_degrees = Vector3(-42.0, 45.0, 0.0)
	camera = Camera3D.new()
	camera.name = "IsoCamera"
	camera.fov = base_fov
	camera.position = Vector3(0.0, 0.0, 16.0)
	camera.current = true
	add_child(camera)

func _process(delta: float) -> void:
	if target:
		global_position = global_position.lerp(target.global_position, clamp(delta * follow_speed, 0.0, 1.0))
	camera.fov = lerp(camera.fov, target_fov, clamp(delta * 8.0, 0.0, 1.0))

func zoom_step(amount: float) -> void:
	target_fov = clamp(target_fov + amount, 20.0, 36.0)

func set_focus_zoom(focused: bool) -> void:
	target_fov = 21.0 if focused else base_fov

func get_screen_basis_vectors() -> Dictionary:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	return {"forward": fwd, "right": right}
