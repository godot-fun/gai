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
	int thumbnail_edge = 0;
	Vector<Ref<DecodedAudioFrame>> decoded_audio_frames;

	SwsContext *sws_context = nullptr;
	SwrContext *swr_context = nullptr;
	std::atomic<DecoderState> decoder_state{DecoderState::READY};
	AVStream *video_stream = nullptr;
	AVStream *audio_stream = nullptr;
	AVIOContext *io_context = nullptr;
	AVFormatContext *format_context = nullptr;
	AVCodecContext *video_codec_context = nullptr;
	AVCodecContext *audio_codec_context = nullptr;
	int audio_channels = 0;
	int audio_rate = 0;
	// Playback, decoded timestamps and seek targets share one clock in seconds.
	double timeline_start = 0.0;
	double video_start = 0.0;
	double video_end = 0.0;
	double duration = 0.0;
	double video_skip_until = 0.0;
	double audio_skip_until = 0.0;
	Ref<FileAccess> video_file;
	AVFrame *rgba_frame = nullptr;
	Vector<Ref<DecodedFrame>> decoded_frames;
	mutable std::mutex queue_mutex;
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
	void seek(double p_time);
	Error open();
	Ref<Image> read_first_frame(int max_edge);
	Vector<Ref<DecodedFrame>> get_decoded_frames();
	Vector<Ref<DecodedAudioFrame>> get_decoded_audio_frames();
	DecoderState get_decoder_state() const;
	bool is_finished() const;

	double get_duration() const;
	double get_video_start() const { return video_start; }
	Vector2i get_size() const { return initial_size; }
	int get_audio_mix_rate() const;
	int get_audio_channel_count() const;
	FFmpegFrameFormat select_frame_format();

	VideoDecoder(Ref<FileAccess> p_file);
	~VideoDecoder();
};

#endif // VIDEO_DECODER_H
