#include "video_decoder.h"

extern "C" {
#include "libavcodec/avcodec.h"
#include "libavutil/imgutils.h"
#include "libavcodec/codec.h"
#include "libavcodec/codec_id.h"
#include "libavformat/avformat.h"
#include "libswresample/swresample.h"
#include "libswscale/swscale.h"
}
#include <cstring>
#include <iterator>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/classes/rendering_server.hpp>

// Stop reading packets when either queue fills. Pictures dominate memory usage,
// while a single second of AAC can span dozens of small packets.
static constexpr int MAX_PENDING_FRAMES = 3;
static constexpr int MAX_PENDING_AUDIO_PACKETS = 128;

// Track duration excludes any lead-in. Compare track ends on the shared timeline.
static double stream_end(const AVStream *stream, double origin) {
	if (!stream || stream->duration <= 0) {
		return 0.0;
	}
	const double base = av_q2d(stream->time_base);
	const double start = stream->start_time == AV_NOPTS_VALUE ? origin : stream->start_time * base;
	return start - origin + stream->duration * base;
}

static double frame_seconds(const AVFrame *frame, const AVStream *stream, double origin) {
	const int64_t pts = frame->best_effort_timestamp != AV_NOPTS_VALUE ? frame->best_effort_timestamp : frame->pts;
	return pts == AV_NOPTS_VALUE ? 0.0 : pts * av_q2d(stream->time_base) - origin;
}

int VideoDecoder::_read_packet_callback(void *p_opaque, uint8_t *p_buf, int p_buf_size) {
	VideoDecoder *decoder = (VideoDecoder *)p_opaque;
	uint64_t read_bytes = decoder->video_file->get_buffer(p_buf, p_buf_size);
	return read_bytes != 0 ? read_bytes : AVERROR_EOF;
}

int64_t VideoDecoder::_stream_seek_callback(void *p_opaque, int64_t p_offset, int p_whence) {
	VideoDecoder *decoder = (VideoDecoder *)p_opaque;
	switch (p_whence & ~AVSEEK_FORCE) {
		case SEEK_CUR: {
			decoder->video_file->seek(decoder->video_file->get_position() + p_offset);
		} break;
		case SEEK_SET: {
			decoder->video_file->seek(p_offset);
		} break;
		case SEEK_END: {
			decoder->video_file->seek_end(p_offset);
		} break;
		case AVSEEK_SIZE: {
			return decoder->video_file->get_length();
		} break;
		default: {
			return -1;
		} break;
	}
	return decoder->video_file->get_position();
}

// FileAccess handles both OS paths and raw PCK entries. Custom AVIO keeps reads,
// length queries and seeks on that same handle throughout the decoder lifetime.
Error VideoDecoder::prepare_decoding() {
	const int buffer_size = 32768;
	auto *buffer = static_cast<uint8_t *>(av_malloc(buffer_size));
	if (!buffer) {
		return ERR_OUT_OF_MEMORY;
	}
	io_context = avio_alloc_context(buffer, buffer_size, 0, this, _read_packet_callback, nullptr, _stream_seek_callback);
	if (!io_context) {
		av_free(buffer);
		return ERR_OUT_OF_MEMORY;
	}
	format_context = avformat_alloc_context();
	if (!format_context) {
		return ERR_OUT_OF_MEMORY;
	}
	format_context->pb = io_context;
	format_context->flags |= AVFMT_FLAG_GENPTS;
	if (avformat_open_input(&format_context, nullptr, nullptr, nullptr) < 0) {
		return ERR_CANT_OPEN;
	}
	if (avformat_find_stream_info(format_context, nullptr) < 0) {
		return ERR_FILE_CORRUPT;
	}

	const int video = av_find_best_stream(format_context, AVMEDIA_TYPE_VIDEO, -1, -1, nullptr, 0);
	if (video < 0) {
		return ERR_FILE_UNRECOGNIZED;
	}
	video_stream = format_context->streams[video];
	if (!thumbnail_edge) {
		const AVCodec *codec = nullptr;
		const int audio = av_find_best_stream(format_context, AVMEDIA_TYPE_AUDIO, -1, video, &codec, 0);
		if (audio >= 0) {
			audio_stream = format_context->streams[audio];
		}
	}
	// Subtracting each track's own start would erase intentional A/V offsets.
	if (format_context->start_time != AV_NOPTS_VALUE) {
		timeline_start = double(format_context->start_time) / AV_TIME_BASE;
	}
	if (video_stream->start_time != AV_NOPTS_VALUE) {
		video_start = video_stream->start_time * av_q2d(video_stream->time_base) - timeline_start;
	}
	video_end = stream_end(video_stream, timeline_start);
	duration = Math::max(video_end, stream_end(audio_stream, timeline_start));
	if (duration <= 0 && format_context->duration > 0) {
		duration = double(format_context->duration) / AV_TIME_BASE;
	}
	return OK;
}

