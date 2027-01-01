#include "ffmpeg_video_stream.h"
#include <iterator>
#include <godot_cpp/classes/scene_tree.hpp>

#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/classes/rd_shader_source.hpp>
#include <godot_cpp/classes/rd_shader_spirv.hpp>
#include <godot_cpp/classes/rd_texture_format.hpp>
#include <godot_cpp/classes/rd_texture_view.hpp>
#include <godot_cpp/classes/rd_uniform.hpp>
#include <godot_cpp/classes/rendering_device.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
typedef RenderingDevice RD;
typedef RenderingServer RS;
#include "yuv_to_rgb.glsl.gen.h"

#define FREE_RD_RID(rid) RS::get_singleton()->get_rendering_device()->free_rid(rid);

// Godot supplies elapsed seconds. Compare both tracks with this clock even if
// one track starts late or has already exhausted its packets.
void FFmpegVideoStreamPlayback::_update(double p_delta) {
	if (paused || !playing) {
		return;
	}

	playback_position += p_delta;

	const auto state = decoder->get_decoder_state();
	if (state == VideoDecoder::FAULTED) {
		playing = false;
		return;
	}

	if (available_frames.is_empty()) {
		for (const auto &frame : decoder->get_decoded_frames()) {
			available_frames.push_back(frame);
		}
	}
	// Skip late frames after a stall, uploading only the most recent due frame.
	Ref<DecodedFrame> last_frame;
	while (!available_frames.is_empty() && available_frames.front()->get()->get_time() <= playback_position) {
		last_frame = available_frames.front()->get();
		available_frames.pop_front();
	}
	if (last_frame.is_valid()) {
		present_frame(last_frame);
	}

	if (available_audio_frames.is_empty()) {
		for (const auto &frame : decoder->get_decoded_audio_frames()) {
			available_audio_frames.push_back(frame);
		}
	}
	List<Ref<DecodedAudioFrame>>::Element *next_audio_frame = available_audio_frames.front();
	while (next_audio_frame && next_audio_frame->get()->get_time() <= playback_position) {
		Ref<DecodedAudioFrame> audio_frame = next_audio_frame->get();
		// The audio ring buffer can accept fewer frames than requested.
		const int channels = decoder->get_audio_channel_count();
		const int sample_count = audio_frame->sample_data.size() / channels;
		// mix_audio takes a frame count and an interleaved sample offset.
		const int written = mix_audio(sample_count - audio_offset, audio_frame->sample_data, audio_offset * channels);
		if (written > 0) {
			audio_offset += written;
		}
		if (written >= 0 && audio_offset < sample_count) {
			break;
		}
		audio_offset = 0;
		next_audio_frame = next_audio_frame->next();
		available_audio_frames.pop_front();
	}
	// Input EOF may precede the last upload. Check both playback lists and
	// the decoder queues before allowing Godot to emit finished.
	if (available_frames.is_empty() && available_audio_frames.is_empty() &&
			playback_position >= decoder->get_duration() && decoder->is_finished()) {
		playing = false;
	}
}

void FFmpegVideoStreamPlayback::present_frame(const Ref<DecodedFrame> &last_frame) {
	waiting_for_frame = false;
	Ref<Image> last_frame_image = last_frame->get_image();
	if (yuv_converter.is_valid()) {
		Ref<Image> y_plane = last_frame->get_yuv_image_plane(0);
		Ref<Image> u_plane = last_frame->get_yuv_image_plane(1);
		Ref<Image> v_plane = last_frame->get_yuv_image_plane(2);
		Ref<Image> a_plane = last_frame->get_yuv_image_plane(3);

		ERR_FAIL_COND(!y_plane.is_valid());
		ERR_FAIL_COND(!u_plane.is_valid());
		ERR_FAIL_COND(!v_plane.is_valid());

		if (yuv_converter->get_frame_size() != Vector2i(y_plane->get_width(), y_plane->get_height())) {
			yuv_converter->set_frame_size(Vector2i(y_plane->get_width(), y_plane->get_height()));
		}
		yuv_converter->set_plane_image(0, y_plane);
		yuv_converter->set_plane_image(1, u_plane);
		yuv_converter->set_plane_image(2, v_plane);
		yuv_converter->set_plane_image(3, a_plane);
		yuv_converter->convert();
	} else if (texture.is_valid()) {
		if (texture->get_size() != last_frame_image->get_size() || texture->get_format() != last_frame_image->get_format()) {
			texture->set_image(last_frame_image);
		} else {
			texture->update(last_frame_image);
		}
	}
}

