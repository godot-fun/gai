extends RefCounted

## Dimensions are in cubie pitches. The three pitch radii share one module.
const Cut := preload("res://agent/views/visuals/black_rubiks_cube/Machining.gd")
const CUBIE_SIZE := 0.96
const MODULE := 0.056
const TOOTH_CHAMFER := 0.009
const DRIVE := 36
const CRANK := 24
const IDLER := 18
const THROW := 0.35
const ROD_LENGTH := 1.57
const LINK_HALF := ROD_LENGTH * 0.5
const RAM_SLEEVE := 0.615
const RAM_STEM := 0.672
const RAIL_HALF := 0.389
const SHOE_HALF := 0.365
const PLATE_SPAN := 2.678
const PLATE_STEP := 0.053
const AXLE := MODULE * (DRIVE + CRANK) * 0.5
const AUX_AXIS := MODULE * (DRIVE + IDLER) * 0.5
const EXTENT := 3.06
const SEAT := 2.35
const PISTON_END := 1.174
const PIN_HEIGHT := 0.52
const JOURNAL_HEIGHT := 0.6175
const GAUGE_STEPS := 16
const GAUGE_WIDTH := 0.089
const JOURNAL_INNER := 0.125
const JOURNAL_OUTER := 0.175
const JOURNAL_BALLS := 16
const JOURNAL_PITCH := (JOURNAL_INNER + JOURNAL_OUTER) * 0.5
const JOURNAL_RADIUS := (JOURNAL_OUTER - JOURNAL_INNER) * 0.5
const CAM := 0.246
const LINK := 0.335
const PUMP_FACE := 2.20
const JAW_TRAVEL := 0.121
const FOLLOWER := 0.76
const PIN_RADIUS := 0.024
const SLOT_RADIUS := 0.036
const SCROLL_ARC := 0.974
const EYE_RADIUS := 0.094
const PLUNGER_END := 0.678
const SCREW_PITCH := 0.115
const SCREW_TURNS := 7
const SHAFT_SECTION := [
	Vector2(0.066, -0.5 * SCREW_PITCH), Vector2(0.066, -0.038),
	Vector2(0.070, -0.033), Vector2(0.096, -0.018),
	Vector2(0.099, -0.014), Vector2(0.099, 0.014),
	Vector2(0.096, 0.018), Vector2(0.070, 0.033),
	Vector2(0.066, 0.038), Vector2(0.066, 0.5 * SCREW_PITCH),
]
const SLIDE_TRAVEL := 0.59
const COILS := 4.5
const WIRE_RADIUS := 0.022
const BALLS := 36
const RACE := 1.315
const BALL_RADIUS := 0.086
const TRACK_TEETH := 48
const TRACK_MODULE := 0.0544
const TRACK_CHAMFER := 0.008
const TRACK_DEPTH := 0.094
const CAGE_HALF_WIDTH := 0.096
const RETAINER_FACE := RACE + 0.058
const DOG_RADIUS := 1.66
const DOG_PITCH := 0.064
const DOG_WIDTH := 0.056
const DOG_HEIGHT := 0.102
const DOG_STOP := 0.013
const STAY_LENGTH := 0.649
const STAY_TOP := 0.353
const STAY_PLANE := 1.159
const STAY_OFFSET := 0.021
const STAY_BAYS := 3
const STAY_INSET := 0.102
const TUBE_THROW := 0.369
const TUBE_RADIUS := 0.241
const COLLAR_DEPTH := 0.10
const VANES := 6
const VANE_PITCH := 0.096
const VANE_AXIS := Vector3(-0.031, -0.269, 0.009)
const SHIELD := 0.746
const THROAT := 0.531
const SHIM := 0.023
const FRONT_GUARD := 1.019
## Put the longest cuts first, so small jobs can fill idle workers.
const STOCK := [
	&"Bridge", &"Crank", &"LeadScrew", &"Track", &"Socket", &"Scroll", &"Idler", &"Spring",
	&"Piston", &"Bushing", &"Retainer", &"Backplate", &"Sleeve", &"AperturePins", &"DeckBolts",
	&"InspectionCover", &"Jaw", &"EndPlate", &"Rod", &"Slide", &"Plunger", &"PumpArm",
	&"IndexFork", &"IndexComb",
	&"Stay", &"StayPivot", &"StayGuide",
	&"DrawTube", &"Bayonet", &"Vane", &"Shield", &"Apron",
	&"Seal", &"SealCorner",
	&"Manifold", &"Head", &"WayLeft", &"WayRight", &"WheelBed", &"ReturnElbow",
	&"PumpBed", &"Toggle", &"CrossPin", &"Thimble", &"SlideEnd", &"ManifoldTube", &"Saddle",
	&"TieSleeve", &"TieBar", &"TieInner",
]

static var cache: Dictionary[StringName, ArrayMesh] = {}
static var journal_set: MultiMesh
var material := ShaderMaterial.new()
var ball_metal := ShaderMaterial.new()


func _init() -> void:
	material.shader = preload("res://agent/views/visuals/black_rubiks_cube/Machined.gdshader")
	ball_metal.shader = preload("res://agent/views/visuals/black_rubiks_cube/Journal.gdshader")
	pass


## Cache the stock, never the moving transform. Opposing banks share meshes.
func mesh(id: StringName) -> ArrayMesh:
	if not cache.has(id):
		var stock := Cut.new()
		cut_part(id, stock)
		cache[id] = stock.mesh(null)
	return cache[id]


## Each job owns its vertex buffers. Materials and meshes stay on the main thread.
static func cut_part(id: StringName, stock: Cut) -> void:
	match id:
		&"Socket": socket(stock)
		&"Scroll": scroll(stock)
		&"Sleeve": sleeve(stock)
		&"Jaw": jaw(stock)
		&"Crank": wheel(stock, CRANK)
		&"Idler": wheel(stock, IDLER)
		&"PumpArm": pump_arm(stock)
		&"Plunger": plunger(stock)
		&"Backplate": backplate(stock)
		&"Bridge": bridge(stock)
		&"Manifold": manifold(stock)
		&"Head": head(stock)
		&"WayLeft": way(stock, -1)
		&"WayRight": way(stock, 1)
		&"WheelBed": bearing_bed(stock, AXLE)
		&"PumpBed": bearing_bed(stock, AUX_AXIS)
		&"ReturnElbow": return_elbow(stock)
		&"ManifoldTube": manifold_tube(stock)
		&"Slide": slide(stock)
		&"Saddle": saddle(stock)
		&"TieSleeve": tie_sleeve(stock)
		&"TieBar": tie_bar(stock, 0.103)
		&"TieInner": tie_bar(stock, 0.079)
		&"SlideEnd": slide_end(stock)
		&"Bushing": bushing(stock)
		&"LeadScrew": lead_screw(stock)
		&"EndPlate": end_plate(stock)
		&"InspectionCover": inspection_cover(stock)
		&"Vane": vane(stock)
		&"Shield": machine_guard(stock, SHIELD)
		&"Apron": machine_guard(stock, THROAT * 2.0 - 0.008)
		&"Seal": seal(stock, false)
		&"SealCorner": seal(stock, true)
		&"Retainer": retainer(stock)
		&"Track": bearing_track(stock)
		&"DeckBolts": deck_bolts(stock)
		&"IndexFork": index_dogs(stock, true)
		&"IndexComb": index_dogs(stock, false)
		&"Stay": stay(stock)
		&"StayPivot": stay_pivot(stock)
		&"StayGuide": stay_guide(stock)
		&"DrawTube": draw_tube(stock)
		&"Bayonet": bayonet(stock)
		&"AperturePins": aperture_pins(stock)
		&"Rod": rod(stock, true)
		&"Toggle": rod(stock, false)
		&"CrossPin": cross_pin(stock)
		&"Thimble": thimble(stock)
		&"Piston": piston(stock)
		&"Spring": stock.helix(0.142, COILS, WIRE_RADIUS, Color(Cut.NICKEL, 0.75))
	pass


