class_name BatchTabView
extends MarginContainer

signal run_batch_requested(config: Dictionary)
signal cancel_batch_requested()
signal inspect_seed_requested(seed_str: String, enable_wfc: bool)
signal export_csv_requested(path: String)

var _spin_count: SpinBox
var _txt_prefix: LineEdit
var _chk_random_seeds: CheckBox
var _chk_disable_wfc: CheckBox
var _btn_run: Button
var _progress: ProgressBar
var _lbl_status: Label
var _rtl_summary: RichTextLabel
var _btn_view_table: Button
var _btn_export_csv: Button
var _spin_threads: SpinBox

var _results_popup: AcceptDialog
var _results_table: Tree
var _export_dialog: FileDialog
var _cached_results: Array[Dictionary] = []

func _init() -> void:
	name = "Batch"
	add_theme_constant_override("margin_top", 10)
	add_theme_constant_override("margin_left", 10)
	add_theme_constant_override("margin_right", 10)
	add_theme_constant_override("margin_bottom", 10)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)

	var title = Label.new()
	title.text = "Headless Batch Rasterizer"
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	# 1. Run Count
	var row_count = HBoxContainer.new()
	var lbl_count = Label.new()
	lbl_count.text = "Iterations:"
	lbl_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin_count = SpinBox.new()
	_spin_count.min_value = 1
	_spin_count.max_value = 100000
	_spin_count.value = 100
	row_count.add_child(lbl_count)
	row_count.add_child(_spin_count)
	vbox.add_child(row_count)
	
	# 1b. Worker Threads
	var max_threads = max(1, OS.get_processor_count())
	var row_threads = HBoxContainer.new()
	var lbl_threads = Label.new()
	lbl_threads.text = "Worker Threads (Max %d):" % max_threads
	lbl_threads.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin_threads = SpinBox.new()
	_spin_threads.min_value = 1
	_spin_threads.max_value = max_threads
	_spin_threads.value = max(1, max_threads - 2)
	row_threads.add_child(lbl_threads)
	row_threads.add_child(_spin_threads)
	vbox.add_child(row_threads)
	
	# 2. Seed Prefix
	var row_prefix = HBoxContainer.new()
	var lbl_prefix = Label.new()
	lbl_prefix.text = "Seed Prefix:"
	lbl_prefix.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_txt_prefix = LineEdit.new()
	_txt_prefix.text = "eval"
	_txt_prefix.custom_minimum_size = Vector2(120, 0)
	row_prefix.add_child(lbl_prefix)
	row_prefix.add_child(_txt_prefix)
	vbox.add_child(row_prefix)

	# 3. Toggles
	_chk_random_seeds = CheckBox.new()
	_chk_random_seeds.text = "Randomize Seeds (otherwise Prefix + Index)"
	_chk_random_seeds.button_pressed = true
	vbox.add_child(_chk_random_seeds)

	_chk_disable_wfc = CheckBox.new()
	_chk_disable_wfc.text = "Skip Textural WFC Pass (Recommended for Speed)"
	_chk_disable_wfc.button_pressed = true
	vbox.add_child(_chk_disable_wfc)

	# 4. Run / Progress
	_btn_run = Button.new()
	_btn_run.text = "Run Batch Rasterization"
	_btn_run.custom_minimum_size = Vector2(0, 34)
	_btn_run.pressed.connect(_on_run_clicked)
	vbox.add_child(_btn_run)

	_progress = ProgressBar.new()
	_progress.value = 0
	vbox.add_child(_progress)

	_lbl_status = Label.new()
	_lbl_status.text = "Ready."
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_lbl_status)

	vbox.add_child(HSeparator.new())

	# 5. Aggregate Summary Readout
	_rtl_summary = RichTextLabel.new()
	_rtl_summary.bbcode_enabled = true
	_rtl_summary.selection_enabled = true
	_rtl_summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rtl_summary.text = "[color=gray]Run a batch to view validity rates and aggregate metrics.[/color]"
	vbox.add_child(_rtl_summary)

	# 6. Action Buttons
	var row_actions = HBoxContainer.new()
	_btn_view_table = Button.new()
	_btn_view_table.text = "Inspect Table"
	_btn_view_table.disabled = true
	_btn_view_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_view_table.pressed.connect(func(): _results_popup.popup_centered())
	row_actions.add_child(_btn_view_table)

	_btn_export_csv = Button.new()
	_btn_export_csv.text = "Export CSV"
	_btn_export_csv.disabled = true
	_btn_export_csv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_export_csv.pressed.connect(func():
		_export_dialog.current_file = "raster_batch_" + str(Time.get_unix_time_from_system()) + ".csv"
		_export_dialog.popup_centered_ratio(0.5)
	)
	row_actions.add_child(_btn_export_csv)
	vbox.add_child(row_actions)

	_setup_popups()

func _setup_popups() -> void:
	_results_popup = AcceptDialog.new()
	_results_popup.title = "Batch Raster Results (Double-click row to inspect seed)"
	_results_popup.size = Vector2(960, 600)

	_results_table = Tree.new()
	_results_table.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results_table.item_activated.connect(_on_row_double_clicked)
	_results_popup.add_child(_results_table)
	add_child(_results_popup)

	_export_dialog = FileDialog.new()
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.add_filter("*.csv", "CSV Data File")
	_export_dialog.use_native_dialog = true
	_export_dialog.file_selected.connect(func(path: String): export_csv_requested.emit(path))
	add_child(_export_dialog)

