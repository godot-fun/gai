class_name AgentEvents
extends RefCounted

## Application state notifications shared by the agent runtime, managers, and UI.
## Managers and runtime code emit completed state changes; UI code may observe them.
## UI actions must call a manager's public command method directly. Managers must not
## subscribe to UI-originated events through this event bus.
##
## Workspace root switches are framework lifecycle events, so [signal gdf.events.workspace_changed]
## carries them.

## Pi agent-core event names. Multi-session: agent/turn signals include session_id.

# prompt("...")
# ├─ before_agent_start       # user message ready, run about to start
# │   ├─ agent_start          # whole run begins
# │   │   ├─ turn_start       # one LLM round + tools
# │   │   │   ├─ message_update   (assistant streaming)
# │   │   │   ├─ message_complete (assistant response received)
# │   │   │   ├─ tool_execution_start
# │   │   │   └─ tool_execution_end
# │   │   └─ turn_end
# │   └─ agent_end            # whole run ends
# └─ after_agent_end          # wrap-up done, session idle


static var events := Events.new()


class Events:
	# ===========================================================================
	# AGENT RUNTIME EVENTS — AgentLoop -> manager/UI
	# ===========================================================================

	# Around the agent lifecycle
	## A user message is about to run. Not emitted on resume.
	signal before_agent_start(session_id: int, message: String)
	## The session is idle again. Not emitted after a manual stop.
	signal after_agent_end(session_id: int, error_message: String)

	# Agent lifecycle
	signal agent_start(session_id: int)
	signal agent_end(session_id: int, error_message: String)

	# Turn lifecycle — one LLM call + tool executions
	signal turn_start(session_id: int)
	## [param turn] is the 1-based index of the finished turn within the current run.
	signal turn_end(session_id: int, turn: int)

	# Message lifecycle
	signal message_update(session_id: int, chunk: String, stream_kind: String)
	signal message_complete(session_id: int, usage: OpenAiUsage)

	# Tool execution lifecycle
	signal tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant])
	signal tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult)

	# ===========================================================================
	# APPLICATION STATE NOTIFICATIONS — manager/common -> UI
	# ===========================================================================

	# UI lifecycle
	## Theme UI. Prepared is emitted after the derived palette and internal caches are ready.
	signal theme_changing
	signal theme_change_ready
	signal theme_changed

	signal theme_color_changing
	## Prepared is emitted after accent-derived colors and internal caches are ready.
	signal theme_color_change_ready
	signal theme_color_changed

	## User interface scale preset changed. Prepared is emitted after shared typography, spacing,
	## control-size tokens and caches are ready.
	signal ui_scale_changing(scale: float)
	signal ui_scale_change_ready(scale: float)
	signal ui_scale_changed(scale: float)

	## I18n locale. Prepared is emitted after the translation server and persisted locale are updated.
	signal locale_changing(locale: String)
	signal locale_change_ready(locale: String)
	signal locale_changed

	## Emitted whenever the root window or a focused CommonWindow receives the ui_cancel action.
	signal ui_cancel

	# Session management
	signal session_added(session_id: int, title: String)
	signal session_removed(session_id: int)
	signal session_selected(session_id: int, previous_session_id: int)
	signal session_title_changed(session_id: int, title: String)
	## Runtime-only unread flag changed (see [method AgentSessionManager.set_unread]).
	signal session_unread_changed(session_id: int, unread: bool)

	# Session run control
	signal session_stop(session_id: int, error_message: String)
	## Context compaction lifecycle. A manual trigger reads the outcome of its own request instead.
	signal compaction_start(session_id: int)
	signal compaction_end(session_id: int, success: bool)

	# Pending message queue
	## Pending user messages changed for one session.
	signal session_queue_changed(session_id: int)

	# Chat entries
	signal chat_entry_add(session_id: int, entry: ChatEntry)
	signal chat_entry_update(session_id: int, entry: ChatEntry, stream_kind: String)
	## A chat entry was deleted. When delete_from_here is true, the selected entry and every
	## entry after it were removed; otherwise only the selected entry was removed.
	signal chat_entry_delete(session_id: int, entry_idx: int, delete_from_here: bool)

	# ===========================================================================
	# LOCAL SERVICES — manager -> UI
	# ===========================================================================

	## Local TypeScript service started and is ready to accept requests.
	signal web_server_started
	## MCP tool discovery completed and the aggregate tool registry should refresh.
	signal mcp_tools_changed

	# ===========================================================================
	# SETTINGS — common -> UI
	# ===========================================================================

	## Markdown bubble rendering switched (see [method AgentSetting.set_markdown_enabled]).
	signal markdown_changed(enabled: bool)
	## Proxy address changed (see [method NetworkSetting.save_proxy_address]).
	signal proxy_address_changed
	## API model profiles, active model, or default reasoning effort changed.
	signal model_settings_changed

	# ---------------------------------------------------------------------------

	## Chat-search shortcut changed (see [method ShortcutSetting.set_search_shortcut]).
	signal search_shortcut_changed
	## Previous user-message shortcut changed (see [method ShortcutSetting.set_prev_user_message_shortcut]).
	signal prev_user_message_shortcut_changed
	## Next user-message shortcut changed (see [method ShortcutSetting.set_next_user_message_shortcut]).
	signal next_user_message_shortcut_changed
	## Previous agent-reply shortcut changed (see [method ShortcutSetting.set_prev_reply_shortcut]).
	signal prev_reply_shortcut_changed
	## Next agent-reply shortcut changed (see [method ShortcutSetting.set_next_reply_shortcut]).
	signal next_reply_shortcut_changed
	## Sense push-to-talk shortcut changed (see [method ShortcutSetting.set_sense_shortcut]).
	signal sense_shortcut_changed

	# ===========================================================================
	# UI-ONLY COORDINATION — UI -> UI; managers must never subscribe below
	# ===========================================================================

	## Emitted after ChatBubbleFlusher applies a pending batch (every ~100 ms while streaming).
	signal chat_bubble_flushed
	## Middle-button chat-history auto-scroll interaction started.
	signal middle_scroll_started
	## Middle-button chat-history auto-scroll interaction ended.
	signal middle_scroll_ended(at_bottom: bool)

	# Chat navigation and input
	## A search result requests that the chat history reveal a specific persisted entry.
	signal chat_search_result_selected(session_id: int, entry_index: int)
	## A bubble handed its body back to the chat input (delete / revert) for re-editing.
	signal chat_input_prefill(text: String)
	## Floating chat input height changed; chat history uses it to keep the latest reply unobscured.
	signal chat_input_height_changed(height: float)

	# Sidebar session row actions (SessionRow -> AgentSessionSidebar)
	## User clicked a session row title (select or start rename when already active).
	signal session_select_pressed(session_id: int)
	## User clicked the session row delete button.
	signal session_delete_pressed(session_id: int)
	## The engine ended a row's drag (dropped anywhere or cancelled) — [SessionRowDrag] cancels it.
	signal session_drag_ended(session_id: int)

	# ===========================================================================
	# EDITOR EVENTS
	# ===========================================================================

	## Workspace editor selected a file for display.
	signal editor_file_selected(path: String)
	## Workspace editor created a file.
	signal editor_file_created(path: String)
	## Workspace editor deleted a file.
	signal editor_file_deleted(path: String)
	## Workspace editor directory contents changed.
	signal editor_directory_changed(parent_path: String)

	pass