func part(id: StringName) -> MeshInstance3D:
	var component := MeshInstance3D.new()
	component.name = id
	component.mesh = mesh(id)
	component.material_override = material
	return component


static func radial(angle: float, origin: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, angle), origin)


static func aperture_pins(stock: Cut) -> void:
	const Plate := preload("res://agent/views/visuals/black_rubiks_cube/ObsidianPlate.gd")
	for i: int in Plate.LEAVES:
		stock.frame = radial(TAU * i / Plate.LEAVES)
		stock.ring(Vector3(Plate.PIN_RADIUS, 0, 0.043), 0.0105, 0.0041, 0.006, Cut.BRASS, 16)
		stock.screw(Vector3(Plate.PIN_RADIUS, 0, 0.046), 0.0074)
	pass


## Punch and countersink one window in a strip, then roll the strip onto
## the race. The bore follows the ball profile to leave a small running gap.
static func retainer(stock: Cut) -> void:
	const FACE := RETAINER_FACE
	const BACK := RACE + 0.027
	const HALF := Vector2(FACE * PI / BALLS, CAGE_HALF_WIDTH)
	var edge := PackedVector2Array()
	var land := PackedVector2Array()
	var rim := PackedVector2Array()
	var lip := PackedVector2Array()
	var throat := PackedVector2Array()
	var inside := PackedVector2Array()
	for i: int in 48:
		var axis := Vector2(1.0, float(i % 12) / 6.0 - 1.0)
		var p := axis.rotated(PI * 0.5 * floori(i / 12.0)) * HALF
		var unit := p.normalized()
		edge.append(p)
		land.append(p * Vector2(0.97, 0.948))
		rim.append(unit * 0.0865)
		lip.append(unit * 0.081)
		throat.append(unit * 0.074)
		inside.append(unit * BALL_RADIUS)
	stock.band(Vector3.ZERO, edge, BACK, edge, FACE - 0.003, Cut.IRON)
	stock.band(Vector3.ZERO, edge, FACE - 0.003, land, FACE, Cut.STEEL)
	stock.band(Vector3.ZERO, land, FACE, rim, FACE, Cut.GUNMETAL, false, false)
	stock.band(Vector3.ZERO, rim, FACE, lip, FACE, Cut.BRONZE)
	stock.band(Vector3.ZERO, lip, FACE, throat, FACE - 0.006, Cut.NICKEL, true)
	stock.band(Vector3.ZERO, throat, FACE - 0.006, inside, BACK, Cut.IRON)
	stock.band(Vector3.ZERO, inside, BACK, edge, BACK, Cut.GUNMETAL)
	# Each stamped link is secured by a pair of brass eyelets. Countersink
	# them in the flat blank so the press marks follow the rolled wall.
	for side: int in [-1, 1]:
		var rivet := Vector3(0.089, 0.053 * side, FACE)
		stock.ring(rivet, 0.015, 0.005, 0.004, Cut.IRON, 16, 0.001)
		stock.ring(rivet + Vector3.BACK * 0.002, 0.012, 0.004, 0.0035, Cut.BRASS, 16, 0.001)
		stock.block(rivet - Vector3.RIGHT * 0.183, Vector3(0.014, 0.006, 0.0012), Cut.BRONZE, 0.002)
	for i: int in stock.vertices.size():
		var p := stock.vertices[i]
		var angle := p.x / FACE
		stock.vertices[i] = Vector3(0, p.y, p.z).rotated(Vector3.UP, angle)
		stock.normals[i] = stock.normals[i].rotated(Vector3.UP, angle)
	pass


## The back of a race sits flush on its deck. The free face meets the cage.
static func bearing_track(stock: Cut) -> void:
	stock.rim(Vector3(0, 0, 0.041), Cut.gear_outline(TRACK_TEETH, TRACK_MODULE), 1.177, 0.07, TRACK_CHAMFER, Cut.BRASS)
	stock.ring(Vector3(0, 0, 0.009), 1.329, 1.17, 0.018, Cut.GUNMETAL, 144, 0.004)
	stock.ring(Vector3(0, 0, 0.048), 1.291, 1.174, 0.067, Cut.BRONZE, 144, 0.006)
	stock.ring(Vector3(0, 0, 0.074), 1.326, 1.174, 0.024, Cut.BRONZE, 144, 0.005)
	stock.ring(Vector3(0, 0, TRACK_DEPTH - 0.008), 1.358, 1.19, 0.016, Cut.NICKEL, 144, 0.004)
	pass


static func deck_bolts(stock: Cut) -> void:
	for i: int in 4:
		stock.frame = radial((i + 0.5) * PI * 0.5).translated_local(Vector3.RIGHT * DOG_RADIUS)
		stock.block(Vector3(0, 0, -0.003), Vector3(0.224, 0.466, 0.019), Cut.GUNMETAL, 0.052)
		stock.block(Vector3(0, 0, 0.007), Vector3(0.166, 0.323, 0.006), Cut.RECESS, 0.015)
		for side: int in [-1, 1]:
			stock.block(Vector3(0.088 * side, 0, 0.008), Vector3(0.012, 0.301, 0.006), Cut.BRONZE, 0.005)
			var pin := Vector3(0, side * 0.193, 0.007)
			stock.ring(pin, 0.035, 0.017, 0.007, Cut.BRASS, 20, 0.002)
			stock.screw(pin, 0.023)
	pass


## A two-pronged fork enters the three dogs of the other deck. Fourfold
## symmetry keeps both sets in register after any number of quarter turns.
static func index_dogs(stock: Cut, fork: bool) -> void:
	var alloy := Cut.STEEL if fork else Cut.BRASS
	var tip := Cut.NICKEL if fork else Cut.BRASS.lightened(0.23)
	for i: int in 4:
		stock.frame = radial((i + 0.5) * PI * 0.5).translated_local(Vector3.RIGHT * DOG_RADIUS)
		for slot: int in range(-1 if fork else -2, 3, 2):
			var y := slot * DOG_PITCH
			var foot := Vector3(0, y, DOG_HEIGHT - 0.081)
			stock.block(foot, Vector3(0.146, DOG_WIDTH, 0.13), alloy, 0.012)
			stock.block(Vector3(0, y, DOG_HEIGHT - 0.010), Vector3(0.138, 0.048, 0.020), tip, 0.010)
			stock.block(Vector3(-0.004, y, DOG_HEIGHT - 0.001), Vector3(0.086, 0.013, 0.002), Cut.IRON, 0.005)
			# A pinned wear strip on the outer flank. This face is seen
			# edge-on to the deck as the two halves come into register.
			var base := stock.frame
			stock.frame *= Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.073, y, 0.045))
			stock.block(Vector3.ZERO, Vector3(0.063, 0.033, 0.004), Cut.GUNMETAL, 0.009)
			stock.block(Vector3(0.003, 0, 0.002), Vector3(0.051, 0.021, 0.002), Cut.RECESS, 0.006)
			stock.block(Vector3(0.01, 0, 0.003), Vector3(0.028, 0.006, 0.002), Cut.BRASS if fork else Cut.STEEL, 0.002)
			stock.screw(Vector3(-0.014, 0, 0.003), 0.008)
			stock.frame = base
	pass