// VideoStreamPlayer suspends _update while paused. Only poll until the decoder
// supplies the requested frame, without advancing the clock or mixing audio.
void FFmpegVideoStreamPlayback::set_seek_polling(bool enabled) {
	SceneTree *tree = SceneTree::get_singleton();
	if (!tree) {
		return;
	}
	const Callable poll = callable_mp(this, &FFmpegVideoStreamPlayback::poll_paused_seek);
	if (tree->is_connected("process_frame", poll) == enabled) {
		return;
	}
	if (enabled) {
		tree->connect("process_frame", poll);
	} else {
		tree->disconnect("process_frame", poll);
	}
}

// Retain the rest of the batch for resume. Only the first picture belongs
// to the paused position, and audio must remain untouched.
void FFmpegVideoStreamPlayback::poll_paused_seek() {
	const auto state = decoder->get_decoder_state();
	if (playing && paused && state != VideoDecoder::FAULTED) {
		const auto frames = decoder->get_decoded_frames();
		if (frames.is_empty() && state != VideoDecoder::END_OF_STREAM) {
			return;
		}
		if (!frames.is_empty()) {
			present_frame(frames[0]);
			for (int i = 1; i < frames.size(); ++i) {
				available_frames.push_back(frames[i]);
			}
		}
	}
	set_seek_polling(false);
}

// The worker has finished probing. Texture creation and renderer selection happen here.
void FFmpegVideoStreamPlayback::load(const Ref<VideoDecoder> &p_decoder) {
	decoder = p_decoder;
	const Vector2i size = decoder->get_size();
	if (decoder->select_frame_format() != FFmpegFrameFormat::RGBA8) {
		yuv_converter.instantiate();
		yuv_converter->set_frame_size(size);
	} else {
		texture = ImageTexture::create_from_image(Image::create(size.x, size.y, false, Image::FORMAT_RGBA8));
	}
}

bool FFmpegVideoStreamPlayback::_is_paused() const {
	return paused;
}

bool FFmpegVideoStreamPlayback::_is_playing() const {
	return playing;
}

void FFmpegVideoStreamPlayback::_set_paused(bool p_paused) {
	paused = p_paused;
	// A slider can pause the player immediately after submitting its first seek.
	set_seek_polling(paused && playing && waiting_for_frame);
}

void FFmpegVideoStreamPlayback::_play() {
	if (decoder->get_decoder_state() == VideoDecoder::FAULTED) {
		playing = false;
		return;
	}
	clear();
	playing = true;
	_seek(0.0);
}

void FFmpegVideoStreamPlayback::_stop() {
	// Retain the output texture so the same player can restart after stop or EOF.
	clear();
	playback_position = 0.0;
	if (yuv_converter.is_valid()) {
		yuv_converter->clear_output_texture();
	}
}

// Discard local batches as well as decoder-side data. audio_offset belongs
// to the old front packet and cannot carry over to the next position.
void FFmpegVideoStreamPlayback::_seek(double p_time) {
	p_time = Math::clamp(p_time, 0.0, _get_length());
	decoder->seek(p_time);
	available_frames.clear();
	available_audio_frames.clear();
	audio_offset = 0;
	playback_position = p_time;
	// During an audio lead-in, neither the previous image nor a future frame is due.
	waiting_for_frame = p_time >= decoder->get_video_start();
	if (!waiting_for_frame) {
		if (yuv_converter.is_valid()) {
			yuv_converter->clear_output_texture();
		} else {
			const Vector2i size = decoder->get_size();
			texture->set_image(Image::create(size.x, size.y, false, Image::FORMAT_RGBA8));
		}
	}
	set_seek_polling(paused && playing && waiting_for_frame);
}

double FFmpegVideoStreamPlayback::_get_length() const {
	return decoder->get_duration();
}

Ref<Texture2D> FFmpegVideoStreamPlayback::_get_texture() const {
	if (yuv_converter.is_valid()) {
		return yuv_converter->get_output_texture();
	}
	return texture;
}

double FFmpegVideoStreamPlayback::_get_playback_position() const {
	return playback_position;
}

int32_t FFmpegVideoStreamPlayback::_get_mix_rate() const {
	return decoder->get_audio_mix_rate();
}

int32_t FFmpegVideoStreamPlayback::_get_channels() const {
	return decoder->get_audio_channel_count();
}

void FFmpegVideoStreamPlayback::clear() {
	set_seek_polling(false);
	waiting_for_frame = false;
	available_frames.clear();
	available_audio_frames.clear();
	audio_offset = 0;
	playing = false;
}

