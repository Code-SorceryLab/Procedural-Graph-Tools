class_name RasterExperimentRunner
extends RefCounted

signal progress_updated(completed: int, total: int)
signal experiment_finished(results: Array[Dictionary], summary: Dictionary)

var is_running: bool = false
var _results: Array[Dictionary] = []
var _group_task_id: int = -1
var _total_tasks: int = 0
var _completed_tasks: int = 0
var _mutex: Mutex
var _cancel_flag: bool = false
var _batch_start_ms: int = 0
var _active_thread_count: int = 1


# Runs N rasterizations across WorkerThreadPool.
# Upgrade seam: pass a non-empty pipeline_stack later to generate a fresh Graph per run.
func run_batch(
	base_graph: Graph,
	base_exec_params: Dictionary,
	raw_biome_params: Dictionary,
	run_configs: Array[Dictionary],
	pipeline_stack: Array[GraphModifier] = [],
	thread_count: int = -1
) -> void:
	_total_tasks = run_configs.size()
	_completed_tasks = 0
	_results.resize(_total_tasks)
	_mutex = Mutex.new()
	_cancel_flag = false
	is_running = true
	_batch_start_ms = Time.get_ticks_msec()

	if _total_tasks == 0 or (base_graph == null and pipeline_stack.is_empty()):
		_monitor_progress.call_deferred()
		return

	# Preload all disk-backed configs ONCE on the main thread to avoid concurrent file I/O
	var shared_bundle = {
		"exec_params": base_exec_params.duplicate(true),
		"raw_biomes": raw_biome_params.duplicate(true),
		"room_decks": base_exec_params.get("global_room_decks", ConfigManager.load_room_decks()).duplicate(true),
		"spawn_decks": base_exec_params.get("global_spawn_decks", ConfigManager.load_spawn_decks()).duplicate(true)
	}

	# Warm any cached spatial stats on the main thread before workers read base_graph
	if base_graph != null:
		base_graph.get_spatial_stats()

	if not pipeline_stack.is_empty():
		GraphModifier.preregister_semantics(pipeline_stack)

	var max_logical = max(1, OS.get_processor_count())
	if thread_count <= 0:
		_active_thread_count = max(1, max_logical - 2)
	else:
		_active_thread_count = clampi(thread_count, 1, max_logical)

	_group_task_id = WorkerThreadPool.add_group_task(
		_process_single_run.bind(base_graph, shared_bundle, run_configs, pipeline_stack),
		_total_tasks,
		_active_thread_count,
		true,
		"Raster Experiment Batch"
	)
	_monitor_progress.call_deferred()

func cancel() -> void:
	if _mutex:
		_mutex.lock()
		_cancel_flag = true
		_mutex.unlock()

# ==============================================================================
# THREADED WORKER
# ==============================================================================
func _process_single_run(idx: int, base_graph: Graph, shared_bundle: Dictionary, run_configs: Array, pipeline_stack: Array[GraphModifier]) -> void:
	_mutex.lock()
	var cancelled = _cancel_flag
	_mutex.unlock()

	if cancelled:
		_mutex.lock()
		_completed_tasks += 1
		_mutex.unlock()
		return

	var run_cfg: Dictionary = run_configs[idx]
	var seed_str = str(run_cfg.get("realizer_seed", "batch_" + str(idx)))
	var enable_textural_wfc = run_cfg.get("enable_textural_wfc", false)

	# 1. Resolve Graph (isolated clone of fixed graph today; dynamic pipeline graph when upgraded)
	var target_graph: Graph = base_graph.clone() if pipeline_stack.is_empty() else _build_graph_from_pipeline(pipeline_stack, run_cfg)

	# 2. Build thread-local execution parameters
	var local_params: Dictionary = shared_bundle["exec_params"].duplicate(true)
	local_params["realizer_seed"] = seed_str
	local_params["headless_mode"] = true
	local_params["enable_textural_wfc"] = enable_textural_wfc

	# Generate seed-specific shopping lists using preloaded decks
	var room_lists = DistributionEngine.generate_shopping_lists(
		target_graph, shared_bundle["room_decks"], shared_bundle["raw_biomes"], seed_str, "room_decks"
	)
	local_params["room_shopping_lists"] = room_lists

	var spawn_lists = DistributionEngine.generate_shopping_lists(
		target_graph, shared_bundle["spawn_decks"], shared_bundle["raw_biomes"], seed_str, "spawn_decks"
	)

	# 3. Execute synchronous headless realization (empty Callable skips VCR & OS.delay_msec)
	var realizer = GraphRealizer.new()
	realizer.realize(target_graph, local_params, spawn_lists, Callable(), null)

	var report = realizer.get_meta("progression_report") if realizer.has_meta("progression_report") else {}
	var flat_metrics = _flatten_raster_report(realizer, report)

	# Keep recorded params lean so CSV/Table columns stay clean
	var csv_params = {
		"realizer_seed": seed_str,
		"enable_textural_wfc": enable_textural_wfc
	}

	_mutex.lock()
	_results[idx] = { "run_id": idx, "params": csv_params, "metrics": flat_metrics }
	_completed_tasks += 1
	_mutex.unlock()