## The front centre cubie is the square spindle. Four hardened dogs bear
## against its flats. The annular gear clears even the corners of the spindle.
static func socket(stock: Cut) -> void:
	stock.rim(Vector3(0, 0, 0.18), Cut.gear_outline(DRIVE, MODULE), 0.731, 0.25, TOOTH_CHAMFER, Cut.STEEL)
	stock.ring(Vector3(0, 0, 0.307), 0.936, 0.704, 0.042, Cut.GUNMETAL, 112)
	stock.ring(Vector3(0, 0, 0.343), 0.707, 0.692, 0.072, Cut.NICKEL, 112, 0.005)
	for i: int in 4:
		stock.frame = radial(i * PI * 0.5)
		for sign_y: int in [-1, 1]:
			stock.block(Vector3(0.607, sign_y * 0.314, 0.372), Vector3(0.087, 0.045, 0.112), Cut.GUNMETAL, 0.013)
			stock.block(Vector3(0.72, sign_y * 0.314, 0.408), Vector3(0.238, 0.045, 0.043), Cut.GUNMETAL, 0.018)
			stock.block(Vector3(0.72, sign_y * 0.312, 0.43), Vector3(0.219, 0.017, 0.012), Cut.NICKEL, 0.007)
	pass


## The follower is fixed to the jaw. Rotating the scroll sweeps an
## Archimedean slot under the pin and closes the chuck on all four flats.
static func follower_radius(angle: float) -> float:
	return FOLLOWER + JAW_TRAVEL * clampf(0.5 - angle / SCROLL_ARC, 0.0, 1.0)


static func scroll_profile(slot: bool, inset: float) -> PackedVector2Array:
	const STEPS := 36
	const CAP := 9
	var profile := PackedVector2Array()
	for side: int in [1, -1]:
		for i: int in range(-CAP, STEPS + CAP + 1):
			# The two edges of each groove share radial stations with
			# the rim. Without these the triangles can cut across a bend.
			var t := clampf(float(i) / STEPS, 0.0, 1.0)
			var angle := (t - 0.5) * SCROLL_ARC * side
			var cap := float(maxi(-i, i - STEPS)) / CAP
			var radius := 0.821 + side * (0.113 - inset)
			if slot:
				var reach := follower_radius(angle)
				var tip := maxf(0.0, cap) * 1.45
				radius = reach + side * (SLOT_RADIUS - inset) * cos(tip)
				angle += signf(angle) * (SLOT_RADIUS - inset) / reach * sin(tip)
			elif cap > 0.0:
				angle += signf(angle) * cap * (0.767 - inset / 0.82 - SCROLL_ARC * 0.5)
				radius -= side * 0.021 * pow(cap, 10.0)
			profile.append(Vector2.from_angle(angle) * radius)
	return profile


static func scroll(stock: Cut) -> void:
	var outside := scroll_profile(false, 0.0)
	var cheek := scroll_profile(false, 0.007)
	var mouth := scroll_profile(true, 0.0)
	var channel := scroll_profile(true, 0.006)
	for i: int in 4:
		stock.frame = radial(i * PI * 0.5)
		stock.recessed_strip(outside, cheek, mouth, channel, 0.325, 0.378, 0.036, Cut.BRASS, Cut.IRON)
		for side: int in [-1, 1]:
			stock.frame = radial(i * PI * 0.5 + side * 0.675)
			stock.screw(Vector3(0.82, 0, 0.373), 0.036)
	pass


## The shaft travels with the centre cubie. Its four ribbed flats key into
## the clamps before the socket starts to turn.
static func sleeve(stock: Cut) -> void:
	stock.ring(Vector3(0, 0, -0.828), 0.252, 0.082, 0.75, Cut.STEEL)
	stock.ring(Vector3(0, 0, -0.53), 0.366, 0.214, 0.125, Cut.BRASS, 12)
	for i: int in 4:
		stock.frame = radial(i * PI * 0.5) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.48, 0.0, 0.0))
		stock.block(Vector3.ZERO, Vector3(0.718, 0.662, 0.017), Cut.GUNMETAL, 0.086)
		stock.block(Vector3(0.056, 0, 0.009), Vector3(0.537, 0.562, 0.009), Cut.RECESS, 0.063)
		for rib: int in 6:
			var x := -0.139 + rib * 0.078
			stock.block(Vector3(x, 0, 0.016), Vector3(0.044, 0.45, 0.013), Cut.STEEL, 0.016)
		stock.block(Vector3(-0.28, 0, 0.009), Vector3(0.037, 0.463, 0.012), Cut.BRASS, 0.014)
	pass


static func jaw(stock: Cut) -> void:
	stock.block(Vector3(0.664, 0, 0.471), Vector3(0.322, 0.576, 0.154), Cut.STEEL, 0.084)
	stock.block(Vector3(0.668, 0, 0.547), Vector3(0.256, 0.51, 0.022), Cut.GUNMETAL, 0.063)
	stock.block(Vector3(0.551, 0, 0.519), Vector3(0.096, 0.446, 0.11), Cut.IRON)
	stock.block(Vector3(0.548, 0, 0.574), Vector3(0.032, 0.24, 0.018), Cut.PAINT, 0.009)
	stock.ring(Vector3(FOLLOWER, 0, 0.381), PIN_RADIUS, 0.009, 0.07, Cut.NICKEL, 24, 0.003)
	stock.ring(Vector3(FOLLOWER, 0, 0.554), 0.059, 0.031, 0.024, Cut.BRONZE, 28, 0.004)
	stock.screw(Vector3(FOLLOWER, 0, 0.569), 0.038)
	for sign_y: int in [-1, 1]:
		stock.screw(Vector3(0.688, sign_y * 0.147, 0.563), 0.064)
	pass


## The roller cage turns independently of both the throw and the big end.
## Two journals share a sphere set, including the local axis at each ball.
func journal() -> MultiMeshInstance3D:
	if journal_set == null:
		var ball := SphereMesh.new()
		ball.radius = JOURNAL_RADIUS
		ball.height = JOURNAL_RADIUS * 2.0
		ball.radial_segments = 20
		ball.rings = 10
		journal_set = MultiMesh.new()
		journal_set.transform_format = MultiMesh.TRANSFORM_3D
		journal_set.mesh = ball
		journal_set.instance_count = JOURNAL_BALLS
		for i: int in JOURNAL_BALLS:
			var pose := radial(TAU * i / JOURNAL_BALLS)
			pose.origin = pose.basis.x * JOURNAL_PITCH
			journal_set.set_instance_transform(i, pose)
	var cage := MultiMeshInstance3D.new()
	cage.multimesh = journal_set
	cage.material_override = ball_metal
	return cage


## Filleted spoke with a separate milled oil pocket. The roots broaden
## where they meet the hub and the inside shoulder of the ring gear.
static func spoke_profile(inset: float, pocket: bool) -> PackedVector2Array:
	const STEPS := 16
	var profile := PackedVector2Array()
	for side: int in [1, -1]:
		for i: int in range(STEPS + 1):
			var u := -side * cos(PI * i / STEPS)
			var length := (0.109 if pocket else 0.193) - inset
			var width := 0.056 + 0.028 * u * u + 0.015 * pow(u, 4)
			if pocket:
				width = 0.029 * sqrt(1.0 - 0.86 * pow(u, 8))
			profile.append(Vector2(0.346 + u * length, (width - inset) * -side))
	return profile


