extends Control

## Run the shared article or paste a smaller Markdown sample in the inspector.
@export_multiline var markdown: String = MarkdownArticleFixture.ARTICLE

@onready var background: ColorRect = $Background
@onready var content_scroll: ScrollContainer = $ContentScroll
@onready var page_margin: MarginContainer = $ContentScroll/PageMargin
@onready var article_body: VBoxContainer = $ContentScroll/PageMargin/ArticleBody


func _ready() -> void:
	background.color = Colors.surface
	ScrollBarStyle.apply(content_scroll.get_v_scroll_bar(), ScrollBarStyle.Thickness.LG)
	content_scroll.resized.connect(update_page_insets)
	update_page_insets()
	page_margin.add_theme_constant_override("margin_top", Margin.ma_8)
	page_margin.add_theme_constant_override("margin_bottom", Margin.ma_12)
	article_body.add_theme_constant_override("separation", Margin.ma_4)
	render_article()
	gdf.events.test_passed.emit()
	pass


func update_page_insets() -> void:
	var width := content_scroll.size.x - content_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var inset := MarkdownHelper.reading_inset(width, Margin.ma_4)
	page_margin.add_theme_constant_override("margin_left", inset)
	page_margin.add_theme_constant_override("margin_right", inset)
	pass


func render_article() -> void:
	article_body.add_child(MarkdownHelper.create_rich_text_label(Colors.primary_text, markdown, true))
	pass
