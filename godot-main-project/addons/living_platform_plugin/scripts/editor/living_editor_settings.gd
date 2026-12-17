@tool
extends RefCounted
class_name LivingEditorSettings

## Editor-only access to the edited LivingEnvironment and persisted plugin settings.
## No UI. No remote I/O.

const KEY_OMEKA_URL := "living_platform/omeka_url_default"
const LEGACY_KEY_OMEKA_URL := "curator/omeka_url_default"
const DEFAULT_OMEKA_URL := "omekadev.livingculture.it"

const KEY_SHOW_CURATOR_DOCK := "living_platform/show_curator_dock"
const KEY_GITHUB_REPO := "living_platform/github_repo"
const DEFAULT_GITHUB_REPO := "IlClamaz/lcp-editor"
const KEY_ENV_PWD_PREFIX := "living_platform/save_pwd_env_"
const LEGACY_KEY_ENV_PWD_PREFIX := "curator/save_pwd_env_"
const KEY_DEFAULT_NEXTCLOUD_PWD := "living_platform/nextcloud_default_pwd"


func get_environment(editor_interface: EditorInterface) -> LivingEnvironment:
	if editor_interface == null:
		return null
	var sr := editor_interface.get_edited_scene_root()
	if sr == null:
		return null
	return sr as LivingEnvironment if sr is LivingEnvironment else null


func edited_scene_root(editor_interface: EditorInterface) -> Node:
	return null if editor_interface == null else editor_interface.get_edited_scene_root()


func load_global_default_url(editor_interface: EditorInterface) -> String:
	if editor_interface == null:
		return DEFAULT_OMEKA_URL
	var es := editor_interface.get_editor_settings()
	for key in [KEY_OMEKA_URL, LEGACY_KEY_OMEKA_URL]:
		if es.has_setting(key):
			var saved := str(es.get_setting(key)).strip_edges()
			if saved != "":
				return saved
	return DEFAULT_OMEKA_URL


func save_global_default_url(editor_interface: EditorInterface, url: String) -> void:
	if editor_interface == null:
		return
	var es := editor_interface.get_editor_settings()
	es.set_setting(KEY_OMEKA_URL, url)


func apply_global_url_to_current_scene(editor_interface: EditorInterface, url: String) -> void:
	var env := get_environment(editor_interface)
	if env == null:
		return
	var new_url := url.strip_edges()
	if new_url == "":
		return
	if str(env.OMEKA_BASE_URL).strip_edges() == new_url:
		return
	env.OMEKA_BASE_URL = new_url


func load_default_nextcloud_password(editor_interface: EditorInterface) -> String:
	if editor_interface == null:
		return ""
	var es := editor_interface.get_editor_settings()
	if es.has_setting(KEY_DEFAULT_NEXTCLOUD_PWD):
		return str(es.get_setting(KEY_DEFAULT_NEXTCLOUD_PWD)).strip_edges()
	return ""


func save_default_nextcloud_password(editor_interface: EditorInterface, pwd: String) -> void:
	if editor_interface == null:
		return
	var es := editor_interface.get_editor_settings()
	es.set_setting(KEY_DEFAULT_NEXTCLOUD_PWD, pwd.strip_edges())


func has_explicit_env_password(editor_interface: EditorInterface, env_id: int) -> bool:
	if editor_interface == null or env_id <= 0:
		return false
	var es := editor_interface.get_editor_settings()
	for prefix: String in [KEY_ENV_PWD_PREFIX, LEGACY_KEY_ENV_PWD_PREFIX]:
		var key: String = prefix + str(env_id)
		if es.has_setting(key) and str(es.get_setting(key)).strip_edges() != "":
			return true
	return false


func load_env_password(editor_interface: EditorInterface, env_id: int) -> String:
	if editor_interface == null:
		return ""
	var es := editor_interface.get_editor_settings()
	if env_id > 0:
		for prefix: String in [KEY_ENV_PWD_PREFIX, LEGACY_KEY_ENV_PWD_PREFIX]:
			var key: String = prefix + str(env_id)
			if es.has_setting(key):
				var per_env := str(es.get_setting(key)).strip_edges()
				if per_env != "":
					return per_env
	return load_default_nextcloud_password(editor_interface)


func save_env_password(editor_interface: EditorInterface, env_id: int, pwd: String) -> void:
	if editor_interface == null or env_id <= 0:
		return
	var es := editor_interface.get_editor_settings()
	es.set_setting(KEY_ENV_PWD_PREFIX + str(env_id), pwd.strip_edges())


static func is_auth_error(msg: String) -> bool:
	var lower := msg.to_lower()
	return "401" in lower or "unauthorized" in lower


func load_show_curator_dock(editor_interface: EditorInterface) -> bool:
	if editor_interface == null:
		return true
	var es := editor_interface.get_editor_settings()
	if es.has_setting(KEY_SHOW_CURATOR_DOCK):
		return bool(es.get_setting(KEY_SHOW_CURATOR_DOCK))
	return true


func save_show_curator_dock(editor_interface: EditorInterface, show: bool) -> void:
	if editor_interface == null:
		return
	var es := editor_interface.get_editor_settings()
	es.set_setting(KEY_SHOW_CURATOR_DOCK, show)


func load_github_repo(editor_interface: EditorInterface) -> String:
	if editor_interface == null:
		return DEFAULT_GITHUB_REPO
	var es := editor_interface.get_editor_settings()
	if es.has_setting(KEY_GITHUB_REPO):
		var saved := str(es.get_setting(KEY_GITHUB_REPO)).strip_edges()
		if saved != "":
			return saved
	return DEFAULT_GITHUB_REPO


func save_github_repo(editor_interface: EditorInterface, repo_slug: String) -> void:
	if editor_interface == null:
		return
	var es := editor_interface.get_editor_settings()
	es.set_setting(KEY_GITHUB_REPO, repo_slug.strip_edges())
