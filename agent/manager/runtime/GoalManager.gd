class_name GoalManager
extends Object

## Persistent mode: when the agent is about to stop, [AgentLoop] asks it to check the goal and carry on instead.
## The run ends once [UpdateGoalTool] marks the goal complete or blocked.

const STATUS_ACTIVE := "active"
const STATUS_COMPLETE := "complete"
const STATUS_BLOCKED := "blocked"
## Codex stops an active goal after this many empty replies in a row.
const EMPTY_REPLY_LIMIT := 3

## Identifies the check in saved sessions, so it must not change.
const CHECK_PREFIX := "# Persistent mode check"
## Only the model sees the check; the chat never shows it. The tool description holds the complete/blocked rules.
const CHECK_MESSAGE := CHECK_PREFIX + "\nAutomatic continuation, not a new request from the user. Keep working toward the original request. Call update_goal when it is complete or blocked."


## Hidden continuation checks are user-role messages without a chat entry.
static func is_check_message(message: ChatMessage) -> bool:
	return message is UserChatMessage and (message as UserChatMessage).plain_text().begins_with(CHECK_PREFIX)


static func _static_init() -> void:
	AgentEvents.events.before_agent_start.connect(on_before_agent_start)
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.turn_end.connect(on_turn_end)
	pass


## A new user message starts the goal again. Persistent mode stays on after the goal ends.
static func on_before_agent_start(session_id: int, _message: String) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null and session.reasoning_effort == ModelSetting.REASONING_EFFORT_GOAL:
		session.goal.status = STATUS_ACTIVE
		session.goal.empty_replies = 0
	pass


## Continue keeps an unfinished goal going. A session saved before goal status existed starts active.
static func on_agent_start(session_id: int) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null and session.reasoning_effort == ModelSetting.REASONING_EFFORT_GOAL and StringUtils.is_blank(session.goal.status):
		session.goal.status = STATUS_ACTIVE
	pass


## A finished tool turn is progress, so the empty-reply count starts over. Text turns leave the count to [method try_continue].
static func on_turn_end(session_id: int, _turn: int) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session == null or session.reasoning_effort != ModelSetting.REASONING_EFFORT_GOAL or session.messages.is_empty():
		return
	var last: ChatMessage = session.messages.back()
	if last is AssistantChatMessage and (last as AssistantChatMessage).tool_calls.is_empty():
		return
	session.goal.empty_replies = 0
	pass


## After a text reply. Three empty replies in a row block the goal, matching Codex.
## Returns true after appending a hidden check, so the loop keeps going.
static func try_continue(session: AgentSession, content: String) -> bool:
	if session.reasoning_effort != ModelSetting.REASONING_EFFORT_GOAL or not session.pending_messages.is_empty():
		return false
	# Switching persistent mode on mid-run leaves status blank until the next text reply.
	if StringUtils.is_blank(session.goal.status):
		session.goal.status = STATUS_ACTIVE
	if session.goal.status != STATUS_ACTIVE:
		return false
	if StringUtils.is_blank(content):
		session.goal.empty_replies += 1
		if session.goal.empty_replies >= EMPTY_REPLY_LIMIT:
			session.goal.status = STATUS_BLOCKED
			return false
	else:
		session.goal.empty_replies = 0
	session.messages.append(ChatMessage.user(CHECK_MESSAGE))
	return true
