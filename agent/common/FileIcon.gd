class_name FileIcon
extends RefCounted

## Resolves a workspace path to a Material icon in [code]res://agent/asset/icon[/code].
## Names are matched in lowercase. [code].gd[/code] uses [code]godot.svg[/code], not a file named [code]gd.svg[/code].
## Directories reuse the colorless Material Symbols folders from [code]res://agent/asset/mdi[/code],
## tinted with the accent color so they follow the theme like the toolbar app icons.
##
## Shared by the editor file tree, editor tabs, Markdown links and code block headers.

## Glyph for a path the icon set does not know, and the answer of [method icon_stem] for it.
const GENERIC_STEM := "file"

## Language names mapped to file extensions or filenames for icons and syntax highlighting.
const LANGUAGE_ALIASES: Dictionary[String, String] = {
	"gdscript": "gd", "python": "py", "python3": "py", "ruby": "rb", "perl": "pl", "julia": "jl",
	"c++": "cpp", "csharp": "cs", "c#": "cs", "rust": "rs", "golang": "go", "kotlin": "kt",
	"objective-c": "m", "objectivec": "m", "objc": "m", "objective-c++": "mm", "objcpp": "mm",
	"javascript": "js", "typescript": "ts", "javascriptreact": "jsx", "typescriptreact": "tsx",
	"solidity": "sol", "protobuf": "proto", "shader": "glsl", "godot-shader": "gdshader",
	"shell": "sh", "shellscript": "sh", "powershell": "ps1", "pwsh": "ps1", "batch": "bat",
	"postgres": "psql", "postgresql": "psql", "mysql": "sql", "sqlite": "sql",
	"latex": "tex", "bibtex": "bib", "docker": "dockerfile", "make": "makefile", "scons": "sconstruct",
	"gitignore": ".gitignore", "gitattributes": ".gitattributes", "editorconfig": ".editorconfig",
	"config": "cfg", "dotenv": "env", "godot-scene": "tscn", "godot-resource": "tres",
}

const FILE_NAMES: Dictionary[String, String] = {
	"dockerfile": "docker",
	"gnumakefile": "makefile",
	"sconstruct": "scons",
	"sconscript": "scons",
	"cmakelists.txt": "cmake",
	".gitignore": "git",
	".gitattributes": "git",
	".gitmodules": "git",
	".gitconfig": "git",
	"go.mod": "go-mod",
	"go.sum": "go-mod",
	"package.json": "nodejs",
	"tsconfig.json": "tsconfig",
	"copying": "license",
	"contributors": "authors",
}

const EXTENSIONS: Dictionary[String, String] = {
	"gd": "godot",
	"tscn": "godot-assets",
	"tres": "godot-assets",
	"godot": "godot-assets",
	"gdextension": "godot-assets",
	"gdshader": "godot-assets",
	"gdshaderinc": "godot-assets",
	"import": "godot-assets",
	"py": "python",
	"pyw": "python",
	"pyi": "python",
	"jl": "julia",
	"rb": "ruby",
	"rake": "ruby",
	"pl": "prolog",
	"pm": "perl",
	"cs": "csharp",
	"cc": "cpp",
	"cxx": "cpp",
	"hh": "hpp",
	"hxx": "hpp",
	"m": "objective-c",
	"mm": "objective-cpp",
	"js": "javascript",
	"mjs": "javascript",
	"cjs": "javascript",
	"jsx": "react",
	"ts": "typescript",
	"mts": "typescript",
	"cts": "typescript",
	"tsx": "react_ts",
	"kt": "kotlin",
	"kts": "kotlin",
	"rs": "rust",
	"sol": "solidity",
	"yml": "yaml",
	"jsonc": "json",
	"json5": "json",
	"ini": "settings",
	"cfg": "settings",
	"conf": "settings",
	"properties": "settings",
	"env": "tune",
	"htm": "html",
	"xhtml": "html",
	"md": "markdown",
	"mdown": "markdown",
	"mkd": "markdown",
	"mdc": "markdown",
	"mmd": "markdown",
	"qmd": "markdown",
	"rmd": "markdown",
	"scss": "sass",
	"sh": "console",
	"bash": "console",
	"zsh": "console",
	"fish": "console",
	"bat": "console",
	"cmd": "console",
	"ps1": "powershell",
	"psm1": "powershell",
	"sql": "database",
	"psql": "database",
	"ddl": "database",
	"dml": "database",
	"rej": "diff",
	"patch": "git",
	"cls": "tex",
	"sty": "tex",
	"bib": "bibliography",
	"glsl": "shader",
	"vert": "shader",
	"frag": "shader",
	"geom": "shader",
	"tesc": "shader",
	"tese": "shader",
	"comp": "shader",
	"hlsl": "shader",
	"fx": "shader",
	"wgsl": "shader",
	"bmp": "image",
	"dds": "image",
	"exr": "image",
	"jpg": "image",
	"jpeg": "image",
	"gif": "image",
	"ktx": "image",
	"png": "image",
	"tga": "image",
	"webp": "image",
	"ico": "image",
	"tif": "image",
	"tiff": "image",
	"avif": "image",
	"heic": "image",
	"wav": "audio",
	"mp3": "audio",
	"ogg": "audio",
	"flac": "audio",
	"aac": "audio",
	"m4a": "audio",
	"avi": "video",
	"m4v": "video",
	"mkv": "video",
	"mov": "video",
	"mp4": "video",
	"mpeg": "video",
	"mpg": "video",
	"ogv": "video",
	"webm": "video",
	"ttf": "font",
	"otf": "font",
	"woff": "font",
	"woff2": "font",
	"eot": "font",
	"gz": "zip",
	"tgz": "zip",
	"tar": "zip",
	"bz2": "zip",
	"xz": "zip",
	"7z": "zip",
	"rar": "zip",
	"txt": "document",
	"3ds": "3d",
	"dae": "3d",
	"fbx": "3d",
	"glb": "3d",
	"gltf": "3d",
	"obj": "3d",
	"ply": "3d",
	"stl": "3d",
	"vrm": "3d",
	"blend": "blender",
}

