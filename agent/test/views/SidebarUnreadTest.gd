extends RefCounted

## The sidebar marks a finished session unread unless the user could see the result.
##
## Headless has no foreground window, which is exactly the background case: the open chat keeps
## its unread flag until the window comes back to the front.


func row_finished_in_background_stays_unread_test() -> void:
	var saved_indexes := AgentSessionManager.session_indexes
	var saved_active := AgentSessionManager.active_session_id
	var saved_dir := AgentSessionScope.resolved_dir
	AgentSessionScope.resolved_dir = "user://sidebar_unread"
	DirAccess.make_dir_recursive_absolute(AgentSessionScope.resolved_dir)
	AgentSessionManager.session_indexes = AgentSessionIndexes.new()
	var entry := AgentSessionIndexes.SessionIndex.new()
	entry.id = 401
	AgentSessionManager.session_indexes.indexes.append(entry)
	AgentSessionManager.active_session_id = 401

	var host := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	var sidebar := AgentSessionSidebar.new()
	var row := SessionRow.new()
	row.build(401, "chat")
	host.add_child(row)
	sidebar.session_rows[401] = row
	# [method AgentSessionSidebar.setup] wires this in the app; the bare sidebar needs it by hand.
	AgentEvents.events.session_unread_changed.connect(sidebar.on_session_unread_changed)

	sidebar.mark_session_finished(401, false)
	assert(AgentSessionManager.is_unread(401))
	assert(row.unread and row.run_fx.visible and not row.run_fx.is_processing())
	row.set_running(true)
	row.run_fx._process(SessionRowRunFx.OPEN_SECONDS)
	assert(not row.unread and row.run_fx.water == Vector2.ONE)
	# The flag is cleared while the window is in front; the row follows.
	sidebar.mark_session_finished(401, true)
	assert(not AgentSessionManager.is_unread(401))
	assert(not row.unread and row.run_fx.water == Vector2.ONE)
	row.run_fx._process(SessionRowRunFx.CLEAR_SECONDS)
	assert(not row.run_fx.visible and not row.run_fx.is_processing())
	# A background finish on the open chat, then the user comes back to the window.
	sidebar.mark_session_finished(401, false)
	assert(AgentSessionManager.is_unread(401))
	sidebar.on_window_focus_entered()
	assert(not AgentSessionManager.is_unread(401) and not row.unread)
	row.run_fx._process(SessionRowRunFx.CLEAR_SECONDS)
	assert(not row.run_fx.visible and not row.run_fx.is_processing())

	AgentEvents.events.session_unread_changed.disconnect(sidebar.on_session_unread_changed)
	# The open chat lives on the index object, so the index has to go back first.
	AgentSessionManager.session_indexes = saved_indexes
	AgentSessionManager.active_session_id = saved_active
	AgentSessionScope.resolved_dir = saved_dir
	sidebar.free()
	host.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	pass
