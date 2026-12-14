@tool
extends RefCounted
class_name LivingEnvironmentInstantiator

## Creates a new curated LivingEnvironment scene from the base template,
## opens it in the Godot editor, ensures camera/lights, and triggers rebuild.

signal started()
signal failed(msg: String)
signal opened_new_scene(path: String)
signal rebuild_finished(success: bool, env: LivingEnvironment)

const DEFAULT_TEMPLATE_SCENE := "res://addons/living_platform_plugin/scripts/core/living_environment_root.tscn"
const DEFAULT_CURATED_DIR := "res://" + LivingConstants.SAVED_SCENES_FOLDER

var editor_interface: EditorInterface
var settings: LivingEditorSettings
var scene_setup: LivingSceneSetup

var template_scene_path: String = DEFAULT_TEMPLATE_SCENE
var curated_scenes_dir: String = DEFAULT_CURATED_DIR


func configure(
	_editor_interface: EditorInterface,
	_settings: LivingEditorSettings,
	_scene_setup: LivingSceneSetup,
	_template_scene_path: String = DEFAULT_TEMPLATE_SCENE,
	_curated_scenes_dir: String = DEFAULT_CURATED_DIR
) -> void:
	editor_interface = _editor_interface
	settings = _settings
	scene_setup = _scene_setup
	template_scene_path = _template_scene_path
	curated_scenes_dir = _curated_scenes_dir


func run(desired_env_id: int, env_name: String, omeka_url: String) -> void:
	if editor_interface == null or settings == null or scene_setup == null:
		failed.emit("Instantiator not configured")
		return

	started.emit()

	var new_path := _create_copy_from_template(desired_env_id, env_name)
	if new_path == "":
		return

	opened_new_scene.emit(new_path)
	editor_interface.open_scene_from_path(new_path)
	call_deferred("_continue_after_open", desired_env_id, omeka_url)


func _continue_after_open(desired_env_id: int, omeka_url: String) -> void:
	var env := settings.get_environment(editor_interface)
	if env == null:
		failed.emit("Cannot find LivingEnvironment after opening template copy")
		return
	_continue_on_env(env, desired_env_id, omeka_url)


func _continue_on_env(env: LivingEnvironment, desired_env_id: int, omeka_url: String) -> void:
	settings.apply_global_url_to_current_scene(editor_interface, omeka_url)
	scene_setup.ensure_all(env, settings.edited_scene_root(editor_interface))

	if int(env.item_id) != desired_env_id:
		env.item_id = desired_env_id

	if env.rebuild_completed.is_connected(_on_env_build_finished):
		env.rebuild_completed.disconnect(_on_env_build_finished)

	env.rebuild_completed.connect(_on_env_build_finished.bind(env), CONNECT_ONE_SHOT)
	env.rebuild_environment()


func _on_env_build_finished(success: bool, env: LivingEnvironment) -> void:
	rebuild_finished.emit(success, env)


func _create_copy_from_template(desired_env_id: int, env_name: String) -> String:
	if template_scene_path.strip_edges() == "":
		failed.emit("Template scene path not set")
		return ""

	var tpl := load(template_scene_path) as PackedScene
	if tpl == null:
		failed.emit("Template not found: %s" % template_scene_path)
		return ""

	var root := tpl.instantiate()
	if root == null or not (root is LivingEnvironment):
		if root != null:
			root.free()
		failed.emit("Template root is not LivingEnvironment")
		return ""

	if curated_scenes_dir.strip_edges() == "":
		root.free()
		failed.emit("Curated scenes dir not set")
		return ""

	if not DirAccess.dir_exists_absolute(curated_scenes_dir):
		var derr := DirAccess.make_dir_recursive_absolute(curated_scenes_dir)
		if derr != OK:
			root.free()
			failed.emit("Cannot create directory: %s" % curated_scenes_dir)
			return ""

	var regex := RegEx.new()
	regex.compile("[^a-zA-Z0-9_\\s-]")
	var sanitized := regex.sub(env_name, "", true)
	var safe_name := sanitized.strip_edges().to_lower().replace(" ", "_")
	if safe_name == "":
		safe_name = "env_" + str(desired_env_id)

	var date_str := Time.get_date_string_from_system()
	var fname := "%s_-_%s_-_xy.tscn" % [safe_name, date_str]
	var new_path := "%s/%s" % [curated_scenes_dir, fname]

	var counter := 1
	while FileAccess.file_exists(new_path):
		counter += 1
		fname = "%s_-_%s_-_xy_-_%d.tscn" % [safe_name, date_str, counter]
		new_path = "%s/%s" % [curated_scenes_dir, fname]

	var ps := PackedScene.new()
	var perr := ps.pack(root)
	root.free()
	if perr != OK:
		failed.emit("PackedScene.pack failed (%s)" % str(perr))
		return ""

	var serr := ResourceSaver.save(ps, new_path)
	if serr != OK:
		failed.emit("ResourceSaver.save failed (%s): %s" % [str(serr), new_path])
		return ""

	return new_path
