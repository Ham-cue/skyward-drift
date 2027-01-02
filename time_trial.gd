extends Node3D

@onready var player: CharacterBody3D = get_parent().get_node("Player")
@onready var start: Area3D = $Start
@onready var gates: Array = [$Ring1, $Ring2, $Ring3, $Finish]

var next_gate := 0
var time := 0.0
var best := 0.0
var running := false
var finished := false
var label := Label.new()


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)
	label.position = Vector2(20, 20)
	label.add_theme_font_size_override("font_size", 28)

	start.body_exited.connect(_on_start_exited)
	for i in gates.size():
		gates[i].body_entered.connect(_on_gate_entered.bind(i))

	restart.call_deferred()


func restart() -> void:
	running = false
	finished = false
	time = 0.0
	next_gate = 0
	player.respawn(start.global_position)
	colour_gates()


func _process(delta: float) -> void:
	if running:
		time += delta

	var text := "Time %.2f   Gate %d/%d" % [time, next_gate, gates.size()]
	if best > 0.0:
		text += "   Best %.2f" % best
	if finished:
		text += "\nFinished! R to go again"
	label.text = text

	if player.global_position.y < -10.0:
		restart()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_R and event.pressed and not event.echo:
		restart()


func _on_start_exited(body: Node3D) -> void:
	if body == player and not finished:
		running = true


func _on_gate_entered(body: Node3D, index: int) -> void:
	if body != player or not running or index != next_gate:
		return
	next_gate += 1
	if next_gate == gates.size():
		running = false
		finished = true
		if best == 0.0 or time < best:
			best = time
	colour_gates()


# Yellow is next, green is done, grey is later.
func colour_gates() -> void:
	for i in gates.size():
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color.DIM_GRAY
		if i < next_gate:
			material.albedo_color = Color.GREEN
		elif i == next_gate:
			material.albedo_color = Color.YELLOW
		gates[i].get_node("Mesh").material_override = material
