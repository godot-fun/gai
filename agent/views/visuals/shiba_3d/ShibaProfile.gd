extends RefCounted

## One set of proportions and timing for the whole visit. The stage owns
## display size, so joints and contact targets stay in the same units.
enum Member { RED, BLACK, CREAM, PUPPY }
enum Coat { RED, BLACK, CREAM, SESAME }

static var last_puppy_coat := -1

var member: Member
var coat_color := Coat.RED
var display_scale := 1.0
var ears := Vector3(0.39, 0.515, 0.237)
var ear_tilt := 0.29
var cheeks := Vector2.ONE
var eye_scale := 1.0
var build := Vector3.ONE
var leg_width := 1.0
var tail_scale := 1.0
var wag_rate := 1.0
var breathing := 1.0
var neck_rate := 9.0
var step_time := 1.0


func _init(kind: Member = Member.RED) -> void:
	member = kind
	match member:
		Member.BLACK:
			coat_color = Coat.BLACK
			ears = Vector3(0.371, 0.528, 0.231)
			ear_tilt = 0.22
			wag_rate = 0.84
			breathing = 0.94
			neck_rate = 5.8
		Member.CREAM:
			coat_color = Coat.CREAM
			ears = Vector3(0.406, 0.475, 0.245)
			ear_tilt = 0.36
			cheeks = Vector2(1.032, 1.012)
			eye_scale = 0.94
			build = Vector3(1.078, 1.0, 1.026)
			leg_width = 1.04
			wag_rate = 0.71
			breathing = 0.81
			neck_rate = 6.9
		Member.PUPPY:
			coat_color = Coat.BLACK
			display_scale = 0.58
			ears = Vector3(0.37, 0.377, 0.221)
			ear_tilt = 0.48
			cheeks = Vector2(1.086, 1.054)
			eye_scale = 1.21
			build = Vector3(1.025, 0.94, 0.957)
			leg_width = 1.105
			tail_scale = 0.82
			wag_rate = 1.39
			breathing = 1.24
			neck_rate = 12.5
			step_time = 0.78
	pass


static func for_visit(completed: int) -> Member:
	return Member.values()[completed % Member.size()]


## Pick once before mounting the puppy. Keep its proportions, gait and
## markings independent of the adult sharing the stage.
func choose_puppy_coat(adult: Coat) -> void:
	var choices := Coat.values()
	choices.erase(adult)
	choices.erase(last_puppy_coat)
	coat_color = choices.pick_random()
	last_puppy_coat = coat_color
	pass


func apply_coat(coat: ShaderMaterial) -> void:
	var dark := coat_color == Coat.BLACK
	coat.set_shader_parameter("black_tan", dark)
	coat.set_shader_parameter("cream_coat", coat_color == Coat.CREAM)
	coat.set_shader_parameter("sesame_coat", coat_color == Coat.SESAME)
	coat.set_shader_parameter("puppy", member == Member.PUPPY)
	if coat.next_pass != null:
		coat.next_pass.set_shader_parameter("dark_coat", dark)
	pass
