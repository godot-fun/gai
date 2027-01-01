class_name MarkdownRender
extends Object

const MAX_REMOTE_IMAGE_BYTES := 20 * FileUtils.BYTES_PER_MB
const IMAGE_OPEN := "[img]"
const IMAGE_CLOSE := "[/img]"


## Insert icons and media placeholders in source order, then resolve each URL once.
static func render_markdown_with_images(markdown_label: MarkdownRichTextLabel, result: MarkdownParseResult) -> void:
	markdown_label.clear()
	var cursor := 0
	for image in result.images:
		var image_start := result.bbcode.find(IMAGE_OPEN, cursor)
		var image_end := result.bbcode.find(IMAGE_CLOSE, image_start + IMAGE_OPEN.length())
		if image_start < 0 or image_end < 0:
			break
		markdown_label.append_text(result.bbcode.substr(cursor, image_start - cursor))
		if image.icon != null:
			var size := ControlSize.icon_sm
			var region := Rect2()
			if not image.key.is_empty():
				# Expand the copy target around the SVG's transparent edges, keeping the glyph at 16/24.
				size = ControlSize.icon_lg
				region = Rect2(Vector2.ZERO, image.icon.get_size()).grow(image.icon.get_width() * 0.25)
			markdown_label.add_image(image.icon, size, size, Color.WHITE, INLINE_ALIGNMENT_CENTER, region, image.key)
		else:
			append_markdown_image(markdown_label, image)
		cursor = image_end + IMAGE_CLOSE.length()
	markdown_label.append_text(result.bbcode.substr(cursor))
	# Add all occurrences first. A cached texture may resolve synchronously.
	for image_url: String in markdown_label.image_textures:
		if markdown_label.image_textures[image_url] == null:
			load_markdown_image(markdown_label, image_url)
	pass


static func append_markdown_image(markdown_label: MarkdownRichTextLabel, image: MarkdownParseResult.InlineImage) -> void:
	var index := markdown_label.images.size()
	var image_url := image.url
	markdown_label.track_image(image)
	markdown_label.push_meta(image_url, RichTextLabel.META_UNDERLINE_NEVER)
	var image_tooltip := image_url if HttpUtils.is_valid_http_url(image_url) else FileUtils.normalize_path(image_url)
	if not image.alt_text.is_empty():
		image_tooltip = image.alt_text + FileUtils.NEWLINE_LF + image_tooltip
	var texture := markdown_label.image_textures[image_url]
	var width := markdown_label.image_width(index, markdown_label.image_area_width())
	if texture == null:
		texture = IconStyle.tinted(Icons.MDI_HOURGLASS_EMPTY, Colors.secondary_text, ControlSize.icon_lg)
	markdown_label.add_image(texture, width, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER, Rect2(), index, false,
			image_tooltip, RichTextLabel.IMAGE_UNIT_PIXEL, RichTextLabel.IMAGE_UNIT_PIXEL, image.alt_text)
	markdown_label.pop()
	pass


## A stream delta can request the same download or video frame before it finishes.
static func load_markdown_image(markdown_label: MarkdownRichTextLabel, image_url: String) -> void:
	var remote := HttpUtils.is_valid_http_url(image_url)
	var path := CacheManager.get_markdown_remote_image_cache_path(image_url) if remote else image_url
	var download := remote and not FileAccess.file_exists(path)
	var video := not remote and VideoHelper.is_video_path(image_url)
	var texture: Texture2D
	if download or video:
		# Suppress duplicate work only within this label. The disk cache stores
		# undecorated pixels and each label owns its displayed texture.
		if markdown_label.has_meta(media_loading_meta_key(image_url)):
			return
		set_media_loading(markdown_label, image_url, true)
		if video:
			# Only a click may search the workspace recursively for a missing link.
			var target := MarkdownHelper.document_link_path(image_url, markdown_label.document_path)
			var local := MarkdownHelper.resolve_local_link(target)
			if local.is_empty():
				texture = IconStyle.tinted(Icons.MDI_PLAY_CIRCLE, Colors.secondary_text, ControlSize.icon_lg)
			else:
				texture = await async_video_cover(local)
		else:
			texture = await download_remote_image_texture(image_url, path)
	else:
		texture = await ResourceHelper.async_load(path)
	if not is_instance_valid(markdown_label):
		return
	if download or video:
		set_media_loading(markdown_label, image_url, false)
	update_label_image(markdown_label, image_url, texture)
	pass


## RichTextLabel draws a single texture per inline image. Decorate only the display copy.
static func async_video_cover(path: String) -> Texture2D:
	var frame := await VideoThumbnailCache.async_load_image(path)
	if frame == null:
		return null
	var edge := mini(ControlSize.xxl, mini(frame.get_width(), frame.get_height()) / 2)
	if edge > 0:
		var badge := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><circle cx="24" cy="24" r="24" fill="black" fill-opacity=".68"/><path d="M18 13L35 24L18 35Z" fill="white"/></svg>'
		badge.load_svg_from_string(svg, edge / 48.0)
		frame.convert(Image.FORMAT_RGBA8)
		frame.blend_rect(badge, Rect2i(Vector2i.ZERO, badge.get_size()), (frame.get_size() - badge.get_size()) / 2)
	return ImageTexture.create_from_image(frame)


static func update_label_image(markdown_label: MarkdownRichTextLabel, image_url: String, texture: Texture2D) -> void:
	# A stream delta or an editor change may have replaced the image during the load.
	if not markdown_label.image_textures.has(image_url):
		return
	if texture == null:
		texture = IconStyle.tinted(Icons.MDI_BROKEN_IMAGE, Colors.warning, ControlSize.icon_lg)
	markdown_label.image_textures[image_url] = texture
	markdown_label.resize_images(image_url)
	pass


static func download_remote_image_texture(image_url: String, cache_path: String) -> Texture2D:
	var response := await HttpHelper.async_get(image_url, AsyncHttp.DEFAULT_TIMEOUT_MILLIS, NetworkSetting.get_proxy_address())
	if not response.is_ok() or response.body.is_empty():
		Log.error("markdown image download failed url:[{}] code:[{}]", image_url, response.code)
		return null
	if response.body.size() > MAX_REMOTE_IMAGE_BYTES:
		Log.error("markdown image is too large url:[{}] bytes:[{}]", image_url, response.body.size())
		return null
	var absolute_cache_path := FileUtils.globalize_writable_path(cache_path)
	if absolute_cache_path.is_empty():
		Log.error("markdown image cache directory failed path:[{}]", CacheManager.get_markdown_image_cache_dir())
		return null
	var cache_error := ImageHelper.save_image(response.body, absolute_cache_path)
	if cache_error != OK:
		Log.error("markdown image cache failed path:[{}] err:[{}]", cache_path, cache_error)
		return null
	var texture: Texture2D = await ResourceHelper.async_load(cache_path)
	return texture


static func set_media_loading(markdown_label: MarkdownRichTextLabel, image_url: String, loading: bool) -> void:
	var meta_key := media_loading_meta_key(image_url)
	if loading:
		markdown_label.set_meta(meta_key, true)
		return
	markdown_label.remove_meta(meta_key)
	pass


static func media_loading_meta_key(image_url: String) -> StringName:
	return StringName("media_" + image_url.sha256_text())
