extends Node3D

class_name PlayerOrbit

## Orbit camera controller for Web and Mobile Model Viewer experiences.
## Features Google Model Viewer-style 1-finger orbit, 2-finger pinch zoom, 2-finger pan, and desktop mouse controls.
## Also supports Guided Visit Tour navigation (N / P keys or Web JS bridge), matching LivingPlayer behavior.

@export var target_position: Vector3 = Vector3(0.0, 1.2, -1.0)
@export var target_node: Node3D = null

@export var distance: float = 8.5
@export var min_distance: float = 0.5
@export var max_distance: float = 50.0

@export var orbit_speed: float = 0.005
@export var zoom_speed: float = 0.8
@export var pan_speed: float = 0.005

@export var min_pitch: float = deg_to_rad(-85.0)
@export var max_pitch: float = deg_to_rad(85.0)

@export var smoothness: float = 14.0
@export var friction: float = 6.0

# ========================================================
# VISIT TOUR NAVIGATION (N / P)
# ========================================================
@export_group("VISIT NAVIGATION")
@export var enable_visit_navigation: bool = true
@export var desktop_next_key: Key = KEY_N
@export var desktop_prev_key: Key = KEY_P
@export var smooth_visit_transition: bool = true
## Durata in secondi del passaggio/volo fluido da un punto di visita all'altro
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:s") var visit_transition_duration: float = 1.6
## Moltiplicatore di velocità del passaggio (1.0 = normale, 2.0 = 2x più veloce, 0.5 = 2x più lento)
@export_range(0.1, 5.0, 0.1) var visit_transition_speed: float = 1.0
## Tipo di curva di transizione tra i punti (Cubic, Sine, Quad...)
@export var visit_transition_trans: Tween.TransitionType = Tween.TRANS_CUBIC
## Tipo di accelerazione/decelerazione (In-Out per partenze e arrivi morbidi)
@export var visit_transition_ease: Tween.EaseType = Tween.EASE_IN_OUT
@export var default_visit_offset_m: float = 1.8

signal visit_point_reached(item_id: int, target_node: Node3D, target_index: int)

@onready var camera: Camera3D = $Camera3D

var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _target_distance: float = 8.5
var _target_pan: Vector3 = Vector3.ZERO

var _current_yaw: float = 0.0
var _current_pitch: float = 0.0
var _current_distance: float = 8.5
var _current_pan: Vector3 = Vector3.ZERO

var _is_mouse_dragging: bool = false
var _is_mouse_panning: bool = false
var _drag_velocity: Vector2 = Vector2.ZERO

# Touch tracking for mobile
var _touch_positions: Dictionary = {} # int -> Vector2
var _touch_prev_dist: float = -1.0
var _touch_prev_midpoint: Vector2 = Vector2.ZERO

# Visit tour state
var _cached_env_item_id: int = -1
var _cached_nodes_by_item_id: Dictionary = {} # int -> Node3D
var _visit_tour_started: bool = false
var _visit_tour_env_id: int = -1
var _local_tour_index: int = 0
var _visit_tween: Tween = null
var _is_in_visit_transition: bool = false
var _js_cb_next = null
var _js_cb_prev = null
var _js_cb_goto = null
var _js_cb_notify_current = null


func _stop_visit_transition() -> void:
	if _is_in_visit_transition:
		if _visit_tween and _visit_tween.is_valid():
			_visit_tween.kill()
		_is_in_visit_transition = false
		_current_yaw = wrapf(_current_yaw, -PI, PI)
		_target_yaw = _current_yaw
		_target_pitch = _current_pitch
		_target_distance = _current_distance
		_target_pan = _current_pan


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if target_node != null and is_instance_valid(target_node):
		_target_pan = target_node.global_position
	else:
		_target_pan = target_position

	var initial_offset := global_position - _target_pan
	if initial_offset.length_squared() > 0.01:
		_target_distance = initial_offset.length()
		_target_yaw = atan2(initial_offset.x, initial_offset.z)
		var horiz := Vector2(initial_offset.x, initial_offset.z).length()
		_target_pitch = clampf(atan2(initial_offset.y, horiz), min_pitch, max_pitch)
	else:
		_target_distance = distance

	_current_yaw = _target_yaw
	_current_pitch = _target_pitch
	_current_distance = _target_distance
	_current_pan = _target_pan

	if camera:
		camera.current = true

	if enable_visit_navigation:
		_setup_web_js_bridge()