## A spoked wheel with through-openings and an independent bearing race.
static func wheel(stock: Cut, count: int) -> void:
	var crank := count == CRANK
	var radius := MODULE * count * 0.5
	var web := radius - 0.164
	var finish := Cut.BRASS if crank else Cut.STEEL
	stock.rim(Vector3(0, 0, 0.18), Cut.gear_outline(count, MODULE), web, 0.228, TOOTH_CHAMFER, finish)
	stock.ring(Vector3(0, 0, 0.288), web + 0.05, web + 0.022, 0.033, finish.darkened(0.35))
	stock.ring(Vector3(0, 0, 0.184), 0.21, 0.095, 0.256, finish)
	var spokes := 6 if crank else 4
	for i: int in spokes:
		stock.frame = radial(i * TAU / spokes)
		if crank:
			stock.recessed_strip(spoke_profile(0, false), spoke_profile(0.009, false), spoke_profile(0, true), spoke_profile(0.006, true), 0.098, 0.258, 0.021, finish, Cut.BRONZE)
		else:
			stock.block(Vector3(web * 0.5 + 0.09, 0, 0.178), Vector3(web - 0.1, 0.127, 0.16), finish)
	stock.frame = Transform3D.IDENTITY
	stock.ring(Vector3(0, 0, 0.32), 0.182, 0.119, 0.05, Cut.IRON)
	stock.ring(Vector3(0, 0, 0.34), 0.133, 0.07, 0.076, Cut.STEEL if crank else Cut.BRASS)
	stock.screw(Vector3(0, 0, 0.365), 0.085)
	if crank:
		counterweight(stock)
		stock.ring(Vector3(THROW, 0, 0.36), 0.116, 0.047, 0.26, Cut.STEEL, 24)
		stock.ring(Vector3(THROW, 0, PIN_HEIGHT - 0.015), 0.188, 0.096, 0.156, Cut.IRON, 40)
		stock.ring(Vector3(THROW, 0, 0.596), 0.191, JOURNAL_OUTER, 0.051, Cut.NICKEL, 48, 0.004)
		stock.ring(Vector3(THROW, 0, 0.606), JOURNAL_INNER, 0.064, 0.061, Cut.BRASS, 40, 0.006)
		stock.ring(Vector3(THROW, 0, 0.636), 0.096, 0.061, 0.011, Cut.GUNMETAL, 36, 0.004)
		stock.screw(Vector3(THROW, 0, PIN_HEIGHT + 0.118), 0.083)
	else:
		stock.ring(Vector3(CAM, 0, 0.383), 0.063, 0.014, 0.26, Cut.BRASS, 20)
		stock.ring(Vector3(CAM, 0, PIN_HEIGHT), 0.106, 0.055, 0.128, Cut.BRONZE, 24)
		stock.screw(Vector3(CAM, 0, 0.591), 0.065)
	pass


## The weight follows the free annulus between the hub and the spoke roots,
## opposite the crank throw. The two bolts straddle the centre of mass.
static func weight_profile(inset: float) -> PackedVector2Array:
	const STEPS := 24
	var profile := PackedVector2Array()
	for side: int in [1, -1]:
		for i: int in range(STEPS + 1):
			var t := (2.0 * i / STEPS - 1.0) * side
			var relief := 0.026 * pow(absf(t), 12.0)
			var radius := 0.364 + side * (0.116 - inset - relief)
			profile.append(Vector2.from_angle(PI + t * (0.793 - inset / 0.364)) * radius)
	return profile


static func counterweight(stock: Cut) -> void:
	stock.recessed_strip(weight_profile(0.0), weight_profile(0.012), weight_profile(0.034), weight_profile(0.046), 0.251, 0.367, 0.024, Cut.BRONZE, Cut.BRONZE.darkened(0.21))
	for side: int in [-1, 1]:
		stock.frame = radial(PI + side * 0.438)
		stock.ring(Vector3(0.364, 0, 0.349), 0.063, 0.031, 0.019, Cut.BRASS, 24, 0.004)
		stock.screw(Vector3(0.364, 0, 0.364), 0.046)
	stock.frame = Transform3D.IDENTITY
	pass


static func pump_arm(stock: Cut) -> void:
	stock.block(Vector3(0, LINK * 0.5, 0), Vector3(0.106, LINK, 0.076), Cut.STEEL, 0.03)
	stock.block(Vector3(0, LINK * 0.5, 0.04), Vector3(0.042, LINK - 0.214, 0.018), Cut.IRON, 0.014)
	pass


static func plunger(stock: Cut) -> void:
	stock.ring(Vector3.ZERO, EYE_RADIUS, 0.041, 0.149, Cut.NICKEL, 24)
	stock.screw(Vector3(0, 0, 0.085), 0.057)
	stock.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3(0, 0, PLUNGER_END * 0.5 + 0.028), 0.052, 0.018, PLUNGER_END - 0.056, Cut.NICKEL, 24)
	pass


## Compression nut and turned ferrule at each end of the return pipe.
static func union_nut(stock: Cut, seat: Vector3, side: int) -> void:
	var bank := stock.frame
	stock.frame *= Transform3D(Basis(Vector3.UP, side * PI * 0.5), seat)
	stock.ring(Vector3(0, 0, 0.026), 0.082, 0.045, 0.059, Cut.STEEL, 6, 0.006)
	stock.ring(Vector3(0, 0, 0.073), 0.061, 0.043, 0.041, Cut.BRONZE, 24, 0.005)
	stock.ring(Vector3(0, 0, 0.089), 0.066, 0.044, 0.012, Cut.BRASS, 24, 0.004)
	stock.frame = bank
	pass


static func manifold(stock: Cut) -> void:
	stock.block(Vector3(0, 2.405, 0.353), Vector3(0.82, 0.361, 0.573), Cut.GUNMETAL, 0.084)
	stock.block(Vector3(0, 2.407, 0.643), Vector3(0.33, 0.19, 0.05), Cut.IRON, 0.048)
	for i: int in 3:
		stock.block(Vector3((i - 1) * 0.082, 2.405, 0.676), Vector3(0.038, 0.116, 0.036), Cut.BRASS, 0.008, -0.29)
	var bank := stock.frame
	stock.frame *= Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, PUMP_FACE + 0.025, PIN_HEIGHT))
	stock.ring(Vector3.ZERO, 0.101, 0.056, 0.05, Cut.BRASS, 24)
	stock.frame = bank
	for side: int in [-1, 1]:
		var path := PackedVector2Array([
			Vector2(0.29 * side, 2.395), Vector2(0.673 * side, 2.395),
			Vector2(0.673 * side, 1.305), Vector2(0.991 * side, 1.305),
			Vector2(0.991 * side, 2.433), Vector2(1.156 * side, 2.433),
		])
		stock.pipe(path, 0.446, 0.046, 0.13, Cut.BRASS)
		union_nut(stock, Vector3(0.41 * side, 2.395, 0.446), side)
		union_nut(stock, Vector3(1.055 * side, 2.433, 0.446), side)
		for x: float in [0.673, 0.991]:
			stock.frame = bank * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(x * side, 1.8, 0.446))
			stock.ring(Vector3.ZERO, 0.058, 0.044, 0.201, Cut.BRONZE, 20, 0.004)
		stock.frame = bank
		stock.block(Vector3(0.842 * side, 1.80, 0.404), Vector3(0.564, 0.162, 0.218), Cut.GUNMETAL)
		stock.screw(Vector3(0.842 * side, 1.8, 0.521), 0.061)
		stock.ring(Vector3(0.274 * side, 2.405, 0.643), 0.096, 0.052, 0.082, Cut.BRONZE, 6)
		stock.screw(Vector3(0.274 * side, 2.405, 0.684), 0.046)
	pass


## Mating pipes ride on separate banks. A ferrule bridges the split
## only after the two axial planes have registered.
static func return_elbow(stock: Cut) -> void:
	union_nut(stock, Vector3.ZERO, -1)
	pass


static func manifold_tube(stock: Cut) -> void:
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3.ZERO, 0.043, 0.032, 0.143, Cut.NICKEL, 24, 0.003)
	stock.ring(Vector3(0, 0, -0.023), 0.058, 0.04, 0.034, Cut.BRASS, 24, 0.004)
	pass


