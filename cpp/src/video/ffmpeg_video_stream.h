#ifndef FFMPEG_VIDEO_STREAM_H
#define FFMPEG_VIDEO_STREAM_H

#include "video_decoder.h"

// Headers for building as GDExtension plug-in.
#include <godot_cpp/classes/texture2drd.hpp>
#include <godot_cpp/classes/video_stream.hpp>
#include <godot_cpp/classes/video_stream_playback.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/templates/list.hpp>
#include <godot_cpp/templates/vector.hpp>

using namespace godot;

/**
 * Converts CPU-decoded 4:2:0 planes on the rendering thread. Keep the descriptor
 * sets and PushConstant layout in sync with yuv_to_rgb.glsl.
 */
class YUVGPUConverter : public RefCounted {
	// Playback-thread inputs. Render commands receive snapshots, never these fields.
	Ref<Image> yuv_plane_images[4];
	Vector2i input_frame_size;
	// Stable wrapper, instantiated before any commands are submitted.
	Ref<Texture2DRD> out_texture;
	// GPU state below is only accessed on the render thread.
	RID shader;
	RID yuv_plane_textures[4];
	RID yuv_planes_uniform_sets[4];
	RID pipeline;
	RID out_uniform_set;
	Vector2i frame_size;

	struct PushConstant {
		uint32_t use_alpha;
	} push_constant = {};
	static_assert(sizeof(PushConstant) == sizeof(uint32_t), "YUV shader push constant must match its single GLSL bool.");

private:
	void _ensure_pipeline();
	Error _ensure_plane_textures();
	Error _ensure_output_texture();
	RID _create_uniform_set(const RID &p_texture_rd_rid, int p_set_idx);
	void _upload_plane_images(const Array &p_planes);
	void _clear_texture_internal();
	void _convert_internal(const Vector2i &p_size, const Array &p_planes);
	// Bind as RefCounted: this private helper is not a registered Godot class.
	static void _initialize_on_render_thread(Ref<RefCounted> p_converter, Vector2i p_size);
	static void _convert_on_render_thread(Ref<RefCounted> p_converter, Vector2i p_size, Array p_planes);
	static void _clear_on_render_thread(Ref<RefCounted> p_converter);
	static void _free_on_render_thread(Array p_rids, Ref<Texture2DRD> p_texture);

public:
	// Called from playback's owning thread, not concurrently by multiple producers.
	void set_plane_image(int p_plane_idx, Ref<Image> p_image);
	Vector2i get_frame_size() const;
	void set_frame_size(const Vector2i &p_frame_size);
	void convert();
	Ref<Texture2D> get_output_texture() const;
	void clear_output_texture();

	YUVGPUConverter();
	~YUVGPUConverter();
};

/**
 * One player's clock, output texture and pending audio/video batches.
 * Godot advances this object on the main thread. The decoder can continue
 * filling its own queues while the player consumes the current batch.
 */
class FFmpegVideoStreamPlayback : public VideoStreamPlayback {
	GDCLASS(FFmpegVideoStreamPlayback, VideoStreamPlayback);

	double playback_position = 0.0f;

	Ref<VideoDecoder> decoder;
	List<Ref<DecodedFrame>> available_frames;
	List<Ref<DecodedAudioFrame>> available_audio_frames;
	// Frames already accepted from the front audio packet, independent of channel count.
	int audio_offset = 0;
	Ref<ImageTexture> texture;
	bool paused = false;
	bool playing = false;
	// Allows a paused seek to present one picture without advancing the playback clock.
	bool waiting_for_frame = false;

	Ref<YUVGPUConverter> yuv_converter;

protected:
	void clear();
	void present_frame(const Ref<DecodedFrame> &frame);
	void poll_paused_seek();
	void set_seek_polling(bool enabled);
	static void _bind_methods() {}; // Required by GDExtension, do not remove

public:
	void load(const Ref<VideoDecoder> &p_decoder);

	bool _is_paused() const override;
	void _update(double p_delta) override;
	bool _is_playing() const override;
	void _set_paused(bool p_paused) override;
	void _play() override;
	void _stop() override;
	void _seek(double p_time) override;
	double _get_length() const override;
	Ref<Texture2D> _get_texture() const override;
	double _get_playback_position() const override;
	int32_t _get_mix_rate() const override;
	int32_t _get_channels() const override;
};

/**
 * Shareable Godot resource. A prepared decoder transfers to one playback instance.
 * Each additional player opens a new decoder so its seek position remains independent.
 */
class FFmpegVideoStream : public VideoStream {
	GDCLASS(FFmpegVideoStream, VideoStream);

	// A prepared decoder belongs to the first player only. Other players open their own.
	Ref<VideoDecoder> prepared;
	// The inherited file property can change between preparation and player assignment.
	String prepared_path;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("prepare"), &FFmpegVideoStream::prepare);
		ClassDB::bind_method(D_METHOD("get_first_frame", "max_edge"), &FFmpegVideoStream::get_first_frame);
	}

public:
	/** Decode a cover on a separate file handle without consuming the prepared stream. */
	Ref<Image> get_first_frame(int max_edge) {
		Ref<FileAccess> file = FileAccess::open(get_file(), FileAccess::READ);
		if (file.is_null()) {
			return {};
		}
		Ref<VideoDecoder> decoder = memnew(VideoDecoder(file));
		return decoder->read_first_frame(max_edge);
	}

	/** Run before publishing this resource to the UI. Do not change file during preparation. */
	Error prepare() {
		prepared.unref();
		prepared_path = get_file();
		Ref<FileAccess> file = FileAccess::open(prepared_path, FileAccess::READ);
		if (file.is_null()) {
			return ERR_CANT_OPEN;
		}
		Ref<VideoDecoder> decoder = memnew(VideoDecoder(file));
		const Error error = decoder->open();
		if (error == OK) {
			prepared = decoder;
		}
		return error;
	}

	// Direct native callers can skip prepare(), but then opening blocks the assigning thread.
	Ref<VideoStreamPlayback> _instantiate_playback() override {
		if ((prepared.is_null() || prepared_path != get_file()) && prepare() != OK) {
			return {};
		}
		Ref<FFmpegVideoStreamPlayback> pb;
		pb.instantiate();
		pb->load(prepared);
		prepared.unref();
		return pb;
	}
};

#endif // FFMPEG_VIDEO_STREAM_H
