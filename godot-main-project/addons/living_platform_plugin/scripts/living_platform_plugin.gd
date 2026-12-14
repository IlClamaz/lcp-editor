@tool
extends EditorPlugin

# Main hierarchy classes
var LIVING_ITEM_CLASS_NAME = "LivingItem"
var LIVING_ENVIRONMENT_CLASS_NAME = "LivingEnvironment"
var LIVING_AREA_CLASS_NAME = "LivingArea"
var LIVING_OBJECT_CLASS_NAME = "LivingObject"
# Classes for media visualization
var LIVING_IMAGE_CLASS_NAME = "LivingImage"
var LIVING_TEXT_CLASS_NAME = "LivingText"
var LIVING_VIDEO_CLASS_NAME = "LivingVideo"
var LIVING_3DMODEL_CLASS_NAME = "Living3DModel"
var LIVING_TARGET_CLASS_NAME = "LivingTarget"
var LIVING_3DMODEL_ANIMATED_CLASS_NAME = "Living3DModelAnimated"
var LIVING_CROWD_CLASS_NAME = "LivingCrowd"
var LIVING_SCENE_CLASS_NAME = "LivingScene"
var LIVING_CAPTION_CLASS_NAME = "LivingCaption"
var LIVING_CAPTION_LONG_CLASS_NAME = "LivingCaptionLong"
var LIVING_CAPTION_HUD_CLASS_NAME = "LivingCaptionHUD"
# Extra
var LIVING_STARGATE_CLASS_NAME = "LivingStargate"
var LIVING_AUDIO_OBJECT_CLASS_NAME = "LivingAudioObject"
var LIVING_3DMODEL_OBJECT_CLASS_NAME = "Living3DModelObject"
var LIVING_TARGET_OBJECT_CLASS_NAME = "LivingTargetObject"
var LIVING_3DMODEL_ANIMATED_OBJECT_CLASS_NAME = "Living3DModelAnimatedObject"
var LIVING_CROWD_OBJECT_CLASS_NAME = "LivingCrowdObject"
var LIVING_CONTAINER_MODEL_OBJECT_CLASS_NAME = "LivingContainerModelObject"
var LIVING_STARGATE_OBJECT_CLASS_NAME = "LivingStargateObject"
var LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME = "LivingFlatMediaObject"
var LIVING_IMAGE_OBJECT_CLASS_NAME = "LivingImageObject"
var LIVING_VIDEO_OBJECT_CLASS_NAME = "LivingVideoObject"
var LIVING_SLIDESHOW_OBJECT_CLASS_NAME = "LivingSlideShowObject"
var LIVING_VIDEO360_OBJECT_CLASS_NAME = "LivingVideo360Object"
var LIVING_AUDIO_CLASS_NAME = "LivingAudio"

const CURATOR_DOCK_SCRIPT_PATH := "res://addons/living_platform_plugin/scripts/curator_dock/curator_dock.gd"

var _settings: LivingEditorSettings
var _scene_setup: LivingSceneSetup
var _remote: LivingRemoteSceneService
var _instantiator: LivingEnvironmentInstantiator
var _dl_progress: LivingDownloadProgress
var _editor_hooks: LivingEditorHooks
var _updater: LivingPluginUpdater
var _tools_menu: LivingToolsMenu
var _curator_dock: Control


func _enable_plugin() -> void:
	# Add autoloads here.
	pass


func _disable_plugin() -> void:
	# Remove autoloads here.
	pass


