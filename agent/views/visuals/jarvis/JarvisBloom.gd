class_name JarvisBloom
extends Node

## Only the orb's own premultiplied color enters the bloom pyramid. The chat
## underneath is never sampled. Limit the extra render targets to a center square.
const LEVELS := 4
const MAX_RESOLUTION := 1080

var layers: Array[SubViewport] = []
var source: SubViewport
var composite: ShaderMaterial
var light_theme := false
var adaptation := 0.0


func build(view: SubViewport, output: ShaderMaterial) -> void:
	source = view
	composite = output
	var input := source
	for i in LEVELS:
		var layer := SubViewport.new()
		layer.size = Vector2i(2, 2)
		layer.disable_3d = true
		layer.name = "Bloom%d" % i
		layer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(layer)
		var filter := ShaderMaterial.new()
		filter.shader = preload("jarvis_bloom.gdshader")
		filter.set_shader_parameter(&"image", input.get_texture())
		filter.set_shader_parameter(&"prefilter", i == 0)
		var quad := ColorRect.new()
		quad.material = filter
		quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(quad)
		quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layers.append(layer)
		input = layer
	composite.set_shader_parameter(&"near_glow", layers[1].get_texture())
	composite.set_shader_parameter(&"far_glow", layers.back().get_texture())
	source.size_changed.connect(sync_size)
	sync_size()
	pass


func sync_size() -> void:
	var side := mini(source.size.x, source.size.y)
	var pixels := mini(MAX_RESOLUTION, ceili(side * 0.5))
	for layer in layers:
		layer.size = Vector2i.ONE * maxi(pixels, 2)
		pixels = ceili(pixels * 0.5)
	pass


func set_active(active: bool) -> void:
	sync_appearance()
	if not active:
		adaptation = 0.0
	for layer in layers:
		layer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	pass


## Transient glare, chromatic dispersion and refraction stay on the orb's
## own texture. Closing it never changes the brightness of the desktop.
func focus(orb: JarvisOrb, delta: float) -> void:
	var ignition := exp(-pow((orb.deployment - 0.218) / 0.14, 2.0))
	var release := 0.0
	if orb.phase == OrbPhase.Phase.SUCCESS:
		release = exp(-pow((orb.phase_age - 0.56) / 0.136, 2.0))
	var flash := maxf(maxf(ignition, release), absf(orb.last_flash))
	adaptation = lerpf(adaptation, flash, 1.0 - exp(-delta * (12.0 if adaptation < flash else 3.8)))
	var scale := OrbVisualScale.projected_shell_radius(1.0)
	var lens := Vector4(orb.radius * scale, flash, adaptation, orb.deployment)
	composite.set_shader_parameter(&"lens", lens)
	pass


func sync_appearance() -> void:
	if light_theme != ThemeColor.is_light_theme():
		light_theme = ThemeColor.is_light_theme()
		composite.set_shader_parameter(&"light_theme", light_theme)
	pass
