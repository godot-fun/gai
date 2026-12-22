extends SubViewport

## A print uses its own blank paper. It never reads the app's viewport and
## copies only paint parameters, with no chat, input fields or tool labels.
const LONG_EDGE := 3840


static func print_size(window: Vector2) -> Vector2i:
	var aspect := window.aspect() if window.x > 0.0 and window.y > 0.0 else 16.0 / 9.0
	if aspect < 1.0:
		return Vector2i(maxi(1, roundi(LONG_EDGE * aspect)), LONG_EDGE)
	return Vector2i(LONG_EDGE, maxi(1, roundi(LONG_EDGE / aspect)))


func develop(source: InkLandscape, resolution: Vector2i) -> Image:
	var sheet := source.scroll
	if source.departing != null and source.scroll.passage_front(source.passage) < 0.5:
		sheet = source.departing
	var moment := sheet.age
	var day_length := sheet.day_length
	var season := sheet.season
	var wind := source.wind
	var current := source.current
	var variation := source.variant
	var wet := source.wet
	var fresh := source.fresh
	var drop := source.drop
	size = resolution
	disable_3d = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var ground := ColorRect.new()
	ground.color = Colors.app_background
	add_child(ground)
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var print_effect := InkLandscape.new()
	print_effect.start_season = season
	print_effect.day_length = day_length
	print_effect.almanac = sheet.almanac
	print_effect.auto_turn = false
	print_effect.allow_visions = false
	print_effect.forced_vision = sheet.vision
	print_effect.long_scroll = sheet.panorama != null
	add_child(print_effect)
	print_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	print_effect.set_visual_visible(true, false)
	print_effect.set_process(false)
	while print_effect.loading_page:
		await get_tree().process_frame
	if not print_effect.scroll.visible:
		return null
	print_effect.current = current
	print_effect.wind = wind
	print_effect.variant = variation
	print_effect.scroll.variant = variation
	print_effect.scroll.age = moment
	print_effect.spread = InkLandscape.OPEN_SECONDS
	print_effect.wet = wet
	print_effect.fresh = fresh
	print_effect.drop = drop
	print_effect.set_impression(1.0)
	print_effect.paint_frame(print_effect.scroll)
	if print_effect.scroll.panorama != null:
		while print_effect.scroll.panorama.loading:
			await get_tree().process_frame
		print_effect.paint_frame(print_effect.scroll)
	print_effect.update_figures()
	print_effect.queue_redraw()
	# The boat studio is a child viewport. Give both it and the enclosing
	# reflection pass a complete frame before reading back the final print.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_texture().get_image()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	return image


static func write_png(image: Image, path: String) -> Error:
	if image == null or image.is_empty() or path.get_extension().to_lower() != "png":
		return ERR_INVALID_PARAMETER
	var result: int = await ExecutorHelper.async_execute(func() -> int: return image.save_png(path))
	return result as Error
