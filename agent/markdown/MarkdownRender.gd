class_name MarkdownRender
extends Object

const MAX_REMOTE_IMAGE_BYTES := 20 * FileUtils.BYTES_PER_MB


# ----------------------------------------------------------------------------------------------------------------------
# Markdown media rendering
## Appends parsed BBCode and image tags in source order. Local images are inserted
## immediately; remote images use a keyed placeholder that is replaced after download.
static func render_markdown_with_images(markdown_label: MarkdownRichTextLabel, result: MarkdownParseResult) -> void:
	markdown_label.clear()
	var cursor := 0
	for image in result.images:
		var image_start := result.bbcode.find("[img]", cursor)
		var image_end := result.bbcode.find("[/img]", image_start + 5)
		if image_start < 0 or image_end < 0:
			break
		markdown_label.append_text(result.bbcode.substr(cursor, image_start - cursor))
		append_markdown_image(markdown_label, image)
		cursor = image_end + 6
	markdown_label.append_text(result.bbcode.substr(cursor))
	# Add all occurrences first. A cached texture may resolve synchronously.
	for image_url: String in markdown_label.image_widths:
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
	var placeholder := IconStyle.tinted(Icons.MDI_BROKEN_IMAGE, Colors.secondary_text, ControlSize.icon_lg)
	markdown_label.add_image(placeholder, 0, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER, Rect2(), index, false,
			image_tooltip, RichTextLabel.IMAGE_UNIT_PIXEL, RichTextLabel.IMAGE_UNIT_PIXEL, image.alt_text)
	markdown_label.pop()
	pass


static func load_markdown_image(markdown_label: MarkdownRichTextLabel, image_url: String) -> void:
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
	# A stream delta or an editor change may have replaced the image during the load.
	if not markdown_label.image_widths.has(image_url):
		return
	markdown_label.image_widths[image_url] = texture.get_width()
	var mask := RichTextLabel.UPDATE_TEXTURE | RichTextLabel.UPDATE_SIZE
	var available := markdown_label.image_area_width()
	for index in markdown_label.images.size():
		if markdown_label.images[index].url == image_url:
			markdown_label.update_image(index, mask, texture, markdown_label.image_width(index, available), 0)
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


static func set_image_downloading(markdown_label: MarkdownRichTextLabel, image_url: String, downloading: bool) -> void:
	var meta_key := image_download_meta_key(image_url)
	if downloading:
		markdown_label.set_meta(meta_key, true)
		return
	markdown_label.remove_meta(meta_key)
	pass


static func image_download_meta_key(image_url: String) -> StringName:
	return StringName("image_" + image_url.sha256_text())