FFmpegFrameFormat VideoDecoder::select_frame_format() {
	const AVCodecParameters *codec_params = video_stream->codecpar;
	const bool gpu = RenderingServer::get_singleton()->get_rendering_device();
	if (gpu && codec_params->format == AV_PIX_FMT_YUV420P) {
		frame_format = FFmpegFrameFormat::YUV420P;
	} else if (gpu && codec_params->format == AV_PIX_FMT_YUVA420P) {
		frame_format = FFmpegFrameFormat::YUVA420P;
	}
	return frame_format;
}

// A failed open leaves any allocated contexts owned by the decoder for teardown.
Error VideoDecoder::initialize_codecs() {
	auto open_codec = [](AVStream *stream, AVCodecContext *&context, int threads) -> Error {
		const AVCodec *codec = avcodec_find_decoder(stream->codecpar->codec_id);
		if (!codec) {
			return ERR_UNAVAILABLE;
		}
		context = avcodec_alloc_context3(codec);
		if (!context) {
			return ERR_OUT_OF_MEMORY;
		}
		context->pkt_timebase = stream->time_base;
		if (avcodec_parameters_to_context(context, stream->codecpar) < 0) {
			return ERR_INVALID_DATA;
		}
		context->thread_count = threads;
		return avcodec_open2(context, codec, nullptr) < 0 ? ERR_CANT_OPEN : OK;
	};

	Error error = open_codec(video_stream, video_codec_context, thumbnail_edge ? 1 : 0);
	if (error != OK || !audio_stream) {
		return error;
	}
	error = open_codec(audio_stream, audio_codec_context, 1);
	if (error != OK) {
		return error;
	}
	audio_channels = audio_codec_context->ch_layout.nb_channels;
	audio_rate = audio_codec_context->sample_rate;
	return audio_channels > 0 && audio_rate > 0 ? OK : ERR_INVALID_DATA;
}

void VideoDecoder::_seek_command(double p_target_timestamp) {
	avcodec_flush_buffers(video_codec_context);
	// Seeking inside an audio-only tail still needs the last video frame.
	const double video_target = video_end > 0 ? Math::min(p_target_timestamp, Math::max(0.0, video_end - 0.000001)) : p_target_timestamp;
	// Seeking on the video track before its first keyframe skips any audio lead-in.
	const double absolute = timeline_start + video_target;
	const bool audio_lead = audio_stream && video_target < video_start;
	const AVStream *track = audio_lead ? audio_stream : video_stream;
	const int64_t target = int64_t(Math::floor(absolute / av_q2d(track->time_base)));
	if (av_seek_frame(format_context, track->index, target, AVSEEK_FLAG_BACKWARD) < 0) {
		decoder_state = FAULTED;
		return;
	}
	if (audio_channels > 0) {
		avcodec_flush_buffers(audio_codec_context);
		swr_free(&swr_context);
	}
	audio_skip_until = p_target_timestamp;
	video_skip_until = video_target;
	decoder_state = DecoderState::READY;
}

