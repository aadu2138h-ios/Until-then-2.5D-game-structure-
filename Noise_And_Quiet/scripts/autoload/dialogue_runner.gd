extends Node

## Chapter JSON loader and async cutscene/dialogue action sequencer.

signal dialogue_started(event_id: String)
signal dialogue_finished(event_id: String)
signal line_requested(line_data: Dictionary)
signal choice_requested(options: Array)
signal dialogue_hidden()
signal flyer_requested(flyer_data: Dictionary)
signal camera_focus_requested(target_x: float, zoom_val: float, duration: float)
signal camera_reset_requested(duration: float)
signal screen_shake_requested(strength: float, duration: float)
signal custom_action_triggered(action_name: String, payload: Dictionary)

signal _line_advanced()
signal _choice_picked(index: int)
signal _flyer_closed()

var is_active: bool = false
var current_event_id: String = ""
var current_chapter_path: String = ""

var _chapter_cache: Dictionary = {}
var _execution_id: int = 0
var _waiting_for_line: bool = false
var _waiting_for_choice: bool = false
var _waiting_for_flyer: bool = false
var _last_choice_index: int = 0
var _active_choice_options: Array = []


func load_chapter(file_path: String, force_reload: bool = false) -> Dictionary:
	if file_path.is_empty():
		return {}
	if not force_reload and _chapter_cache.has(file_path):
		return _chapter_cache[file_path]

	if not FileAccess.file_exists(file_path):
		push_error("DialogueRunner: Chapter JSON not found: %s" % file_path)
		return {}

	var raw_text: String = FileAccess.get_file_as_string(file_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("DialogueRunner: Failed to parse JSON dictionary in %s" % file_path)
		return {}

	var root: Dictionary = parsed
	var events: Dictionary = {}
	if root.has("events") and root["events"] is Dictionary:
		events = root["events"]
	else:
		events = root

	_chapter_cache[file_path] = events
	current_chapter_path = file_path
	return events


func has_event(file_path: String, event_id: String) -> bool:
	var events := load_chapter(file_path)
	return events.has(event_id)


func start_event(file_path: String, event_id: String) -> void:
	if is_active:
		push_warning("DialogueRunner: Already running event '%s'; ignoring '%s'." % [current_event_id, event_id])
		return

	var target_file: String = file_path if not file_path.is_empty() else current_chapter_path
	var events := load_chapter(target_file)
	if not events.has(event_id):
		push_error("DialogueRunner: Event '%s' not found in %s" % [event_id, target_file])
		return

	var raw_actions: Variant = events[event_id]
	var actions: Array = []
	if raw_actions is Array:
		actions = raw_actions
	elif raw_actions is Dictionary and raw_actions.has("actions") and raw_actions["actions"] is Array:
		actions = raw_actions["actions"]
	else:
		push_error("DialogueRunner: Event '%s' has invalid action list." % event_id)
		return

	current_chapter_path = target_file
	await _run_sequence(actions, event_id)


func start_actions(actions: Array, event_id: String = "inline") -> void:
	if is_active:
		return
	await _run_sequence(actions, event_id)


func stop_dialogue() -> void:
	_execution_id += 1
	_waiting_for_line = false
	_waiting_for_choice = false
	_waiting_for_flyer = false
	is_active = false
	current_event_id = ""
	dialogue_hidden.emit()


func advance_line() -> void:
	if _waiting_for_line:
		_waiting_for_line = false
		_line_advanced.emit()


func choose_option(index: int) -> void:
	if _waiting_for_choice:
		_last_choice_index = index
		_waiting_for_choice = false
		_choice_picked.emit(index)


func close_flyer() -> void:
	if _waiting_for_flyer:
		_waiting_for_flyer = false
		_flyer_closed.emit()


func _run_sequence(actions: Array, event_id: String) -> void:
	_execution_id += 1
	var my_exec_id: int = _execution_id
	is_active = true
	current_event_id = event_id
	dialogue_started.emit(event_id)

	await _execute_action_list(actions, my_exec_id)

	if my_exec_id != _execution_id:
		return

	is_active = false
	var finished_id: String = current_event_id
	current_event_id = ""
	dialogue_hidden.emit()
	dialogue_finished.emit(finished_id)


func _execute_action_list(actions: Array, exec_id: int) -> bool:
	for step_var in actions:
		if exec_id != _execution_id:
			return false
		if not (step_var is Dictionary):
			continue
		var step: Dictionary = step_var
		var should_continue: bool = await _execute_step(step, exec_id)
		if not should_continue or exec_id != _execution_id:
			return false
	return true


func _execute_step(step: Dictionary, exec_id: int) -> bool:
	if step.has("condition") and not evaluate_condition(step["condition"]):
		return true

	var act_type: String = str(step.get("type", step.get("action", ""))).strip_edges().to_lower()
	match act_type:
		"say":
			var speaker: String = str(step.get("speaker", ""))
			var line_data: Dictionary = {
				"speaker": speaker,
				"text": str(step.get("text", "")),
				"portrait": str(step.get("portrait", step.get("portrait_id", _infer_portrait(speaker)))),
				"mood": step.get("mood", step.get("frame", step.get("expression", 0))),
				"style": str(step.get("style", "internal" if bool(step.get("thought", false)) else "normal")),
				"voice": str(step.get("voice", speaker))
			}
			_waiting_for_line = true
			line_requested.emit(line_data)
			if _waiting_for_line:
				await _line_advanced
			return exec_id == _execution_id

		"choice":
			var raw_opts: Variant = step.get("options", step.get("choices", []))
			if not (raw_opts is Array):
				return true
			var valid_opts: Array = []
			for opt_var in raw_opts:
				if opt_var is Dictionary and _is_choice_option_visible(opt_var):
					valid_opts.append(opt_var)
			if valid_opts.is_empty():
				return true

			_active_choice_options = valid_opts
			_last_choice_index = 0
			_waiting_for_choice = true
			choice_requested.emit(valid_opts)
			var picked_idx: int = _last_choice_index
			if _waiting_for_choice:
				picked_idx = await _choice_picked
			if exec_id != _execution_id:
				return false

			if picked_idx < 0 or picked_idx >= valid_opts.size():
				picked_idx = 0
			var chosen: Dictionary = valid_opts[picked_idx]

			# Apply optional flags attached to the chosen option
			if chosen.has("set_flag") and chosen["set_flag"] is Dictionary:
				for k in (chosen["set_flag"] as Dictionary).keys():
					GameState.set_flag(str(k), chosen["set_flag"][k])
			elif chosen.has("set_flag") and chosen["set_flag"] is String:
				GameState.set_flag(str(chosen["set_flag"]), true)
			if chosen.has("flag"):
				GameState.set_flag(str(chosen["flag"]), chosen.get("value", true))
			if chosen.has("flags") and chosen["flags"] is Dictionary:
				for k in (chosen["flags"] as Dictionary).keys():
					GameState.set_flag(str(k), chosen["flags"][k])
			if chosen.has("add_relationship"):
				var rel_key: String = str(chosen.get("relationship_key", "manali_relationship"))
				var cur_rel: int = int(GameState.get_flag(rel_key, 0))
				GameState.set_flag(rel_key, cur_rel + int(chosen["add_relationship"]))

			# Run nested actions or jump to event
			var next_actions: Variant = chosen.get("actions", chosen.get("next", null))
			if next_actions is Array:
				return await _execute_action_list(next_actions, exec_id)
			elif chosen.has("goto"):
				var goto_id: String = str(chosen["goto"])
				var events := load_chapter(current_chapter_path)
				if events.has(goto_id) and events[goto_id] is Array:
					return await _execute_action_list(events[goto_id], exec_id)
			return true

		"wait":
			var dur: float = maxf(0.01, float(step.get("duration", step.get("seconds", 0.5))))
			if bool(step.get("hide_box", false)):
				dialogue_hidden.emit()
			await get_tree().create_timer(dur).timeout
			return exec_id == _execution_id

		"hide_dialogue", "hide_box":
			dialogue_hidden.emit()
			return true

		"walk_to":
			var node_name: String = str(step.get("node_name", step.get("node", step.get("target", "Player"))))
			var target_x: float = float(step.get("target_x", step.get("x", 0.0)))
			var should_wait: bool = bool(step.get("wait", true))
			var actor := resolve_scene_node(node_name)
			if actor:
				var is_3d: bool = actor is Node3D
				var speed: float = float(step.get("speed", 3.2 if is_3d else 175.0))
				if is_3d and actor.has_method("walk_to_pos") and (step.has("target_z") or step.has("z")):
					var tz: float = float(step.get("target_z", step.get("z", (actor as Node3D).position.z)))
					var ty: float = float(step.get("target_y", step.get("y", (actor as Node3D).position.y)))
					if should_wait:
						await actor.walk_to_pos(Vector3(target_x, ty, tz), speed)
					else:
						actor.walk_to_pos(Vector3(target_x, ty, tz), speed)
				elif actor.has_method("walk_to_x"):
					if should_wait:
						await actor.walk_to_x(target_x, speed)
					else:
						actor.walk_to_x(target_x, speed)
				else:
					var cur_x: float = (actor as Node3D).position.x if is_3d else (actor as Node2D).position.x
					var dist: float = absf(target_x - cur_x)
					var dur: float = maxf(0.05, dist / maxf(0.5 if is_3d else 10.0, speed))
					var tw := actor.create_tween()
					tw.tween_property(actor, "position:x", target_x, dur)
					if should_wait:
						await tw.finished
			return exec_id == _execution_id

		"face_dir":
			var node_name: String = str(step.get("node_name", step.get("node", step.get("target", "Player"))))
			var dir_val: int = _parse_dir(step.get("dir", step.get("facing", 1)))
			var actor := resolve_scene_node(node_name)
			if actor:
				if actor.has_method("set_facing"):
					actor.set_facing(dir_val)
				else:
					var spr3 := actor.find_child("AnimatedSprite3D", true, false) as AnimatedSprite3D
					if spr3:
						spr3.flip_h = (dir_val < 0)
					else:
						var spr2 := actor.find_child("AnimatedSprite2D", true, false) as AnimatedSprite2D
						if spr2:
							spr2.flip_h = (dir_val < 0)
			return true

		"play_anim":
			var node_name: String = str(step.get("node_name", step.get("node", step.get("target", "Player"))))
			var anim_name: String = str(step.get("anim_name", step.get("anim", "idle")))
			var actor := resolve_scene_node(node_name)
			if actor:
				if actor.has_method("play_anim"):
					actor.play_anim(anim_name)
				else:
					var spr3 := actor.find_child("AnimatedSprite3D", true, false) as AnimatedSprite3D
					if spr3 and spr3.sprite_frames and spr3.sprite_frames.has_animation(anim_name):
						spr3.play(anim_name)
					else:
						var spr2 := actor.find_child("AnimatedSprite2D", true, false) as AnimatedSprite2D
						if spr2 and spr2.sprite_frames and spr2.sprite_frames.has_animation(anim_name):
							spr2.play(anim_name)
			return true

		"vanish":
			var node_name: String = str(step.get("node_name", step.get("node", "")))
			var should_wait: bool = bool(step.get("wait", true))
			var actor := resolve_scene_node(node_name)
			if actor:
				if actor.has_method("vanish"):
					if should_wait:
						await actor.vanish()
					else:
						actor.vanish()
				elif actor is Node3D or actor is CanvasItem:
					actor.visible = false
			return exec_id == _execution_id

		"camera_zoom":
			var target_x: float = float(step.get("target_x", step.get("x", 0.0)))
			var zoom_val: float = float(step.get("zoom_val", step.get("zoom", 1.25)))
			var dur: float = float(step.get("duration", 0.7))
			var should_wait: bool = bool(step.get("wait", false))
			var cam := get_tree().get_first_node_in_group("cinematic_camera")
			var focus_pos: Vector3 = Vector3(target_x, float(step.get("target_y", step.get("y", 0.0))), float(step.get("target_z", step.get("z", 0.0))))
			if step.has("node_name"):
				var focus_node := resolve_scene_node(str(step["node_name"]))
				if focus_node is Node3D:
					focus_pos = (focus_node as Node3D).global_position
					target_x = focus_pos.x
				elif focus_node is Node2D:
					target_x = (focus_node as Node2D).global_position.x
			camera_focus_requested.emit(target_x, zoom_val, dur)
			if cam is Camera3D and cam.has_method("focus_on"):
				var target_fov: float = 20.0
				if step.has("fov"):
					target_fov = float(step["fov"])
				elif zoom_val > 3.0:
					target_fov = zoom_val
				else:
					var base_f: float = float(cam.base_fov) if "base_fov" in cam else 26.0
					target_fov = clampf(base_f / maxf(0.5, zoom_val), 12.0, 45.0)
				cam.focus_on(focus_pos, target_fov, dur)
			elif cam and cam.has_method("focus_on"):
				cam.focus_on(target_x, Vector2(zoom_val, zoom_val), dur)
			if should_wait and dur > 0.0:
				await get_tree().create_timer(dur).timeout
			return exec_id == _execution_id

		"camera_reset":
			var dur: float = float(step.get("duration", 0.6))
			var should_wait: bool = bool(step.get("wait", false))
			camera_reset_requested.emit(dur)
			var cam := get_tree().get_first_node_in_group("cinematic_camera")
			if cam:
				if cam.has_method("reset_focus"):
					cam.reset_focus(dur)
				elif cam.has_method("reset_camera"):
					cam.reset_camera(dur)
			if should_wait and dur > 0.0:
				await get_tree().create_timer(dur).timeout
			return exec_id == _execution_id

		"screen_shake":
			var strength: float = float(step.get("strength", 6.0))
			var dur: float = float(step.get("duration", 0.35))
			var should_wait: bool = bool(step.get("wait", false))
			screen_shake_requested.emit(strength, dur)
			var cam := get_tree().get_first_node_in_group("cinematic_camera")
			if cam and cam.has_method("shake"):
				var adj_strength: float = strength
				if cam is Camera3D and adj_strength > 1.0:
					adj_strength = clampf(adj_strength * 0.022, 0.04, 0.35)
				cam.shake(adj_strength, dur)
			if should_wait and dur > 0.0:
				await get_tree().create_timer(dur).timeout
			return exec_id == _execution_id

		"set_anxiety":
			if step.has("value"):
				var lock_zero: bool = bool(step.get("lock_zero", false))
				GameState.set_anxiety(float(step["value"]), lock_zero)
			elif step.has("lock_zero"):
				GameState.lock_anxiety_zero(bool(step["lock_zero"]))
			if step.has("freeze"):
				GameState.freeze_anxiety(bool(step["freeze"]))
			return true

		"add_anxiety":
			GameState.add_anxiety(float(step.get("delta", 0.0)))
			return true

		"set_static":
			var target_static: float = clampf(float(step.get("value", 0.0)), 0.0, 1.0)
			var dur: float = float(step.get("duration", 0.0))
			if dur > 0.05:
				var tw := create_tween()
				tw.tween_method(GameState.set_static_intensity, GameState.static_intensity, target_static, dur)
			else:
				GameState.set_static_intensity(target_static)
			return true

		"set_lighting":
			var dur: float = float(step.get("duration", 0.6))
			var target_color: Color = _resolve_lighting_color(step)
			var mod := _find_room_canvas_modulate()
			if mod:
				if dur > 0.02:
					var tw := mod.create_tween()
					tw.tween_property(mod, "color", target_color, dur)
					if bool(step.get("wait", false)):
						await tw.finished
				else:
					mod.color = target_color
			else:
				await _apply_lighting_3d(step, target_color, dur)
			return exec_id == _execution_id

		"set_flag":
			if step.has("flags") and step["flags"] is Dictionary:
				for k in (step["flags"] as Dictionary).keys():
					GameState.set_flag(str(k), step["flags"][k])
			else:
				var flag_key: String = str(step.get("flag", step.get("name", step.get("key", ""))))
				GameState.set_flag(flag_key, step.get("value", true))
			return true

		"add_keepsake":
			var kid: String = str(step.get("id", "keepsake"))
			var ktitle: String = str(step.get("title", kid.capitalize()))
			var kdesc: String = str(step.get("desc", step.get("description", "")))
			var kicon: String = str(step.get("icon_path", step.get("icon", "")))
			GameState.add_keepsake(kid, ktitle, kdesc, kicon)
			if not bool(step.get("silent", false)):
				AudioManager.play_sfx("keepsake_chime", 0.0, -3.0)
			return true

		"show_flyer":
			dialogue_hidden.emit()
			_waiting_for_flyer = true
			flyer_requested.emit(step)
			if _waiting_for_flyer:
				await _flyer_closed
			return exec_id == _execution_id

		"phone_push":
			var tid: String = str(step.get("thread_id", step.get("thread", "manali")))
			var cname: String = str(step.get("contact_name", step.get("contact", tid.capitalize())))
			var sender: String = str(step.get("sender", cname))
			var msg_text: String = str(step.get("text", ""))
			var time_str: String = str(step.get("time", step.get("timestamp", "")))
			var unread: bool = bool(step.get("unread", true))
			GameState.push_phone_message(tid, cname, sender, msg_text, time_str, unread)
			if not bool(step.get("silent", false)):
				AudioManager.play_sfx("phone_chime", 0.0, -4.0)
			return true

		"set_objective":
			var obj_text: String = str(step.get("text", step.get("objective", "")))
			var loc_label: String = str(step.get("location", step.get("location_label", "")))
			GameState.set_objective(obj_text, loc_label)
			return true

		"play_sfx":
			var sfx_name: String = str(step.get("sfx", step.get("name", step.get("sound", ""))))
			var jitter: float = float(step.get("jitter", 0.04))
			var vol_db: float = float(step.get("volume_db", -3.0))
			AudioManager.play_sfx(sfx_name, jitter, vol_db)
			return true

		"play_music":
			var track: String = str(step.get("track", step.get("music", step.get("name", ""))))
			var fade: float = float(step.get("fade", step.get("duration", 0.6)))
			var vol_db: float = float(step.get("volume_db", -4.0))
			AudioManager.play_music(track, fade, vol_db)
			return true

		"stop_music":
			var fade: float = float(step.get("fade", step.get("duration", 0.4)))
			AudioManager.stop_music(fade)
			return true

		"play_ambient":
			var bed: String = str(step.get("bed", step.get("name", "")))
			var vol_db: float = float(step.get("volume_db", -12.0))
			var fade: float = float(step.get("fade", 0.5))
			AudioManager.play_ambient(bed, vol_db, fade)
			return true

		"stop_ambient":
			var bed: String = str(step.get("bed", step.get("name", "")))
			var fade: float = float(step.get("fade", 0.35))
			AudioManager.stop_ambient(bed, fade)
			return true

		"audio_silence":
			AudioManager.audio_silence(float(step.get("fade", 0.0)))
			return true

		"set_visible":
			var node_name: String = str(step.get("node_name", step.get("node", "")))
			var actor := resolve_scene_node(node_name)
			if actor and (actor is CanvasItem or actor is Node3D):
				actor.visible = bool(step.get("visible", true))
			return true

		"set_pos", "teleport":
			var node_name: String = str(step.get("node_name", step.get("node", "Player")))
			var actor := resolve_scene_node(node_name)
			if actor and actor is Node3D:
				var n3 := actor as Node3D
				if step.has("x"):
					n3.position.x = float(step["x"])
				if step.has("y"):
					n3.position.y = float(step["y"])
				if step.has("z"):
					n3.position.z = float(step["z"])
			elif actor and actor is Node2D:
				var n2 := actor as Node2D
				if step.has("x"):
					n2.position.x = float(step["x"])
				if step.has("y"):
					n2.position.y = float(step["y"])
			return true

		"call_node":
			var node_name: String = str(step.get("node_name", step.get("node", "")))
			var method_name: String = str(step.get("method", ""))
			var args: Array = step.get("args", []) if step.get("args", []) is Array else []
			var target := resolve_scene_node(node_name)
			if target and not method_name.is_empty() and target.has_method(method_name):
				target.callv(method_name, args)
			return true

		"if_flag", "branch":
			var cond_ok: bool = false
			if step.has("check"):
				cond_ok = evaluate_condition(step["check"])
			elif step.has("flag"):
				var flag_key: String = str(step["flag"])
				if step.has("equals"):
					cond_ok = (GameState.get_flag(flag_key, null) == step["equals"])
				else:
					cond_ok = GameState.has_flag(flag_key)
			var branch_key: String = "then" if cond_ok else "else"
			if step.has(branch_key) and step[branch_key] is Array:
				return await _execute_action_list(step[branch_key], exec_id)
			return true

		"jump":
			var target_event: String = str(step.get("event_id", step.get("target", "")))
			var events := load_chapter(current_chapter_path)
			if events.has(target_event) and events[target_event] is Array:
				return await _execute_action_list(events[target_event], exec_id)
			return true

		"change_scene":
			var scene_path: String = str(step.get("scene_path", step.get("scene", "")))
			var spawn_id: String = str(step.get("spawn_id", step.get("spawn", "default")))
			var title_card: Dictionary = {}
			var raw_tc: Variant = step.get("title_card", {})
			if raw_tc is Dictionary:
				title_card = raw_tc
			elif raw_tc is String and not String(raw_tc).is_empty():
				title_card = {"title": String(raw_tc)}

			stop_dialogue()
			GameState.request_scene_change(scene_path, spawn_id, title_card)
			return false

		_:
			custom_action_triggered.emit(act_type, step)
			return true


func evaluate_condition(cond: Variant) -> bool:
	if cond == null:
		return true
	if cond is bool:
		return cond
	if cond is String:
		var s: String = cond.strip_edges()
		if s.is_empty():
			return true
		if s.begins_with("!"):
			return not GameState.has_flag(s.substr(1).strip_edges())
		if "==" in s:
			var parts := s.split("==", false, 1)
			return str(GameState.get_flag(parts[0].strip_edges(), "")) == parts[1].strip_edges()
		if ">=" in s:
			var parts := s.split(">=", false, 1)
			return float(GameState.get_flag(parts[0].strip_edges(), 0)) >= float(parts[1].strip_edges())
		return GameState.has_flag(s)
	if cond is Dictionary:
		var d: Dictionary = cond
		if d.has("not_flag"):
			return not GameState.has_flag(str(d["not_flag"]))
		if d.has("flag"):
			var fkey: String = str(d["flag"])
			if d.has("equals"):
				return GameState.get_flag(fkey, null) == d["equals"]
			if d.has("min"):
				return float(GameState.get_flag(fkey, 0)) >= float(d["min"])
			return GameState.has_flag(fkey)
	if cond is Array:
		for sub in cond:
			if not evaluate_condition(sub):
				return false
		return true
	return true


func _is_choice_option_visible(opt: Dictionary) -> bool:
	if opt.has("condition") and not evaluate_condition(opt["condition"]):
		return false
	if opt.has("requires_flag") and not evaluate_condition(opt["requires_flag"]):
		return false
	if opt.has("if_flag") and not evaluate_condition(opt["if_flag"]):
		return false
	if opt.has("min_relationship"):
		var rel_key: String = str(opt.get("relationship_key", "manali_relationship"))
		if float(GameState.get_flag(rel_key, 0)) < float(opt["min_relationship"]):
			return false
	return true


func resolve_scene_node(node_name: String) -> Node:
	if node_name.is_empty():
		return null
	var tree := get_tree()
	if not tree:
		return null
	var lower := node_name.strip_edges().to_lower()
	if lower == "player" or lower == "aadarsh":
		var player_node := tree.get_first_node_in_group("player")
		if player_node:
			return player_node

	var grouped := tree.get_first_node_in_group(node_name)
	if grouped:
		return grouped

	var scene := tree.current_scene
	if not scene:
		return null
	var found := scene.find_child(node_name, true, false)
	if found:
		return found

	# Case-insensitive fallback across current scene descendants
	return _find_child_ci(scene, lower)


func _find_child_ci(root: Node, lower_name: String) -> Node:
	for child in root.get_children():
		if child.name.to_lower() == lower_name:
			return child
		var nested := _find_child_ci(child, lower_name)
		if nested:
			return nested
	return null


func _find_room_canvas_modulate() -> CanvasModulate:
	var tree := get_tree()
	if not tree:
		return null
	var grouped := tree.get_first_node_in_group("room_lighting")
	if grouped is CanvasModulate:
		return grouped as CanvasModulate
	var scene := tree.current_scene
	if not scene:
		return null
	return _find_canvas_modulate_recursive(scene)


func _find_canvas_modulate_recursive(node: Node) -> CanvasModulate:
	if node is CanvasModulate:
		return node as CanvasModulate
	for child in node.get_children():
		var found := _find_canvas_modulate_recursive(child)
		if found:
			return found
	return null


func _apply_lighting_3d(step: Dictionary, target_color: Color, dur: float) -> void:
	var tree := get_tree()
	if not tree or not tree.current_scene:
		return
	var scene := tree.current_scene
	var sun: DirectionalLight3D = tree.get_first_node_in_group("room_sun") as DirectionalLight3D
	if not sun:
		sun = _find_node_of_type(scene, DirectionalLight3D) as DirectionalLight3D
	var world_env: WorldEnvironment = tree.get_first_node_in_group("room_env") as WorldEnvironment
	if not world_env:
		world_env = _find_node_of_type(scene, WorldEnvironment) as WorldEnvironment

	var mode: String = str(step.get("mode", "normal")).strip_edges().to_lower()
	var target_energy: float = float(step.get("energy", -1.0))
	var target_amb: float = float(step.get("ambient_energy", -1.0))
	if target_energy < 0.0:
		match mode:
			"dusk", "warm":
				target_energy = 1.25
			"night", "cold":
				target_energy = 0.55
			"dark", "dim":
				target_energy = 0.25
			"blackout", "off":
				target_energy = 0.04
			_:
				target_energy = 1.15
	if target_amb < 0.0:
		match mode:
			"dusk", "warm":
				target_amb = 0.55
			"night", "cold":
				target_amb = 0.30
			"dark", "dim":
				target_amb = 0.16
			"blackout", "off":
				target_amb = 0.04
			_:
				target_amb = 0.45

	var tw: Tween = null
	if dur > 0.02:
		tw = scene.create_tween().set_parallel(true)
	if sun:
		if tw:
			tw.tween_property(sun, "light_color", target_color, dur)
			tw.tween_property(sun, "light_energy", target_energy, dur)
		else:
			sun.light_color = target_color
			sun.light_energy = target_energy
	if world_env and world_env.environment:
		if tw:
			tw.tween_property(world_env.environment, "ambient_light_color", target_color, dur)
			tw.tween_property(world_env.environment, "ambient_light_energy", target_amb, dur)
		else:
			world_env.environment.ambient_light_color = target_color
			world_env.environment.ambient_light_energy = target_amb
	if tw and bool(step.get("wait", false)):
		await tw.finished


func _find_node_of_type(root: Node, target_type: Variant) -> Node:
	if is_instance_of(root, target_type):
		return root
	for child in root.get_children():
		var found := _find_node_of_type(child, target_type)
		if found:
			return found
	return null


func _resolve_lighting_color(step: Dictionary) -> Color:
	var raw_color: Variant = step.get("color", null)
	if raw_color is String:
		return Color.from_string(String(raw_color), Color.WHITE)
	if raw_color is Array and raw_color.size() >= 3:
		var a: float = float(raw_color[3]) if raw_color.size() >= 4 else 1.0
		return Color(float(raw_color[0]), float(raw_color[1]), float(raw_color[2]), a)

	var mode: String = str(step.get("mode", "normal")).strip_edges().to_lower()
	match mode:
		"dusk", "warm":
			return Color(0.95, 0.80, 0.68, 1.0)
		"night", "cold":
			return Color(0.42, 0.52, 0.72, 1.0)
		"dark", "dim":
			return Color(0.24, 0.30, 0.44, 1.0)
		"blackout", "off":
			return Color(0.05, 0.06, 0.10, 1.0)
		_:
			return Color.WHITE


func _parse_dir(val: Variant) -> int:
	if val is String:
		var s := String(val).strip_edges().to_lower()
		return -1 if (s == "left" or s == "-1" or s == "l") else 1
	return -1 if int(val) < 0 else 1


func _infer_portrait(speaker: String) -> String:
	var lower := speaker.strip_edges().to_lower()
	if "manali" in lower:
		return "manali"
	if "aadarsh" in lower:
		return "aadarsh"
	if "bystander" in lower or "teen" in lower:
		return "bystander"
	return ""
