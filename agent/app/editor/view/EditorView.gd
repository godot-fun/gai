## Common contract for a file display hosted by [Editor].
class_name EditorView
extends Control

signal content_changed


func open_document(_document: EditorDocument) -> void:
	pass


func sync_document(_document: EditorDocument) -> void:
	pass


## Called before a cached view leaves the tree, while its controls still have their live state.
func deactivate() -> void:
	pass


func focus_view() -> void:
	pass
