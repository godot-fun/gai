extends Node2D

## At most one visit per appearance. The guest runs in, shares a single gesture
## and leaves through the same edge. It never changes the leader's lane.
const Partner := preload("ShibaPartner.gd")
const Duet := preload("ShibaDuet.gd")
const Accents := preload("ShibaAccents.gd")
const World := preload("ShibaEnvironment.gd")
const Edge := preload("ShibaEdge.gd")
const Motion := Partner.Motion
const Action := Motion.Action
const Member := Motion.Member
const Act := Duet.Act
const Idle := Duet.Idle
const GAMES: Array[Act] = [Act.NOSE, Act.MIRROR, Act.BALL]
const VISIT_CHANCE := 0.35
const DELAY := 3.35
const BRAKE := 0.27
const HELLO := 0.48
const SETTLE := 0.20
const BALL_SPACE := 0.13

@onready var lead: Shiba3D = get_parent()

var partner: Partner
var first := Duet.new()
var second := Duet.new()
var act := Act.ARRIVE
var game := Act.NOSE
var age := 0.0
var side := 1.0
var exit_distance := 0.0
var clock_rate := 1.0
var release := 0.0
var clear_until := 0.0
var joining := true
var contact := Vector2.ZERO
var ball := Vector2.ZERO
var radius := 0.0
var spin := 0.0
var impact := 0.0
var bounce := 0.0
var launch_x := 0.0


static func ratio(member: Member) -> float:
	return 1.28 if member == Member.PUPPY else 0.58


## Wait for a free moment with time for one whole gesture before the
## ordinary nap. The guest can run home while the leader settles.
static func can_visit(dog: Shiba3D, gesture: Act) -> bool:
	var latest := dog.director.LIE_AFTER - Partner.MAX_RUN - BRAKE - Duet.DURATION[gesture]
	return dog.director.quiet <= latest and available(dog) and guest_width(dog) > 0


static func available(dog: Shiba3D) -> bool:
	return dog.screen.visible and dog.director.running and dog.can_reposition() and dog.director.notice_until <= dog.director.time \
		and dog.navigation.trip == dog.navigation.Trip.NONE and dog.navigation.rate == 0.0 and dog.edge_act.rest == 0.0 \
		and dog.motion.action in [Action.SIT, Action.THINK] and not dog.motion.interacting \
		and dog.motion.attention < 0.12 and dog.smug < 0.05 and dog.elapsed >= dog.clear_until \
		and dog.environment.visitor == World.Visitor.NONE


## Use the larger empty strip. A narrow window may fit a smaller guest
## but should never require shifting or shrinking the primary dog.
static func guest_width(dog: Shiba3D) -> int:
	var host := dog.screen.get_rect()
	var room := maxf(host.position.x, dog.size.x-host.end.x) - Margin.ma_4
	var normal := maxf(Edge.MIN_EDGE, roundf(host.size.x*ratio(dog.motion.profile.member)))
	var width := floori(minf(normal, minf(room, dog.size.y-2*Margin.ma_4)))
	return width if width >= maxf(Edge.MIN_EDGE, 0.5*normal) else 0


func _ready() -> void:
	z_index = 2
	var other := Motion.Profile.new(Member.RED if lead.motion.profile.member == Member.PUPPY else Member.PUPPY)
	if other.member == Member.PUPPY:
		other.choose_puppy_coat(lead.motion.profile.coat_color)
	var width := guest_width(lead)
	side = -1.0 if lead.screen.get_rect().get_center().x >= lead.size.x*0.5 else 1.0
	partner = Partner.new(other, mini(width*2, 864), lead.actor.meshes)
	add_child(partner)
	partner.side = side
	partner.size = Vector2.ONE*width
	partner.actor.apply_light(lead.environment.night, lead.environment.warmth, ThemeColor.is_light_theme())
	partner.place(lead.size, lead.screen.get_rect(), 0.0)
	var room := partner.room(lead.size, lead.screen.get_rect())
	if game == Act.BALL and meeting_point(room) < width+Margin.ma_4:
		game = Act.MIRROR
	partner.start_run(meeting_point(room), false)
	pass


func meeting_point(room: float) -> float:
	if game == Act.BALL:
		return room - BALL_SPACE*(lead.screen.size.x+partner.size.x)
	if game == Act.MIRROR:
		return maxf(partner.size.x+Margin.ma_4, room-roundf(0.12*partner.size.x))
	return room