YUVGPUConverter::~YUVGPUConverter() {
	// Queued commands retain us, so no conversion can still be using these RIDs.
	// Destruction itself may run on any thread: cleanup must not refer to this.
	Array rids;
	for (size_t i = 0; i < std::size(yuv_planes_uniform_sets); i++) {
		if (yuv_planes_uniform_sets[i].is_valid()) {
			rids.push_back(yuv_planes_uniform_sets[i]);
		}
	}
	if (out_uniform_set.is_valid()) {
		rids.push_back(out_uniform_set);
	}
	for (size_t i = 0; i < std::size(yuv_plane_textures); i++) {
		if (yuv_plane_textures[i].is_valid()) {
			rids.push_back(yuv_plane_textures[i]);
		}
	}
	if (pipeline.is_valid()) {
		rids.push_back(pipeline);
	}
	if (shader.is_valid()) {
		rids.push_back(shader);
	}
	RS *rs = RS::get_singleton();
	ERR_FAIL_NULL(rs);
	rs->call_on_render_thread(callable_mp_static(&YUVGPUConverter::_free_on_render_thread).bind(rids, out_texture));
}

void YUVGPUConverter::_free_on_render_thread(Array p_rids, Ref<Texture2DRD> p_texture) {
	// Free uniform sets before their textures, and the pipeline before its shader.
	// RenderingDevice defers physical GPU destruction until in-flight work is safe.
	for (int i = 0; i < p_rids.size(); i++) {
		RID rid = p_rids[i];
		FREE_RD_RID(rid);
	}
	if (p_texture.is_valid() && p_texture->get_texture_rd_rid().is_valid()) {
		RID out_rid = p_texture->get_texture_rd_rid();
		p_texture->set_texture_rd_rid(RID());
		FREE_RD_RID(out_rid);
	}
}

void YUVGPUConverter::_initialize_on_render_thread(Ref<RefCounted> p_converter, Vector2i p_size) {
	YUVGPUConverter *converter = static_cast<YUVGPUConverter *>(p_converter.ptr());
	converter->frame_size = p_size;
	converter->_ensure_output_texture();
}

void YUVGPUConverter::_convert_on_render_thread(Ref<RefCounted> p_converter, Vector2i p_size, Array p_planes) {
	static_cast<YUVGPUConverter *>(p_converter.ptr())->_convert_internal(p_size, p_planes);
}

void YUVGPUConverter::_clear_on_render_thread(Ref<RefCounted> p_converter) {
	static_cast<YUVGPUConverter *>(p_converter.ptr())->_clear_texture_internal();
}

void YUVGPUConverter::_clear_texture_internal() {
	if (out_texture.is_valid() && out_texture->get_texture_rd_rid().is_valid()) {
		RD *rd = RS::get_singleton()->get_rendering_device();
		rd->texture_clear(out_texture->get_texture_rd_rid(), Color(0, 0, 0, 0), 0, 1, 0, 1);
	}
}

void YUVGPUConverter::_ensure_pipeline() {
	if (pipeline.is_valid()) {
		return;
	}

	RD *rd = RS::get_singleton()->get_rendering_device();

	Ref<RDShaderSource> shader_source;
	shader_source.instantiate();
	shader_source->set_stage_source(RenderingDevice::ShaderStage::SHADER_STAGE_COMPUTE, yuv_to_rgb_shader_glsl);
	Ref<RDShaderSPIRV> shader_spirv = rd->shader_compile_spirv_from_source(shader_source);

	shader = rd->shader_create_from_spirv(shader_spirv);
	pipeline = rd->compute_pipeline_create(shader);
}