// The worker survives EOF so replay can seek on the same file. A pending seek
// takes priority over queue backpressure and invalidates any retained packet.
void VideoDecoder::decode_loop() {
	AVPacket *packet = av_packet_alloc();
	AVFrame *frame = av_frame_alloc();
	if (!packet || !frame) {
		decoder_state = FAULTED;
	}
	while (decoder_state != FAULTED) {
		std::unique_lock<std::mutex> lock(queue_mutex);
		wake.wait(lock, [this] {
			return abort_requested || pending_seek ||
					(decoder_state != END_OF_STREAM && decoded_frames.size() < MAX_PENDING_FRAMES && decoded_audio_frames.size() < MAX_PENDING_AUDIO_PACKETS);
		});
		if (abort_requested) {
			break;
		}
		if (pending_seek) {
			const double target = *pending_seek;
			pending_seek.reset();
			decoder_state = READY;
			lock.unlock();
			av_packet_unref(packet);
			_seek_command(target);
			continue;
		}
		lock.unlock();
		_decode_next_frame(packet, frame);
	}
	av_packet_free(&packet);
	av_frame_free(&frame);
}

// If send returned EAGAIN, the packet still owns its buffer. Retry that packet
// after draining the codec before asking the demuxer for the next one.
void VideoDecoder::_decode_next_frame(AVPacket *p_packet, AVFrame *p_receive_frame) {
	int read_frame_result = 0;

	if (p_packet->buf == nullptr) {
		read_frame_result = av_read_frame(format_context, p_packet);
	}

	if (read_frame_result >= 0) {
		decoder_state = DecoderState::RUNNING;

		bool unref_packet = true;

		if ((video_stream && p_packet->stream_index == video_stream->index) || (audio_channels > 0 && p_packet->stream_index == audio_stream->index)) {
			AVCodecContext *codec_ctx = video_codec_context;
			if (audio_channels > 0 && p_packet->stream_index == audio_stream->index) {
				codec_ctx = audio_codec_context;
			}
			int send_packet_result = _send_packet(codec_ctx, p_receive_frame, p_packet);

			if (send_packet_result == -EAGAIN) {
				unref_packet = false;
			}
		}

		if (unref_packet) {
			av_packet_unref(p_packet);
		}
	} else if (read_frame_result == AVERROR_EOF) {
		// Flush delayed pictures and samples before publishing input EOF.
		_send_packet(video_codec_context, p_receive_frame, nullptr);
		if (audio_channels > 0) {
			_send_packet(audio_codec_context, p_receive_frame, nullptr);
		}
		if (decoder_state != FAULTED) {
			decoder_state = END_OF_STREAM;
		}
	} else if (read_frame_result == -EAGAIN) {
		decoder_state = DecoderState::READY;
		OS::get_singleton()->delay_usec(1000);
	} else {
		decoder_state = FAULTED;
		UtilityFunctions::print(vformat("Failed to read data into avcodec packet: %s", ffmpeg_get_error_message(read_frame_result)));
	}
}

int VideoDecoder::_send_packet(AVCodecContext *p_codec_context, AVFrame *p_receive_frame, AVPacket *p_packet) {
	ERR_FAIL_NULL_V(p_codec_context, AVERROR(EINVAL));
	const int send_packet_result = avcodec_send_packet(p_codec_context, p_packet);
	// Drain output on EAGAIN too, so retrying the retained packet can make progress.
	if (send_packet_result == 0 || send_packet_result == -EAGAIN) {
		if (p_codec_context == video_codec_context) {
			_read_decoded_frames(p_receive_frame);
		} else {
			_read_decoded_audio_frames(p_receive_frame);
		}
	} else if (p_codec_context == video_codec_context) {
		UtilityFunctions::print(vformat("Failed to send avcodec packet: %s", ffmpeg_get_error_message(send_packet_result)));
	}

	return send_packet_result;
}

