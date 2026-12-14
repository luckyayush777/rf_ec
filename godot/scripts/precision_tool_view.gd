extends Node3D
## Focus-only models. The picker continues to see just the part beneath the tip.
const Contract = preload("res://scripts/asset_contract.gd")
const MODELS := {
	"screwdriver": preload("res://scenes/screwdriver.tscn"),
	"electric-screwdriver": preload("res://scenes/electric_screwdriver.tscn"),
	"fan-oiler": preload("res://scenes/fan_oiler.tscn"),
}
var models := {}
var tip_offsets := {}
var chuck := Node3D.new()
var drop := MeshInstance3D.new()
var pressure := 0.0
var roll := 0.0
var tip := Vector3.ZERO

func _ready() -> void:
	for id in MODELS:
		var model: Node3D = MODELS[id].instantiate()
		add_child(model)
		# All three native scenes point along +X. Pivot at the very end.
		tip_offsets[id] = Contract.bounds_in(model).end.x
		model.hide()
		models[id] = model
	models["fan-oiler"].get_node("OilLabel").rotate_object_local(Vector3.BACK, PI)
	var electric: Node3D = models["electric-screwdriver"]
	electric.add_child(chuck)
	for part in ["Shaft", "BitHolder", "Bit", "Tip"]:
		electric.get_node(part).reparent(chuck)
	var oil := StandardMaterial3D.new()
	oil.albedo_color = Color("#ffa51c")
	oil.roughness = 0.13
	oil.metallic_specular = 1.0
	var sphere := SphereMesh.new()
	sphere.material = oil
	drop.mesh = sphere
	add_child(drop)
	for mesh in find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stow()

func stow() -> void:
	hide()
	drop.hide()
	pressure = 0.0
	roll = 0.0

func aim(view: CanvasLayer, delta: float) -> void:
	var bench: Node3D = view.bench
	var camera: Camera3D = view.camera
	var tool: String = bench.tools.equipped_tool
	var oiler := tool == "fan-oiler"
	var service: Node = bench.service
	var turning: bool = not oiler and service.active_screw != ""
	var pointer: Vector2 = view.cleaning_pointer
	var hit: Dictionary = {} if turning else view.pick.hit_at(pointer)
	var eye := camera.global_basis
	var reach := camera.global_position.distance_to(view.center)
	var span := 2.0 * reach * tan(deg_to_rad(camera.fov * 0.5))
	var point: Vector3 = hit.get("point", camera.project_position(pointer, reach * 0.65))
	var normal := eye.z
	var oiling := false
	show()
	drop.hide()
	for id in models: models[id].visible = id == tool
	if turning:
		var screw: Node3D = bench.asset_contract.objects[service.active_screw]
		normal = screw.global_basis.y.normalized()
		point = screw.global_position
		# Read the actual screw rotation, including the reverse turn on refit.
		var home: Transform3D = bench.asset_contract.homes[service.active_screw].transform
		var rotation_in_seat := home.basis.inverse() * screw.basis
		roll = atan2(rotation_in_seat.x.z, rotation_in_seat.x.x)
	elif oiler:
		var bearing: Node = bench.bearing
		oiling = bearing.working and not bearing.moving and view.bearing_face() == "bearing" and bearing.surface_of(hit.get("mesh")) == "bearing"
		if oiling: point = bearing.oil_bead.global_position
	elif hit.get("action") in ["screw", "screw_hole"]:
		point = hit.target.global_position
		normal = hit.target.global_basis.y.normalized()
	pressure = move_toward(pressure, 1.0 if turning or oiling else 0.0, delta * 10.0)
	# Keep the barrel off the sight line even when looking straight down a screw.
	var diagonal := eye.x * 0.8 + eye.y * 0.6
	var handle := (diagonal + eye.z * 0.55).normalized()
	if not oiler and normal.dot(eye.z) > 0.0:
		var sight := point.direction_to(camera.global_position)
		var axis := normal.slide(sight)
		# Keep the shaft readable at the near edge of the card, where the
		# camera ray can otherwise look directly down the driver.
		var side := axis.normalized() if axis.length() > 0.4 else diagonal.slide(sight).normalized()
		var engaged := (sight + side * maxf(0.62, axis.length())).normalized()
		handle = handle.slerp(engaged, pressure)
	var x := -handle
	var z := x.cross(eye.z).normalized()
	var frame := Basis(x, z.cross(x), z)
	var length_scale := span * (0.205 if oiler else 0.145)
	tip = point + point.direction_to(camera.global_position) * span * (0.025 * (1.0 - pressure))
	var squeeze := 0.0
	if oiling:
		# The existing drip clock starts at 60% on the first press. The drop
		# leaves the needle just before the real bead and sound are committed.
		var phase: float = bench.bearing.drip_time / bench.bearing.DROP_INTERVAL
		squeeze = smoothstep(0.35, 0.8, phase) * (1.0 - smoothstep(0.85, 1.0, phase))
		tip = point + eye.y * span * (0.067 - 0.012 * squeeze) + eye.z * span * 0.04
		var fall := smoothstep(0.78, 1.0, phase)
		var radius := span * 0.012 * smoothstep(0.04, 0.78, phase)
		drop.visible = radius > 0.00001
		if drop.visible:
			drop.global_position = tip.lerp(point, fall) - eye.y * radius * (1.0 - fall)
			drop.global_basis = eye.scaled_local(Vector3(1, 1.4, 1) * radius * 2.0)
	var model: Node3D = models[tool]
	if tool == "screwdriver": frame = frame * Basis(Vector3.RIGHT, roll)
	elif tool == "electric-screwdriver": chuck.rotation.x = roll
	var scale_factor := Vector3(1, 1.0 - squeeze * 0.12, 1) * length_scale
	var pose := frame.scaled_local(scale_factor)
	model.global_transform = Transform3D(pose, tip - pose.x * float(tip_offsets[tool]))