Error YUVGPUConverter::_ensure_plane_textures() {
	RD *rd = RS::get_singleton()->get_rendering_device();
	for (size_t i = 0; i < std::size(yuv_plane_textures); i++) {
		if (yuv_plane_textures[i].is_valid()) {
			const Ref<RDTextureFormat> format = rd->texture_get_format(yuv_plane_textures[i]);

			int desired_frame_width = i == 0 || i == 3 ? frame_size.width : Math::ceil(frame_size.width / 2.0f);
			int desired_frame_height = i == 0 || i == 3 ? frame_size.height : Math::ceil(frame_size.height / 2.0f);

			if (static_cast<int>(format->get_width()) == desired_frame_width && static_cast<int>(format->get_height()) == desired_frame_height) {
				continue;
			}
		}

		// Texture didn't exist or was invalid, re-create it

		// free existing texture if needed
		if (yuv_plane_textures[i].is_valid()) {
			// Freeing a texture also invalidates its dependent uniform sets.
			FREE_RD_RID(yuv_planes_uniform_sets[i]);
			yuv_planes_uniform_sets[i] = RID();
			FREE_RD_RID(yuv_plane_textures[i]);
		}

		Ref<RDTextureFormat> new_format;
		new_format.instantiate();
		new_format->set_format(RenderingDevice::DATA_FORMAT_R8_UNORM);
		// chroma planes are half the size of the luma plane
		new_format->set_width(i == 0 || i == 3 ? frame_size.width : Math::ceil(frame_size.width / 2.0f));
		new_format->set_height(i == 0 || i == 3 ? frame_size.height : Math::ceil(frame_size.height / 2.0f));
		new_format->set_depth(1);
		new_format->set_array_layers(1);
		new_format->set_mipmaps(1);
		new_format->set_usage_bits(RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_CAN_UPDATE_BIT);

		Ref<RDTextureView> texture_view;
		texture_view.instantiate();
		yuv_plane_textures[i] = rd->texture_create(new_format, texture_view);

		if (yuv_planes_uniform_sets[i].is_valid()) {
			FREE_RD_RID(yuv_planes_uniform_sets[i]);
		}

		yuv_planes_uniform_sets[i] = _create_uniform_set(yuv_plane_textures[i], i);
	}

	return OK;
}

Error YUVGPUConverter::_ensure_output_texture() {
	_ensure_pipeline();
	RD *rd = RS::get_singleton()->get_rendering_device();

	if (out_texture->get_texture_rd_rid().is_valid()) {
		const Ref<RDTextureFormat> format = rd->texture_get_format(out_texture->get_texture_rd_rid());
		if (static_cast<int>(format->get_width()) == frame_size.width && static_cast<int>(format->get_height()) == frame_size.height) {
			return OK;
		}
	}

	if (out_texture->get_texture_rd_rid().is_valid()) {
		FREE_RD_RID(out_uniform_set);
		out_uniform_set = RID();
		RID old_rid = out_texture->get_texture_rd_rid();
		out_texture->set_texture_rd_rid(RID());
		FREE_RD_RID(old_rid);
	}

	Ref<RDTextureFormat> out_texture_format;
	out_texture_format.instantiate();
	out_texture_format->set_format(RenderingDevice::DATA_FORMAT_R8G8B8A8_UNORM);
	out_texture_format->set_width(frame_size.width);
	out_texture_format->set_height(frame_size.height);
	out_texture_format->set_depth(1);
	out_texture_format->set_array_layers(1);
	out_texture_format->set_mipmaps(1);
	// RD::TEXTURE_USAGE_CAN_UPDATE_BIT not needed since we won't update it from the CPU
	out_texture_format->set_usage_bits(RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT | RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT);

	Ref<RDTextureView> texture_view;
	texture_view.instantiate();
	out_texture->set_texture_rd_rid(rd->texture_create(out_texture_format, texture_view));
	rd->texture_clear(out_texture->get_texture_rd_rid(), Color(0, 0, 0, 0), 0, 1, 0, 1);

	if (out_uniform_set.is_valid()) {
		FREE_RD_RID(out_uniform_set);
	}
	out_uniform_set = _create_uniform_set(out_texture->get_texture_rd_rid(), 4);
	return OK;
}

RID YUVGPUConverter::_create_uniform_set(const RID &p_texture_rd_rid, int p_set_idx) {
	Ref<RDUniform> uniform;
	uniform.instantiate();
	uniform->set_binding(0);
	uniform->set_uniform_type(RD::UNIFORM_TYPE_IMAGE);
	uniform->add_id(p_texture_rd_rid);
	TypedArray<RDUniform> uniforms;
	uniforms.push_back(uniform);
	return RS::get_singleton()->get_rendering_device()->uniform_set_create(uniforms, shader, p_set_idx);
}

void YUVGPUConverter::_upload_plane_images(const Array &p_planes) {
	for (int i = 0; i < p_planes.size(); i++) {
		PackedByteArray data = p_planes[i];
		ERR_CONTINUE_MSG(data.is_empty() && i != 3, vformat("YUV plane %d was missing, cannot upload texture data.", i));
		if (data.is_empty()) {
			continue;
		}
		RS::get_singleton()->get_rendering_device()->texture_update(yuv_plane_textures[i], 0, data);
	}
}