## Four thin, stepped armour plates pass behind one another in separate
## planes. All raised machining stays within the inter-plate clearance.
static func backplate(stock: Cut) -> void:
	stock.block(Vector3.ZERO, Vector3(PLATE_SPAN, PLATE_SPAN, 0.029), Cut.GUNMETAL, 0.112, 0.0)
	stock.block(Vector3(0, 0, 0.018), Vector3(2.589, 2.589, 0.011), Cut.IRON, 0.103, 0.0)
	stock.block(Vector3(0, 0, 0.024), Vector3(2.498, 2.498, 0.009), Cut.RECESS, 0.094, 0.0)
	for i: int in 3:
		stock.block(Vector3(0.918 + i * 0.064, 0.0, 0.029), Vector3(0.034, 2.162, 0.006), Cut.IRON, 0.01, 0.0)
	stock.block(Vector3(0.0, 0.0, 0.030), Vector3(3.12, 0.113, 0.009), Cut.GUNMETAL, 0.035, PI * 0.25)
	stock.block(Vector3(0.0, 0.0, 0.034), Vector3(2.98, 0.035, 0.005), Cut.IRON, 0.011, PI * 0.25)
	pass


## The feet of each slide bear on the stepped backplate. A rebated lip
## supports the pump heads. Each pair of bosses carries a tie bolt through
## the casting, with a turned washer visible inside the frame.
static func saddle(stock: Cut) -> void:
	stock.block(Vector3(0, -0.231, -0.256), Vector3(1.38, 0.558, 0.508), Cut.IRON, 0.126)
	stock.block(Vector3(0, -0.127, 0.162), Vector3(1.29, 0.389, 0.406), Cut.GUNMETAL, 0.073)
	stock.block(Vector3(0, -0.417, 0.004), Vector3(1.223, 0.21, 0.056), Cut.GUNMETAL, 0.048)
	stock.block(Vector3(0, -0.416, 0.034), Vector3(0.774, 0.133, 0.017), Cut.RECESS, 0.034)
	for i: int in 8:
		var x := (i - 3.5) * 0.085
		stock.block(Vector3(x, -0.411, 0.05), Vector3(0.035, 0.109, 0.046), Cut.GUNMETAL, 0.012, 0.368)
	for side: int in [-1, 1]:
		var mount := Vector3(0.502 * side, -0.409, 0.028)
		stock.ring(mount, 0.119, 0.063, 0.151, Cut.IRON, 24)
		stock.ring(mount + Vector3.BACK * 0.081, 0.095, 0.056, 0.026, Cut.BRONZE, 24, 0.005)
		stock.screw(mount + Vector3.BACK * 0.096, 0.062)
		stock.block(Vector3(side * 0.314, -0.253, 0.073), Vector3(0.144, 0.35, 0.491), Cut.IRON, 0.036)
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, -0.347, 0.179))
	stock.ring(Vector3.ZERO, 0.054, 0.03, 1.092, Cut.STEEL, 20, 0.006)
	for side: int in [-1, 1]:
		stock.ring(Vector3(0, 0, side * 0.197), 0.067, 0.053, 0.063, Cut.BRASS, 24, 0.004)
	pass


## The central carrier and the four detachable bearing beds are rigid.
static func bridge(stock: Cut) -> void:
	stock.ring(Vector3(0, 0, -0.047), 1.044, 0.277, 0.039, Cut.IRON, 72)
	stock.ring(Vector3(0, 0, -0.019), 0.917, 0.336, 0.025, Cut.GUNMETAL, 96)
	for i: int in 4:
		stock.frame = radial((i + 0.5) * PI * 0.5)
		stock.block(Vector3(0.817, 0, -0.036), Vector3(0.75, 0.314, 0.053), Cut.IRON, 0.104)
		stock.screw(Vector3(1.126, 0, -0.014), 0.076)
	pass


static func bearing_bed(stock: Cut, center: float) -> void:
	var end := 2.312 - center
	# Leave the spaces between the three mounting lugs open to the
	# silvered backplate so the reverse side of the web is visible.
	stock.ring(Vector3(0, 0, -0.014), 0.266, 0.043, 0.107, Cut.GUNMETAL, 48)
	stock.ring(Vector3(0, 0, -0.057), 0.188, 0.068, 0.036, Cut.BRONZE, 32, 0.005)
	stock.ring(Vector3(0, 0, 0.033), 0.246, 0.214, 0.016, Cut.BRONZE, 48, 0.005)
	stock.block(Vector3(end * 0.5, 0, -0.03), Vector3(end, 0.248, 0.085), Cut.IRON, 0.062)
	stock.block(Vector3(end - 0.073, 0, 0.001), Vector3(0.17, 0.662, 0.067), Cut.STEEL, 0.055)
	for side: int in [-1, 1]:
		stock.block(Vector3(-0.121, side * 0.237, -0.042), Vector3(0.628, 0.113, 0.064), Cut.IRON, 0.035, -side * 1.099)
		stock.ring(Vector3(-0.258, side * 0.506, -0.032), 0.098, 0.039, 0.078, Cut.GUNMETAL, 24)
		stock.screw(Vector3(-0.258, side * 0.506, 0.009), 0.055)
		stock.screw(Vector3(end - 0.073, 0.228 * side, 0.035), 0.045)
	pass


## The gauge moves with the outer channel. Its nickel runner overlaps
## the casting on the cylinder head even at bottom dead centre.
static func way(stock: Cut, outward: int) -> void:
	stock.block(Vector3(0, 0.034, -0.066), Vector3(0.904, 1.253, 0.115), Cut.IRON, 0.10)
	stock.block(Vector3(0, 0, 0.026), Vector3(0.70, 1.165, 0.085), Cut.RECESS)
	for flank: int in [-1, 1]:
		var x := flank * 0.369
		stock.block(Vector3(x, 0, 0.263), Vector3(0.115, 1.19, 0.413), Cut.GUNMETAL, 0.027)
		stock.block(Vector3(x, 0, 0.491), Vector3(0.082, 1.136, 0.071), Cut.STEEL, 0.02)
		stock.ring(Vector3(x, -0.507, 0.531), 0.057, 0.027, 0.02, Cut.BRONZE, 20, 0.004)
		stock.screw(Vector3(x, -0.507, 0.544), 0.038)
		if flank == outward:
			stroke_gauge(stock, x, flank)
		else:
			stock.block(Vector3(x, 0, 0.534), Vector3(0.034, 0.922, 0.014), Cut.IRON, 0.008)
			stock.block(Vector3(x, -0.11, 0.541), Vector3(0.009, 0.667, 0.005), Cut.BRONZE)
	pass


static func head(stock: Cut) -> void:
	stock.block(Vector3(0, 0.17, 0.353), Vector3(0.89, 0.34, 0.67), Cut.GUNMETAL, 0.093)
	stock.block(Vector3(0, 0.157, 0.69), Vector3(0.68, 0.12, 0.055), Cut.BRONZE, 0.036)
	for bolt: int in [-1, 1]:
		stock.screw(Vector3(bolt * 0.266, 0.157, 0.724), 0.038)
	for rib: int in 5:
		stock.block(Vector3(0.07 * (rib - 2), 0.157, 0.717), Vector3(0.026, 0.068, 0.009), Cut.IRON, 0.008, -0.32)
	for j: int in 4:
		stock.block(Vector3(0, 0.024 + j * 0.096, 0.368), Vector3(0.978, 0.048, 0.676), Cut.STEEL, 0.018)
	for side: int in [-1, 1]:
		var offset := Vector3(side * 0.369, -0.193, 0.477)
		stock.block(offset, Vector3(0.079, 0.454, 0.07), Cut.STEEL, 0.012)
		stock.block(offset + Vector3(0, 0.056, 0.036), Vector3(0.029, 0.205, 0.009), Cut.BRONZE, 0.006)
	var bank := stock.frame
	stock.frame *= Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.0, PIN_HEIGHT))
	stock.ring(Vector3.ZERO, 0.202, 0.084, 0.033, Cut.IRON, 36, 0.005)
	stock.ring(Vector3(0, 0, 0.015), 0.186, 0.165, 0.021, Cut.BRASS, 36, 0.005)
	stock.ring(Vector3(0, 0, 0.021), 0.115, 0.083, 0.038, Cut.STEEL, 28, 0.006)
	stock.frame = bank
	pass