func _setup_web_js_bridge() -> void:
	if OS.has_feature("web"):
		var window = JavaScriptBridge.get_interface("window")
		if window:
			_js_cb_next = JavaScriptBridge.create_callback(func(_args): visit_next())
			_js_cb_prev = JavaScriptBridge.create_callback(func(_args): visit_prev())
			_js_cb_goto = JavaScriptBridge.create_callback(func(args):
				if args.size() > 0:
					visit_index(int(args[0]))
			)
			_js_cb_notify_current = JavaScriptBridge.create_callback(func(_args):
				_notify_current_point()
			)
			window.godotVisitNext = _js_cb_next
			window.godotVisitPrev = _js_cb_prev
			window.godotVisitIndex = _js_cb_goto
			window.godotNotifyCurrentPoint = _js_cb_notify_current

			# Ricezione comandi inviati via postMessage (compatibile con parent iframe)
			JavaScriptBridge.eval("""
				if (!window._godotMessageListenerRegistered) {
					window._godotMessageListenerRegistered = true;
					window.addEventListener('message', function(event) {
						if (!event.data) return;
						var d = event.data;
						if (typeof d === 'string') {
							if (d === 'next' && window.godotVisitNext) window.godotVisitNext();
							else if (d === 'prev' && window.godotVisitPrev) window.godotVisitPrev();
							else if ((d === 'getState' || d === 'requestState') && window.godotNotifyCurrentPoint) window.godotNotifyCurrentPoint();
						} else if (typeof d === 'object') {
							var act = d.action || d.type;
							if (act === 'next' && window.godotVisitNext) {
								window.godotVisitNext();
							} else if (act === 'prev' && window.godotVisitPrev) {
								window.godotVisitPrev();
							} else if (act === 'goto' && typeof d.index === 'number' && window.godotVisitIndex) {
								window.godotVisitIndex(d.index);
							} else if ((act === 'getState' || act === 'requestState') && window.godotNotifyCurrentPoint) {
								window.godotNotifyCurrentPoint();
							}
						}
					});
				}
			""")


