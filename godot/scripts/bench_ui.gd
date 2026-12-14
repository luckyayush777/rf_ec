extends Control
## Small workshop pictograms. The terminal uses the same silhouettes in one ink.
const PETROL := Color("#103539")
const CREAM := Color("#fff0ce")
const GOLD := Color("#ffb441")
const MINT := Color("#78efbf")
const UI = preload("res://scripts/screen_ui.gd")

var symbol := "":
	set(value):
		if symbol != value:
			symbol = value
			queue_redraw()
var ink := CREAM

func _init(kind := "", pixels := 32, colour := CREAM) -> void:
	symbol = kind
	ink = colour
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * pixels
	size_flags_vertical = SIZE_SHRINK_CENTER

static func enamel(fill := PETROL, edge := Color("#487072")) -> StyleBoxFlat:
	var box := UI.flat(fill, 10, edge)
	box.set_content_margin_all(9)
	box.content_margin_left = 15
	box.content_margin_right = 15
	box.border_width_bottom = 3
	box.shadow_color = Color(0, 0, 0, 0.32)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 3)
	return box

static func cap(label: Label) -> void:
	var key := enamel(CREAM, Color("#c69358"))
	key.set_content_margin_all(2)
	key.content_margin_left = 9
	key.content_margin_right = 9
	key.set_corner_radius_all(5)
	key.shadow_size = 1
	label.add_theme_stylebox_override("normal", key)
	label.add_theme_color_override("font_color", PETROL)
	label.add_theme_font_size_override("font_size", 18)

static func job_icon(job: Dictionary) -> String:
	if job.get("exterior_clean", false): return "dust"
	if job.get("paint", "") != "": return "paint"
	if job.get("source") == "tech" and not job.faults.is_empty(): return job.faults[0]
	return "gpu"

func _draw() -> void:
	draw_set_transform(size / 2, 0, Vector2.ONE * size.x / 32)
	match symbol:
		"sun":
			draw_circle(Vector2.ZERO, 8, GOLD, true, -1, true)
			for i in 8:
				var ray := Vector2.RIGHT.rotated(i * TAU / 8)
				draw_line(ray * 11, ray * 15, GOLD, 2.5, true)
		"moon":
			draw_arc(Vector2(-1, -2), 10, -0.2, 4.2, 28, CREAM, 5, true)
		"dust", "bearing", "fan":
			draw_circle(Vector2.ZERO, 3, ink, true, -1, true)
			for i in 5:
				var blade := Vector2.RIGHT.rotated(i * TAU / 5)
				draw_circle(blade * 10, 4.5, ink, true, -1, true)
				draw_line(blade.rotated(-0.45) * 4, blade * 10, ink, 4, true)
		"paste":
			draw_circle(Vector2(0,8), 6, ink)
			draw_line(Vector2(0,8), Vector2(0,-13), ink, 5)
			for y in [-12,-7,-2]: draw_line(Vector2(5,y),Vector2(11,y),ink,2)
		"paint":
			draw_rect(Rect2(-10,-13,14,9), ink)
			draw_rect(Rect2(-12,-2,19,6), ink)
			draw_line(Vector2(-4,4),Vector2(-7,14),ink,6)
			for y in [-5,1,7]: draw_line(Vector2(9,1),Vector2(15,y),ink,1.5)
		"mouse":
			draw_arc(Vector2(0,-5), 8, PI, TAU, 16, ink, 2, true)
			draw_arc(Vector2(0,5), 8, 0, PI, 16, ink, 2, true)
			for x in [-8,8]: draw_line(Vector2(x,-5),Vector2(x,5),ink,2)
			draw_line(Vector2(-8,-2),Vector2(8,-2),ink,2)
			draw_line(Vector2(-4,-10),Vector2(-4,-3),GOLD,5)
		"tools":
			draw_rect(Rect2(-6,-11,12,6),ink,false,2)
			draw_rect(Rect2(-14,-6,28,17),ink,false,2)
			draw_line(Vector2(-14,1),Vector2(14,1),ink,2)
			draw_rect(Rect2(-2,-2,4,6),ink)
		"blower":
			draw_line(Vector2(-16,-8), Vector2(6,3), CREAM, 3, true)
			draw_line(Vector2(-5,-3), Vector2(12,6), Color("#ff9054"), 10, true)
			draw_line(Vector2(10,-1), Vector2(5,9), CREAM, 2, true)
		"lock":
			draw_arc(Vector2(0,-3), 7, PI, TAU, 16, ink, 4, true)
			draw_rect(Rect2(-11,-3,22,16),ink)
			draw_circle(Vector2(0,4),3,Color("#030a05"))
		_:
			draw_rect(Rect2(-13,-9,27,18),ink,false,2)
			draw_circle(Vector2(5,0),5,ink,false,2,true)
			draw_line(Vector2(-15,-13),Vector2(-15,12),ink,2)
			draw_line(Vector2(-8,12),Vector2(6,12),ink,2)
