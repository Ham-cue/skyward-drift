extends CharacterBody3D

const SPEED = 5.0
const JUMP_VELOCITY = 4.5
const GROUND_ACCEL = 50.0
const AIR_ACCEL = 8.0
const GRAPPLE_RANGE = 40.0
const GRAPPLE_PULL = 30.0
const MAX_GRAPPLE_SPEED = 20.0
const MOUSE_SENSITIVITY = 0.002
const GLIDE_GRAVITY = 12.0   # how fast diving builds speed
const GLIDE_DRAG = 0.005     # higher loses speed faster
const GLIDE_TURN = 25.0      # how quickly you change direction
const STALL_SPEED = 8.0      # slower than this and the nose drops
const MAX_GLIDE_SPEED = 35.0

var grappling := false
var grapple_point := Vector3.ZERO


func _ready() -> void:
	$CameraPivot.position = Vector3(0, 0.8, 0)
	$CameraPivot/SpringArm3D.position = Vector3.ZERO
	$CameraPivot/SpringArm3D.add_excluded_object(get_rid())


func _unhandled_input(event: InputEvent) -> void:
	# Hold left click to grapple, let go to release.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			try_grapple(event.position)
		else:
			grappling = false

	# Hold right click and drag to look around.
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		var pitch: float = $CameraPivot.rotation.x - event.relative.y * MOUSE_SENSITIVITY
		$CameraPivot.rotation.x = clamp(pitch, -1.2, 0.5)


func try_grapple(screen_pos: Vector2) -> void:
	# Fire a ray from the camera through the spot you clicked.
	var camera := get_viewport().get_camera_3d()
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * GRAPPLE_RANGE
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		grapple_point = hit.position
		grappling = true


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# Hold Shift in the air to glide. Look down to dive, up to climb.
	var gliding := Input.is_physical_key_pressed(KEY_SHIFT) and not is_on_floor() and not grappling

	if grappling:
		var pull := global_position.direction_to(grapple_point)
		velocity += pull * GRAPPLE_PULL * delta
		velocity = velocity.limit_length(MAX_GRAPPLE_SPEED)
	elif gliding:
		glide(delta)
	else:
		walk(delta)

	move_and_slide()
	update_cable()
	$CharacterModel.rotation.x = -1.3 if gliding else 0.0


func glide(delta: float) -> void:
	var look: Vector3 = -$CameraPivot.global_basis.z
	var speed := velocity.length()

	if speed < STALL_SPEED:
		look.y = min(look.y, -0.4)
		look = look.normalized()
		speed = max(speed, 6.0)

	speed += (-look.y * GLIDE_GRAVITY - GLIDE_DRAG * speed * speed) * delta
	speed = min(speed, MAX_GLIDE_SPEED)
	velocity = velocity.move_toward(look * speed, GLIDE_TURN * delta)


func walk(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	# In the air with no input, keep your momentum.
	if not is_on_floor() and direction == Vector3.ZERO:
		return

	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, direction.x * SPEED, accel * delta)
	velocity.z = move_toward(velocity.z, direction.z * SPEED, accel * delta)


func update_cable() -> void:
	$Cable.visible = grappling
	if not grappling:
		return
	$Cable.global_position = (grapple_point - global_position) / 2 + global_position
	$Cable.look_at(grapple_point)
	$Cable.scale.z = global_position.distance_to(grapple_point)