func occupied() -> bool:
	return act != Act.LEAVE and joining


## Even a short cancellation should leave the leader alone before the
## overlay fades. If already running out, keep the current stride.
func finish(seconds: float) -> void:
	if act == Act.ARRIVE and lead.director.ending in [Action.JUMP, Action.ROLL, Action.DELIVER]:
		# Budget the rest of the approach and the return together.
		joining = false
		var both := 2.0*partner.duration + BRAKE + HELLO + Partner.PIVOT - age
		clock_rate = maxf(1.0, both/(seconds-0.12))
		return
	if act != Act.LEAVE:
		leave()
	var remaining := Partner.PIVOT + partner.duration - age
	clock_rate = maxf(1.0, remaining/maxf(0.1, seconds-0.10))
	pass


func leave() -> void:
	# On interruption, give the turn solver the pose that was actually
	# visible, including the two independently adjusted heads.
	if act in GAMES and age < Duet.DURATION[act]:
		release = 1.0
		partner.motion.frame.mix_from(second.frame, second.frame, 1.0)
	elif act == Act.ARRIVE and joining:
		release = 1.0
	act = Act.LEAVE
	age = 0.0
	ball = Vector2.ZERO
	exit_distance = partner.inset
	partner.start_run(exit_distance, true)
	queue_redraw()
	pass


## Return true only after the entire display square has crossed the edge.
func advance(delta: float) -> bool:
	var step := delta*clock_rate
	age += step
	var host := lead.screen.get_rect()
	var clearing := lead.elapsed < clear_until
	if clearing or modulate.a < 1.0:
		modulate.a = move_toward(modulate.a, 0.14 if clearing else 1.0, delta*(9.0 if clearing else 2.8))
	if act != Act.LEAVE:
		var room := partner.room(lead.size, host)
		var mark := meeting_point(room)
		var fits := mark >= partner.size.x+Margin.ma_4 and mark <= room and partner.size.y+2*Margin.ma_4 <= lead.size.y
		# Starting a conversation needs an idle leader. Finishing the
		# approach only needs clear ground, even during a streamed reply.
		joining = available(lead)
		var displaced := lead.desk.active() or lead.hunt.phase != lead.hunt.Phase.NONE or lead.elapsed < lead.clear_until
		var done := act in GAMES and (not joining or age >= Duet.DURATION[act])
		var closing := not joining and room < partner.inset
		if clearing or not fits or displaced or done or closing or not lead.screen.visible:
			leave()
		elif act == Act.ARRIVE and age < partner.duration:
			# Aim short of an approaching leader so the guest has room
			# to land and turn, even if the leader keeps walking.
			if lead.navigation.direction == side and lead.navigation.rate > 0.0:
				var speed := lead.navigation.rate*host.size.x/lead.camera.size
				var reserve := speed*(partner.duration-age+BRAKE+HELLO)
				mark = maxf(partner.size.x+Margin.ma_4, mark-reserve)
			partner.run(step, age, mark, false, lead.size, host)
		else:
			# Keep planted paws at touchdown if the leader walks away.
			if act == Act.ARRIVE and not joining:
				mark = partner.inset
			partner.stand(step, mark, lead.size, host)
			if act == Act.ARRIVE and not joining and age >= partner.duration+BRAKE+HELLO:
				leave()
			elif act == Act.ARRIVE and joining and age >= partner.duration+BRAKE:
				act = game
				age = 0.0
	if act == Act.LEAVE:
		release = move_toward(release, 0.0, delta/SETTLE)
		partner.run(step, age, exit_distance, true, lead.size, host)
		return not Rect2(Vector2.ZERO, lead.size).intersects(partner.get_rect())
	return false


func compose(base: Motion.Pose) -> Motion.Pose:
	if act == Act.ARRIVE:
		if not joining:
			return base
		var look := Idle.pulse(age, 0.04, 0.24, partner.duration-0.14, partner.duration+BRAKE)
		return first.watch(base, side, look, 0.75*look)
	if act == Act.LEAVE:
		return first.settle(base, release) if release > 0.0 else base
	return first.perform(base, act, age, side, partner.size.x/lead.screen.size.x, false)