# Seam helper for future Graph + Raster combined sweeps
func _build_graph_from_pipeline(pipeline_stack: Array[GraphModifier], run_cfg: Dictionary) -> Graph:
	var dummy_graph = Graph.new()
	var current_context = { "touched_nodes": [], "touched_edges": [] }

	for i in range(pipeline_stack.size()):
		var template = pipeline_stack[i]
		var mod = template.get_script().new() as GraphModifier
		mod.local_settings = template.local_settings.duplicate(true)
		mod.pipeline_context = current_context.duplicate(true)

		var prefix = "mod_%d_" % i
		for k in run_cfg.keys():
			if k.begins_with(prefix):
				mod.local_settings[k.substr(prefix.length())] = run_cfg[k]

		var recorder = GraphRecorder.new(dummy_graph)
		mod.execute(recorder)
		current_context["touched_nodes"] = recorder.touched_nodes.duplicate()
		current_context["touched_edges"] = recorder.touched_edges.duplicate()

		for cmd in recorder.recorded_commands:
			cmd.execute()

	GraphValidator.validate(dummy_graph, true)
	return dummy_graph

# ==============================================================================
# REPORT FLATTENING & AGGREGATION
# ==============================================================================
func _flatten_raster_report(realizer: GraphRealizer, report: Dictionary) -> Dictionary:
	var meta = report.get("meta", {})
	var analytics = report.get("analytics", {})
	var prog = report.get("progression", report)
	var stats = prog.get("stats", {})

	var locks = prog.get("locks", [])
	var keys = prog.get("keys", [])
	var critical_locks = prog.get("critical_locks", [])
	var vault_locks = prog.get("vault_locks", [])

	var shortcut_count = 0
	var fallback_keys_count = 0
	for k in keys:
		var pm = str(k.get("placement_method", "")).to_lower()
		if pm.contains("shortcut"):
			shortcut_count += 1
		elif pm.contains("emergency") or pm.contains("fallback"):
			fallback_keys_count += 1

	var fallback_vaults_count = 0
	for l in locks:
		if l.get("vault_tag", "") == "Fallback (Non-Terminal)":
			fallback_vaults_count += 1

	var unreachable_dict = analytics.get("unreachable_entities", {})
	var unreachable_total = 0
	for e_name in unreachable_dict:
		unreachable_total += int(unreachable_dict[e_name])

	return {
		# Validation Analytics
		"is_playable": analytics.get("is_playable", false),
		"coverage_percent": analytics.get("coverage_percent", 0.0),
		"total_walkable": analytics.get("total_walkable", 0),
		"reachable_walkable": analytics.get("reachable_walkable", 0),
		"keys_collected": analytics.get("keys_collected", []).size(),
		"keys_missed": analytics.get("keys_missed", []).size(),
		"permanently_locked": analytics.get("permanently_locked", []).size(),
		"unreachable_entities": unreachable_total,

		# Builder Diagnostics
		"time_ms": meta.get("time_ms", 0),
		"grid_width": realizer.grid.width if realizer.grid else 0,
		"grid_height": realizer.grid.height if realizer.grid else 0,
		"custom_rooms_placed": meta.get("custom_rooms_placed", 0),
		"rejected_custom_rooms": meta.get("rejected_custom_rooms", 0),
		"sealed_doorways": meta.get("sealed_doorways", 0),
		"failed_routes": meta.get("failed_routes", 0),
		"wfc_contradictions": meta.get("wfc_contradictions", 0),

		# Progression Metrics
		"start_method": stats.get("start_method", "Unknown"),
		"end_method": stats.get("end_method", "Unknown"),
		"valid_regions": stats.get("valid_region_count", 0),
		"progression_zones": stats.get("area_count", 0),
		"max_depth": stats.get("max_depth", 0),
		"hubs": stats.get("hubs", []).size(),
		"corridors": stats.get("corridors", []).size(),
		"leaves": stats.get("leaves", []).size(),
		"multi_way_doors": stats.get("multi_way_doors", []).size(),
		"critical_locks": critical_locks.size(),
		"vault_locks": vault_locks.size(),
		"fallback_vaults": fallback_vaults_count,
		"shortcuts_placed": shortcut_count,
		"fallback_keys": fallback_keys_count,
		"avg_backtrack": stats.get("avg_backtrack", 0.0),
		"empty_regions": stats.get("empty_regions", []).size(),
		"avg_detour_length": stats.get("avg_detour_length", 0.0),
		"spine_length": prog.get("spine_path", []).size()
	}

