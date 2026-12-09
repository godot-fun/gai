class_name VideoHelper
extends Object

const avi := "avi"
const m4v := "m4v"
const mkv := "mkv"
const mov := "mov"
const mp4 := "mp4"
const mpeg := "mpeg"
const mpg := "mpg"
const ogv := "ogv"
const webm := "webm"
const EXTENSIONS: PackedStringArray = [avi, m4v, mkv, mov, mp4, mpeg, mpg, ogv, webm]


static func is_video_path(path: String) -> bool:
	var clean_path := path.get_slice("?", 0).get_slice("#", 0)
	return EXTENSIONS.has(clean_path.get_extension().to_lower())
