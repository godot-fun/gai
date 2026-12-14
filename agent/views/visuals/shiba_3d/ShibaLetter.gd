extends MeshInstance3D

## A folded change report. The upper seam is the pivot so the paper
## can swing freely below the bite as the dog lifts its head.
const Motion := preload("ShibaMotion.gd")
const SIZE := Vector2(0.90, 0.56)
const BITE := Vector3(0.0, -0.222, 0.978)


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
	rotation = Vector3(pitch, -0.2*arrive + head.basis.get_euler().y*hang, -0.11*hang)
	pass
