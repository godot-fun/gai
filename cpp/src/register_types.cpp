#include "register_types.h"

#include "video/ffmpeg_video_stream.h"
#include "global_hotkey.h"
#include "native_os.h"
#include "summator.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

void initialize_gai_cpp_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(Summator);
	GDREGISTER_CLASS(GlobalHotkey);
	GDREGISTER_CLASS(NativeOS);
	GDREGISTER_ABSTRACT_CLASS(FFmpegVideoStreamPlayback);
	GDREGISTER_CLASS(FFmpegVideoStream);
	GlobalHotkey::create_singleton();
	NativeOS::create_singleton();
}

void uninitialize_gai_cpp_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	NativeOS::destroy_singleton();
	GlobalHotkey::destroy_singleton();
}

extern "C" {
GDExtensionBool GDE_EXPORT gai_cpp_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_gai_cpp_module);
	init_obj.register_terminator(uninitialize_gai_cpp_module);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
