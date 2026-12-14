extends MeshInstance3D

## A folded change report. The upper seam is the pivot so the paper
## can swing freely below the bite as the dog lifts its head.
const Motion := preload("ShibaMotion.gd")
const SIZE := Vector2(0.90, 0.56)
const BITE := Vector3(0.0, -0.222, 0.978)
const SEAL := Vector3(0.0, -SIZE.y*0.56, 0.0)


func _init() -> void:
	var paper := QuadMesh.new()
	paper.size = SIZE
	paper.subdivide_width = 16
	paper.subdivide_depth = 8
	paper.center_offset.y = -SIZE.y*0.5
	var print_material := ShaderMaterial.new()
	print_material.shader = preload("Letter.gdshader")
	paper.material = print_material
	mesh = paper
	visible = false
	pass


func present(motion: Motion, head: Transform3D) -> void:
	# A sleeping dog has both front paws where the letter will land.
	var ready_at := minf(0.4, motion.transition*0.87)
	if motion.action == Motion.Action.WAIT:
		var touch := smoothstep(0.0, 0.30, motion.age)
		visible = touch > 0.02
		# Slide diagonally under the paw so the far corner stays inside
		# the sticker as the camera passes behind the dog.
		var slide := 1.0-touch
		position = Vector3(0.51 + 0.27*slide, 0.048, 0.87 - 0.21*slide + 0.096*motion.frame.wave)
		rotation = Vector3(-1.56, -0.14 - 0.17*slide, 0)
		return
	visible = motion.action == Motion.Action.DELIVER and motion.age >= ready_at
	if not visible:
		return
	var t := motion.age
	var arrive := 1.0 - smoothstep(ready_at, 0.62, t)
	var hang := smoothstep(0.90, 1.32, t)
	var swing := maxf(t-1.31, 0.0)
	var ground := Vector3(-0.30*arrive, 0.048 + 0.22*arrive, 1.145 - 0.075*arrive)
	position = ground.lerp(head*BITE, motion.frame.grip)
	var pitch := -1.56 - 0.17*arrive + 0.19*sin(PI*arrive) + 1.32*hang
	pitch += 0.30*sin(11.0*swing)*exp(-3.3*swing)
	if t > Motion.SET_DOWN:
		var offer := t - Motion.SET_DOWN
		hang *= 1.0 - smoothstep(0.0, 0.29, offer)
		pitch = lerpf(-1.56, pitch, hang)
		var slide := smoothstep(0.38, 0.62, offer)
		ground = Vector3(0.0, 0.049, 0.947 + 0.183*slide)
		position = ground.lerp(head*BITE, motion.frame.grip)
	var step := sin(TAU*smoothstep(1.32, 2.14, t))
	rotation = Vector3(pitch, -0.2*arrive + head.basis.get_euler().y*hang, (-0.11 + 0.074*step)*hang)
	pass
