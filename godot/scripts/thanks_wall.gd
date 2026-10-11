extends Node3D
## The thank-you board: a corkboard and a little shelf on the front wall, to the right of the door,
## where gifts from delighted customers pile up as a record of the neighbourhood. A customer who
## loved the job brings a tray when they collect their card (`delivery_window.collect`): a tin of
## cookies, their kid's crayon drawing or a handwritten card. It slides in on the hatch counter;
## clicking it pins the drawing or card to the board, or stands the tin on the shelf. Once every
## spot is taken, new gifts go up over the oldest. Created after the picker, so only the gift
## trays on the counter (added to it in `receive`) take clicks.
## World units, 1 unit = 0.2 m.
signal notice(text: String)

const Room = preload("res://scripts/shop_interior.gd")
const MARKER_FONT = preload("res://assets/fonts/PermanentMarker-Regular.ttf")
const PEN_FONT = preload("res://assets/fonts/Caveat-Variable.ttf")
const KINDS := ["cookies", "drawing", "card"]
const LABELS := {"cookies": "tin of cookies", "drawing": "drawing", "card": "thank-you card"}
## What the customer says as they hand it in, after how they found the job.
const LINES := {"cookies": "And these are for you - homemade!", "drawing": "My little one drew you something!",
	"card": "We wrote you a card, too."}
## 1.2 x 0.72 m of cork, centred 1.58 m up the wall, 1.2 m to the right of the starter door.
const BOARD_SIZE := Vector2(6.0, 3.6)
const BOARD_X := 27.0
const BOARD_Y := 3.4
## Pinned spots in the board's plane (x right, y up from its centre), and spots on the shelf.
const FLAT_SLOTS := [Vector2(-2.15, 0.8), Vector2(-0.7, 0.85), Vector2(0.75, 0.78), Vector2(2.15, 0.82),
	Vector2(-2.1, -0.85), Vector2(-0.72, -0.8), Vector2(0.72, -0.86), Vector2(2.12, -0.8)]
const SHELF_SLOTS := [-2.0, 0.0, 2.0]
const SHELF_Y := -2.1
const TRAY_SIZE := Vector3(2.2, 0.16, 1.3)
const TIN_COLOURS := ["b8463c", "3d6a9e", "4f7d5a", "c99a3a"]
const CRAYONS := ["d6402e", "2f6fd0", "3c9a3a", "f0b52a", "8a4fb8", "e2762e"]

var bench: Node3D
## Gifts on the board and the shelf, oldest first.
var gifts: Array[Node3D] = []
var flat_count := 0
var tin_count := 0
var rng := RandomNumberGenerator.new()

func configure(world: Node3D) -> void:
	bench = world
	rng.randomize()
	# On the front wall's inner face (the door sits in it), facing into the room.
	var room: Node3D = world.get_node("ShopInterior")
	var door: Node3D = room.find_child("EntranceDoor", true, false)
	var front: float = door.global_position.z if door != null else 9.7
	position = Vector3(BOARD_X, BOARD_Y, wall_face(room, Vector3(BOARD_X, BOARD_Y, front - 8.0), front + 2.0) - 0.02)
	rotation.y = PI
	var wood := Room.flat(Color("7a5536"), 0.7)
	block("BoardFrame", Vector3(BOARD_SIZE.x + 0.36, BOARD_SIZE.y + 0.36, 0.1), Vector3(0, 0, 0.05), wood)
	block("Cork", Vector3(BOARD_SIZE.x, BOARD_SIZE.y, 0.06), Vector3(0, 0, 0.1), Room.flat(Color("b58a5a"), 0.95))
	block("Shelf", Vector3(BOARD_SIZE.x, 0.1, 0.75), Vector3(0, SHELF_Y - 0.05, 0.38), wood)
	for x in [-2.6, 2.6]:
		block("ShelfBracket", Vector3(0.1, 0.4, 0.6), Vector3(x, SHELF_Y - 0.3, 0.3), wood)
	var title := Label3D.new()
	title.name = "Title"
	title.text = "THANK YOU, NEIGHBOURS"
	title.font = MARKER_FONT
	title.font_size = 64
	title.pixel_size = 0.0075
	title.outline_size = 0
	title.modulate = Color("e8e0cc")
	title.position = Vector3(0, BOARD_SIZE.y * 0.5 + 0.45, 0.08)
	add_child(title)