void VideoDecoder::_read_decoded_frames(AVFrame *p_received_frame) {
	while (true) {
		int receive_frame_result = avcodec_receive_frame(video_codec_context, p_received_frame);

		if (receive_frame_result < 0) {
			if (receive_frame_result != -EAGAIN && receive_frame_result != AVERROR_EOF) {
				UtilityFunctions::print(vformat("Failed to receive frame from avcodec: %s", ffmpeg_get_error_message(receive_frame_result)));
			}

			break;
		}

		const double frame_time = frame_seconds(p_received_frame, video_stream, timeline_start);

		// A frame starting before the target may still be the picture visible at that time.
		const double frame_end = frame_time + p_received_frame->duration * av_q2d(video_stream->time_base);
		if (frame_time < video_skip_until && frame_end <= video_skip_until) {
			continue;
		}

		Ref<DecodedFrame> frame = convert_frame(frame_time, p_received_frame);
		if (frame.is_null()) {
			decoder_state = FAULTED;
			return;
		}
		std::lock_guard<std::mutex> lock(queue_mutex);
		if (!pending_seek) {
			decoded_frames.push_back(frame);
		}
		if (thumbnail_edge) {
			return;
		}
	}
}

// The worker copies pixels into images. Only the playback instance uploads textures.
Ref<DecodedFrame> VideoDecoder::convert_frame(double time, const AVFrame *frame) {
	int width = frame->width;
	int height = frame->height;
	if (av_image_check_size(width, height, 0, nullptr) < 0) {
		return {};
	}
	// Size the conversion target first so covers avoid a full-resolution RGBA copy.
	const int longest = Math::max(width, height);
	if (thumbnail_edge && longest > thumbnail_edge) {
		width = Math::max(1, int(av_rescale(width, thumbnail_edge, longest)));
		height = Math::max(1, int(av_rescale(height, thumbnail_edge, longest)));
	}
	if (frame_format != FFmpegFrameFormat::RGBA8) {
		const int planes = frame_format == FFmpegFrameFormat::YUV420P ? 3 : 4;
		if (frame->format != (planes == 3 ? AV_PIX_FMT_YUV420P : AV_PIX_FMT_YUVA420P)) {
			return {};
		}
		Ref<DecodedFrame> result = memnew(DecodedFrame(time, Ref<Image>()));
		result->set_format(frame_format);
		for (int i = 0; i < planes; ++i) {
			const bool chroma = i == 1 || i == 2;
			const int w = chroma ? (width + 1) / 2 : width;
			const int h = chroma ? (height + 1) / 2 : height;
			PackedByteArray data;
			if (data.resize(int64_t(w) * h) != OK) {
				return {};
			}
			av_image_copy_plane(data.ptrw(), w, frame->data[i], frame->linesize[i], w, h);
			result->set_yuv_image_plane(i, Image::create_from_data(w, h, false, Image::FORMAT_R8, data));
		}
		return result;
	}

	// FFmpeg 9 dynamic swscale handles frame format, range, size and padded strides.
	if (!sws_context) {
		sws_context = sws_alloc_context();
		rgba_frame = av_frame_alloc();
	}
	if (!sws_context || !rgba_frame) {
		return {};
	}
	av_frame_unref(rgba_frame);
	rgba_frame->format = AV_PIX_FMT_RGBA;
	rgba_frame->width = width;
	rgba_frame->height = height;
	if (sws_scale_frame(sws_context, rgba_frame, frame) < 0) {
		return {};
	}
	PackedByteArray data;
	if (data.resize(int64_t(width) * height * 4) != OK) {
		return {};
	}
	av_image_copy_plane(data.ptrw(), width * 4, rgba_frame->data[0], rgba_frame->linesize[0], width * 4, height);
	return memnew(DecodedFrame(time, Image::create_from_data(width, height, false, Image::FORMAT_RGBA8, data)));
}