func _compute_summary(valid_results: Array[Dictionary]) -> Dictionary:
	var n = valid_results.size()
	if n == 0:
		return { "total": 0 }

	var playable_count = 0
	var total_time = 0.0
	var total_cov = 0.0
	var total_failed_routes = 0
	var total_fallback_keys = 0
	var total_rejected_rooms = 0
	var total_unreachable_runs = 0
	var full_coverage_count = 0
	var wall_time_ms = max(1, Time.get_ticks_msec() - _batch_start_ms)
	var runs_per_sec = (float(n) * 1000.0) / float(wall_time_ms)
	
	for r in valid_results:
		var m = r["metrics"]
		if m.get("is_playable", false): playable_count += 1
		if m.get("coverage_percent", 0.0) >= 99.99: full_coverage_count += 1
		if m.get("unreachable_entities", 0) > 0: total_unreachable_runs += 1
		total_time += float(m.get("time_ms", 0))
		total_cov += float(m.get("coverage_percent", 0.0))
		total_failed_routes += int(m.get("failed_routes", 0))
		total_fallback_keys += int(m.get("fallback_keys", 0))
		total_rejected_rooms += int(m.get("rejected_custom_rooms", 0))

	return {
		"total": n,
		"playable_count": playable_count,
		"invalid_count": n - playable_count,
		"playable_rate": (float(playable_count) / float(n)) * 100.0,
		"full_coverage_rate": (float(full_coverage_count) / float(n)) * 100.0,
		"avg_time_ms": total_time / float(n),
		"avg_coverage": total_cov / float(n),
		"total_failed_routes": total_failed_routes,
		"total_fallback_keys": total_fallback_keys,
		"total_rejected_rooms": total_rejected_rooms,
		"runs_with_unreachable_entities": total_unreachable_runs,
		"threads_used": _active_thread_count,
		"wall_time_ms": wall_time_ms,
		"runs_per_sec": runs_per_sec,
	}

# ==============================================================================
# MONITORING
# ==============================================================================
func _monitor_progress() -> void:
	if _group_task_id != -1:
		while not WorkerThreadPool.is_group_task_completed(_group_task_id):
			_mutex.lock()
			var count = _completed_tasks
			_mutex.unlock()

			progress_updated.emit(count, _total_tasks)
			await Engine.get_main_loop().process_frame

		WorkerThreadPool.wait_for_group_task_completion(_group_task_id)

	if _completed_tasks < _total_tasks and not _cancel_flag:
		push_error("RasterExperimentRunner: %d worker tasks crashed silently! Check console." % (_total_tasks - _completed_tasks))

	var valid_results: Array[Dictionary] = []
	for r in _results:
		if r != null and not r.is_empty():
			valid_results.append(r)

	var summary = _compute_summary(valid_results)
	is_running = false
	progress_updated.emit(_completed_tasks, _total_tasks)
	experiment_finished.emit(valid_results, summary)