## The z of the first visible room surface a ray from `origin` toward +Z meets (the front wall's
## inner face, wherever the layout puts it), or `fallback`.
static func wall_face(room: Node3D, origin: Vector3, fallback: float) -> float:
	var nearest := INF
	for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var inverse := mesh.global_transform.affine_inverse()
		var from := inverse * origin
		var toward := (inverse.basis * Vector3.BACK).normalized()
		if not mesh.get_aabb().intersects_ray(from, toward): continue
		var hit: Variant = mesh.mesh.generate_triangle_mesh().intersect_ray(from, toward)
		if hit is Dictionary and not hit.is_empty():
			var distance: float = (mesh.global_transform * Vector3(hit.position) - origin).z
			if distance > 0.0: nearest = minf(nearest, distance)
	return origin.z + nearest if nearest < INF else fallback

func block(id: String, size: Vector3, at: Vector3, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = id
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node

static func line_for(kind: String) -> String:
	return LINES.get(kind, "")

## A wicker tray with the gift on it, sized like a parcel so it is carried and handed over the
## same way. Its origin is its bottom centre.
func make_gift(kind: String, person: Dictionary) -> Node3D:
	var tray := Node3D.new()
	tray.name = "GiftTray"
	tray.set_meta("gift_kind", kind)
	tray.set_meta("from", "%s household" % person.family if person.get("family", "") != "" else String(person.get("first", "a neighbour")))
	var wicker := Room.flat(Color("a8804e"), 0.9)
	block("Tray", TRAY_SIZE, Vector3(0, TRAY_SIZE.y * 0.5, 0), wicker, tray)
	for side in [-1.0, 1.0]:
		block("Rim", Vector3(TRAY_SIZE.x, 0.12, 0.08), Vector3(0, TRAY_SIZE.y + 0.04, side * (TRAY_SIZE.z * 0.5 - 0.04)), wicker, tray)
	var item := Node3D.new()
	item.name = "Gift"
	item.set_meta("kind", kind)
	tray.add_child(item)
	item.position = Vector3(0, TRAY_SIZE.y, 0)
	match kind:
		"cookies": build_tin(item)
		"drawing": build_drawing(item, person)
		_: build_card(item, person)
	return tray

func build_tin(item: Node3D) -> void:
	var colour := Color(TIN_COLOURS[rng.randi_range(0, TIN_COLOURS.size() - 1)])
	var tin := MeshInstance3D.new()
	tin.name = "Tin"
	var body := CylinderMesh.new()
	body.top_radius = 0.42
	body.bottom_radius = 0.42
	body.height = 0.3
	body.radial_segments = 20
	body.material = Room.flat(colour, 0.35, 0.6)
	tin.mesh = body
	tin.position.y = 0.15
	item.add_child(tin)
	var lid := MeshInstance3D.new()
	lid.name = "Lid"
	var top := CylinderMesh.new()
	top.top_radius = 0.44
	top.bottom_radius = 0.44
	top.height = 0.06
	top.radial_segments = 20
	top.material = Room.flat(colour.lightened(0.25), 0.3, 0.6)
	lid.mesh = top
	lid.position.y = 0.33
	item.add_child(lid)
	var label := writing("THANKS!", MARKER_FONT, Color("fbf3dc"), 0.0035)
	label.position = Vector3(0, 0.15, 0.425)
	item.add_child(label)

## A sheet of paper with a child's crayon drawing: the house, the sun, the grown-up holding the
## fixed card, and THANK YOU across the top.
func build_drawing(item: Node3D, person: Dictionary) -> void:
	var paper := sheet(Vector2(1.25, 0.9), drawing_texture(rng.randi()))
	item.add_child(paper)
	var words := writing("THANK YOU!", MARKER_FONT, Color(CRAYONS[rng.randi_range(0, CRAYONS.size() - 1)]), 0.0042)
	words.position = Vector3(0, 0.006, -0.3)
	words.rotation.x = -PI * 0.5
	paper.add_child(words)
	var signed := writing("from %s's kid" % person.get("first", "a neighbour"), PEN_FONT, Color("2f6fd0"), 0.0028)
	signed.position = Vector3(0.28, 0.006, 0.36)
	signed.rotation.x = -PI * 0.5
	paper.add_child(signed)

func build_card(item: Node3D, person: Dictionary) -> void:
	var card := sheet(Vector2(1.05, 0.72), null, Color("f6efe0"))
	item.add_child(card)
	var words := writing("Thank you so much\nfor fixing it!\n- %s" % person.get("first", "a neighbour"), PEN_FONT, Color("1f3a8f"), 0.0032)
	words.position = Vector3(0, 0.006, 0)
	words.rotation.x = -PI * 0.5
	card.add_child(words)
	var heart := writing("<3", MARKER_FONT, Color("d6402e"), 0.003)
	heart.position = Vector3(0.38, 0.006, 0.24)
	heart.rotation.x = -PI * 0.5
	card.add_child(heart)

## A flat sheet lying in the item's XZ plane, facing up.
func sheet(size: Vector2, texture: Texture2D, colour := Color.WHITE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Sheet"
	var plane := PlaneMesh.new()
	plane.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.albedo_texture = texture
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	plane.material = material
	node.mesh = plane
	node.position.y = 0.01
	return node

func writing(text: String, font: Font, ink: Color, size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = font
	label.font_size = 64
	label.pixel_size = size
	label.outline_size = 0
	label.modulate = ink
	label.double_sided = true
	return label

static func drawing_texture(seed_value: int) -> ImageTexture:
	var crayon := RandomNumberGenerator.new()
	crayon.seed = seed_value
	var image := Image.create(192, 138, false, Image.FORMAT_RGBA8)
	image.fill(Color("fbfaf3"))
	var colour := func() -> Color: return Color(CRAYONS[crayon.randi_range(0, CRAYONS.size() - 1)])
	# Grass along the bottom with a scribbled top edge.
	for x in range(192):
		var top := 116 + int(4.0 * sin(x * 0.4) + crayon.randf_range(-1.5, 1.5))
		for y in range(top, 138): image.set_pixel(x, y, Color("4caf3e"))
	# The sun with rays, top left.
	disc(image, Vector2(26, 54), 11, Color("f2c230"))
	for ray in range(8):
		var angle := TAU * ray / 8.0
		stroke(image, Vector2(26, 54) + Vector2(cos(angle), sin(angle)) * 15, Vector2(26, 54) + Vector2(cos(angle), sin(angle)) * 22, 1.5, Color("f2c230"))
	# The house.
	var wall: Color = colour.call()
	for y in range(80, 116):
		for x in range(52, 96): image.set_pixel(x, y, wall)
	triangle(image, Vector2(46, 82), Vector2(102, 82), Vector2(74, 56), Color("8a5a34"))
	for y in range(96, 116):
		for x in range(68, 80): image.set_pixel(x, y, Color("6b4428"))
	# The grown-up, holding up the card with its fan.
	var ink := Color("2a2a2a")
	disc(image, Vector2(138, 70), 7, Color("e9b48c"))
	stroke(image, Vector2(138, 77), Vector2(138, 100), 1.6, ink)
	stroke(image, Vector2(138, 100), Vector2(130, 116), 1.6, ink)
	stroke(image, Vector2(138, 100), Vector2(146, 116), 1.6, ink)
	stroke(image, Vector2(138, 84), Vector2(152, 80), 1.6, ink)
	stroke(image, Vector2(138, 84), Vector2(126, 90), 1.6, ink)
	for y in range(72, 88):
		for x in range(150, 178): image.set_pixel(x, y, Color("2f8a5a"))
	disc(image, Vector2(164, 80), 5, Color("9aa3a8"))
	# A big smile on both of them.
	stroke(image, Vector2(135, 72), Vector2(141, 72), 1.0, ink)
	return ImageTexture.create_from_image(image)

static func disc(image: Image, centre: Vector2, radius: float, colour: Color) -> void:
	for y in range(int(centre.y - radius), int(centre.y + radius) + 1):
		for x in range(int(centre.x - radius), int(centre.x + radius) + 1):
			if Vector2(x, y).distance_to(centre) <= radius and x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
				image.set_pixel(x, y, colour)

static func stroke(image: Image, from: Vector2, to: Vector2, width: float, colour: Color) -> void:
	var steps := maxi(1, int(from.distance_to(to) * 2.0))
	for step in range(steps + 1):
		disc(image, from.lerp(to, step / float(steps)), width, colour)

static func triangle(image: Image, a: Vector2, b: Vector2, c: Vector2, colour: Color) -> void:
	var shape := PackedVector2Array([a, b, c])
	for y in range(int(minf(a.y, minf(b.y, c.y))), int(maxf(a.y, maxf(b.y, c.y))) + 1):
		for x in range(int(minf(a.x, minf(b.x, c.x))), int(maxf(a.x, maxf(b.x, c.x))) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), shape): image.set_pixel(x, y, colour)

## A tray has come in on the hatch counter: it can be clicked.
func receive(tray: Node3D) -> void:
	tray.set_meta("action", "gift")
	var picker = bench.get("picker")
	if picker != null: picker.add_meshes(tray)

## Takes the gift off its tray and puts it up: drawings and cards pinned to the board, tins on
## the shelf. The tray goes.
func pin(tray: Node3D) -> Node3D:
	if not is_instance_valid(tray) or not tray.has_meta("gift_kind") or not tray.has_node("Gift"): return null
	var kind: String = tray.get_meta("gift_kind")
	var item: Node3D = tray.get_node("Gift")
	tray.remove_meta("action")
	item.reparent(self)
	var spot: Transform3D
	if kind == "cookies":
		var slot := tin_count % SHELF_SLOTS.size()
		spot = Transform3D(Basis.IDENTITY, Vector3(SHELF_SLOTS[slot] + 0.1 * (tin_count / SHELF_SLOTS.size()), SHELF_Y, 0.38))
		tin_count += 1
	else:
		var slot := flat_count % FLAT_SLOTS.size()
		var layer := flat_count / FLAT_SLOTS.size()
		var at: Vector2 = FLAT_SLOTS[slot] + Vector2(0.12, -0.1) * layer
		# Face the room, a little askew, held by a pin.
		var lean := Basis(Vector3.FORWARD, deg_to_rad(rng.randf_range(-7.0, 7.0))) * Basis(Vector3.RIGHT, PI * 0.5)
		spot = Transform3D(lean, Vector3(at.x, at.y, 0.14 + 0.012 * layer))
		flat_count += 1
		var pin_head := MeshInstance3D.new()
		pin_head.name = "Pin"
		var ball := SphereMesh.new()
		ball.radius = 0.05
		ball.height = 0.1
		ball.material = Room.flat(Color("d6402e"), 0.4)
		pin_head.mesh = ball
		pin_head.position = Vector3(0, 0.05, -0.32)
		item.add_child(pin_head)
	var motion := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(item, "transform", spot, 0.6)
	gifts.append(item)
	notice.emit("Put the %s's %s up on the thank-you board." % [tray.get_meta("from"), LABELS.get(kind, "gift")])
	tray.queue_free()
	return item