void VideoDecoder::_read_decoded_audio_frames(AVFrame *p_received_frame) {

	while (true) {
		int receive_frame_result = avcodec_receive_frame(audio_codec_context, p_received_frame);

		if (receive_frame_result < 0) {
			if (receive_frame_result != -EAGAIN && receive_frame_result != AVERROR_EOF) {
				UtilityFunctions::print(vformat("Failed to receive frame from avcodec: %s", ffmpeg_get_error_message(receive_frame_result)));
			}

			break;
		}

		const double frame_time = frame_seconds(p_received_frame, audio_stream, timeline_start);

		// A seek may land inside an AAC packet. Keep the samples after the target.
		const int skip = int(Math::clamp(Math::round((audio_skip_until - frame_time) * audio_rate), 0.0, double(p_received_frame->nb_samples)));
		if (skip == p_received_frame->nb_samples) {
			continue;
		}

		// Convert to packed floats at the native sample rate, directly into Godot storage.
		if (!swr_context) {
			if (swr_alloc_set_opts2(&swr_context, &audio_codec_context->ch_layout, AV_SAMPLE_FMT_FLT, audio_rate,
					&p_received_frame->ch_layout, AVSampleFormat(p_received_frame->format), p_received_frame->sample_rate, 0, nullptr) < 0 ||
					swr_init(swr_context) < 0) {
				decoder_state = FAULTED;
				return;
			}
		}
		Ref<DecodedAudioFrame> audio_frame = memnew(DecodedAudioFrame(frame_time + double(skip) / audio_rate));
		const int capacity = swr_get_out_samples(swr_context, p_received_frame->nb_samples);
		if (capacity < 0 || audio_frame->sample_data.resize(int64_t(capacity) * audio_channels) != OK) {
			decoder_state = FAULTED;
			return;
		}
		uint8_t *output = reinterpret_cast<uint8_t *>(audio_frame->sample_data.ptrw());
		const int frames = swr_convert(swr_context, &output, capacity, p_received_frame->extended_data, p_received_frame->nb_samples);
		if (frames <= skip) {
			continue;
		}
		if (skip > 0) {
			// The cutoff counts sample frames. The packed destination contains all channels.
			const int64_t offset = int64_t(skip) * audio_channels;
			std::memmove(output, output + offset * sizeof(float), int64_t(frames - skip) * audio_channels * sizeof(float));
		}
		audio_frame->sample_data.resize(int64_t(frames - skip) * audio_channels);
		std::lock_guard<std::mutex> lock(queue_mutex);
		if (!pending_seek) {
			decoded_audio_frames.push_back(audio_frame);
		}
	}
}

void VideoDecoder::seek(double p_time) {
	// Coalesce scrub requests. Frames from an in-flight packet are discarded
	// under this same lock until the worker picks up the newest timestamp.
	std::lock_guard<std::mutex> lock(queue_mutex);
	decoded_frames.clear();
	decoded_audio_frames.clear();
	// Start the worker on first playback, after all metadata has been read.
	if (!worker.joinable()) {
		if (p_time > 0) {
			pending_seek = p_time;
		}
		worker = std::thread(&VideoDecoder::decode_loop, this);
	} else {
		pending_seek = p_time;
		wake.notify_one();
	}
}

// One-shot decoder owned by the calling worker. No playback thread, audio or GPU resources.
Ref<Image> VideoDecoder::read_first_frame(int max_edge) {
	thumbnail_edge = Math::clamp(max_edge, 1, 2048);
	if (open() != OK) {
		return {};
	}
	AVPacket *packet = av_packet_alloc();
	AVFrame *frame = av_frame_alloc();
	// Bound work for damaged streams that never yield a displayable frame.
	for (int i = 0; packet && frame && i < 512 && decoded_frames.is_empty(); ++i) {
		_decode_next_frame(packet, frame);
		if (decoder_state == END_OF_STREAM || decoder_state == FAULTED) {
			break;
		}
	}
	av_packet_free(&packet);
	av_frame_free(&frame);
	return decoded_frames.is_empty() ? Ref<Image>() : decoded_frames[0]->get_image();
}

