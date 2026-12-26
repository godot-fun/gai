class_name GoalManager
extends Object

## Persistent mode: when the agent is about to stop, [AgentLoop] asks it to check the goal and carry on instead.
## The run ends once [UpdateGoalTool] marks the goal complete or blocked.

const STATUS_ACTIVE := "active"
const STATUS_COMPLETE := "complete"
const STATUS_BLOCKED := "blocked"
## Bound automatic checks even when the model keeps paraphrasing its final answer.
const NO_TOOL_REPLY_LIMIT := 3

## Identifies the check in saved sessions, so it must not change.
const CHECK_PREFIX := "# Persistent mode check"
## Only the model sees the check; the chat never shows it. The tool description holds the complete/blocked rules.
const CHECK_MESSAGE := CHECK_PREFIX + "\nAutomatic continuation, not a new user request. Keep working on the original request. Call the update_goal tool only if it is offered."


## Hidden continuation checks are user-role messages without a chat entry.
static func is_check_message(message: ChatMessage) -> bool:
	return message is UserChatMessage and (message as UserChatMessage).plain_text().begins_with(CHECK_PREFIX)


static func _static_init() -> void:
	AgentEvents.events.before_agent_start.connect(on_before_agent_start)
	AgentEvents.events.tool_execution_start.connect(on_tool_execution_start)
	pass


## A new user message starts the goal again. Persistent mode stays on after the goal ends.
static func on_before_agent_start(session_id: int, _message: String) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null and session.is_goal_mode():
		session.goal.status = STATUS_ACTIVE
		session.goal.replies_without_tools = 0
	pass


## A tool call is progress, so the count of replies without tools starts over.
static func on_tool_execution_start(session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null and session.is_goal_mode():
		session.goal.replies_without_tools = 0
	pass


## A text summary alone cannot confirm success or keep the run alive indefinitely.
## Returns true after appending a hidden check, so the loop keeps going.
static func try_continue(session: AgentSession) -> bool:
	if not session.is_goal_mode() or not session.pending_messages.is_empty():
		return false
	# Continue, or switching persistent mode on mid-run, can leave status blank until the next text reply.
	if StringUtils.is_blank(session.goal.status):
		session.goal.status = STATUS_ACTIVE
	if session.goal.status != STATUS_ACTIVE:
		return false
	session.goal.replies_without_tools += 1
	if session.goal.replies_without_tools >= NO_TOOL_REPLY_LIMIT:
		session.goal.status = STATUS_BLOCKED
		return false
	session.messages.append(ChatMessage.user(CHECK_MESSAGE))
	return true
