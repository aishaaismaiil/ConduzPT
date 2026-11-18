extends Camera3D
## Camara "voadora" para explorar a cidade.
## W A S D = mover | Q / E = descer / subir | Shift = mais rapido
## Botao direito do rato + mover o rato = olhar em volta

@export var speed: float = 60.0
@export var sensitivity: float = 0.003


func _ready() -> void:
	near = 1.0
	far = 5000.0
	look_at_from_position(Vector3(0.0, 90.0, 120.0), Vector3.ZERO, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotate_y(-motion.relative.x * sensitivity)
		rotate_object_local(Vector3.RIGHT, -motion.relative.y * sensitivity)


func _process(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		dir -= global_transform.basis.z
	if Input.is_physical_key_pressed(KEY_S):
		dir += global_transform.basis.z
	if Input.is_physical_key_pressed(KEY_A):
		dir -= global_transform.basis.x
	if Input.is_physical_key_pressed(KEY_D):
		dir += global_transform.basis.x
	if Input.is_physical_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		dir -= Vector3.UP
	if dir != Vector3.ZERO:
		var v := speed
		if Input.is_physical_key_pressed(KEY_SHIFT):
			v *= 4.0
		global_position += dir.normalized() * v * delta
