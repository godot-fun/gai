class_name UpdateGoalTool
extends AgentTool

## Persistent mode ends when the model marks the goal complete or blocked (see [GoalManager]).

const NAME := "update_goal"
const ARG_STATUS := "status"


func _init() -> void:
	name = NAME
	description = """
		Update the persistent-mode goal. The run keeps going until this is called.
		Set status to complete only when the latest user request is actually done and verified against the current files, command output, and results. Do not mark complete just because you are stopping.
		Set status to blocked only when the same blocker needs the user and you cannot make progress yourself. Do not use blocked because the work is hard, slow, uncertain, or would benefit from clarification.
	"""
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	return ToolParameters.Parameters.new().enum_prop(ARG_STATUS, [GoalManager.STATUS_COMPLETE, GoalManager.STATUS_BLOCKED], "complete only when the request is done and verified; blocked only when progress needs the user", true)


func async_execute(session: AgentSession, args: Dictionary[String, Variant], _cancel_scope: CancelScope) -> AgentToolResult:
	var status := str(args.get(ARG_STATUS, ""))
	if session.reasoning_effort != ModelSetting.REASONING_EFFORT_GOAL:
		return AgentToolResult.error("error: persistent mode is off")
	if status != GoalManager.STATUS_COMPLETE and status != GoalManager.STATUS_BLOCKED:
		return AgentToolResult.error("error: status must be complete or blocked")
	if StringUtils.is_not_blank(session.goal.status) and session.goal.status != GoalManager.STATUS_ACTIVE:
		return AgentToolResult.error("error: goal is not active")
	session.goal.status = status
	session.goal.empty_replies = 0
	return AgentToolResult.ok("goal " + status)
# AgentTool-Interface-Implement-End
