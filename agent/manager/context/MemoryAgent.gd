class_name MemoryAgent
extends RefCounted

## Event-free agent loop used to maintain the app's memory. Its dedicated tool registry can only read or
## overwrite existing files in the memory index, and its internal turns stay out of chat UI.
##
## Unlike [AgentLoop], this class emits no lifecycle, streaming, or tool events and does not
## persist messages. The caller owns the temporary message array and consumes only the final
## completion; the memory files its tools rewrite are ordinary file edits.

static func run(session: AgentSession, ai_client: OpenAiClient, messages: Array[ChatMessage]) -> OpenAiCompletion:
	for _turn in range(8):
		var completion := await ai_client.async_chat_messages_stream(messages, MemoryToolRegistry.schemas, func(_chunk: String, _stream_kind: String) -> void: pass)
		if completion.has_error() or completion.tool_calls.is_empty():
			return completion

		# Preserve the full turn because some providers validate tool-result messages against it.
		messages.append(ChatMessage.assistant_tool_calls(completion.tool_calls, completion.content, completion.reasoning_content))
		for tool_call: ToolCall in completion.tool_calls:
			var tool_name := tool_call.function.name
			var tool: AgentTool = MemoryToolRegistry.tools.get(tool_name)
			var result: AgentToolResult
			if tool == null:
				result = AgentToolResult.error(StringUtils.format("unknown tool '{}'", tool_name))
			else:
				# Parse failures are returned to the model as tool errors so it can correct and retry.
				var args := tool.parse_args(tool_call.function.arguments)
				if args.has(AgentTool.ARG_PARSE_ERROR):
					result = AgentToolResult.error(str(args[AgentTool.ARG_PARSE_ERROR]))
				else:
					@warning_ignore("redundant_await")
					result = await tool.async_execute(session, args, ai_client.cancel_scope)
			messages.append(ChatMessage.tool_result(tool_call.id, result.content))

	return OpenAiCompletion.failure("memory agent max turns exceeded")
