extends Control

## Run the shared article or paste a smaller Markdown sample in the inspector.
@export_multiline var markdown: String = MarkdownArticleFixture.ARTICLE
## Set a maximum width to reproduce a narrow split or conversation without resizing the window.
@export_range(0, 1600, 1, "or_greater", "suffix:px") var preview_width := 0

@onready var background: ColorRect = $Background
@onready var content_scroll: ScrollContainer = $ContentScroll
@onready var page_margin: MarginContainer = $ContentScroll/PageMargin
@onready var article_body: VBoxContainer = $ContentScroll/PageMargin/ArticleBody


func _ready() -> void:
	I18nHelper.init_i18n()
	background.color = Colors.surface
	content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	ScrollBarStyle.apply(content_scroll.get_v_scroll_bar(), ScrollBarStyle.Thickness.LG)
	content_scroll.resized.connect(update_page_insets)
	update_page_insets()
	page_margin.add_theme_constant_override("margin_top", Margin.ma_8)
	page_margin.add_theme_constant_override("margin_bottom", Margin.ma_12)
	article_body.add_theme_constant_override("separation", Margin.ma_4)
	article_body.add_child(MarkdownHelper.create_rich_text_label(Colors.primary_text, markdown, true))
	gdf.events.test_passed.emit()
	pass


func update_page_insets() -> void:
	var width := content_scroll.size.x - content_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var inset := MarkdownHelper.reading_inset(width, Margin.ma_4)
	if preview_width > 0:
		inset = maxi(Margin.ma_4, floori((width - preview_width) * 0.5))
	page_margin.add_theme_constant_override("margin_left", inset)
	page_margin.add_theme_constant_override("margin_right", inset)
	pass
