class_name AgentNotification
extends RefCounted

## Desktop notifications for agent runs — a toast pops up in the bottom-right corner of the active
## screen, plus an optional sound clip. Both are toggled in [AgentSettingWindow] and persisted
## through [AgentNotifySetting].


## Fade of the notification sound when it starts and when its configured duration elapses.
const START_FADE_SECONDS := 0.3
const STOP_FADE_SECONDS := 0.5

## Seconds of playback the queued runs still owe the playlist, summed over every run that asked
## for a sound. See [method play_sound_notifications].
var remaining_seconds := 0.0


func setup() -> void:
	# after_agent_end follows wrap-up, so the error bubble is already in the chat and a manual stop never arrives here.
	AgentEvents.events.after_agent_end.connect(on_after_agent_end)
	# The playlist is polled once per second instead of one delayed stop per run — see
	# [method check_sound_notifications].
	SchedulerBus.schedule_at_fixed_rate(check_sound_notifications, TimeUtils.MILLIS_PER_SECOND, "agent_notification_sound")
	pass


## Desktop toast when a run ends, always in the bottom-right corner of the active screen.
func on_after_agent_end(session_id: int, _error_message: String) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	# Git and asset diffs land after the reply during wrap-up, so the outcome is the newest error or agent entry.
	var entry := find_outcome_entry(session)
	if entry == null:
		return
	if AgentSetting.get_notification_window():
		var accent := Colors.error if entry.kind == ChatEntry.KIND_ERROR else Colors.success
		DesktopToast.show_toast(entry.title, entry.body, accent)
	if AgentSetting.get_notification_sound():
		play_sound_notifications()
	pass


func find_outcome_entry(session: AgentSession) -> ChatEntry:
	for index in range(session.chat_entries.size() - 1, -1, -1):
		var entry: ChatEntry = session.chat_entries[index]
		if entry.kind == ChatEntry.KIND_ERROR or entry.kind == ChatEntry.KIND_AGENT:
			return entry
	return null


## Play the configured folder as one continuous playlist, silenced once every run that asked for a
## sound got its seconds. A playlist that is still running keeps going and a paused one is resumed,
## so a second run does not restart the same beep — only a different folder starts a fresh playlist.
func play_sound_notifications() -> void:
	var audios := ResourceHelper.get_all_audio_files(AgentSetting.get_notification_sound_folder())
	if audios.is_empty():
		return
	audios.shuffle()
	var volume_linear := AgentSetting.get_notification_sound_volume_linear()
	if has_playlist(audios):
		Audio.resume_musics(START_FADE_SECONDS, volume_linear)
	else:
		Audio.play_musics(audios, volume_linear, START_FADE_SECONDS)
	# The countdown is shared: a run landing while the sound still plays adds its seconds to the
	# remaining ones, so the clip an earlier run asked for is never cut short by a later run.
	remaining_seconds = maxf(remaining_seconds, 0.0) + AgentSetting.get_notification_sound_seconds()
	pass


## Once-per-second tick of the shared countdown above. The pause is asked for again on every tick
## after the countdown runs out instead of once, because a track starting in between cancels the
## fade and would otherwise leave the playlist playing forever. Pausing an already paused playlist
## is a no-op, so the extra ticks cost nothing.
func check_sound_notifications() -> void:
	if remaining_seconds > 0:
		remaining_seconds -= 1
		if remaining_seconds > 0:
			return
	stop_sound_notifications()
	pass


## True while the music player already runs (or holds) exactly these clips. The playlist rotates as
## it plays, so the order is ignored.
func has_playlist(clips: Array[String]) -> bool:
	if not Audio.is_playing_music() and not Audio.is_music_paused():
		return false
	var loaded := Audio.musics.duplicate()
	var requested := clips.duplicate()
	loaded.sort()
	requested.sort()
	return loaded == requested


## Fade the music out and pause it, so the next run picks the sound up where this one left it.
func stop_sound_notifications() -> void:
	Audio.pause_musics(STOP_FADE_SECONDS)
	pass
