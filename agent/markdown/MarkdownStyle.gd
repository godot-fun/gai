class_name MarkdownStyle
extends Object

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


static func language_label(language: String) -> String:
	return LANGUAGE_LABELS.get(language.to_lower(), language) if not language.is_empty() else "Code"


static func code_panel() -> StyleBoxFlat:
	return StyleBoxCache.get_shared(&"agent.markdown.code", func() -> StyleBoxFlat:
		var border := Color(Colors.outline_variant, Weights.w_6)
		return StyleBoxHelper.create_style_box_flat(Colors.surface_container, ControlSize.radius_lg, 0, 0, border, ControlSize.border_xs)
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
		return Margin.ma_2
	return ControlSize.border_sm if after_heading else Margin.ma_1


static func inline_code_color() -> Color:
	return Colors.primary_text.lerp(Colors.teal, Weights.w_6)


static func quote_color() -> Color:
	return Colors.secondary_text.lerp(Colors.primary_text, Weights.w_5)


static func alert_surface(surface: Color) -> Color:
	var strong := surface == Colors.error_surface or surface == Colors.warning_surface
	return Colors.surface.lerp(surface, Weights.w_11 if strong else Weights.w_8)


static func table_background(row: int) -> Color:
	if row == 0:
		return Colors.surface.lerp(Colors.surface_container, Weights.w_10)
	return Colors.surface if row % 2 else Colors.surface.lerp(Colors.surface_container, Weights.w_5)
