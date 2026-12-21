class_name EventHorizonParams
extends RefCounted

## Every animatable quantity of the film lives in one flat object. The director's
## timeline tweens it; the pipeline and gravity bed only read it.
## Ported field-for-field from the WebGL film's `systems/params.ts`.

# ---------------------------------------------------------------- black hole
var disk_speed := 1.0
var disk_bright := 1.0
var beaming := 0.92
var haze := 1.0
var ring_boost := 1.0
var ripple := 0.0
var ripple_r := 0.0
var waves := 0.0
var hot := 1.0
# ---------------------------------------------------------------- observatory camera
var dolly := 1.0
var elev_add := 0.0
var fov_mul := 1.0
var frame := 1.0
var roll := 0.0
var observatory := 1.0
var idle_rate := 1.0
var sky_reveal := 0.0
var encounter := 0.0
## Seconds relative to the polar outburst. Negative values drive the preceding eclipse.
var eruption_age := -2.0
var eruption_strength := 1.0
# ---------------------------------------------------------------- gravity bed
var gravity := 0.0
var swirl := 0.0
var drag := 0.2
var tremor := 0.0
var pull := 0.0
var tidal := 0.0
var lens := 0.0
var lens_mask := 0.0
var einstein := 1.3
var warp := 0.0
var consume := 0.0
# ---------------------------------------------------------------- transitions
var bh := 1.0
var streak := 0.0
var tunnel := 0.0
var tunnel_speed := 0.0
var hue := 0.0
var aperture := 0.0
var uni := 0.0
var uni_gain := 1.0
var uni_travel := 1.0
var implode := 0.0
# ---------------------------------------------------------------- post
var flash := 0.0
var flash_cool := 0.0
var fade := 0.0
var exposure := 1.0
var bloom := 1.0
var ca := 0.0
var grain := 1.0
var vignette := 1.0
var shake := 0.0
var kick := 0.0
## Opacity of the whole overlay, used only for the intro/outro materialisation so the
## observatory cross-fades with the page instead of popping a black disc onto it.
var cover := 1.0


static func idle() -> EventHorizonParams:
	return EventHorizonParams.new()


## Restores every field except the ones listed in [param except] to its idle value.
func reset(except: Array[StringName] = []) -> void:
	var defaults := idle_values()
	for key: StringName in defaults:
		if except.has(key):
			continue
		set(key, defaults[key])
	pass


static func idle_values() -> Dictionary[StringName, float]:
	return {
		&"disk_speed": 1.0,
		&"disk_bright": 1.0,
		&"beaming": 0.92,
		&"haze": 1.0,
		&"ring_boost": 1.0,
		&"ripple": 0.0,
		&"ripple_r": 0.0,
		&"waves": 0.0,
		&"hot": 1.0,
		&"dolly": 1.0,
		&"elev_add": 0.0,
		&"fov_mul": 1.0,
		&"frame": 1.0,
		&"roll": 0.0,
		&"observatory": 1.0,
		&"idle_rate": 1.0,
		&"sky_reveal": 0.0,
		&"encounter": 0.0,
		&"eruption_age": -2.0,
		&"eruption_strength": 1.0,
		&"gravity": 0.0,
		&"swirl": 0.0,
		&"drag": 0.2,
		&"tremor": 0.0,
		&"pull": 0.0,
		&"tidal": 0.0,
		&"lens": 0.0,
		&"lens_mask": 0.0,
		&"einstein": 1.3,
		&"warp": 0.0,
		&"consume": 0.0,
		&"bh": 1.0,
		&"streak": 0.0,
		&"tunnel": 0.0,
		&"tunnel_speed": 0.0,
		&"hue": 0.0,
		&"aperture": 0.0,
		&"uni": 0.0,
		&"uni_gain": 1.0,
		&"uni_travel": 1.0,
		&"implode": 0.0,
		&"flash": 0.0,
		&"flash_cool": 0.0,
		&"fade": 0.0,
		&"exposure": 1.0,
		&"bloom": 1.0,
		&"ca": 0.0,
		&"grain": 1.0,
		&"vignette": 1.0,
		&"shake": 0.0,
		&"kick": 0.0,
		&"cover": 1.0,
	}
