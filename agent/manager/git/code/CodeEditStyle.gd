class_name CodeEditStyle
extends Object

## Shared CodeEdit fonts, caret, selection, and scrollbars for the git diff viewer and chat composer.

static func apply_base(edit: CodeEdit) -> void:
	edit.add_theme_font_override("font", Fonts.code())
	edit.add_theme_color_override("font_color", Colors.primary_text)
	edit.add_theme_color_override("font_readonly_color", Colors.disabled_text)
	edit.add_theme_color_override("font_selected_color", Colors.primary_text)
	edit.add_theme_color_override("caret_color", ThemeColor.accent_theme_color())
	edit.add_theme_color_override("selection_color", ThemeColor.selection_color)
	edit.add_theme_constant_override("line_spacing", Margin.ma_1)
	ScrollBarStyle.apply(edit.get_v_scroll_bar(), ScrollBarStyle.Thickness.LG)
	ScrollBarStyle.apply(edit.get_h_scroll_bar(), ScrollBarStyle.Thickness.LG)
	pass


## Side-by-side diff panes. The read-only side passes [param background] `Colors.deep_surface` so it
## sits behind the editable side; its text stays primary because the pane is historical, not disabled.
static func apply_diff_editor(edit: CodeEdit, background: Color = Colors.surface) -> void:
	var editor_style := StyleBoxHelper.create_style_box_flat(background, 0, 0, Margin.ma_2)
	# Keep text inset from the top and sides, but do not reserve bottom padding inside the editor.
	# TextEdit places its scrollbars inside this style box; a bottom inset makes the vertical
	# grabber stop above the horizontal bar, so the right Git diff scrollbar cannot visually reach
	# the bottom of the pane.
	StyleBoxHelper.apply_margin(editor_style, Margin.ma_0, Margin.ma_2, Margin.ma_0, Margin.ma_2)
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, editor_style.duplicate())
	edit.add_theme_color_override("background_color", background)
	apply_base(edit)
	edit.add_theme_color_override("font_readonly_color", Colors.primary_text)
	edit.add_theme_color_override("line_number_color", Colors.secondary_text)
	edit.add_theme_color_override("current_line_color", Color(ThemeColor.accent_theme_color(), 0.10))
	pass
