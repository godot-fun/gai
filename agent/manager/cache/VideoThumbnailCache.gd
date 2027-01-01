## Cache undecorated frames on disk. Markdown adds the play glyph when rendering.
## Hits intentionally skip source metadata. An in-place replacement can keep
## the old cover until the path's PNG is removed and the label reloads.
class_name VideoThumbnailCache
extends Object

const MAX_EDGE := ControlSize.IMAGE_XL


## Normalize once so equivalent paths use the same PNG. Serialize reads and
## writes on the shared executor to avoid overlapping writes for one key.
static func async_load_image(path: String) -> Image:
	# Packed resources must keep their virtual paths.
	if path.begins_with("res://") and not OS.has_feature("editor"):
		path = path.simplify_path()
	else:
		path = FileUtils.normalize_path(path)
	var png := CacheManager.get_video_cover_cache_path(path)
	return await ExecutorHelper.async_execute(load_image.bind(path, png)) as Image


## All filesystem work runs on the serial executor. Only the main thread creates textures.
static func load_image(path: String, png: String) -> Image:
	if FileAccess.file_exists(png) and FileAccess.get_size(png) > 0:
		var cached := Image.new()
		if cached.load(png) == OK:
			return cached
	var image := VideoHelper.read_first_frame(path, MAX_EDGE)
	if image == null or image.is_empty():
		return null
	if DirAccess.make_dir_recursive_absolute(png.get_base_dir()) == OK:
		image.save_png(png)
	return image
