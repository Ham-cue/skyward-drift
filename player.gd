extends CharacterBody3D

const SPEED = 5.0
const SPRINT_SPEED = 9.0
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
const BOOT_SPEED = 5.0
const WALL_REEL_SPEED = 12.0 # grapple speed while stuck to a surface
const BOOT_DURATION = 3.0    # seconds before they switch off
const BOOT_STICK = 2.0       # pushes you into the surface
const BOOT_TURN = 10.0       # how fast you rotate onto a new surface
const HALF_HEIGHT = 1.0      # half the capsule's height

var grappling := false
var grapple_point := Vector3.ZERO
var boots_on := false
var boot_time := 0.0
var attached := false
var surface_normal := Vector3.UP
var attach_cooldown := 0.0
var wing_open := false


func _ready() -> void:
	$CameraPivot.position = Vector3(0, 0.8, 0)
	$CameraPivot/SpringArm3D.position = Vector3.ZERO
	$CameraPivot/SpringArm3D.add_excluded_object(get_rid())


func _unhandled_input(event: InputEvent) -> void:
	# Pressing Shift while already in the air opens the wingsuit.
	if event is InputEventKey and event.physical_keycode == KEY_SHIFT and event.pressed and not event.echo:
		if not is_on_floor():
			wing_open = true

	# F activates the boots. Press again to switch off early.
	if event is InputEventKey and event.physical_keycode == KEY_F and event.pressed and not event.echo:
		boots_on = not boots_on
		boot_time = BOOT_DURATION
		print("Boots on: ", boots_on)
		if not boots_on:
			detach()

	# Hold left click to grapple, let go to release.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			try_grapple(event.position)
		else:
			grappling = false

	# Hold right click and drag to look around.
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		rotate_object_local(Vector3.UP, -event.relative.x * MOUSE_SENSITIVITY)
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
		# A hook on the surface you're stuck to keeps you on it.
		# A hook anywhere else pulls you off.
		if attached:
			var feet := global_position - surface_normal * HALF_HEIGHT
			if (grapple_point - feet).dot(surface_normal) > 0.5:
				detach()


func _physics_process(delta: float) -> void:
	attach_cooldown -= delta

	# The timer pauses while you're stuck to a wall or ceiling.
	var on_wall := attached and surface_normal.dot(Vector3.UP) < 0.7
	if boots_on and not on_wall:
		boot_time -= delta
		if boot_time <= 0.0:
			boots_on = false
			detach()
			print("Boots on: ", boots_on)
	var move_dir := surface_direction()

	if attached and grappling:
		var to_point := (grapple_point - global_position).slide(surface_normal)
		move_dir = to_point.normalized() if to_point.length() > 0.5 else Vector3.ZERO

	if boots_on and (attached or not grappling) and attach_cooldown <= 0.0:
		find_surface(move_dir)

	if attached:
		magnetic_move(delta, move_dir)
		return

	align_to(Vector3.UP, delta)

	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# Hold Shift after pressing it mid-air to glide. Look down to dive, up to climb.
	if not Input.is_physical_key_pressed(KEY_SHIFT) or is_on_floor():
		wing_open = false
	var gliding := wing_open and not grappling

	if grappling:
		var pull := global_position.direction_to(grapple_point)
		velocity += pull * GRAPPLE_PULL * delta
		velocity = velocity.limit_length(MAX_GRAPPLE_SPEED)
	elif gliding:
		glide(delta)
	else:
		walk(delta)

	move_and_slide()

	# Grappled into a wall or ceiling with the boots active: stick to it.
	if boots_on and grappling:
		for i in get_slide_collision_count():
			var collision := get_slide_collision(i)
			var normal := collision.get_normal()
			if normal.dot(Vector3.UP) < 0.7:  # ignore the floor
				grappling = false
				attach(collision.get_position(), normal)
				break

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
	var top_speed := SPRINT_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else SPEED
	velocity.x = move_toward(velocity.x, direction.x * top_speed, accel * delta)
	velocity.z = move_toward(velocity.z, direction.z * top_speed, accel * delta)


func update_cable() -> void:
	$Cable.visible = grappling
	if not grappling:
		return
	$Cable.global_position = (grapple_point - global_position) / 2 + global_position
	var up := Vector3.UP
	if absf(global_position.direction_to(grapple_point).dot(up)) > 0.99:
		up = Vector3.RIGHT
	$Cable.look_at(grapple_point, up)
	$Cable.scale.z = global_position.distance_to(grapple_point)


# ---------- Magnetic boots ----------

func surface_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := global_basis * Vector3(input_dir.x, 0, input_dir.y)
	return direction.slide(surface_normal).normalized()


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func find_surface(move_dir: Vector3) -> void:
	var pos := global_position
	var up := surface_normal if attached else Vector3.UP
	var hit := {}

	# 1. Something in front of us (walking into a wall, or flying at one).
	var ahead := move_dir if attached else velocity.normalized()
	if ahead != Vector3.ZERO:
		hit = ray(pos, pos + ahead * 1.0)

	# 2. The surface under our feet.
	if not hit:
		hit = ray(pos, pos - up * (HALF_HEIGHT + 0.4))

	# 3. Walked over an edge, so wrap round onto the side.
	if not hit and attached and move_dir != Vector3.ZERO:
		var below := pos - up * (HALF_HEIGHT + 0.3)
		hit = ray(below, below - move_dir * 1.2)

	if hit:
		attach(hit.position, hit.normal)
	else:
		detach()


func attach(point: Vector3, normal: Vector3) -> void:
	# On a big change of surface, move out so the body doesn't get stuck in it.
	var current := surface_normal if attached else Vector3.UP
	if current.angle_to(normal) > 0.5:
		global_position = point + normal * HALF_HEIGHT
		velocity = Vector3.ZERO
	attached = true
	surface_normal = normal
	up_direction = normal


func detach() -> void:
	attached = false
	surface_normal = Vector3.UP
	up_direction = Vector3.UP


func magnetic_move(delta: float, move_dir: Vector3) -> void:
	align_to(surface_normal, delta)
	var speed := BOOT_SPEED
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed = SPRINT_SPEED
	if grappling:
		speed = WALL_REEL_SPEED
	velocity = move_dir * speed - surface_normal * BOOT_STICK

	if Input.is_action_just_pressed("ui_accept"):
		velocity = surface_normal * JUMP_VELOCITY * 1.5 + move_dir * BOOT_SPEED
		attach_cooldown = 0.4
		detach()

	move_and_slide()
	update_cable()
	$CharacterModel.rotation.x = 0.0


# Rotates the player so their head points along new_up.
func align_to(new_up: Vector3, delta: float) -> void:
	var current := global_basis.y.normalized()
	var angle := current.angle_to(new_up)
	if angle < 0.001:
		return
	var axis := current.cross(new_up)
	if axis.length() < 0.001:
		axis = global_basis.x
	var step := minf(angle, BOOT_TURN * delta)
	global_basis = (Basis(axis.normalized(), step) * global_basis).orthonormalized()
