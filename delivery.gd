extends Node3D

const REACH = 3.0            # how close counts as arriving
const BASE_TIME = 8.0        # seconds every delivery gets
const METRES_PER_SECOND = 5.0  # extra time for far addresses

@onready var player: CharacterBody3D = get_parent().get_node("Player")
@onready var spawn: Marker3D = $Spawn
@onready var pickup: Marker3D = $Pickup
@onready var drop_offs: Array = $DropOffs.get_children()

var carrying := false
var target: Marker3D
var time_left := 0.0
var streak := 0
var best := 0
var message := "Go pick up a pizza"
var beam := MeshInstance3D.new()
var beam_material := StandardMaterial3D.new()
var label := Label.new()


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)
	label.position = Vector2(20, 20)
	label.add_theme_font_size_override("font_size", 28)

	# A tall see-through beam that marks where to go.
	var shape := CylinderMesh.new()
	shape.top_radius = 1.0
	shape.bottom_radius = 1.0
	shape.height = 40.0
	beam.mesh = shape
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = beam_material
	add_child(beam)

	restart.call_deferred()


func restart() -> void:
	streak = 0
	message = "Go pick up a pizza"
	player.respawn(spawn.global_position)
	go_to_pickup()


func go_to_pickup() -> void:
	carrying = false
	target = pickup
	show_target(Color(1.0, 0.8, 0.0, 0.35))


func take_pizza() -> void:
	carrying = true
	var options := drop_offs.filter(func(spot): return spot != target)
	target = options.pick_random()
	var distance := pickup.global_position.distance_to(target.global_position)
	time_left = BASE_TIME + distance / METRES_PER_SECOND
	message = "Deliver it hot"
	show_target(Color(0.1, 1.0, 0.3, 0.35))


func show_target(colour: Color) -> void:
	beam_material.albedo_color = colour
	beam.global_position = target.global_position + Vector3.UP * 19.0

	var backpack: MeshInstance3D = player.get_node("CharacterModel/Backpack")
	backpack.visible = carrying
	backpack.scale = Vector3.ONE * 1.4
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.1, 0.1)
	backpack.material_override = red


func _process(delta: float) -> void:
	var distance := player.global_position.distance_to(target.global_position)

	if carrying:
		time_left -= delta
		if time_left <= 0.0:
			message = "Pizza went cold, streak lost"
			streak = 0
			go_to_pickup()
		elif distance < REACH:
			streak += 1
			best = maxi(best, streak)
			message = "Delivered! Back for the next one"
			go_to_pickup()
	elif distance < REACH:
		take_pizza()

	label.text = "%s\nIn a row %d   Best %d   %dm away" % [message, streak, best, int(distance)]
	if carrying:
		label.text += "   %.1fs" % time_left

	if player.global_position.y < -10.0:
		player.respawn(spawn.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_R and event.pressed and not event.echo:
		restart()
