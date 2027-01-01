#ifndef VIDEO_DECODER_H
#define VIDEO_DECODER_H

#include <atomic>
#include <thread>
#include <condition_variable>
#include <mutex>
#include <optional>
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/image_texture.hpp>
#include <godot_cpp/classes/os.hpp>

#include <godot_cpp/godot.hpp>
#include <godot_cpp/templates/list.hpp>

using namespace godot;


String ffmpeg_get_error_message(int p_error_code);

enum class FFmpegFrameFormat {
	RGBA8,
	YUV420P,
	YUVA420P,
};

/** A snapshot of one picture. The decoder copies pixels before FFmpeg reuses its frame. */
class DecodedFrame : public RefCounted {
	double time;
	Ref<Image> image;
	Ref<Image> yuv_images[4];
	FFmpegFrameFormat format;

public:
	Ref<Image> get_image() const { return image; };

	double get_time() const;

	void set_yuv_image_plane(int p_plane_idx, Ref<Image> p_image);
	Ref<Image> get_yuv_image_plane(int p_plane_idx) const;

	DecodedFrame(double p_time, Ref<Image> p_image);

	FFmpegFrameFormat get_format() const { return format; }
	void set_format(const FFmpegFrameFormat &p_format) { format = p_format; }
};

/** Interleaved floats at the native rate. Time identifies the first retained sample frame. */
class DecodedAudioFrame : public RefCounted {
	double time;

public:
	PackedFloat32Array sample_data;
	double get_time() const;
	DecodedAudioFrame(double p_time) { time = p_time; };
};

struct SwsContext;
struct SwrContext;
struct AVStream;
struct AVIOContext;
struct AVFormatContext;
struct AVCodecContext;
struct AVCodec;
struct AVFrame;
struct AVPacket;

/**
 * Owns one file and its FFmpeg contexts. See README.md for the thread and seek model.
 * Open once before handing the decoder to playback. After the first seek, only the
 * decoder thread reads packets or flushes codecs. A cover uses a separate instance
 * and runs synchronously on its caller's worker.
 */
class VideoDecoder : public RefCounted {
public:
	enum DecoderState {
		READY,
		RUNNING,
		FAULTED,
		END_OF_STREAM
	};

private:
	FFmpegFrameFormat frame_format = FFmpegFrameFormat::RGBA8;
	Vector2i initial_size;
	// A positive limit selects cover extraction and skips audio and GPU initialization.
	int thumbnail_edge = 0;
	Vector<Ref<DecodedAudioFrame>> decoded_audio_frames;

	// The decoder owns the conversion contexts and custom I/O buffer.
	SwsContext *sws_context = nullptr;
	SwrContext *swr_context = nullptr;
	std::atomic<DecoderState> decoder_state{DecoderState::READY};
	// The format context owns both streams.
	AVStream *video_stream = nullptr;
	AVStream *audio_stream = nullptr;
	AVIOContext *io_context = nullptr;
	AVFormatContext *format_context = nullptr;
	AVCodecContext *video_codec_context = nullptr;
	AVCodecContext *audio_codec_context = nullptr;
	int audio_channels = 0;
	int audio_rate = 0;
	// Playback, decoded timestamps and seek targets share one clock in seconds.
	// Container origin in source seconds. Track bounds and seek cutoffs are relative to it.
	double timeline_start = 0.0;
	// A positive video start leaves the surface clear while earlier audio plays.
	double video_start = 0.0;
	// The picture may end before the media duration. Tail seeks still need its final frame.
	double video_end = 0.0;
	double duration = 0.0;
	// Worker-only cutoffs after a seek. Audio can continue beyond the video cutoff.
	double video_skip_until = 0.0;
	double audio_skip_until = 0.0;
	Ref<FileAccess> video_file;
	AVFrame *rgba_frame = nullptr;
	Vector<Ref<DecodedFrame>> decoded_frames;
	// Protect both decoded queues, pending_seek and abort_requested. Never hold this
	// lock while decoding, joining the worker or calling the renderer.
	mutable std::mutex queue_mutex;
	// Wake on consumption, a replacement seek or shutdown, including while parked at EOF.
	std::condition_variable wake;
	std::optional<double> pending_seek;
	bool abort_requested = false;
	std::thread worker;

	static int _read_packet_callback(void *p_opaque, uint8_t *p_buf, int p_buf_size);
	static int64_t _stream_seek_callback(void *p_opaque, int64_t p_offset, int p_whence);
	Error prepare_decoding();
	Error initialize_codecs();

	void _seek_command(double p_target_timestamp);
	void decode_loop();
	void _decode_next_frame(AVPacket *p_packet, AVFrame *p_receive_frame);
	int _send_packet(AVCodecContext *p_codec_context, AVFrame *p_receive_frame, AVPacket *p_packet);
	void _read_decoded_frames(AVFrame *p_received_frame);
	void _read_decoded_audio_frames(AVFrame *p_received_frame);

	Ref<DecodedFrame> convert_frame(double time, const AVFrame *frame);

public:
	/** Replace any outstanding target and return before the requested picture is ready. */
	void seek(double p_time);
	/** Probe the file and initialize codec metadata without starting the playback thread. */
	Error open();
	/** Open a fresh decoder in cover mode. Returns an empty reference if no picture is available. */
	Ref<Image> read_first_frame(int max_edge);
	// Both getters transfer a batch so playback can consume it outside queue_mutex.
	Vector<Ref<DecodedFrame>> get_decoded_frames();
	Vector<Ref<DecodedAudioFrame>> get_decoded_audio_frames();
	DecoderState get_decoder_state() const;
	/** Decoder-side completion only. Playback must still drain its local lists. */
	bool is_finished() const;

	double get_duration() const;
	double get_video_start() const { return video_start; }
	Vector2i get_size() const { return initial_size; }
	int get_audio_mix_rate() const;
	int get_audio_channel_count() const;
	// Select the output on the main thread before the worker starts converting pictures.
	FFmpegFrameFormat select_frame_format();

	VideoDecoder(Ref<FileAccess> p_file);
	~VideoDecoder();
};

#endif // VIDEO_DECODER_H
