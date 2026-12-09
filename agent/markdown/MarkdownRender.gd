class_name MarkdownRender
extends Object

const MAX_REMOTE_IMAGE_BYTES := 20 * FileUtils.BYTES_PER_MB
const IMAGE_PLACEHOLDER_TEXTURE: Texture2D = preload("res://agent/asset/mdi/broken_image.svg")
const VIDEO_PLACEHOLDER_TEXTURE: Texture2D = preload("res://agent/asset/mdi/video_file.svg")


# ----------------------------------------------------------------------------------------------------------------------
# Markdown media rendering
## Appends parsed BBCode and image tags in source order. Local images are inserted
## immediately; remote images use a keyed placeholder that is replaced after download.
static func render_markdown_with_images(markdown_label: MarkdownRichTextLabel, result: MarkdownParseResult) -> void:
	markdown_label.clear()
	var cursor := 0
	for index in result.images.size():
		var image_start := result.bbcode.find("[img]", cursor)
		var image_end := result.bbcode.find("[/img]", image_start + 5)
		if image_start < 0 or image_end < 0:
			break
		markdown_label.append_text(result.bbcode.substr(cursor, image_start - cursor))
		append_markdown_image(markdown_label, result.images[index])
		cursor = image_end + 6
	markdown_label.append_text(result.bbcode.substr(cursor))
	pass


static func append_markdown_image(markdown_label: MarkdownRichTextLabel, markdown_image: MarkdownParseResult.MarkdownImage) -> void:
	var image_url := markdown_image.image_url
	var is_video := VideoHelper.is_video_path(image_url)
	markdown_label.push_meta(image_url, RichTextLabel.META_UNDERLINE_NEVER)
	var placeholder := VIDEO_PLACEHOLDER_TEXTURE if is_video else IMAGE_PLACEHOLDER_TEXTURE
	var image_tooltip := image_url if HttpUtils.is_valid_http_url(image_url) else FileUtils.normalize_path(image_url)
	markdown_label.add_image(placeholder, 0, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER, Rect2(), image_url, false, image_tooltip)
	markdown_label.pop()
	if is_video:
		return
	if HttpUtils.is_valid_http_url(image_url):
		var cache_path := CacheManager.get_markdown_remote_image_cache_path(image_url)
		if FileAccess.file_exists(cache_path):
			load_image_into_label(markdown_label, image_url, cache_path)
			return
		if markdown_label.has_meta(image_download_meta_key(image_url)):
			return
		set_image_downloading(markdown_label, image_url, true)
		download_remote_image(markdown_label, image_url, cache_path)
		return
	load_image_into_label(markdown_label, image_url, image_url)
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Image loading and display
static func load_image_into_label(markdown_label: MarkdownRichTextLabel, image_url: String, path: String) -> void:
	var texture: Texture2D = await ResourceHelper.async_load(path)
	if texture == null or not is_instance_valid(markdown_label):
		return
	update_label_image(markdown_label, image_url, texture)
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Remote image download and cache
static func download_remote_image(markdown_label: MarkdownRichTextLabel, image_url: String, cache_path: String) -> void:
	var texture := await download_remote_image_texture(image_url, cache_path)
	if not is_instance_valid(markdown_label):
		return
	set_image_downloading(markdown_label, image_url, false)
	if texture != null:
		update_label_image(markdown_label, image_url, texture)
	pass


static func update_label_image(markdown_label: MarkdownRichTextLabel, image_url: String, texture: Texture2D) -> void:
	var display_size := get_image_display_size(texture)
	markdown_label.update_image(image_url, RichTextLabel.UPDATE_TEXTURE | RichTextLabel.UPDATE_SIZE, texture, display_size.x, display_size.y)
	pass


static func get_image_display_size(texture: Texture2D) -> Vector2i:
	var source_size := texture.get_size()
	if source_size.x <= ControlSize.image_lg:
		return Vector2i(source_size.round())
	var scale := ControlSize.image_lg / source_size.x
	return Vector2i(maxi(1, roundi(source_size.x * scale)), maxi(1, roundi(source_size.y * scale)))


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


static func set_image_downloading(markdown_label: MarkdownRichTextLabel, image_url: String, downloading: bool) -> void:
	var meta_key := image_download_meta_key(image_url)
	if downloading:
		markdown_label.set_meta(meta_key, true)
		return
	markdown_label.remove_meta(meta_key)
	pass


static func image_download_meta_key(image_url: String) -> StringName:
	return StringName("image_" + image_url.sha256_text())
