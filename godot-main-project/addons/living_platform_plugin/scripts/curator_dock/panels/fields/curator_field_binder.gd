@tool
extends RefCounted
class_name CuratorFieldBinder

## Builds Appearance / Behavior widgets from CuratorFieldSpec and binds undo-aware edits.

var appearance_block: VBoxContainer
var appearance_container: VBoxContainer
var behavior_block: VBoxContainer
var behavior_container: VBoxContainer
var undo_redo: EditorUndoRedoManager

var _registry := CuratorFieldRegistry.new()
var _syncing: bool = false
var _accent := Color(0.25, 0.45, 0.65)
var _bound_preview_target: Object = null
var _live_float_widgets: Dictionary = {}
var _live_string_enum_widgets: Dictionary = {}
var _live_buttons: Array[Dictionary] = []


func bind_ui(
	_appearance_block: VBoxContainer,
	_appearance_container: VBoxContainer,
	_behavior_block: VBoxContainer,
	_behavior_container: VBoxContainer
) -> void:
	appearance_block = _appearance_block
	appearance_container = _appearance_container
	behavior_block = _behavior_block
	behavior_container = _behavior_container


func set_undo_redo(ur: EditorUndoRedoManager) -> void:
	undo_redo = ur


func clear() -> void:
	_unbind_preview_signal()
	_live_float_widgets.clear()
	_live_string_enum_widgets.clear()
	_live_buttons.clear()
	_clear_container(appearance_container)
	_clear_container(behavior_container)
	if appearance_block != null:
		appearance_block.visible = false
	if behavior_block != null:
		behavior_block.visible = false


func refresh(target: Node, node_visible: bool) -> void:
	clear()
	if target == null or not node_visible:
		return

	_bind_preview_signal(target)
	var specs: Array[CuratorFieldSpec] = _registry.specs_for(target)
	var has_appearance := false
	var has_behavior := false

	for spec in specs:
		if spec.visible_if.is_valid() and not spec.visible_if.call(target):
			continue
		if spec.ui != CuratorFieldSpec.UiKind.BUTTON and not _target_has_property(target, spec.property):
			continue
		match spec.section:
			CuratorFieldSpec.Section.APPEARANCE:
				_add_field_row(appearance_container, target, spec)
				has_appearance = true
			CuratorFieldSpec.Section.BEHAVIOR:
				_add_field_row(behavior_container, target, spec)
				has_behavior = true

	if appearance_block != null:
		appearance_block.visible = has_appearance
	if behavior_block != null:
		behavior_block.visible = has_behavior


func _clear_container(container: Control) -> void:
	if container == null:
		return
	while container.get_child_count() > 0:
		var child := container.get_child(0)
		container.remove_child(child)
		child.free()


