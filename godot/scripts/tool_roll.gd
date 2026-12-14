@tool
extends Node3D
## Segmented canvas physically winds around a roll; pockets follow the fabric.
const GameMode = preload("res://scripts/game_mode.gd")
## Height and scale in default pocket order.
const POCKETS := {
	"Screwdriver": [0.4, 0.78],
	"ElectricScrewdriver": [0.42, 0.72],
	"ScrewPlate": [0.42, 0.26],
	"DevBlower": [0.43, 0.7],
	"Spudger": [0.36, 0.78],
	"IpaWipe": [0.38, 0.7],
	"PasteSyringe": [0.37, 0.78],
	"FanOiler": [0.37, 0.78],
	"AirBlower": [0.4, 0.62],
	"Loupe": [0.37, 0.85],
	"SuctionPen": [0.32, 0.72],
	"WideScraper": [0.36, 0.78],
	"VeilDrop": [0.4, 0.85]}
## Canvas strips are 0.15 wide; pockets sit on every fifth strip from the third. The roll
## unrolls rightward from its fixed left edge.
const STRIPS := 75
var capacity := 15
const STRIP_WIDTH := 0.15
const LEFT_EDGE := 3.0
var strips: Array[Node3D] = []
var opening := 0.0
var cloth: StandardMaterial3D
var trim: StandardMaterial3D
var seam: StandardMaterial3D

func material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.95
	return result

func box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	node.mesh = mesh
	parent.add_child(node)
	node.position = at

func _ready() -> void:
	for child in get_children():
		if child.name in POCKETS or child.name == "Lid":
			if child.name == "Lid":
				for old in child.get_children():
					child.remove_child(old)
					old.queue_free()
			continue
		remove_child(child)
		child.queue_free()
	cloth = material(Color("#485357"))
	trim = material(Color("#202a2e"))
	seam = material(Color("#b19d71"))
	for i in range(STRIPS):
		var strip := Node3D.new()
		add_child(strip)
		strips.append(strip)
		box(strip, Vector3.ZERO, Vector3(0.155, 0.055, 3.3), cloth)
		for z in [-1.61, 1.61]:
			box(strip, Vector3(0, 0.034, z), Vector3(0.15, 0.025, 0.07), trim)
			box(strip, Vector3(0, 0.051, z), Vector3(0.085, 0.009, 0.012), seam)
	for i in range(STRIPS / 5):
		var strip: Node3D = strips[2 + i * 5]
		box(strip, Vector3(0, 0.11, 0.52), Vector3(0.66, 0.16, 1.45), trim)
		box(strip, Vector3(0, 0.2, 0.55), Vector3(0.62, 0.045, 1.34), cloth)
		box(strip, Vector3(0, 0.21, -0.2), Vector3(0.6, 0.025, 0.065), trim)
		for x in [-0.29, 0.29]:
			for z in range(9):
				box(strip, Vector3(x, 0.228, -0.05 + z * 0.14), Vector3(0.015, 0.008, 0.065), seam)
		# Retaining webbing and empty, dark pocket mouths remain visible.
		box(strip, Vector3(0, 0.14, -0.8), Vector3(0.62, 0.07, 0.15), trim)
	for index in [9, 30]:
		box(strips[index], Vector3(0, -0.07, 0), Vector3(0.13, 0.06, 3.65), trim)
		box(strips[index], Vector3(0, 0.07, 1.8), Vector3(0.24, 0.12, 0.3), seam)
	for tool_name in POCKETS:
		var tool := get_node_or_null(NodePath(tool_name)) as Node3D
		if tool == null: continue
		var pocket: Array = POCKETS[tool_name]
		tool.position = Vector3(pocket_x(POCKETS.keys().find(tool_name)), pocket[0], -0.1)
		tool.rotation = Vector3(0, PI / 2, 0)
		tool.scale = Vector3.ONE * pocket[1]
		tool.set_meta("roll_home", tool.transform)
		tool.set_meta("pocket", POCKETS.keys().find(tool_name))
	set_opening(0.0)

func pocket_x(index: int) -> float:
	return -LEFT_EDGE + (index + 0.5) * 5.0 * STRIP_WIDTH

func set_opening(value: float) -> void:
	opening = value
	var flat := value * capacity * 5 * STRIP_WIDTH
	for i in range(strips.size()):
		strips[i].visible = i < capacity * 5
		if not strips[i].visible: continue
		var length := (i + 0.5) * STRIP_WIDTH
		var angle := maxf(0, length - flat) / 0.56
		var radius := 0.56 + angle * 0.009
		strips[i].position = Vector3(-LEFT_EDGE * value + minf(length, flat) + sin(angle) * radius, 0.15 + (1 - cos(angle)) * radius, 0)
		strips[i].rotation.z = angle
	for tool_name in POCKETS:
		var tool := get_node_or_null(NodePath(tool_name)) as Node3D
		# Equipped or placed tools are reparented away from the roll.
		if tool != null and tool.has_meta("roll_home"):
			var open_home: Transform3D = tool.get_meta("roll_home")
			tool.position.x = open_home.origin.x + LEFT_EDGE * (1 - value)
			tool.visible = not tool.get_meta("shop_locked", false) and value > (int(tool.get_meta("pocket")) + 0.75) / capacity and (tool_name != "DevBlower" or GameMode.dev())