Error VideoDecoder::open() {
	if (io_context) {
		return ERR_ALREADY_IN_USE;
	}
	Error error = prepare_decoding();
	if (error != OK) {
		return error;
	}
	error = initialize_codecs();
	if (error != OK) {
		return error;
	}
	initial_size = Vector2i(video_codec_context->width, video_codec_context->height);
	if (initial_size.x <= 0 || initial_size.y <= 0 || av_image_check_size(initial_size.x, initial_size.y, 0, nullptr) < 0) {
		return ERR_INVALID_DATA;
	}
	return OK;
}

Vector<Ref<DecodedFrame>> VideoDecoder::get_decoded_frames() {
	std::lock_guard<std::mutex> lock(queue_mutex);
	Vector<Ref<DecodedFrame>> frames = std::move(decoded_frames);
	wake.notify_one();
	return frames;
}

Vector<Ref<DecodedAudioFrame>> VideoDecoder::get_decoded_audio_frames() {
	std::lock_guard<std::mutex> lock(queue_mutex);
	Vector<Ref<DecodedAudioFrame>> frames = std::move(decoded_audio_frames);
	wake.notify_one();
	return frames;
}

VideoDecoder::DecoderState VideoDecoder::get_decoder_state() const {
	std::lock_guard<std::mutex> lock(queue_mutex);
	return pending_seek && decoder_state != FAULTED ? READY : decoder_state.load();
}

bool VideoDecoder::is_finished() const {
	std::lock_guard<std::mutex> lock(queue_mutex);
	return decoder_state == END_OF_STREAM && !pending_seek && decoded_frames.is_empty() && decoded_audio_frames.is_empty();
}

double VideoDecoder::get_duration() const {
	return duration;
}

int VideoDecoder::get_audio_mix_rate() const {
	return audio_rate;
}

int VideoDecoder::get_audio_channel_count() const {
	return audio_channels;
}

VideoDecoder::VideoDecoder(Ref<FileAccess> p_file) {
	video_file = p_file;
}

// The worker holds a raw pointer to this decoder. Join it before closing AVIO,
// even if it was asleep with full queues or waiting for a seek at EOF.
VideoDecoder::~VideoDecoder() {
	if (worker.joinable()) {
		{
			std::lock_guard<std::mutex> lock(queue_mutex);
			abort_requested = true;
		}
		wake.notify_one();
		worker.join();
	}

	if (format_context != nullptr) {
		avformat_close_input(&format_context);
	}

	if (video_codec_context != nullptr) {
		avcodec_free_context(&video_codec_context);
	}

	if (audio_codec_context != nullptr) {
		avcodec_free_context(&audio_codec_context);
	}

	sws_free_context(&sws_context);
	av_frame_free(&rgba_frame);

	swr_free(&swr_context);

	if (io_context != nullptr) {
		av_free(io_context->buffer);
		avio_context_free(&io_context);
	}
}

DecodedFrame::DecodedFrame(double p_time, Ref<Image> p_image) {
	time = p_time;
	image = p_image;
	format = FFmpegFrameFormat::RGBA8;
}

double DecodedFrame::get_time() const { return time; }


void DecodedFrame::set_yuv_image_plane(int p_plane_idx, Ref<Image> p_image) {
	ERR_FAIL_INDEX((size_t)p_plane_idx, std::size(yuv_images));
	yuv_images[p_plane_idx] = p_image;
}

Ref<Image> DecodedFrame::get_yuv_image_plane(int p_plane_idx) const {
	ERR_FAIL_INDEX_V((size_t)p_plane_idx, std::size(yuv_images), Ref<Image>());
	return yuv_images[p_plane_idx];
}

double DecodedAudioFrame::get_time() const {
	return time;
}

String ffmpeg_get_error_message(int p_error_code) {
	const uint64_t buffer_size = 256;
	Vector<char> buffer;
	buffer.resize(buffer_size);

	int str_error_code = av_strerror(p_error_code, buffer.ptrw(), buffer.size());

	if (str_error_code < 0) {
		return vformat("%d (av_strerror failed with code %d)", p_error_code, str_error_code);
	}

	return String::utf8(buffer.ptr());
}