func _add_field_row(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var before_count := parent.get_child_count()
	match spec.ui:
		CuratorFieldSpec.UiKind.BOOL:
			_add_bool(parent, target, spec)
		CuratorFieldSpec.UiKind.FLOAT:
			_add_float(parent, target, spec)
		CuratorFieldSpec.UiKind.INT:
			_add_int(parent, target, spec)
		CuratorFieldSpec.UiKind.STRING:
			_add_string(parent, target, spec)
		CuratorFieldSpec.UiKind.ENUM:
			_add_enum(parent, target, spec)
		CuratorFieldSpec.UiKind.STRING_ENUM:
			_add_string_enum(parent, target, spec)
		CuratorFieldSpec.UiKind.VECTOR2:
			_add_vector2(parent, target, spec)
		CuratorFieldSpec.UiKind.VECTOR3:
			_add_vector3(parent, target, spec)
		CuratorFieldSpec.UiKind.COLOR:
			_add_color(parent, target, spec)
		CuratorFieldSpec.UiKind.BUTTON:
			_add_button(parent, target, spec)
	if spec.tooltip != "" and parent.get_child_count() > before_count:
		_apply_tooltip_recursive(parent.get_child(parent.get_child_count() - 1), spec.tooltip)


func _apply_tooltip_recursive(node: Node, tip: String) -> void:
	if node is Control:
		var ctrl := node as Control
		ctrl.tooltip_text = tip
		if ctrl is Label and ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
		if ctrl is SpinBox:
			var le := (ctrl as SpinBox).get_line_edit()
			if le != null:
				le.tooltip_text = tip
	for child in node.get_children():
		_apply_tooltip_recursive(child, tip)


func _add_bool(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.clip_text = true
	row.add_child(lbl)
	var cb := CheckBox.new()
	cb.button_pressed = bool(target.get(spec.property))
	cb.toggled.connect(func(v: bool):
		_commit_property(target, spec.property, v, "Change %s" % spec.label)
		if spec.refresh_after_change:
			call_deferred("refresh", target, true)
	)
	row.add_child(cb)
	parent.add_child(row)


func _add_float(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.clip_text = true
	wrap.add_child(lbl)

	var max_v := spec.max_value
	if spec.max_provider.is_valid():
		max_v = maxf(float(spec.max_provider.call(target)), spec.min_value + spec.step)

	var spin := SpinBox.new()
	spin.min_value = spec.min_value
	spin.max_value = max_v
	spin.step = spec.step
	spin.suffix = spec.suffix
	spin.custom_minimum_size = Vector2(64, 0)
	spin.value = float(target.get(spec.property))

	if spec.use_slider:
		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slider := HSlider.new()
		slider.min_value = spec.min_value
		slider.max_value = max_v
		slider.step = spec.step
		slider.custom_minimum_size = Vector2(40, 0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value = spin.value
		var slider_style := StyleBoxFlat.new()
		slider_style.bg_color = _accent
		slider_style.corner_radius_top_left = 4
		slider_style.corner_radius_top_right = 4
		slider_style.corner_radius_bottom_left = 4
		slider_style.corner_radius_bottom_right = 4
		slider.add_theme_stylebox_override("grabber_area", slider_style)
		slider.add_theme_stylebox_override("grabber_area_highlight", slider_style)
		slider.value_changed.connect(func(v: float):
			if _syncing:
				return
			if not is_equal_approx(spin.value, v):
				spin.value = v
		)
		spin.value_changed.connect(func(v: float):
			if _syncing:
				return
			if not is_equal_approx(slider.value, v):
				slider.value = v
			_on_numeric_changed(target, spec.property, v, "Change %s" % spec.label, spec.is_transient)
		)
		_live_float_widgets[spec.property] = {
			"slider": slider,
			"spin": spin,
			"spec": spec,
		}
		hbox.add_child(slider)
		hbox.add_child(spin)
		wrap.add_child(hbox)
	else:
		spin.value_changed.connect(func(v: float):
			_on_numeric_changed(target, spec.property, v, "Change %s" % spec.label, spec.is_transient)
		)
		_live_float_widgets[spec.property] = {
			"slider": null,
			"spin": spin,
			"spec": spec,
		}
		wrap.add_child(spin)

	parent.add_child(wrap)


func _add_int(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = spec.min_value
	spin.max_value = spec.max_value
	spin.step = maxf(spec.step, 1.0)
	spin.rounded = true
	spin.value = float(int(target.get(spec.property)))
	spin.value_changed.connect(func(v: float):
		_on_numeric_changed(target, spec.property, int(v), "Change %s" % spec.label)
	)
	row.add_child(spin)
	parent.add_child(row)


func _add_string(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var wrap := VBoxContainer.new()
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	wrap.add_child(lbl)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text = str(target.get(spec.property))
	edit.text_submitted.connect(func(t: String):
		_commit_property(target, spec.property, t, "Change %s" % spec.label)
	)
	edit.focus_exited.connect(func():
		_commit_property(target, spec.property, edit.text, "Change %s" % spec.label)
	)
	wrap.add_child(edit)
	parent.add_child(wrap)


func _add_enum(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_stretch_ratio = 0.45
	lbl.clip_text = true
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.size_flags_stretch_ratio = 0.55
	opt.fit_to_longest_item = false
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.custom_minimum_size = Vector2(0, 0)
	for i in range(spec.enum_keys.size()):
		opt.add_item(String(spec.enum_keys[i]).replace("ATTENUATION_", "").capitalize(), i)
	var current: int = int(target.get(spec.property))
	if current >= 0 and current < spec.enum_keys.size():
		opt.select(current)
	CuratorDockUIBuilder.update_option_none_color(opt)
	opt.item_selected.connect(func(idx: int):
		CuratorDockUIBuilder.update_option_none_color(opt)
		_commit_property(target, spec.property, idx, "Change %s" % spec.label)
		if spec.refresh_after_change:
			call_deferred("refresh", target, true)
	)
	row.add_child(opt)
	parent.add_child(row)


func _add_string_enum(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_stretch_ratio = 0.45
	lbl.clip_text = true
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.size_flags_stretch_ratio = 0.55
	opt.fit_to_longest_item = false
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.custom_minimum_size = Vector2(0, 0)
	var options: PackedStringArray = spec.enum_provider.call(target) if spec.enum_provider.is_valid() else PackedStringArray()
	var current := str(target.get(spec.property))
	var selected_idx := -1
	for i in range(options.size()):
		var raw_val := String(options[i])
		var display := raw_val if raw_val != "" else "[None]"
		opt.add_item(display, i)
		opt.set_item_metadata(i, raw_val)
		if raw_val == current:
			selected_idx = i
	if selected_idx >= 0:
		opt.select(selected_idx)
	elif options.size() > 0:
		opt.select(0)
	CuratorDockUIBuilder.update_option_none_color(opt)
	opt.item_selected.connect(func(idx: int):
		CuratorDockUIBuilder.update_option_none_color(opt)
		if _syncing:
			return
		var chosen := str(opt.get_item_metadata(idx))
		_commit_property(target, spec.property, chosen, "Change %s" % spec.label, spec.is_transient)
		if spec.refresh_after_change:
			call_deferred("refresh", target, true)
	)
	_live_string_enum_widgets[spec.property] = opt
	row.add_child(opt)
	parent.add_child(row)


func _add_button(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var btn := Button.new()
	btn.text = spec.label
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button_active_state(btn, target, spec)
	_live_buttons.append({"btn": btn, "spec": spec, "target": target})
	btn.pressed.connect(func():
		if spec.button_action.is_valid():
			spec.button_action.call(target)
		_refresh_live_buttons()
		if spec.refresh_after_change:
			call_deferred("refresh", target, true)
	)
	parent.add_child(btn)


func _add_vector2(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var wrap := VBoxContainer.new()
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	wrap.add_child(lbl)
	var current: Vector2 = target.get(spec.property) as Vector2
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var spin_x := _make_axis_spin("X", current.x, spec)
	var spin_y := _make_axis_spin("Y", current.y, spec)
	var apply_xy := func():
		if _syncing:
			return
		var next := Vector2(spin_x.value, spin_y.value)
		_commit_property(target, spec.property, next, "Change %s" % spec.label)
	spin_x.value_changed.connect(func(_v): apply_xy.call())
	spin_y.value_changed.connect(func(_v): apply_xy.call())
	row.add_child(spin_x)
	row.add_child(spin_y)
	wrap.add_child(row)
	parent.add_child(wrap)


func _add_vector3(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var wrap := VBoxContainer.new()
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	wrap.add_child(lbl)
	var current: Vector3 = target.get(spec.property) as Vector3
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var spin_x := _make_axis_spin("X", current.x, spec)
	var spin_y := _make_axis_spin("Y", current.y, spec)
	var spin_z := _make_axis_spin("Z", current.z, spec)
	var apply_xyz := func():
		if _syncing:
			return
		var next := Vector3(spin_x.value, spin_y.value, spin_z.value)
		_commit_property(target, spec.property, next, "Change %s" % spec.label)
	spin_x.value_changed.connect(func(_v): apply_xyz.call())
	spin_y.value_changed.connect(func(_v): apply_xyz.call())
	spin_z.value_changed.connect(func(_v): apply_xyz.call())
	row.add_child(spin_x)
	row.add_child(spin_y)
	row.add_child(spin_z)
	wrap.add_child(row)
	parent.add_child(wrap)


func _add_color(parent: Control, target: Node, spec: CuratorFieldSpec) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = spec.label + ":"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var picker := ColorPickerButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size = Vector2(70, 0)
	picker.color = target.get(spec.property) as Color
	picker.color_changed.connect(func(c: Color):
		_commit_property(target, spec.property, c, "Change %s" % spec.label)
	)
	row.add_child(picker)
	parent.add_child(row)


func _make_axis_spin(axis: String, value: float, spec: CuratorFieldSpec) -> SpinBox:
	var spin := SpinBox.new()
	spin.prefix = axis + " "
	spin.min_value = spec.min_value
	spin.max_value = spec.max_value
	spin.step = spec.step
	spin.suffix = spec.suffix
	spin.value = value
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spin


func _on_numeric_changed(target: Node, property: String, new_val: Variant, action_name: String, is_transient: bool = false) -> void:
	if _syncing:
		return
	_commit_property(target, property, new_val, action_name, is_transient)


func _commit_property(target: Node, property: String, new_val: Variant, action_name: String, is_transient: bool = false) -> void:
	if target == null or not is_instance_valid(target):
		return
	if _syncing:
		return
	var old_val: Variant = target.get(property)
	if typeof(old_val) == typeof(new_val) and old_val == new_val:
		return
	# Float compare
	if typeof(old_val) == TYPE_FLOAT and typeof(new_val) == TYPE_FLOAT:
		if is_equal_approx(float(old_val), float(new_val)):
			return
	if typeof(old_val) == TYPE_VECTOR3 and typeof(new_val) == TYPE_VECTOR3:
		if (old_val as Vector3).is_equal_approx(new_val as Vector3):
			return
	if typeof(old_val) == TYPE_COLOR and typeof(new_val) == TYPE_COLOR:
		if (old_val as Color).is_equal_approx(new_val as Color):
			return

	if is_transient or undo_redo == null:
		target.set(property, new_val)
	else:
		undo_redo.create_action(action_name)
		undo_redo.add_do_property(target, property, new_val)
		undo_redo.add_undo_property(target, property, old_val)
		undo_redo.commit_action()

	if Engine.is_editor_hint() and not is_transient:
		EditorInterface.mark_scene_as_unsaved()


func _bind_preview_signal(target: Node) -> void:
	_unbind_preview_signal()
	if target != null and target.has_signal("preview_state_changed"):
		_bound_preview_target = target
		var cb := Callable(self, "_on_target_preview_state_changed")
		if not target.is_connected("preview_state_changed", cb):
			target.connect("preview_state_changed", cb)


func _unbind_preview_signal() -> void:
	if _bound_preview_target != null and is_instance_valid(_bound_preview_target):
		var cb := Callable(self, "_on_target_preview_state_changed")
		if _bound_preview_target.is_connected("preview_state_changed", cb):
			_bound_preview_target.disconnect("preview_state_changed", cb)
	_bound_preview_target = null


func _on_target_preview_state_changed(
	time_sec: float,
	duration_sec: float,
	clip_name: String,
	_is_clip_playing: bool,
	_is_behavior_playing: bool
) -> void:
	_syncing = true

	if _live_float_widgets.has("preview_time"):
		var entry: Dictionary = _live_float_widgets["preview_time"]
		var spin := entry.get("spin") as SpinBox
		var slider := entry.get("slider") as Slider
		var safe_max := maxf(duration_sec, 0.1)
		if spin != null and is_instance_valid(spin):
			spin.max_value = safe_max
			spin.value = clampf(time_sec, 0.0, safe_max)
		if slider != null and is_instance_valid(slider):
			slider.max_value = safe_max
			slider.value = clampf(time_sec, 0.0, safe_max)

	if clip_name != "" and _live_string_enum_widgets.has("preview_animation"):
		var opt := _live_string_enum_widgets["preview_animation"] as OptionButton
		if opt != null and is_instance_valid(opt):
			for i in range(opt.item_count):
				if str(opt.get_item_metadata(i)) == clip_name:
					if opt.selected != i:
						opt.select(i)
						CuratorDockUIBuilder.update_option_none_color(opt)
					break

	_syncing = false
	_refresh_live_buttons()


func _refresh_live_buttons() -> void:
	for row in _live_buttons:
		var btn := row.get("btn") as Button
		var spec := row.get("spec") as CuratorFieldSpec
		var tgt := row.get("target") as Node
		if btn != null and is_instance_valid(btn) and spec != null and tgt != null and is_instance_valid(tgt):
			_apply_button_active_state(btn, tgt, spec)


func _apply_button_active_state(btn: Button, target: Node, spec: CuratorFieldSpec) -> void:
	if not spec.active_if.is_valid():
		return
	var is_active := bool(spec.active_if.call(target))
	if is_active:
		if spec.active_label != "":
			btn.text = spec.active_label
		var sb := StyleBoxFlat.new()
		sb.bg_color = spec.active_color
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		btn.add_theme_stylebox_override("normal", sb)
		var sb_hover := sb.duplicate() as StyleBoxFlat
		sb_hover.bg_color = spec.active_color.lightened(0.12)
		btn.add_theme_stylebox_override("hover", sb_hover)
		btn.add_theme_stylebox_override("pressed", sb)
	else:
		btn.text = spec.label
		btn.remove_theme_stylebox_override("normal")
		btn.remove_theme_stylebox_override("hover")
		btn.remove_theme_stylebox_override("pressed")


func _target_has_property(target: Object, property: String) -> bool:
	if target == null or property.is_empty():
		return false
	for p in target.get_property_list():
		if str(p.get("name", "")) == property:
			return true
	return false