func _enter_tree() -> void:
	# Initialization of the plugin goes here.
	# Add the new type with a name, a parent type, a script and an icon.
	# SceneItem and its subclasses
	add_custom_type(LIVING_ITEM_CLASS_NAME, "Node3D", preload("core/living_item.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_ENVIRONMENT_CLASS_NAME, LIVING_ITEM_CLASS_NAME, preload("core/living_environment.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_AREA_CLASS_NAME, LIVING_ITEM_CLASS_NAME, preload("core/living_area.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_OBJECT_CLASS_NAME, LIVING_ITEM_CLASS_NAME, preload("core/LivingObjects/living_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_AUDIO_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_audio_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_3DMODEL_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_3dmodel_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_TARGET_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_target_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_3DMODEL_ANIMATED_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_3dmodel_animated_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_CROWD_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_crowd_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_CONTAINER_MODEL_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_container_model_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_STARGATE_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_stargate_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_flat_media_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_IMAGE_OBJECT_CLASS_NAME, LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_image_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_VIDEO_OBJECT_CLASS_NAME, LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_video_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_SLIDESHOW_OBJECT_CLASS_NAME, LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_slideshow_object.gd"), preload("../LCLogo.png"))
	add_custom_type(LIVING_VIDEO360_OBJECT_CLASS_NAME, LIVING_OBJECT_CLASS_NAME, preload("core/LivingObjects/living_video360_object.gd"), preload("../LCLogo.png"))

	# Classes for media visualization
	add_custom_type(LIVING_IMAGE_CLASS_NAME, "MeshInstance3D", preload("media/image/living_image.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_SCENE_CLASS_NAME, "Node3D", preload("media/scene/living_scene.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_TEXT_CLASS_NAME, "MeshInstance3D", preload("media/text/living_text.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_VIDEO_CLASS_NAME, "Sprite3D", preload("media/video/living_video.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_3DMODEL_CLASS_NAME, "Node3D", preload("media/model3d/living_3dmodel.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_TARGET_CLASS_NAME, "Node3D", preload("media/target/living_target.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_3DMODEL_ANIMATED_CLASS_NAME, "CharacterBody3D", preload("media/model3d/living_3dmodel_animated.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_CROWD_CLASS_NAME, "Node3D", preload("media/crowd/living_crowd.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_STARGATE_CLASS_NAME, "Node3D", preload("media/stargate/living_stargate.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_AUDIO_CLASS_NAME, "AudioStreamPlayer3D", preload("media/audio/living_audio.gd"), preload("../icon.svg"))

	# Classes for captions and HUD
	add_custom_type(LIVING_CAPTION_CLASS_NAME, "Node3D", preload("ui/living_caption/living_caption.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_CAPTION_LONG_CLASS_NAME, LIVING_CAPTION_CLASS_NAME, preload("ui/living_caption/living_caption_long.gd"), preload("../icon.svg"))
	add_custom_type(LIVING_CAPTION_HUD_CLASS_NAME, LIVING_CAPTION_CLASS_NAME, preload("ui/living_caption/living_caption_hud.gd"), preload("../icon.svg"))

	# Initialize shared editor services (work independently of the Curator Dock UI)
	var ei := get_editor_interface()
	_settings = LivingEditorSettings.new()
	_scene_setup = LivingSceneSetup.new()
	_remote = LivingRemoteSceneService.new()
	_remote.bind_settings(_settings)
	_instantiator = LivingEnvironmentInstantiator.new()
	_instantiator.configure(ei, _settings, _scene_setup)
	_dl_progress = LivingDownloadProgress.new()
	_editor_hooks = LivingEditorHooks.new()
	_editor_hooks.bind(ei, get_undo_redo(), _settings, self)
	_updater = LivingPluginUpdater.new()

	var dock_available := ResourceLoader.exists(CURATOR_DOCK_SCRIPT_PATH)
	var show_dock := dock_available and _settings.load_show_curator_dock(ei)

	_tools_menu = LivingToolsMenu.new()
	_tools_menu.register(
		self,
		ei,
		_settings,
		_scene_setup,
		_instantiator,
		_remote,
		_dl_progress,
		_updater,
		dock_available,
		show_dock
	)
	_tools_menu.toggle_dock_requested.connect(_on_toggle_curator_dock)

	if show_dock:
		_mount_curator_dock()

	call_deferred("_check_plugin_updates_on_startup")


func _exit_tree() -> void:
	_unmount_curator_dock()

	if _tools_menu != null:
		if _tools_menu.toggle_dock_requested.is_connected(_on_toggle_curator_dock):
			_tools_menu.toggle_dock_requested.disconnect(_on_toggle_curator_dock)
		_tools_menu.unregister()
		_tools_menu = null

	if _dl_progress != null:
		_dl_progress.stop()
		_dl_progress = null

	if _editor_hooks != null:
		_editor_hooks.unbind()
		_editor_hooks = null

	_instantiator = null
	_remote = null
	_scene_setup = null
	_settings = null
	_updater = null

	# Clean-up of the plugin goes here.
	# Always remember to remove it from the engine when deactivated.
	remove_custom_type(LIVING_AUDIO_CLASS_NAME)
	remove_custom_type(LIVING_STARGATE_CLASS_NAME)

	remove_custom_type(LIVING_CAPTION_HUD_CLASS_NAME)
	remove_custom_type(LIVING_CAPTION_LONG_CLASS_NAME)
	remove_custom_type(LIVING_CAPTION_CLASS_NAME)
	remove_custom_type(LIVING_TARGET_CLASS_NAME)
	remove_custom_type(LIVING_3DMODEL_CLASS_NAME)
	remove_custom_type(LIVING_VIDEO_CLASS_NAME)
	remove_custom_type(LIVING_TEXT_CLASS_NAME)
	remove_custom_type(LIVING_IMAGE_CLASS_NAME)

	remove_custom_type(LIVING_VIDEO360_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_SLIDESHOW_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_VIDEO_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_IMAGE_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_FLAT_MEDIA_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_3DMODEL_ANIMATED_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_CROWD_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_CONTAINER_MODEL_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_TARGET_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_3DMODEL_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_AUDIO_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_STARGATE_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_OBJECT_CLASS_NAME)
	remove_custom_type(LIVING_AREA_CLASS_NAME)
	remove_custom_type(LIVING_ENVIRONMENT_CLASS_NAME)
	remove_custom_type(LIVING_ITEM_CLASS_NAME)


func _on_toggle_curator_dock(show: bool) -> void:
	if _settings != null:
		_settings.save_show_curator_dock(get_editor_interface(), show)
	if show:
		_mount_curator_dock()
	else:
		_unmount_curator_dock()
	if _tools_menu != null:
		_tools_menu.set_dock_checked(_curator_dock != null)


func _mount_curator_dock() -> void:
	if _curator_dock != null and is_instance_valid(_curator_dock):
		return
	if not ResourceLoader.exists(CURATOR_DOCK_SCRIPT_PATH):
		return
	var dock_script := load(CURATOR_DOCK_SCRIPT_PATH) as Script
	if dock_script == null:
		push_warning("LivingPlatform: Could not load Curator Dock script at %s" % CURATOR_DOCK_SCRIPT_PATH)
		return
	var dock: Control = dock_script.new()
	dock.editor_interface = get_editor_interface()
	dock.undo_redo = get_undo_redo()
	dock.settings = _settings
	dock.remote = _remote
	dock.scene_setup = _scene_setup
	dock.inst = _instantiator
	dock.hooks = _editor_hooks
	dock.dl = _dl_progress
	dock.updater = _updater
	dock.tools_menu = _tools_menu
	dock.name = "Curator"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	_curator_dock = dock


func _unmount_curator_dock() -> void:
	if _curator_dock != null and is_instance_valid(_curator_dock):
		remove_control_from_docks(_curator_dock)
		_curator_dock.queue_free()
	_curator_dock = null


func _check_plugin_updates_on_startup() -> void:
	if _updater == null or _settings == null or not is_inside_tree():
		return
	var repo := _settings.load_github_repo(get_editor_interface())
	var res := await _updater.check_for_updates(self, repo)
	if res.get("update_available", false):
		push_warning("LivingPlatform: C'è una nuova versione del plugin disponibile (%s). Usa Project -> Tools -> Living Culture Platform per aggiornare." % str(res.get("latest_version", "")))