static var present: Dictionary[String, bool] = {}
static var textures: Dictionary[String, Texture2D] = {}


## Resource path of the SVG for [param file_path]; always loadable, [code]file.svg[/code] when nothing matches.
static func icon_path(file_path: String) -> String:
	return Icons.icon(icon_stem(file_path))


## Return an empty path when the caller should use its own fallback.
## Prefer the language name because an extension can be ambiguous (Perl and Prolog share .pl).
static func language_icon_path(language: String) -> String:
	var name := language.strip_edges().to_lower()
	if name.is_empty():
		return StringUtils.EMPTY
	var stem := icon_stem(name)
	if stem == GENERIC_STEM:
		var suffix: String = LANGUAGE_ALIASES.get(name, name)
		stem = icon_stem("." + suffix.trim_prefix("."))
	return StringUtils.EMPTY if stem == GENERIC_STEM else Icons.icon(stem)


## Stem of the SVG this path maps to, or [constant GENERIC_STEM] when the set has no glyph for it — the
## answer a caller needs to fall back to its own marker instead of drawing a blank page icon.
static func icon_stem(file_path: String) -> String:
	var file_name := file_path.get_file().to_lower()
	var stem: String = FILE_NAMES.get(file_name, "")
	if stem.is_empty():
		var extension := file_name.get_extension()
		if extension.is_empty():
			stem = file_name if has_icon(file_name) else ""
		else:
			stem = EXTENSIONS.get(extension, "")
			if stem.is_empty() and has_icon(extension):
				stem = extension
	return stem if has_icon(stem) else GENERIC_STEM


## Texture for a file row, loaded once per icon.
static func texture(file_path: String) -> Texture2D:
	var path := icon_path(file_path)
	if textures.has(path):
		return textures[path]
	var loaded := load(path) as Texture2D
	if loaded != null:
		textures[path] = loaded
	return loaded


## Texture for a folder row. The Material Symbols folders carry no fill color, so [IconStyle] tints
## them with the accent color; [param expanded] picks the open glyph.
static func folder_texture(expanded: bool) -> Texture2D:
	return IconStyle.tinted(Icons.MDI_FOLDER_OPEN if expanded else Icons.MDI_FOLDER, ThemeColor.accent_theme_color())


## Whether the set has a glyph for [param stem]. [method ResourceLoader.exists] instead of
## [method FileAccess.file_exists] because the sheet ships as imported [code].svg[/code]: an exported
## build packs the imported texture plus a remap, not the source file, and only the loader API follows
## the remap. Asked once per stem, so the heavier call does not repeat.
static func has_icon(stem: String) -> bool:
	if stem.is_empty():
		return false
	if present.has(stem):
		return present[stem]
	var found := ResourceLoader.exists(Icons.icon(stem))
	present[stem] = found
	return found