func _on_run_clicked() -> void:
	if _btn_run.text == "Cancel Batch":
		_btn_run.disabled = true
		_lbl_status.text = "Cancelling... waiting for active workers."
		cancel_batch_requested.emit()
		return

	run_batch_requested.emit({
		"count": int(_spin_count.value),
		"prefix": _txt_prefix.text.strip_edges(),
		"randomize": _chk_random_seeds.button_pressed,
		"enable_wfc": not _chk_disable_wfc.button_pressed,
		"threads": int(_spin_threads.value)
	})

func set_running_state(running: bool) -> void:
	if running:
		_btn_run.text = "Cancel Batch"
		_btn_run.modulate = Color(1.0, 0.4, 0.4)
		_btn_run.disabled = false
		_btn_view_table.disabled = true
		_btn_export_csv.disabled = true
	else:
		_btn_run.text = "Run Batch Rasterization"
		_btn_run.modulate = Color.WHITE
		_btn_run.disabled = false

func update_progress(completed: int, total: int) -> void:
	_progress.max_value = max(1, total)
	_progress.value = completed
	_lbl_status.text = "Rasterizing: %d / %d" % [completed, total]

func display_results(results: Array[Dictionary], summary: Dictionary, was_cancelled: bool) -> void:
	_cached_results = results
	set_running_state(false)

	var total = summary.get("total", 0)
	_lbl_status.text = ("Cancelled. Collected %d runs." if was_cancelled else "Complete! Evaluated %d rasters.") % total

	if total == 0:
		_rtl_summary.text = "[color=orange]No completed runs to report.[/color]"
		return

	_btn_view_table.disabled = false
	_btn_export_csv.disabled = false

	var valid_rate = summary.get("playable_rate", 0.0)
	var rate_color = "green" if valid_rate >= 99.0 else ("orange" if valid_rate >= 90.0 else "red")

	var s = "[b]Aggregate Validity Summary[/b]\n"
	s += "  Playable (Valid): [color=%s]%d / %d (%.2f%%)[/color]\n" % [rate_color, summary["playable_count"], total, valid_rate]
	s += "  Invalid (Softlocks): [color=%s]%d[/color]\n" % ["red" if summary["invalid_count"] > 0 else "gray", summary["invalid_count"]]
	s += "  100%% Reachability Rate: %.2f%%\n" % summary["full_coverage_rate"]
	s += "  Avg Walkable Coverage: %.2f%%\n" % summary["avg_coverage"]
	s += "  Avg Raster Time: %.1f ms\n\n" % summary["avg_time_ms"]
	s += "[b]Failure & Fallback Totals[/b]\n"
	s += "  Failed A* Routes: %d\n" % summary["total_failed_routes"]
	s += "  Emergency/Fallback Keys: %d\n" % summary["total_fallback_keys"]
	s += "  Rejected Custom Rooms: %d\n" % summary["total_rejected_rooms"]
	s += "  Runs w/ Unreachable Entities: %d\n" % summary["runs_with_unreachable_entities"]
	s += "  Wall-Clock Time: %.2f s (%.1f runs/sec @ %d threads)\n" % [
		summary.get("wall_time_ms", 0) / 1000.0,
		summary.get("runs_per_sec", 0.0),
		summary.get("threads_used", 1)
	]
	_rtl_summary.text = s

	_populate_table(results)

func _populate_table(results: Array[Dictionary]) -> void:
	_results_table.clear()
	if results.is_empty(): return

	var p_keys = results[0]["params"].keys()
	var m_keys = results[0]["metrics"].keys()

	_results_table.columns = 1 + p_keys.size() + m_keys.size()
	_results_table.set_column_titles_visible(true)
	_results_table.set_column_title(0, "ID")

	var col = 1
	for k in p_keys:
		_results_table.set_column_title(col, k)
		col += 1
	for k in m_keys:
		_results_table.set_column_title(col, k.capitalize())
		col += 1

	var root = _results_table.create_item()
	_results_table.hide_root = true

	# Cap table rendering to 2,000 rows so huge sweeps don't freeze the Tree UI (CSV exports all rows)
	var limit = min(results.size(), 2000)
	for i in range(limit):
		var row = results[i]
		var item = _results_table.create_item(root)
		item.set_text(0, str(row["run_id"]))
		item.set_metadata(0, row["params"])

		var is_valid = row["metrics"].get("is_playable", false)
		if not is_valid:
			item.set_custom_color(0, Color(1.0, 0.35, 0.35))

		col = 1
		for k in p_keys:
			item.set_text(col, str(row["params"].get(k, "")))
			col += 1
		for k in m_keys:
			var val = row["metrics"].get(k, 0)
			if val is float: val = "%.2f" % val
			item.set_text(col, str(val))
			if k == "is_playable" and not is_valid:
				item.set_custom_color(col, Color(1.0, 0.35, 0.35))
			col += 1

func _on_row_double_clicked() -> void:
	var item = _results_table.get_selected()
	if not item: return
	var p = item.get_metadata(0)
	if typeof(p) == TYPE_DICTIONARY and p.has("realizer_seed"):
		_results_popup.hide()
		inspect_seed_requested.emit(str(p["realizer_seed"]), p.get("enable_wfc", false))