## At dead centre the wrist is exactly one rod length plus or minus
## the throw from the crank axis. Cut the scale between those limits.
static func stroke_gauge(stock: Cut, x: float, outward: int) -> void:
	stock.block(Vector3(x, 0, 0.533), Vector3(GAUGE_WIDTH, 0.898, 0.018), Cut.IRON, 0.022)
	stock.block(Vector3(x + 0.037 * outward, 0, 0.542), Vector3(0.006, 0.83, 0.007), Cut.BRONZE, 0.002)
	for i: int in range(GAUGE_STEPS + 1):
		var level := THROW * (2.0 * i / GAUGE_STEPS - 1.0)
		var major := i % 4 == 0
		var span := 0.052 if major else 0.025
		var center := Vector3(x + outward * (0.032 - span * 0.5), level, 0.542)
		stock.block(center, Vector3(span, 0.012 if major else 0.007, 0.008), Cut.BRASS if major else Cut.STEEL, 0.003)
	pass


## Telescoping tie bar running between adjacent sections of the sliding cover.
## A sliding barrel and four guide pins tie each front and rear shoe to
## the middle casing. Both shoulders telescope into the solid housings.
static func draw_tube(stock: Cut) -> void:
	var length := TUBE_THROW + 0.126
	stock.ring(Vector3.ZERO, TUBE_RADIUS, 0.212, length, Cut.STEEL, 48)
	for i: int in range(-2, 3):
		var y := 0.035 * i
		stock.ring(Vector3(0, 0, y), 0.245, 0.239, 0.013, Cut.IRON, 36, 0.002)
		stock.ring(Vector3(0, 0, y + 0.008), 0.247, 0.239, 0.005, Cut.NICKEL, 36, 0.002)
	for i: int in 4:
		stock.frame = radial((i + 0.5) * PI * 0.5)
		stock.ring(Vector3(0.426, 0, 0), 0.041, 0.01, length, Cut.NICKEL, 16)
		for side: int in [-1, 1]:
			stock.ring(Vector3(0.426, 0, side * 0.126), 0.059, 0.040, 0.099, Cut.BRONZE, 16, 0.005)
	pass


static func bayonet(stock: Cut) -> void:
	stock.ring(Vector3(0, 0, 0.034), 0.353, 0.253, 0.094, Cut.GUNMETAL, 56)
	stock.ring(Vector3(0, 0, 0.021), 0.36, 0.339, 0.013, Cut.NICKEL, 56, 0.003)
	stock.ring(Vector3(0, 0, 0.076), 0.346, 0.252, 0.027, Cut.BRASS, 56, 0.005)
	stock.ring(Vector3(0, 0, COLLAR_DEPTH - 0.009), 0.307, 0.25, 0.018, Cut.IRON, 56, 0.004)
	for i: int in 20:
		stock.frame = radial(TAU * i / 20)
		stock.block(Vector3(0.351, 0, 0.046), Vector3(0.016, 0.056, 0.032), Cut.BRONZE if i % 5 == 0 else Cut.STEEL, 0.005)
	pass


## A shallow pocket follows the web between the three hinge bosses.
## All six links of a folding brace are cut from the same blank.
static func stay(stock: Cut) -> void:
	stock.block(Vector3.ZERO, Vector3(STAY_LENGTH, 0.055, 0.031), Cut.STEEL, 0.013)
	for side: int in [-1, 1]:
		var x := side * 0.25 * STAY_LENGTH
		stock.block(Vector3(x, 0, 0.015), Vector3(0.251, 0.029, 0.006), Cut.GUNMETAL, 0.009)
		stock.block(Vector3(x, 0, 0.018), Vector3(0.229, 0.013, 0.004), Cut.IRON, 0.006)
		stock.block(Vector3(x, 0.011, 0.018), Vector3(0.208, 0.004, 0.003), Cut.BRONZE, 0.001)
	for i: int in range(-1, 2):
		var axis := Vector3(i * 0.5 * STAY_LENGTH, 0, 0)
		stock.ring(axis, 0.039, 0.014, 0.033, Cut.GUNMETAL, 24, 0.004)
		stock.ring(axis + Vector3.BACK * 0.016, 0.035, 0.015, 0.006, Cut.BRASS, 24, 0.002)
	pass


static func stay_pivot(stock: Cut) -> void:
	stock.ring(Vector3.ZERO, 0.013, 0.003, 0.095, Cut.STEEL, 14, 0.002)
	stock.ring(Vector3(0, 0, 0.044), 0.031, 0.011, 0.011, Cut.BRONZE, 24, 0.003)
	stock.ring(Vector3(0, 0, 0.048), 0.026, 0.013, 0.007, Cut.NICKEL, 20, 0.002)
	stock.screw(Vector3(0, 0, 0.052), 0.019)
	pass


## The upper hinge is fixed. The lower roller travels in this dovetail
## until the brace straightens above the opposite-handed lead screw.
static func stay_guide(stock: Cut) -> void:
	stock.block(Vector3(0, 0.038, -0.086), Vector3(0.125, 0.753, 0.074), Cut.GUNMETAL, 0.032)
	stock.block(Vector3(0, -0.036, -0.049), Vector3(0.066, 0.586, 0.008), Cut.RECESS, 0.026)
	for side: int in [-1, 1]:
		stock.block(Vector3(0.041 * side, 0.028, -0.047), Vector3(0.013, 0.682, 0.009), Cut.STEEL, 0.004)
		stock.block(Vector3(0, 0.302 * side, -0.092), Vector3(0.193, 0.09, 0.079), Cut.IRON, 0.022)
	stock.ring(Vector3(0, STAY_TOP, -0.052), 0.045, 0.014, 0.021, Cut.BRONZE, 24, 0.004)
	stock.block(Vector3(0.004, 0.291, -0.046), Vector3(0.062, 0.014, 0.009), Cut.BRASS, 0.004)
	pass


static func slide(stock: Cut) -> void:
	stock.block(Vector3(0, 0, -0.22), Vector3(RAIL_HALF * 2.0, 0.704, 0.54), Cut.IRON, 0.09)
	stock.block(Vector3(0, 0, 0.063), Vector3(RAIL_HALF * 2.0, 0.342, 0.16), Cut.RECESS, 0.064)
	for side: int in [-1, 1]:
		stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.244 * side, 0.24))
		stock.ring(Vector3.ZERO, 0.066, 0.053, RAIL_HALF * 2.0, Cut.NICKEL, 20)
	pass


## The narrow sections run back under the end castings on either side.
static func slide_end(stock: Cut) -> void:
	var span := SHOE_HALF * 2.0
	stock.block(Vector3(0, 0, -0.20), Vector3(span, 0.619, 0.423), Cut.GUNMETAL, 0.079)
	stock.block(Vector3(0, 0, 0.031), Vector3(span, 0.298, 0.104), Cut.IRON)
	for side: int in [-1, 1]:
		stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.244 * side, 0.24))
		stock.ring(Vector3.ZERO, 0.052, 0.016, span, Cut.STEEL, 20)
	pass


## The rear stay is coaxial with the front slide. The smaller of the two
## hollow bars nests inside the larger one when the case closes.
static func tie_sleeve(stock: Cut) -> void:
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3.ZERO, 0.15, 0.106, RAIL_HALF * 2.0, Cut.IRON, 28)
	stock.ring(Vector3.ZERO, 0.161, 0.148, 0.432, Cut.GUNMETAL, 28, 0.005)
	for side: int in [-1, 1]:
		stock.ring(Vector3(0, 0, 0.31 * side), 0.161, 0.142, 0.051, Cut.BRONZE, 28, 0.005)
		stock.ring(Vector3(0, 0, 0.366 * side), 0.164, 0.106, 0.046, Cut.STEEL, 28, 0.005)
	for i: int in 8:
		var angle := i * TAU / 8.0
		stock.block(Vector3(0.159, 0, 0).rotated(Vector3.BACK, angle), Vector3(0.017, 0.042, 0.403), Cut.IRON, 0.005, angle)
	pass