func _unhandled_input(event: InputEvent) -> void:
	# ========================================================
	# GESTIONE TASTI VISITA (N / P)
	# ========================================================
	if enable_visit_navigation and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == desktop_next_key or ke.physical_keycode == desktop_next_key:
				visit_next()
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == desktop_prev_key or ke.physical_keycode == desktop_prev_key:
				visit_prev()
				get_viewport().set_input_as_handled()
				return

	# ========================================================
	# GESTIONE TOUCH (SMARTPHONE E TABLET)
	# ========================================================
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_stop_visit_transition()
			_touch_positions[st.index] = st.position
			_drag_velocity = Vector2.ZERO
			if _touch_positions.size() == 2:
				var pts: Array = _touch_positions.values()
				_touch_prev_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_touch_prev_midpoint = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			_touch_positions.erase(st.index)
			if _touch_positions.size() < 2:
				_touch_prev_dist = -1.0
		return

	if event is InputEventScreenDrag:
		_stop_visit_transition()
		var sd := event as InputEventScreenDrag
		_touch_positions[sd.index] = sd.position

		if _touch_positions.size() == 1:
			# 1 Dito: Rotazione orbitale standard
			var delta_yaw: float = -sd.relative.x * orbit_speed
			var delta_pitch: float = -sd.relative.y * orbit_speed
			_target_yaw += delta_yaw
			_target_pitch = clampf(_target_pitch + delta_pitch, min_pitch, max_pitch)
			_drag_velocity = Vector2(delta_yaw, delta_pitch)

		elif _touch_positions.size() >= 2:
			# 2 Dita: Pinch-to-zoom (zoom avanti/indietro) + Pan (spostamento target)
			_drag_velocity = Vector2.ZERO
			var pts: Array = _touch_positions.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var current_dist: float = p0.distance_to(p1)
			var current_midpoint: Vector2 = (p0 + p1) * 0.5

			if _touch_prev_dist > 0.0 and current_dist > 0.0:
				# Pinch Zoom con scala proporzionale
				var ratio: float = _touch_prev_dist / current_dist
				_target_distance = clampf(_target_distance * ratio, min_distance, max_distance)

				# Pan con due dita
				var midpoint_delta: Vector2 = current_midpoint - _touch_prev_midpoint
				var cam_basis := camera.global_transform.basis
				var right := cam_basis.x
				var up := cam_basis.y
				var pan_factor: float = pan_speed * (_current_distance * 0.08)
				var pan_delta := (-right * midpoint_delta.x + up * midpoint_delta.y) * pan_factor
				_target_pan += pan_delta

			_touch_prev_dist = current_dist
			_touch_prev_midpoint = current_midpoint
		return

	# ========================================================
	# GESTIONE MOUSE (DESKTOP)
	# Ignora se è attivo un tocco sullo schermo
	# ========================================================
	if not _touch_positions.is_empty():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_mouse_dragging = mb.pressed
			if mb.pressed:
				_stop_visit_transition()
				_drag_velocity = Vector2.ZERO
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_mouse_panning = mb.pressed
			if mb.pressed:
				_stop_visit_transition()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_stop_visit_transition()
			_target_distance = clampf(_target_distance - zoom_speed, min_distance, max_distance)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_stop_visit_transition()
			_target_distance = clampf(_target_distance + zoom_speed, min_distance, max_distance)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_mouse_dragging:
			_stop_visit_transition()
			var delta_yaw: float = -mm.relative.x * orbit_speed
			var delta_pitch: float = -mm.relative.y * orbit_speed
			_target_yaw += delta_yaw
			_target_pitch = clampf(_target_pitch + delta_pitch, min_pitch, max_pitch)
			_drag_velocity = Vector2(delta_yaw, delta_pitch)
		elif _is_mouse_panning:
			_stop_visit_transition()
			var cam_basis := camera.global_transform.basis
			var right := cam_basis.x
			var up := cam_basis.y
			var pan_delta := (-right * mm.relative.x + up * mm.relative.y) * pan_speed * (_current_distance * 0.1)
			_target_pan += pan_delta


func _process(delta: float) -> void:
	if not camera:
		return

	# Se è in corso una transizione guidata tra punti di visita, lascia che il Tween guidi la camera
	if _is_in_visit_transition:
		var rot := Basis(Vector3.UP, _current_yaw) * Basis(Vector3.RIGHT, _current_pitch)
		var offset := rot * Vector3(0.0, 0.0, _current_distance)
		camera.global_position = _current_pan + offset
		camera.look_at(_current_pan, Vector3.UP)
		return

	# Inerzia / Momentum quando si rilascia il trascinamento
	if not _is_mouse_dragging and _touch_positions.is_empty():
		if _drag_velocity.length_squared() > 0.0000001:
			_target_yaw += _drag_velocity.x
			_target_pitch = clampf(_target_pitch + _drag_velocity.y, min_pitch, max_pitch)
			_drag_velocity = _drag_velocity.lerp(Vector2.ZERO, clampf(delta * friction, 0.0, 1.0))

	# Smorzamento fluido (smoothing) verso le coordinate desiderate
	var blend := clampf(delta * smoothness, 0.0, 1.0)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, blend)
	_current_pitch = lerpf(_current_pitch, _target_pitch, blend)
	_current_distance = lerpf(_current_distance, _target_distance, blend)
	_current_pan = _current_pan.lerp(_target_pan, blend)

	var rot := Basis(Vector3.UP, _current_yaw) * Basis(Vector3.RIGHT, _current_pitch)
	var offset := rot * Vector3(0.0, 0.0, _current_distance)
	camera.global_position = _current_pan + offset
	camera.look_at(_current_pan, Vector3.UP)


# ========================================================
# METODI GUIDED VISIT TOUR (AVANTI / INDIETRO)
# ========================================================

func visit_next() -> void:
	_step_visit(1)


func visit_prev() -> void:
	_step_visit(-1)


