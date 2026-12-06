class_name LiquidFrequencySignals
extends RefCounted

## The feature frame that replaces the reference's Web Audio analysis.
##
## The reference derives everything from an FFT: bass drives the swelling and the shockwaves, mid
## drives the flow speed, treble drives the surface shimmer and the shard release, beats fire the
## impulses, and a detected drop fires the climax. An agent run has no spectrum, but it has a very
## similar shape of activity, so this class maps agent events onto the same five channels:
##
## | agent event                | channel                                                |
## |----------------------------|--------------------------------------------------------|
## | turn start                 | beat (medium)                                          |
## | sentence finished in prose | beat (soft) — the run "speaks", so the metal pulses     |
## | tool call started          | beat (hard) + bass surge + tension                     |
## | tool call finished         | beat (medium) + onset                                  |
## | streamed characters        | treble (fast) and mid (slow) — the surface shimmers     |
## | message complete           | beat (hard)                                            |
## | chat entry added           | beat (soft)                                            |
##
## Decays are per second, so a burst of events still reads as a rhythm instead of a blur.

## Impulse decay rates, in e-folds per second.
const KICK_DECAY := 5.0
const ONSET_DECAY := 6.5
const BASS_DECAY := 1.7
const TREBLE_RISE := 14.0
const TREBLE_FALL := 3.2
const MID_RISE := 5.0
const MID_FALL := 0.9
const ENERGY_RISE := 6.0
const ENERGY_FALL := 0.55
const TENSION_RISE := 0.35
const TENSION_FALL := 0.7

## Beat strengths of each event kind, in the reference's 0..1 beat-strength range.
const TURN_BEAT := 0.55
const SENTENCE_BEAT := 0.45
const TOOL_BEAT := 0.95
const TOOL_END_BEAT := 0.55
const COMPLETE_BEAT := 1.0
const ENTRY_BEAT := 0.35

## Characters per second that saturate the treble and mid channels.
const TREBLE_FULL_RATE := 260.0
const MID_FULL_RATE := 70.0
## A tool call this recent keeps the sculpture charged, which is the reference's build-up.
const TENSION_PER_TOOL := 0.18
const TENSION_STREAM := 0.02
## Keeps the smoothed energy in the range a real spectrum analysis would report.
const ENERGY_GAIN := 0.72

var bass: float = 0.0
var mid: float = 0.0
var treble: float = 0.0
var energy: float = 0.0
var kick: float = 0.0
var onset: float = 0.0
var tension: float = 0.0
var pulse: float = 0.0

## True only on the frame a beat fires; [method clear_impulses] resets it after the engine reads it.
var beat: bool = false
var beat_strength: float = 0.0
var beat_count: int = 0

var clock: float = 0.0
var stream_rate: float = 0.0
var stream_pending: int = 0

## Sentence separators of both prose styles, so a finished sentence lands as a soft beat.
const SENTENCE_MARKS: Array[String] = [".", "。", "!", "！", "?", "？", ";", "；", "\n"]


## Registers a beat. The strongest beat inside one frame wins, so a chunk burst cannot stack.
func hit_beat(strength: float) -> void:
	beat = true
	beat_strength = maxf(beat_strength, clampf(strength, 0.0, 1.5))
	beat_count += 1
	kick = maxf(kick, clampf(strength, 0.0, 1.0))
	onset = minf(1.0, onset + clampf(strength, 0.0, 1.0) * 0.55)
	pass


## A deliberate interaction pulse (double click) — not an agent event.
func pulse_at(strength: float = 1.0) -> void:
	pulse = maxf(pulse, strength)
	hit_beat(strength)
	pass


func on_turn_start() -> void:
	hit_beat(TURN_BEAT)
	pass


## Prose streaming is the run's "voice": characters raise treble and mid, sentence ends beat.
func on_stream(chunk: String) -> void:
	if chunk.is_empty():
		return
	stream_pending += chunk.length()
	for mark: String in SENTENCE_MARKS:
		if not chunk.contains(mark):
			continue
		tension = minf(1.0, tension + TENSION_STREAM)
		hit_beat(SENTENCE_BEAT)
		break
	pass


func on_message_complete() -> void:
	hit_beat(COMPLETE_BEAT)
	tension = maxf(tension, 0.25)
	pass


func on_turn_end() -> void:
	hit_beat(TOOL_END_BEAT)
	pass


func on_tool_start() -> void:
	hit_beat(TOOL_BEAT)
	bass = minf(1.0, bass + 0.55)
	tension = minf(1.0, tension + TENSION_PER_TOOL)
	pass


func on_tool_end() -> void:
	hit_beat(TOOL_END_BEAT)
	pass


func on_entry() -> void:
	hit_beat(ENTRY_BEAT)
	pass


func update(delta: float) -> void:
	clock += delta
	# Character rate over a one-second window, so the treble tracks the stream instead of chunks.
	stream_rate += (float(stream_pending) / maxf(delta, 1e-3) - stream_rate) * (1.0 - exp(-delta * 6.0))
	stream_pending = 0

	kick *= exp(-delta * KICK_DECAY)
	onset *= exp(-delta * ONSET_DECAY)
	bass *= exp(-delta * BASS_DECAY)
	pulse *= exp(-delta * KICK_DECAY)

	var treble_target := clampf(stream_rate / TREBLE_FULL_RATE, 0.0, 1.0)
	var mid_target := clampf(stream_rate / MID_FULL_RATE, 0.0, 1.0)
	treble += (treble_target - treble) * (1.0 - exp(-delta * (TREBLE_RISE if treble_target > treble else TREBLE_FALL)))
	mid += (mid_target - mid) * (1.0 - exp(-delta * (MID_RISE if mid_target > mid else MID_FALL)))

	# A tool call is this piece's kick, and a kick is loud: the raw impulse channels all peak at 1.0.
	# The reference's `f.energy` is a normalised spectrum level that sits around 0.3-0.6 during a
	# track and only reaches ~0.9 at a drop, so the channels are scaled to that range here instead of
	# being handed to the visuals at full scale.
	var activity := maxf(treble, maxf(bass * 0.8, maxf(kick * 0.85, onset * 0.6))) * ENERGY_GAIN
	energy += (activity - energy) * (1.0 - exp(-delta * (ENERGY_RISE if activity > energy else ENERGY_FALL)))

	# Tension is the reference's build-up: it only climbs while tool calls keep arriving.
	tension *= exp(-delta * TENSION_FALL)
	tension = clampf(tension + bass * delta * TENSION_RISE, 0.0, 1.0)
	pass


## Called by the engine once the frame has consumed the one-shot flags.
func clear_impulses() -> void:
	beat = false
	beat_strength = 0.0
	pass


func reset() -> void:
	bass = 0.0
	mid = 0.0
	treble = 0.0
	energy = 0.0
	kick = 0.0
	onset = 0.0
	tension = 0.0
	pulse = 0.0
	stream_rate = 0.0
	stream_pending = 0
	beat = false
	beat_strength = 0.0
	beat_count = 0
	clock = 0.0
	pass