void YUVGPUConverter::set_plane_image(int p_plane_idx, Ref<Image> p_image) {
	ERR_FAIL_INDEX((size_t)p_plane_idx, std::size(yuv_plane_images));
	if (!p_image.is_valid()) {
		yuv_plane_images[p_plane_idx] = p_image;
		return;
	}
	// Sanity checks
	int desired_frame_width = p_plane_idx == 0 || p_plane_idx == 3 ? input_frame_size.width : Math::ceil(input_frame_size.width / 2.0f);
	int desired_frame_height = p_plane_idx == 0 || p_plane_idx == 3 ? input_frame_size.height : Math::ceil(input_frame_size.height / 2.0f);
	ERR_FAIL_COND_MSG(p_image->get_width() != desired_frame_width, vformat("Wrong YUV plane width for plane %d, expected %d got %d", p_plane_idx, desired_frame_width, p_image->get_width()));
	ERR_FAIL_COND_MSG(p_image->get_height() != desired_frame_height, vformat("Wrong YUV plane height for plane %d, expected %d got %d", p_plane_idx, desired_frame_height, p_image->get_height()));
	ERR_FAIL_COND_MSG(p_image->get_format() != Image::FORMAT_R8, "Wrong image format, expected R8");
	yuv_plane_images[p_plane_idx] = p_image;
}

Vector2i YUVGPUConverter::get_frame_size() const { return input_frame_size; }

void YUVGPUConverter::set_frame_size(const Vector2i &p_frame_size) {
	ERR_FAIL_COND_MSG(p_frame_size.x == 0, "Frame size cannot be zero!");
	ERR_FAIL_COND_MSG(p_frame_size.y == 0, "Frame size cannot be zero!");
	input_frame_size = p_frame_size;

	yuv_plane_images[0].unref();
	yuv_plane_images[1].unref();
	yuv_plane_images[2].unref();
	yuv_plane_images[3].unref();
	RS::get_singleton()->call_on_render_thread(callable_mp_static(&YUVGPUConverter::_initialize_on_render_thread).bind(Ref<RefCounted>(this), p_frame_size));
}

void YUVGPUConverter::convert() {
	// Image data uses copy-on-write storage. Retain a stable snapshot even if
	// playback replaces its images or the decoder recycles the source frame.
	Array planes;
	for (const Ref<Image> &image : yuv_plane_images) {
		planes.push_back(image.is_valid() ? image->get_data() : PackedByteArray());
	}
	RS::get_singleton()->call_on_render_thread(callable_mp_static(&YUVGPUConverter::_convert_on_render_thread).bind(Ref<RefCounted>(this), input_frame_size, planes));
}

void YUVGPUConverter::_convert_internal(const Vector2i &p_size, const Array &p_planes) {
	frame_size = p_size;
	// A size change can invalidate both the plane textures and their uniform sets.
	_ensure_pipeline();
	_ensure_plane_textures();
	_ensure_output_texture();
	_upload_plane_images(p_planes);

	RD *rd = RS::get_singleton()->get_rendering_device();

	PackedByteArray alpha = p_planes[3];
	push_constant.use_alpha = alpha.is_empty() ? 0 : 1;

	PackedByteArray push_constant_data;
	// Godot 4.7's RenderingDevice strictly validates the push constant size
	// against what the compute shader declares (4 bytes here: bool use_alpha).
	// Uploading the padded 16-byte struct gets the call rejected on every
	// frame, so the YUV->RGB pipeline never executes and video never renders
	// in Forward+/Mobile on Godot 4.7+. Pass only the declared 4 bytes.
	push_constant_data.resize(4);
	memcpy(push_constant_data.ptrw(), &push_constant, 4);

	const auto compute_list = rd->compute_list_begin();
	rd->compute_list_bind_compute_pipeline(compute_list, pipeline);

	rd->compute_list_set_push_constant(compute_list, push_constant_data, push_constant_data.size());
	rd->compute_list_bind_uniform_set(compute_list, yuv_planes_uniform_sets[0], 0);
	rd->compute_list_bind_uniform_set(compute_list, yuv_planes_uniform_sets[1], 1);
	rd->compute_list_bind_uniform_set(compute_list, yuv_planes_uniform_sets[2], 2);
	rd->compute_list_bind_uniform_set(compute_list, yuv_planes_uniform_sets[3], 3);
	rd->compute_list_bind_uniform_set(compute_list, out_uniform_set, 4);

	rd->compute_list_dispatch(compute_list, Math::ceil(frame_size.x / 8.0f), Math::ceil(frame_size.y / 8.0f), 1);
	rd->compute_list_end();
}

Ref<Texture2D> YUVGPUConverter::get_output_texture() const {
	return out_texture;
}

void YUVGPUConverter::clear_output_texture() {
	RS::get_singleton()->call_on_render_thread(callable_mp_static(&YUVGPUConverter::_clear_on_render_thread).bind(Ref<RefCounted>(this)));
}

YUVGPUConverter::YUVGPUConverter() {
	out_texture.instantiate();
}