func visit_index(target_index: int) -> void:
	var env := _get_environment()
	if env == null:
		return
	var path := _get_visit_path(env)
	if path.is_empty():
		return
	var path_size := path.size()
	var idx := target_index % path_size
	if idx < 0:
		idx += path_size

	var session_mgr: Node = get_node_or_null("/root/LivingSessionManager") if is_inside_tree() else null
	var use_session_mgr := false
	if session_mgr != null and session_mgr.has_method("get_item_code"):
		var entity_code: String = session_mgr.get_item_code(env.item_id)
		if entity_code != "":
			use_session_mgr = true

	_apply_visit_index(env, path, idx, use_session_mgr)


func _step_visit(delta: int) -> void:
	var env := _get_environment()
	if env == null:
		return

	var path := _get_visit_path(env)
	if path.is_empty():
		return

	var path_size := path.size()
	var current_index := _local_tour_index

	# Verifica se env.item_id è una vera entità censita in LivingSessionManager
	var session_mgr: Node = get_node_or_null("/root/LivingSessionManager") if is_inside_tree() else null
	var use_session_mgr := false
	if session_mgr != null and session_mgr.has_method("get_item_code"):
		var entity_code: String = session_mgr.get_item_code(env.item_id)
		if entity_code != "":
			use_session_mgr = true
			current_index = session_mgr.get_tour_index(env.item_id)

	var current_mod_index := current_index % path_size
	var target_index: int

	if env.item_id != _visit_tour_env_id:
		_visit_tour_started = false
		_visit_tour_env_id = env.item_id

	if not _visit_tour_started:
		# Primo Next va alla prima tappa (0); primo Prev va all'ultima tappa
		target_index = 0 if delta > 0 else path_size - 1
		_visit_tour_started = true
	else:
		var raw_index := current_mod_index + delta
		target_index = raw_index % path_size
		if target_index < 0:
			target_index += path_size
		if target_index == current_mod_index and path_size > 1:
			return

	_apply_visit_index(env, path, target_index, use_session_mgr)


func _apply_visit_index(env: LivingEnvironment, path: Array[int], target_index: int, use_session_mgr: bool = false) -> void:
	_visit_tour_started = true
	_local_tour_index = target_index

	if use_session_mgr:
		var session_mgr: Node = get_node_or_null("/root/LivingSessionManager") if is_inside_tree() else null
		if session_mgr != null and session_mgr.has_method("set_tour_index"):
			session_mgr.set_tour_index(env.item_id, target_index)

	_ensure_cache(env)
	var target_item_id := path[target_index]
	var target_node: Node3D = _cached_nodes_by_item_id.get(target_item_id, null)
	if target_node == null:
		# Fallback scansione ricorsiva diretta se non ancora in cache
		for child in env.find_children("*", "Node3D", true, false):
			if child.get("item_id") == target_item_id:
				target_node = child
				_cached_nodes_by_item_id[target_item_id] = child
				break

	if target_node == null:
		push_warning("PlayerOrbit: nodo target per item_id %d non trovato nella scena." % target_item_id)
		return

	teleport_to_object(target_node, false)
	visit_point_reached.emit(target_item_id, target_node, target_index)
	_notify_web_visit_point(target_index, target_item_id, target_node, path.size())


func _notify_current_point() -> void:
	var env := _get_environment()
	if env == null:
		return
	var path := _get_visit_path(env)
	if path.is_empty():
		return
	var idx := _local_tour_index % path.size()
	if idx < 0:
		idx += path.size()
	var item_id := path[idx]
	_ensure_cache(env)
	var node: Node3D = _cached_nodes_by_item_id.get(item_id, null)
	_notify_web_visit_point(idx, item_id, node, path.size())


