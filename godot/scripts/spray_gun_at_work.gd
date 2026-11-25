extends Node3D
## The spray gun in the focus view while it is in hand (bench_closeup.gd): held at the view's lower
## right with its nozzle turned onto the spot under the pointer, the trigger pulled while spraying,
## and a cone of paint with flying droplets from the nozzle to the shroud. Looks only: gpu_paint.gd
## lays the coat along the view.
const GUN_SCENE = preload("res://scenes/spray_gun.tscn")
const CONE_SHADER = preload("res://shaders/spray_cone.gdshader")
const Paint = preload("res://scripts/gpu_paint.gd")
## The nozzle's tip and the trigger's pivot in the gun's own units (models/spray-gun.md: nozzle
## along +X, up +Y).
const TIP := Vector3(0.66, 0.25, 0.0)
const TRIGGER_PIVOT := Vector3(0.15, 0.31, 0.0)
## How far the trigger swings back toward the grip while spraying (radians).
const TRIGGER_PULL := -0.28
## Where the nozzle sits in the view (shares of its half-width and half-height) and how far out
## (a share of the camera's distance to the part).
const SCREEN_SPOT := Vector2(0.34, -0.3)
const DEPTH := 0.4
## The gun's size against the view's half-height at the nozzle.
const SIZE := 0.3
## The cone's radius at the nozzle; where it lands it matches the spray's footprint.
const NOZZLE_RADIUS := 0.008
## How long a droplet takes to reach the shroud.
const DROPLET_TIME := 0.16

var gun: Node3D
var trigger: Node3D
var trigger_rest: Transform3D
var cone: MeshInstance3D
var cone_material: ShaderMaterial
var droplets: CPUParticles3D
var droplet_material: StandardMaterial3D
var aim_point := Vector3.ZERO
var aimed := false
## 0 to 1: how far the trigger is pulled and the spray has built up.
var flow := 0.0

func _init() -> void:
	name = "SprayGunAtWork"
	gun = GUN_SCENE.instantiate()
	add_child(gun)
	trigger = gun.find_child("Trigger", true, false) as Node3D
	if trigger != null: trigger_rest = trigger.transform
	for node in gun.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone = MeshInstance3D.new()
	cone.name = "PaintCone"
	var shape := CylinderMesh.new()
	shape.height = 1.0
	shape.top_radius = NOZZLE_RADIUS
	shape.bottom_radius = Paint.SPRAY_RADIUS
	shape.cap_top = false
	shape.cap_bottom = false
	shape.radial_segments = 24
	shape.rings = 6
	cone.mesh = shape
	cone_material = ShaderMaterial.new()
	cone_material.shader = CONE_SHADER
	cone_material.set_shader_parameter("grain", make_grain())
	cone.material_override = cone_material
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.visible = false
	add_child(cone)
	droplets = CPUParticles3D.new()
	droplets.name = "PaintDroplets"
	droplets.emitting = false
	droplets.local_coords = false
	droplets.amount = 70
	droplets.lifetime = DROPLET_TIME
	droplets.direction = Vector3.RIGHT
	droplets.gravity = Vector3(0, -0.4, 0)
	droplets.scale_amount_min = 0.5
	droplets.scale_amount_max = 1.4
	var drop := SphereMesh.new()
	drop.radius = 0.0035
	drop.height = 0.007
	drop.radial_segments = 6
	drop.rings = 3
	droplet_material = StandardMaterial3D.new()
	droplet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = droplet_material
	droplets.mesh = drop
	droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(droplets)
	visible = false

## One frame in hand: `target` is where the pointer meets the part (or the view beyond it),
## `reach` the camera's distance to the part, `paint` the gpu_paint.gd node for the gun's load.
func hold(camera: Camera3D, target: Vector3, reach: float, spraying: bool, paint: Node, delta: float) -> void:
	visible = true
	aim_point = target if not aimed else aim_point.lerp(target, 1.0 - exp(-22.0 * delta))
	aimed = true
	var depth := reach * DEPTH
	var half_height := depth * tan(deg_to_rad(camera.fov * 0.5))
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var tip: Vector3 = camera.global_transform * Vector3(SCREEN_SPOT.x * half_height * aspect, SCREEN_SPOT.y * half_height, -depth)
	var heading := aim_point - tip
	if heading.length() < 0.001: heading = -camera.global_basis.z
	var forward := heading.normalized()
	var up: Vector3 = camera.global_basis.y
	up = (up - forward * forward.dot(up)).normalized()
	var turn := Basis(forward, up, forward.cross(up))
	var size := half_height * SIZE
	gun.global_transform = Transform3D(turn.scaled(Vector3.ONE * size), tip - turn * TIP * size)
	flow = move_toward(flow, 1.0 if spraying else 0.0, delta * (12.0 if spraying else 8.0))
	if trigger != null:
		var pull := Basis(Vector3.BACK, TRIGGER_PULL * minf(flow * 2.0, 1.0))
		trigger.transform = Transform3D(pull, TRIGGER_PIVOT - pull * TRIGGER_PIVOT) * trigger_rest
	load_paint(paint)
	var reach_out := heading.length()
	cone.visible = flow > 0.01 and reach_out > 0.01
	if cone.visible:
		var side := forward.cross(up).normalized()
		cone.global_transform = Transform3D(Basis(side, -heading, -up), tip + heading * 0.5)
		cone_material.set_shader_parameter("strength", flow)
	droplets.global_transform = Transform3D(turn, tip)
	droplets.spread = rad_to_deg(atan2(Paint.SPRAY_RADIUS, maxf(reach_out, 0.01)))
	droplets.initial_velocity_min = reach_out / DROPLET_TIME * 0.85
	droplets.initial_velocity_max = reach_out / DROPLET_TIME * 1.05
	droplets.emitting = spraying

## Puts the gun away (the view closed, or another tool in hand).
func stow() -> void:
	visible = false
	aimed = false
	flow = 0.0
	droplets.emitting = false
	cone.visible = false

## The band and labels match the gun on the desk: the loaded colour and finish.
func load_paint(paint: Node) -> void:
	var colour := Color(Paint.COLOURS[paint.gun_colour].color)
	cone_material.set_shader_parameter("paint_color", colour)
	droplet_material.albedo_color = colour
	var band := gun.find_child("PaintBand", true, false) as MeshInstance3D
	if band != null: band.material_override = paint.band_material
	var colour_label := gun.find_child("ColourLabel", true, false) as Label3D
	if colour_label != null: colour_label.text = Paint.COLOURS[paint.gun_colour].label.to_upper()
	var finish_label := gun.find_child("FinishLabel", true, false) as Label3D
	if finish_label != null: finish_label.text = Paint.FINISHES[paint.gun_finish].label.to_upper()

## Seamless grain the cone streams along.
static func make_grain() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	noise.frequency = 0.06
	noise.seed = 31
	var image := noise.get_seamless_image(64, 64)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
