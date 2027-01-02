extends Area3D

@export var strength := 40.0     # how hard it pushes up
@export var max_rise := 14.0     # fastest it can lift you
@export var pulsing := false     # tick this to make it switch on and off
@export var on_seconds := 3.0
@export var off_seconds := 2.0

var clock := 0.0


func _physics_process(delta: float) -> void:
	var blowing := true
	if pulsing:
		clock = fmod(clock + delta, on_seconds + off_seconds)
		blowing = clock < on_seconds
	$Mesh.visible = blowing

	if not blowing:
		return

	for body in get_overlapping_bodies():
		if body is CharacterBody3D and body.velocity.y < max_rise:
			body.velocity.y = minf(body.velocity.y + strength * delta, max_rise)
