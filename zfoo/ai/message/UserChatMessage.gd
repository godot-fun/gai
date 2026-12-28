class_name UserChatMessage
extends ChatMessage

const IMAGE_MAX_EDGE := 1920

var parts: Array[ChatUserPart] = []


func _init(_parts: Array[ChatUserPart] = []) -> void:
	role = ROLE_USER
	parts = _parts
	pass


func first_image_data_url() -> String:
	for part: ChatUserPart in parts:
		if part is UserImageUrlPart:
			return (part as UserImageUrlPart).image_url
	return StringUtils.EMPTY


## Plain text of a text-only user message. Mixed or empty parts return empty.
func plain_text() -> String:
	if parts.size() == 1 and parts[0] is UserTextPart:
		return (parts[0] as UserTextPart).text
	return StringUtils.EMPTY


func to_api_dict() -> Dictionary:
	if parts.size() == 1 and parts[0] is UserTextPart:
		return {"role": role, "content": (parts[0] as UserTextPart).text}
	var wire: Array = []
	for part: ChatUserPart in parts:
		if part != null:
			wire.append(part.to_api_dict())
	return {"role": role, "content": wire}


func deep_clone() -> ChatMessage:
	var cloned := UserChatMessage.new()
	cloned.parts.resize(parts.size())
	for index in parts.size():
		cloned.parts[index] = parts[index].deep_clone() if parts[index] != null else null
	return cloned


static func with_text(body: String) -> UserChatMessage:
	return UserChatMessage.new([ChatUserPart.text_part(body)])


static func with_text_and_data_url(body: String, data_url: String) -> UserChatMessage:
	var list: Array[ChatUserPart] = []
	if StringUtils.is_not_blank(body):
		list.append(ChatUserPart.text_part(body))
	list.append(ChatUserPart.image_url_part(data_url))
	return UserChatMessage.new(list)


## Builds a caption + image message from [param image_path], or a text-only message when encoding fails.
## The read / decode / downscale / re-encode pass runs on the worker pool: a multi-megapixel image costs
## seconds of CPU, so the main thread keeps rendering while it waits.
static func async_from_image_path(caption: String, image_path: String) -> UserChatMessage:
	var data_url := StringUtils.EMPTY
	var encoded: Variant = await ExecutorHelper.async_execute_pooled(encode_image_path_to_data_url.bind(image_path))
	if encoded is String:
		data_url = encoded
	if StringUtils.is_blank(data_url):
		return with_text(caption)
	var body := caption
	if StringUtils.is_blank(body):
		body = StringUtils.format("Image read: {}", image_path)
	return with_text_and_data_url(body, data_url)


## Reads, decodes, downscales, and re-encodes [param image_path] into a base64 data URL.
## Only touches thread-safe Godot APIs, so [method async_from_image_path] may run it on the worker pool.
## When the encoded image exceeds [param max_image_bytes], the longest edge is reduced and the image is
## encoded again until it fits or reaches the minimum edge size.
static func encode_image_path_to_data_url(image_path: String, max_image_bytes: int = 8 * FileUtils.BYTES_PER_MB) -> String:
	if max_image_bytes <= 0:
		return StringUtils.EMPTY
	var image_bytes := FileUtils.read_file_to_byte_array(image_path)
	if image_bytes.is_empty():
		Log.info("UserChatMessage encode_image_path read failed or empty path:[{}]", image_path)
		return StringUtils.EMPTY
	var decoded_image := ImageHelper.decode_image(image_bytes)
	if decoded_image == null or decoded_image.image == null or decoded_image.image.is_empty():
		Log.info("UserChatMessage encode_image_path decode failed path:[{}]", image_path)
		return StringUtils.EMPTY
	# Signature sniffing picks the encoder; decoded_image.format handles exotic containers and unknown extensions.
	var image_format := ImageHelper.detect_image_format(image_bytes)
	if image_format.is_empty():
		image_format = decoded_image.format
	var mime_subtype := ImageHelper.png if image_format == ImageHelper.png or image_format == ImageHelper.svg else ImageHelper.webp if image_format == ImageHelper.webp else ImageHelper.jpeg
	var source_edge := maxi(decoded_image.image.get_width(), decoded_image.image.get_height())
	var current_edge := mini(IMAGE_MAX_EDGE, source_edge)
	var original_bytes := image_bytes.size()
	var can_reuse_original := image_format == ImageHelper.jpg or image_format == ImageHelper.png or image_format == ImageHelper.webp
	if can_reuse_original and source_edge <= IMAGE_MAX_EDGE and original_bytes <= max_image_bytes:
		return StringUtils.format("data:image/{};base64,{}", mime_subtype, Marshalls.raw_to_base64(image_bytes))
	for attempt in 8:
		var candidate := decoded_image.image.duplicate() as Image
		var encoded_bytes := resize_and_encode_image(candidate, image_format, current_edge)
		if not encoded_bytes.is_empty() and encoded_bytes.size() <= max_image_bytes:
			Log.info("UserChatMessage image encoded path:[{}] original_bytes:[{}] encoded_bytes:[{}] edge:[{}] attempts:[{}]", image_path, original_bytes, encoded_bytes.size(), current_edge, attempt + 1)
			return StringUtils.format("data:image/{};base64,{}", mime_subtype, Marshalls.raw_to_base64(encoded_bytes))
		if current_edge <= 256:
			break
		var next_edge := maxi(256, floori(float(current_edge) * 0.8))
		if next_edge >= current_edge:
			break
		current_edge = next_edge
	Log.info("UserChatMessage encode_image_path size limit exceeded path:[{}] original_bytes:[{}] max_bytes:[{}] last_edge:[{}]", image_path, original_bytes, max_image_bytes, current_edge)
	return StringUtils.EMPTY


## Resize in place so callers can use the encoded image dimensions for coordinates.
static func resize_and_encode_image(image: Image, image_format: String, max_edge: int = IMAGE_MAX_EDGE) -> PackedByteArray:
	if image == null or image.is_empty():
		return PackedByteArray()
	ImageHelper.resize_image_to_max_size(image, Vector2i(max_edge, max_edge))
	if image_format == ImageHelper.png or image_format == ImageHelper.svg:
		return image.save_png_to_buffer()
	if image_format == ImageHelper.webp:
		return image.save_webp_to_buffer(0.90)
	return image.save_jpg_to_buffer(0.90)


static func from_dict(data: Dictionary) -> UserChatMessage:
	var parsed: Array[ChatUserPart] = []
	for item: Variant in data.get("parts", []):
		if item is ChatUserPart:
			parsed.append(item)
		elif typeof(item) == TYPE_DICTIONARY:
			var part := ChatUserPart.from_dict(item)
			if part != null:
				parsed.append(part)
	return UserChatMessage.new(parsed)
