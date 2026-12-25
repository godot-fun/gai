class_name MarkdownStyle
extends Object

static var inline_material := ShaderMaterial.new()

## Match common fence aliases while preserving arbitrary labels such as file names.
const LANGUAGE_LABELS := {
	"gd": "GDScript", "gdscript": "GDScript", "gdshader": "Godot Shader",
	"js": "JavaScript", "javascript": "JavaScript", "ts": "TypeScript", "typescript": "TypeScript",
	"py": "Python", "python": "Python", "python3": "Python 3", "java": "Java", "go": "Go", "rust": "Rust",
	"cs": "C#", "csharp": "C#", "c#": "C#", "cpp": "C++", "c++": "C++", "c": "C",
	"sh": "Shell", "shell": "Shell", "bash": "Bash", "powershell": "PowerShell", "ps1": "PowerShell",
	"sql": "SQL", "css": "CSS", "html": "HTML", "json": "JSON", "xml": "XML", "yaml": "YAML",
	"md": "Markdown", "markdown": "Markdown", "jsx": "JSX", "tsx": "TSX", "text": "Text",
}


static func _static_init() -> void:
	inline_material.shader = preload("res://agent/markdown/inline_code.gdshader")
	pass


static func language_label(language: String) -> String:
	return LANGUAGE_LABELS.get(language.to_lower(), language) if not language.is_empty() else "Code"


static func line_spacing() -> int:
	return Margin.ma_1 + ControlSize.border_xs


static func code_title_color() -> Color:
	return Colors.secondary_text.lerp(Colors.primary_text, Weights.w_4)


## The header and body are adjacent paragraphs. Join the two surfaces across the
## label's line spacing, leaving only the outside corners rounded.
static func code_header() -> StyleBoxFlat:
	return StyleBoxCache.get_shared(&"agent.markdown.code_header", func() -> StyleBoxFlat:
		var style := StyleBoxHelper.create_style_box_flat(Colors.surface_container_high)
		style.corner_radius_top_left = ControlSize.radius_lg
		style.corner_radius_top_right = ControlSize.radius_lg
		style.expand_margin_bottom = line_spacing()
		return style
	) as StyleBoxFlat


static func code_panel() -> StyleBoxFlat:
	return StyleBoxCache.get_shared(&"agent.markdown.code", func() -> StyleBoxFlat:
		var style := StyleBoxHelper.create_style_box_flat(Colors.surface_container)
		style.corner_radius_bottom_left = ControlSize.radius_lg
		style.corner_radius_bottom_right = ControlSize.radius_lg
		return style
	) as StyleBoxFlat


## The editor palette is designed for a different background. Bring its light
## theme colors closer to the body ink on the pale code panel.
static func syntax_color(color: Color) -> Color:
	if color == CodeColors.comment:
		return Colors.secondary_text
	return color.lerp(Colors.primary_text, Weights.w_7 if ThemeColor.is_light_theme() else Weights.w_4)


## A blank source line already gets the label's line separation on both sides. Only the
## remaining space is contributed by its font. A heading belongs with what follows it.
static func blank_line_size(before_heading: bool, after_heading: bool) -> int:
	if before_heading:
		return Margin.ma_2 + ControlSize.border_sm
	return ControlSize.border_xs if after_heading else Margin.ma_1


static func inline_code_color() -> Color:
	return Colors.primary_text.lerp(Colors.teal, Weights.w_9)


static func inline_code_surface() -> Color:
	return Colors.surface_container.lerp(Colors.teal_surface, Weights.w_6)


static func quote_color() -> Color:
	return Colors.secondary_text.lerp(Colors.primary_text, Weights.w_8)


static func marker_color() -> Color:
	return Colors.secondary_text.lerp(Colors.teal, Weights.w_8)


static func quote_panel() -> StyleBoxFlat:
	return StyleBoxCache.get_shared(&"agent.markdown.quote", func() -> StyleBoxFlat:
		var fill := Colors.surface.lerp(Colors.surface_container, Weights.w_8)
		var panel := StyleBoxHelper.create_style_box_flat(fill, ControlSize.radius_md)
		panel.border_color = marker_color()
		panel.border_width_left = ControlSize.border_md
		panel.corner_radius_top_left = ControlSize.radius_xs
		panel.corner_radius_bottom_left = ControlSize.radius_xs
		return panel
	) as StyleBoxFlat


static func alert_surface(surface: Color) -> Color:
	var strong := surface == Colors.error_surface or surface == Colors.warning_surface
	return Colors.surface.lerp(surface, Weights.w_11 if strong else Weights.w_10)


## Opaque body cells cover this surface below the header, even when it wraps.
static func table_panel() -> StyleBoxFlat:
	return StyleBoxCache.get_shared(&"agent.markdown.table", func() -> StyleBoxFlat:
		var style := StyleBoxHelper.create_style_box_flat(Colors.surface_container)
		style.corner_radius_top_left = ControlSize.radius_lg
		style.corner_radius_top_right = ControlSize.radius_lg
		# Native column rounding can leave one physical pixel uncovered on the right.
		style.expand_margin_right = -1.0
		return style
	) as StyleBoxFlat


static func table_background(row: int) -> Color:
	if row == 0:
		return Color.TRANSPARENT
	return Colors.surface if row % 2 else Colors.surface.lerp(Colors.surface_container, Weights.w_5)