static func tie_bar(stock: Cut, radius: float) -> void:
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3.ZERO, radius, radius - 0.022, SHOE_HALF * 2.0, Cut.STEEL, 24, 0.005)
	pass


static func bushing(stock: Cut) -> void:
	stock.block(Vector3(0, 0, 0.27), Vector3(0.337, 0.405, 0.24), Cut.GUNMETAL, 0.061)
	stock.block(Vector3(0, 0, 0.391), Vector3(0.295, 0.367, 0.014), Cut.IRON, 0.056)
	for side: int in [-1, 1]:
		stock.block(Vector3(0, side * 0.149, 0.398), Vector3(0.171, 0.019, 0.013), Cut.BRONZE, 0.006)
	stock.ring(Vector3(0, 0, 0.40), 0.126, 0.051, 0.036, Cut.STEEL, 32, 0.008)
	stock.screw(Vector3(0, 0, 0.422), 0.082)
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.244, 0.24))
	stock.ring(Vector3(0, 0, -0.029), 0.108, 0.067, 0.382, Cut.BRASS, 28)
	stock.ring(Vector3(0, 0, -0.175), 0.113, 0.088, 0.043, Cut.IRON, 28, 0.005)
	stock.ring(Vector3(0, 0, -0.133), 0.111, 0.092, 0.011, Cut.BRONZE, 28, 0.003)
	stock.frame.origin.y = -0.244
	stock.ring(Vector3(0, 0, 0.095), 0.097, 0.069, 0.137, Cut.GUNMETAL, 24, 0.006)
	stock.ring(Vector3(0, 0, 0.031), 0.105, 0.073, 0.023, Cut.BRONZE, 24, 0.004)
	stock.frame = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-0.168, 0, 0.275))
	stock.ring(Vector3.ZERO, 0.132, 0.102, 0.032, Cut.BRONZE, 28, 0.006)
	stock.ring(Vector3(0, 0, 0.017), 0.119, 0.102, 0.012, Cut.BRASS, 28, 0.004)
	pass


## A U-shaped casting around a retracting carriage. Leave the centre
## open for the complete slide nut and both guides, including their lips.
static func end_plate(stock: Cut) -> void:
	stock.block(Vector3(-0.23, 0, 0), Vector3(0.363, 0.824, 0.028), Cut.GUNMETAL, 0.063)
	stock.block(Vector3(-0.221, 0, 0.016), Vector3(0.268, 0.681, 0.016), Cut.RECESS, 0.061)
	for i: int in 5:
		stock.block(Vector3(-0.226, (i - 2) * 0.104, 0.026), Vector3(0.196, 0.056, 0.024), Cut.IRON, 0.021, -0.24)
		stock.block(Vector3(-0.226, (i - 2) * 0.104 + 0.016, 0.037), Vector3(0.159, 0.008, 0.006), Cut.STEEL, 0.003, -0.24)
	for side: int in [-1, 1]:
		stock.screw(Vector3(-0.343, side * 0.341, 0.022), 0.041)
		stock.block(Vector3(0.153, side * 0.387, -0.001), Vector3(0.494, 0.05, 0.027), Cut.GUNMETAL, 0.014)
		stock.block(Vector3(0.158, side * 0.374, 0.015), Vector3(0.416, 0.012, 0.009), Cut.BRONZE, 0.004)
	stock.block(Vector3(-0.058, 0, 0.017), Vector3(0.021, 0.721, 0.018), Cut.STEEL, 0.008)
	pass


## Leave the gasket and the guide lands on the inboard wall when the
## shutters close. Allow for the spindle ribs on the opposing surface.
static func inspection_cover(stock: Cut) -> void:
	stock.block(Vector3(0, 0, -0.005), Vector3(0.818, 0.818, 0.014), Cut.RECESS, 0.067)
	stock.block(Vector3(0, 0, 0.002), Vector3(0.775, 0.765, 0.005), Cut.GUNMETAL, 0.057)
	stock.block(Vector3(-0.031, 0, 0.004), Vector3(0.49, 0.676, 0.003), Cut.RECESS, 0.051)
	stock.block(Vector3(0.275, 0, 0.006), Vector3(0.139, 0.48, 0.005), Cut.IRON, 0.022)
	stock.block(Vector3(0.246, 0, 0.008), Vector3(0.012, 0.414, 0.005), Cut.BRONZE, 0.005)
	for i: int in 9:
		var major := i % 4 == 0
		stock.block(Vector3(0.29, 0.046 * (i - 4), 0.009), Vector3(0.058 if major else 0.03, 0.009, 0.004), Cut.BRASS if major else Cut.STEEL, 0.003)
	for side: int in [-1, 1]:
		var mount := Vector3(0.275, 0.301 * side, 0.005)
		stock.ring(mount, 0.049, 0.027, 0.009, Cut.IRON, 24, 0.003)
		stock.screw(mount, 0.034)
		var edge := VANE_AXIS.x + 0.208 * side
		stock.block(Vector3(edge, 0, 0.008), Vector3(0.024, 0.572, 0.008), Cut.STEEL, 0.008)
		stock.block(Vector3(edge, 0, 0.012), Vector3(0.009, 0.531, 0.003), Cut.IRON, 0.003)
	pass


## Origin is the hinge axis. The free lip sweeps up from the bottom of
## the pocket as the opposing block clears the spindle.
static func vane(stock: Cut) -> void:
	stock.block(Vector3(0, 0.033, 0), Vector3(0.373, 0.066, 0.006), Cut.GUNMETAL, 0.013)
	stock.block(Vector3(0, 0.057, 0.003), Vector3(0.348, 0.011, 0.003), Cut.NICKEL, 0.004)
	stock.block(Vector3(0, 0.019, 0.003), Vector3(0.314, 0.016, 0.003), Cut.IRON, 0.006)
	stock.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3.ZERO, 0.0065, 0.002, 0.419, Cut.BRONZE, 12, 0.001)
	pass


## A cut-out grille with a hardened scraper at the leading edge. Through
## the slots the first brass teeth are visible before the guard releases.
static func machine_guard(stock: Cut, height: float) -> void:
	var span := height * 0.5
	var flange := span - 0.242
	for side: int in [-1, 1]:
		var y := (span - flange * 0.5) * side
		stock.block(Vector3(0, y, 0), Vector3(SHIELD, flange, 0.011), Cut.GUNMETAL, 0.038)
		stock.block(Vector3(0, y, 0.006), Vector3(0.606, flange * 0.56, 0.004), Cut.IRON, 0.025)
		stock.block(Vector3(0, y, 0.009), Vector3(0.445, 0.012, 0.004), Cut.STEEL, 0.004)
		stock.block(Vector3(0.29 * side, 0, 0), Vector3(0.166, 0.484, 0.011), Cut.IRON, 0.008)
		stock.block(Vector3(0.331 * side, 0, 0.006), Vector3(0.04, height - 0.094, 0.008), Cut.STEEL, 0.01)
		stock.block(Vector3(0.319 * side, 0, 0.010), Vector3(0.013, height - 0.2, 0.004), Cut.BRONZE, 0.004)
	for i: int in range(-2, 3):
		var y := i * 0.095
		stock.block(Vector3(0, y, 0.001), Vector3(0.45, 0.051, 0.011), Cut.GUNMETAL, 0.012)
		stock.block(Vector3(0, y + 0.009, 0.007), Vector3(0.422, 0.012, 0.005), Cut.STEEL, 0.005)
	pass