func _notify_web_visit_point(index: int, item_id: int, node: Node3D, total: int) -> void:
	if not OS.has_feature("web"):
		return

	var title: String = ""
	var desc: String = ""
	var node_name: String = ""
	if node != null:
		node_name = node.name
		if "title" in node and node.title != null and str(node.title) != "":
			title = str(node.title)
		elif "item_title" in node and node.item_title != null and str(node.item_title) != "":
			title = str(node.item_title)
		else:
			title = node_name

		if "short_description" in node and node.short_description != null and str(node.short_description) != "":
			desc = str(node.short_description)
		elif "description" in node and node.description != null and str(node.description) != "":
			desc = str(node.description)

	var payload_dict := {
		"index": index,
		"itemId": item_id,
		"name": node_name,
		"title": title,
		"description": desc,
		"total": total
	}
	var json_str := JSON.stringify(payload_dict)

	var js_code := """
		(function() {
			var detail = %s;
			window.godotCurrentVisitPoint = detail;
			try {
				var evt = new CustomEvent('godot-visit', { detail: detail });
				window.dispatchEvent(evt);
			} catch(e) {}
			if (typeof window.onGodotVisit === 'function') {
				try { window.onGodotVisit(detail); } catch(e) {}
			}
			if (window.parent && window.parent !== window) {
				try {
					window.parent.postMessage({ type: 'godot-visit', data: detail }, '*');
				} catch(e) {}
			}
		})();
	""" % json_str

	JavaScriptBridge.eval(js_code)


func _get_environment() -> LivingEnvironment:
	var scene_mgr: Node = get_node_or_null("/root/LivingSceneManager") if is_inside_tree() else null
	if scene_mgr != null and scene_mgr.has_method("get_current_scene"):
		var env = scene_mgr.get_current_scene()
		if env is LivingEnvironment:
			return env
	if is_inside_tree() and get_tree() != null and get_tree().current_scene is LivingEnvironment:
		return get_tree().current_scene as LivingEnvironment
	var p: Node = get_parent()
	while p != null:
		if p is LivingEnvironment:
			return p as LivingEnvironment
		p = p.get_parent()
	return null


func _get_visit_path(env: LivingEnvironment) -> Array[int]:
	# Se visit_path ha elementi validi (> 0), usa quelli
	if env.visit_path.size() > 0:
		var valid_ids: Array[int] = []
		for id in env.visit_path:
			if id > 0:
				valid_ids.append(id)
		if not valid_ids.is_empty():
			return valid_ids

	# Fallback: raccoglie tutti i LivingObject dalla scena
	var ids: Array[int] = []
	var seen: Dictionary = {}
	var nodes := env.find_children("*", "LivingObject", true, false)
	for n in nodes:
		if n == null:
			continue
		var obj := n as LivingObject
		var id: int = obj.item_id
		if obj is LivingTargetObject:
			id = (obj as LivingTargetObject).get_effective_item_id()
		if id > 0 and not seen.has(id):
			ids.append(id)
			seen[id] = true
	return ids


func _ensure_cache(env: LivingEnvironment) -> void:
	if env == null:
		return
	if env.item_id == _cached_env_item_id and not _cached_nodes_by_item_id.is_empty():
		return

	_cached_env_item_id = env.item_id
	_cached_nodes_by_item_id.clear()

	var nodes := env.find_children("*", "LivingObject", true, false)
	for n in nodes:
		if n == null:
			continue
		var obj := n as LivingObject
		var id: int = obj.item_id
		if obj is LivingTargetObject:
			id = (obj as LivingTargetObject).get_effective_item_id()
		if id <= 0:
			continue
		if obj is LivingTargetObject and (obj as LivingTargetObject).is_scene_target():
			_cached_nodes_by_item_id[id] = obj
		elif not _cached_nodes_by_item_id.has(id):
			_cached_nodes_by_item_id[id] = obj


