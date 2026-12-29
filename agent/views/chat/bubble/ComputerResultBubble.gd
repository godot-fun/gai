class_name ComputerResultBubble
extends ImageResultBubble


func panel_color() -> Color:
	return Colors.control_surface


func title_color(entry: ChatEntry) -> Color:
	return ResultBubble.title_color_for(entry)