## Clip the concentric lands at the straight seam which separates an
## apron and its adjacent corner. Where the two cuts meet, the witness
## marks on all eight pieces register into a single graduated circle.
static func sector(corner: bool, inside: float, outside: float, margin: float, inset: float) -> PackedVector2Array:
	var profile := PackedVector2Array()
	for side: int in [1, -1]:
		var radius := outside - inset if side > 0 else inside + inset
		var edge := margin + inset
		var split := asin((THROAT + (edge if corner else -edge)) / radius)
		var start := split if corner else -split
		var end := PI * 0.5 - split if corner else split
		for i: int in 25:
			var angle := lerpf(start, end, (i if side > 0 else 24 - i) / 24.0)
			profile.append(Vector2.from_angle(angle) * radius)
	return profile


static func seal(stock: Cut, corner: bool) -> void:
	var outside := sector(corner, 0.86, 1.12, 0.006, 0.0)
	var lip := sector(corner, 0.86, 1.12, 0.006, 0.008)
	var mouth := sector(corner, 0.906, 1.079, 0.021, 0.0)
	var bed := sector(corner, 0.906, 1.079, 0.021, 0.008)
	stock.recessed_strip(outside, lip, mouth, bed, 0.011, 0.053, 0.024, Cut.STEEL, Cut.IRON)
	var brass := sector(corner, 0.925, 0.962, 0.035, 0.0)
	var land := sector(corner, 0.925, 0.962, 0.035, 0.005)
	stock.band(Vector3.ZERO, brass, 0.029, brass, 0.039, Cut.BRONZE)
	stock.band(Vector3.ZERO, brass, 0.039, land, 0.044, Cut.BRASS)
	stock.close_strip(land, 0.044, true, Cut.BRASS)
	var base := PI * 0.25 if corner else 0.0
	var count := 3 if corner else 8
	for i: int in range(-count, count + 1):
		stock.frame = radial(base + i * TAU / 112.0)
		var major := i % 4 == 0
		if i == 0:
			stock.ring(Vector3(1.01, 0, 0.036), 0.047, 0.02, 0.014, Cut.BRONZE, 18, 0.004)
			stock.screw(Vector3(1.01, 0, 0.043), 0.035)
		else:
			stock.block(Vector3(1.023, 0, 0.035), Vector3(0.079 if major else 0.052, 0.024 if major else 0.013, 0.014), Cut.BRASS if major else Cut.NICKEL, 0.006)
	pass


## Opposite-handed threads move the two end blocks apart on one shaft.
static func lead_screw(stock: Cut) -> void:
	var profile := PackedVector2Array(SHAFT_SECTION)
	for side: int in [-1, 1]:
		stock.thread(profile, SCREW_PITCH, SCREW_TURNS, side, Cut.STEEL)
	stock.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3.ZERO, 0.064, 0.009, 1.794, Cut.IRON, 24)
	stock.ring(Vector3.ZERO, 0.118, 0.024, 0.152, Cut.BRONZE, 40)
	for side: int in [-1, 1]:
		stock.ring(Vector3(0, 0, side * 0.073), 0.121, 0.055, 0.017, Cut.BRASS, 36, 0.004)
	for i: int in 18:
		stock.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO) * radial(TAU * i / 18.0)
		stock.block(Vector3(0.117, 0, 0), Vector3(0.01, 0.021, 0.11), Cut.GUNMETAL, 0.003)
	pass


## Denser stations at the ends form the fillets that blend into the pin
## bosses. Each pair of points belongs to the same transverse section.
static func rod_profile(inset: float, pocket: bool) -> PackedVector2Array:
	const STEPS := 24
	var profile := PackedVector2Array()
	var start := (0.154 if pocket else 0.058) + inset
	var end := LINK_HALF - (0.159 if pocket else 0.058) - inset
	for side: int in [1, -1]:
		for i: int in range(STEPS + 1):
			var t := -cos(PI * i / STEPS) * side
			var y := lerpf(start, end, 0.5 * t + 0.5)
			var shoulder := pow(absf(t), 6.0)
			var w := 0.079 - 0.005 * t + 0.019 * shoulder
			if pocket:
				w = (0.045 - 0.005 * t + 0.012 * shoulder) * sqrt(1.0 - 0.89 * pow(absf(t), 16.0))
			profile.append(Vector2((w - inset) * side, y))
	return profile


static func rod(stock: Cut, driven: bool) -> void:
	stock.recessed_strip(rod_profile(0.0, false), rod_profile(0.014, false), rod_profile(0.0, true), rod_profile(0.012, true), -0.048, 0.052, 0.034, Cut.NICKEL if driven else Cut.STEEL, Cut.GUNMETAL)
	stock.ring(Vector3(0, LINK_HALF if driven else 0.0, 0), 0.11, 0.054, 0.105, Cut.IRON, 28, 0.008)
	pass


static func cross_pin(stock: Cut) -> void:
	stock.ring(Vector3.ZERO, 0.054, 0.021, 0.195, Cut.STEEL, 24)
	stock.ring(Vector3(0, 0, 0.066), 0.118, 0.065, 0.03, Cut.BRONZE, 32, 0.006)
	stock.ring(Vector3(0, 0, 0.079), 0.096, 0.046, 0.018, Cut.BRASS, 32, 0.005)
	stock.screw(Vector3(0, 0, 0.082), 0.064)
	stock.block(Vector3(0.074, 0, 0.09), Vector3(0.029, 0.012, 0.008), Cut.IRON, 0.003)
	pass


static func thimble(stock: Cut) -> void:
	stock.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3(0, 0, RAM_SLEEVE * 0.5), 0.081, 0.059, RAM_SLEEVE, Cut.NICKEL, 24)
	stock.ring(Vector3(0, 0, 0.026), 0.092, 0.067, 0.035, Cut.BRONZE, 24, 0.005)
	pass


static func piston(stock: Cut) -> void:
	stock.block(Vector3.ZERO, Vector3(0.622, 0.342, 0.34), Cut.STEEL, 0.064)
	stock.block(Vector3(0, 0, 0.173), Vector3(0.565, 0.282, 0.023), Cut.GUNMETAL, 0.051)
	stock.ring(Vector3(0, 0, 0.184), 0.142, 0.065, 0.057, Cut.BRASS, 36)
	stock.ring(Vector3(0, 0, 0.212), 0.111, 0.061, 0.019, Cut.IRON, 32, 0.005)
	stock.screw(Vector3(0, 0, 0.221), 0.086)
	for side: int in [-1, 1]:
		stock.block(Vector3(side * 0.218, 0, 0.186), Vector3(0.115, 0.17, 0.014), Cut.IRON, 0.033)
		stock.screw(Vector3(side * 0.217, 0, 0.197), 0.038)
		stock.block(Vector3(side * 0.326, 0, 0.061), Vector3(0.082, 0.056, 0.052), Cut.GUNMETAL, 0.013)
		stock.block(Vector3(side * 0.335, 0, 0.088), Vector3(0.068, 0.016, 0.016), Cut.BRASS, 0.007)
	stock.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	stock.ring(Vector3(0, 0, RAM_STEM * 0.5 + 0.05), 0.058, 0.017, RAM_STEM - 0.10, Cut.STEEL, 20)
	stock.ring(Vector3(0, 0, 0.179), 0.198, 0.051, 0.067, Cut.GUNMETAL, 28)
	stock.ring(Vector3(0, 0, 0.208), 0.192, 0.165, 0.027, Cut.BRONZE, 36, 0.005)
	stock.ring(Vector3(0, 0, 0.218), 0.115, 0.081, 0.035, Cut.NICKEL, 28, 0.005)
	pass