## Sposta la camera orbitale verso il nodo target specificato
func teleport_to_object(target_node_to_visit: Node3D, instant: bool = false) -> void:
	if target_node_to_visit == null or not is_instance_valid(target_node_to_visit):
		return

	var aabb: AABB = LivingUtils.get_node_aabb(target_node_to_visit)
	var has_geometry := aabb.size.length_squared() > 0.01

	if has_geometry:
		# L'oggetto ha una geometria 3D reale (es. modello edificio, statua):
		# orientiamo la camera attorno all'oggetto
		var obj_center := target_node_to_visit.global_transform * aabb.get_center()
		var visit_pos := obj_center + Vector3(0.0, 1.5, aabb.size.z * 0.8 + 2.0)
		if target_node_to_visit.has_method("get_visit_transform"):
			var vt: Transform3D = target_node_to_visit.get_visit_transform()
			visit_pos = vt.origin
			if is_zero_approx(visit_pos.y) and not is_zero_approx(obj_center.y):
				visit_pos.y = obj_center.y

		_apply_orbit_pose(visit_pos, obj_center, instant)
	else:
		# L'oggetto è un punto di vista / marker di camera (es. Point1, Point2, Point3, Point4):
		# La telecamera va ESATTAMENTE alla posizione globale del nodo
		var cam_pos := target_node_to_visit.global_position
		# In Godot la direzione verso cui guarda un nodo 3D è -basis.z
		var look_dir := -target_node_to_visit.global_transform.basis.z.normalized()
		if look_dir.length_squared() < 0.0001:
			look_dir = Vector3.FORWARD

		# Calcoliamo il perno orbitale verso cui guarda il punto di vista
		var pivot_point := target_position
		var to_pivot := pivot_point - cam_pos
		var proj := to_pivot.dot(look_dir)
		if proj > 1.0:
			pivot_point = cam_pos + look_dir * proj
		else:
			pivot_point = cam_pos + look_dir * maxf(to_pivot.length(), 10.0)

		_apply_orbit_pose(cam_pos, pivot_point, instant)


## Teletrasporta la camera orbitale al Transform di visita dato (compatibile con interfaccia LivingCamera)
func teleport_player_to(target_transform: Transform3D, target_node_ref: Node3D = null, instant: bool = false) -> void:
	if target_node_ref != null and is_instance_valid(target_node_ref):
		teleport_to_object(target_node_ref, instant)
		return

	var visit_pos := target_transform.origin
	var look_dir := target_transform.basis.z.normalized()
	if look_dir.length_squared() < 0.0001:
		look_dir = Vector3.FORWARD

	var pivot_point := visit_pos + look_dir * 8.0
	_apply_orbit_pose(visit_pos, pivot_point, instant)


func _apply_orbit_pose(cam_pos: Vector3, pivot: Vector3, instant: bool = false) -> void:
	_target_pan = pivot
	var cam_offset := cam_pos - _target_pan
	var dist := cam_offset.length()
	if dist > max_distance:
		max_distance = dist * 1.5
	_target_distance = clampf(dist, min_distance, max_distance)

	var desired_yaw := atan2(cam_offset.x, cam_offset.z)
	var horiz := Vector2(cam_offset.x, cam_offset.z).length()
	_target_pitch = clampf(atan2(cam_offset.y, horiz), min_pitch, max_pitch)

	_drag_velocity = Vector2.ZERO

	var dur: float = visit_transition_duration / maxf(visit_transition_speed, 0.01)

	if instant or not smooth_visit_transition or dur <= 0.01:
		_stop_visit_transition()
		_target_yaw = desired_yaw
		_current_yaw = _target_yaw
		_current_pitch = _target_pitch
		_current_distance = _target_distance
		_current_pan = _target_pan
		if camera:
			var rot := Basis(Vector3.UP, _current_yaw) * Basis(Vector3.RIGHT, _current_pitch)
			var offset := rot * Vector3(0.0, 0.0, _current_distance)
			camera.global_position = _current_pan + offset
			camera.look_at(_current_pan, Vector3.UP)
		return

	# Calcola il percorso angolare più breve verso la nuova inquadratura
	var final_yaw := _current_yaw + wrapf(desired_yaw - _current_yaw, -PI, PI)
	_target_yaw = final_yaw

	if _visit_tween and _visit_tween.is_valid():
		_visit_tween.kill()

	_is_in_visit_transition = true
	_visit_tween = create_tween().set_parallel(true).set_trans(visit_transition_trans).set_ease(visit_transition_ease)
	_visit_tween.tween_property(self, "_current_yaw", final_yaw, dur)
	_visit_tween.tween_property(self, "_current_pitch", _target_pitch, dur)
	_visit_tween.tween_property(self, "_current_distance", _target_distance, dur)
	_visit_tween.tween_property(self, "_current_pan", _target_pan, dur)
	_visit_tween.chain().tween_callback(func():
		_is_in_visit_transition = false
		_current_yaw = wrapf(_current_yaw, -PI, PI)
		_target_yaw = _current_yaw
	)
