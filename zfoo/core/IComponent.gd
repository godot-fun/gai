@abstract
class_name IComponent
extends RefCounted

static var components: Array[IComponent]

func start() -> void:
	if components.has(self):
		return
	components.append(self)
	Log.info("start component [{}]", self.get_script().get_global_name())
	pass

func update() -> void:
	pass