func present(delta: float) -> void:
	var base := partner.motion.frame
	if act in GAMES:
		base = second.perform(base, act, age, -side, lead.screen.size.x/partner.size.x, true)
	elif act == Act.ARRIVE and not joining and age > partner.duration+BRAKE:
		var hello := sin(PI*clampf((age-partner.duration-BRAKE)/HELLO, 0.0, 1.0))
		base.look.z += 0.27*side*hello
		base.look.x -= 0.16*hello
		base.wag += hello
		base.emote(Motion.Emotion.HAPPY, hello)
	partner.pose(delta, base)
	if act == Act.NOSE:
		touch_noses()
		queue_redraw()
	elif act == Act.BALL:
		pass_ball()
		queue_redraw()
	pass


## Project through both orthographic cameras after breathing and the
## head springs have settled. Only move the two necks, never the feet.
func touch_noses() -> void:
	var a := lead.environment.project(lead.actor.nose.global_position, lead.camera)
	var b := partner.project(partner.actor.nose)
	var main := lead.screen.get_rect()
	var span := main.size.x+partner.size.x
	var close := Idle.pulse(age, 0.41, 0.70, 1.48, 1.72)
	# Keep each nose inside its own paper border, even when one head
	# is much larger or the actors approach from the other direction.
	var reach := side*(0.5 - 0.042 + 0.002*first.target.sniff)
	var height := lerpf(a.y, b.y, main.size.x/span)
	var near := Vector2(main.get_center().x + reach*main.size.x, height)
	var far := Vector2(partner.get_rect().get_center().x - reach*partner.size.x, height)
	var shift := (near-a).limit_length(0.13*main.size.x)*close
	if close > 0.0:
		first.frame.head += adjust_head(lead.actor, lead.camera, shift, main.size.x)
		var other := (far-b).limit_length(0.13*partner.size.x)*close
		second.frame.head += adjust_head(partner.actor, partner.camera, other, partner.size.x)
	if age <= 1.36:
		contact = (near+far)*0.5 - Vector2(0, span*0.18)
	pass


static func adjust_head(actor: Partner.Actor, camera: Camera3D, offset: Vector2, width: float) -> Vector3:
	var world := camera.global_basis*Vector3(offset.x, -offset.y, 0.0)*(camera.size/width)
	var shift := actor.rig.global_basis.inverse()*world
	actor.head.position += shift
	actor.update_shadow(0.0)
	return shift


## A single ball follows the pushing paw until release, bounces twice
## and lands at the other paw. The return starts at that actual catch.
func pass_ball() -> void:
	var a := lead.actor.paws[Duet.near_paw(side)]
	var b := partner.actor.paws[Duet.near_paw(-side)]
	radius = minf(0.045*maxf(lead.screen.size.x, partner.size.x), 0.070*minf(lead.screen.size.x, partner.size.x))
	var from := lead.environment.project(a.global_position, lead.camera).x+side*radius*1.53
	var to := partner.project(b).x-side*radius*1.53
	var returning := age >= Duet.CATCH
	var start := Duet.SEND if returning else Duet.PUSH
	var stop := Duet.RECEIVE if returning else Duet.CATCH
	if age < start:
		launch_x = to if returning else from
	var phase := clampf(inverse_lerp(start, stop, age), 0.0, 1.0)
	var x := lerpf(launch_x, from if returning else to, 1.31*phase-0.31*phase*phase)
	var hop := phase/0.63 if phase < 0.63 else (phase-0.63)/0.37
	var height := (1.18 if phase < 0.63 else 0.40)*4.0*hop*(1.0-hop)
	bounce = height*0.16
	impact = maxf(exp(-700.0*pow(phase-0.63, 2)), exp(-106.0*pow(age-stop, 2)))
	if returning:
		impact += Idle.pulse(age, Duet.CATCH-0.06, Duet.CATCH+0.04, Duet.SEND-0.12, Duet.SEND)
	if not ball.is_zero_approx():
		spin += (x-ball.x)/radius
	ball = Vector2(x, partner.baseline - radius*(1.22+height))
	pass


func _draw() -> void:
	if act == Act.NOSE:
		Accents.paint_heart(self, contact, 0.8*maxf(lead.screen.size.x, partner.size.x), clampf((age-1.13)/1.22, 0.0, 1.0))
	elif act == Act.BALL:
		var alpha := Idle.pulse(age, 0.04, 0.39, Duet.DURATION[act]-0.5, Duet.DURATION[act])
		World.paint_ball(self, ball, partner.baseline, radius, spin, bounce, impact, alpha)
	pass
