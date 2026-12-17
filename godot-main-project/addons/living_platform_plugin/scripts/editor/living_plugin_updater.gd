@tool
extends RefCounted
class_name LivingPluginUpdater

## Checks GitHub Releases for newer versions of Living Platform Plugin
## and installs release zip packages into res://addons/living_platform_plugin/.

signal check_finished(ok: bool, update_available: bool, latest_version: String, message: String)
signal update_progress(status_text: String)
signal update_finished(ok: bool, message: String)

const PLUGIN_CFG_PATH := "res://addons/living_platform_plugin/plugin.cfg"
const PLUGIN_DEST_ROOT := "res://addons/living_platform_plugin"
const BUNDLED_CA_PATH := "res://addons/living_platform_plugin/certs/cacert.pem"
const TEMP_ZIP_PATH := "user://lcp_plugin_update.zip"

var current_version: String = "0.0.0"
var latest_version: String = ""
var latest_release_url: String = ""
var latest_release_notes: String = ""
var latest_download_url: String = ""
var update_available: bool = false
var is_busy: bool = false
var _bundled_tls_options: TLSOptions
var _bundled_tls_checked: bool = false


func get_installed_version() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PLUGIN_CFG_PATH) == OK:
		current_version = str(cfg.get_value("plugin", "version", "0.0.0")).strip_edges()
	return current_version


func check_for_updates(host: Node, repo_slug: String) -> Dictionary:
	if host == null or not host.is_inside_tree():
		return {"ok": false, "update_available": false, "latest_version": "", "message": "Host not in tree"}

	get_installed_version()
	var slug := _normalize_repo_slug(repo_slug)
	if slug == "":
		var err_res := {"ok": false, "update_available": false, "latest_version": "", "message": "Invalid GitHub repo"}
		check_finished.emit(false, false, "", err_res["message"])
		return err_res

	is_busy = true
	var api_url := "https://api.github.com/repos/%s/releases/latest" % slug
	var headers := PackedStringArray([
		"User-Agent: LivingPlatformPlugin",
		"Accept: application/vnd.github+json"
	])

	var res := await _http_get_bytes(host, api_url, headers, 15.0)
	is_busy = false

	if not res.get("ok", false):
		var code := int(res.get("code", 0))
		var msg := "No releases found on GitHub (%s)." % slug if code == 404 else str(res.get("error", "Connection error"))
		update_available = false
		check_finished.emit(code == 404, false, "", msg)
		return {"ok": code == 404, "update_available": false, "latest_version": "", "message": msg}

	var body_text: String = (res["body"] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(body_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		var msg := "Invalid GitHub API response."
		check_finished.emit(false, false, "", msg)
		return {"ok": false, "update_available": false, "latest_version": "", "message": msg}

	var data := parsed as Dictionary
	var tag := str(data.get("tag_name", "")).strip_edges()
	if tag == "":
		tag = str(data.get("name", "")).strip_edges()

	latest_version = tag
	latest_release_url = str(data.get("html_url", ""))
	latest_release_notes = str(data.get("body", "")).strip_edges()
	latest_download_url = _pick_download_url(data)
	update_available = _is_newer_version(latest_version, current_version)

	var status_msg := ""
	if update_available:
		status_msg = "A new plugin version is available (%s)" % latest_version
	else:
		status_msg = "Plugin is up to date (%s)" % current_version

	check_finished.emit(true, update_available, latest_version, status_msg)
	return {
		"ok": true,
		"update_available": update_available,
		"latest_version": latest_version,
		"message": status_msg,
	}


func download_and_install_update(host: Node, repo_slug: String = "") -> Dictionary:
	if is_busy:
		return {"ok": false, "message": "Update already in progress."}
	if host == null or not host.is_inside_tree():
		return {"ok": false, "message": "Host not in tree."}

	if latest_download_url == "" and repo_slug != "":
		var chk := await check_for_updates(host, repo_slug)
		if not chk.get("ok", false):
			update_finished.emit(false, str(chk.get("message", "Failed checking updates.")))
			return {"ok": false, "message": str(chk.get("message", "Failed checking updates."))}

	if latest_download_url == "":
		var no_url := "No downloadable release archive found."
		update_finished.emit(false, no_url)
		return {"ok": false, "message": no_url}

	is_busy = true
	update_progress.emit("Downloading release %s from GitHub..." % latest_version)

	var headers := PackedStringArray([
		"User-Agent: LivingPlatformPlugin",
		"Accept: application/octet-stream"
	])
	var dl_res := await _http_get_bytes(host, latest_download_url, headers, 120.0)
	if not dl_res.get("ok", false):
		is_busy = false
		var err := "Download failed: %s" % str(dl_res.get("error", "Unknown"))
		update_finished.emit(false, err)
		return {"ok": false, "message": err}

	var f := FileAccess.open(TEMP_ZIP_PATH, FileAccess.WRITE)
	if f == null:
		is_busy = false
		var err := "Unable to write temporary archive %s" % TEMP_ZIP_PATH
		update_finished.emit(false, err)
		return {"ok": false, "message": err}
	f.store_buffer(dl_res["body"] as PackedByteArray)
	f.close()

	update_progress.emit("Extracting and installing update...")
	var install_res := _extract_plugin_from_zip(TEMP_ZIP_PATH)
	if FileAccess.file_exists(TEMP_ZIP_PATH):
		DirAccess.remove_absolute(TEMP_ZIP_PATH)

	is_busy = false

	if not install_res.get("ok", false):
		var err := str(install_res.get("error", "Extraction failed"))
		update_finished.emit(false, err)
		return {"ok": false, "message": err}

	get_installed_version()
	update_available = false
	var count := int(install_res.get("files", 0))
	var ok_msg := "Plugin updated to version %s (%d files). Restart or reload the project to apply all scripts." % [latest_version, count]
	update_finished.emit(true, ok_msg)
	return {"ok": true, "message": ok_msg}


func _extract_plugin_from_zip(zip_path: String) -> Dictionary:
	var reader := ZIPReader.new()
	var err := reader.open(zip_path)
	if err != OK:
		return {"ok": false, "error": "Unable to open ZIP file (%s)" % str(err)}

	var files := reader.get_files()
	var prefix := _detect_plugin_prefix_in_zip(files)
	if prefix == "<INVALID>":
		reader.close()
		return {"ok": false, "error": "Plugin structure (plugin.cfg) not found in archive."}

	var extracted := 0
	for entry in files:
		if entry.ends_with("/"):
			continue
		if prefix != "" and not entry.begins_with(prefix):
			continue

		var rel_path := entry.substr(prefix.length()) if prefix != "" else entry
		if rel_path == "" or rel_path.contains(".."):
			continue
		if rel_path.begins_with(".git/") or rel_path.contains("/__pycache__/") or rel_path.ends_with(".pyc"):
			continue

		var target_path := PLUGIN_DEST_ROOT.path_join(rel_path)
		var target_dir := target_path.get_base_dir()
		if not DirAccess.dir_exists_absolute(target_dir):
			DirAccess.make_dir_recursive_absolute(target_dir)

		var data := reader.read_file(entry)
		var out := FileAccess.open(target_path, FileAccess.WRITE)
		if out == null:
			push_warning("LivingPluginUpdater: skipped locked/unwritable file %s" % target_path)
			continue
		out.store_buffer(data)
		out.close()
		extracted += 1

	reader.close()
	return {"ok": true, "files": extracted}


func _detect_plugin_prefix_in_zip(files: PackedStringArray) -> String:
	# Prefer addons/living_platform_plugin/plugin.cfg anywhere in the archive
	for f in files:
		if f == "addons/living_platform_plugin/plugin.cfg":
			return "addons/living_platform_plugin/"
		var marker := "/addons/living_platform_plugin/plugin.cfg"
		var idx := f.find(marker)
		if idx != -1:
			return f.substr(0, idx + marker.length() - "plugin.cfg".length())

	# Fallback: plugin.cfg directly at archive root or single top-level directory
	for f in files:
		if f == "plugin.cfg":
			return ""
		if f.ends_with("/plugin.cfg") and f.count("/") == 1:
			return f.substr(0, f.length() - "plugin.cfg".length())

	return "<INVALID>"


func _pick_download_url(release: Dictionary) -> String:
	var assets = release.get("assets", [])
	if typeof(assets) == TYPE_ARRAY:
		for asset in assets:
			if typeof(asset) != TYPE_DICTIONARY:
				continue
			var name := str(asset.get("name", "")).to_lower()
			var url := str(asset.get("browser_download_url", ""))
			if name.ends_with(".zip") and url != "":
				return url
	return str(release.get("zipball_url", ""))


func _normalize_repo_slug(raw: String) -> String:
	var s := raw.strip_edges()
	s = s.trim_suffix(".git").trim_suffix("/")
	if s.begins_with("https://github.com/"):
		s = s.substr("https://github.com/".length())
	elif s.begins_with("http://github.com/"):
		s = s.substr("http://github.com/".length())
	var parts := s.split("/", false)
	if parts.size() >= 2:
		return "%s/%s" % [parts[0], parts[1]]
	return ""


func _is_newer_version(remote_ver: String, local_ver: String) -> bool:
	var r := _parse_semver(remote_ver)
	var l := _parse_semver(local_ver)
	if r.is_empty():
		return false
	var max_len := maxi(r.size(), l.size())
	for i in range(max_len):
		var rv := r[i] if i < r.size() else 0
		var lv := l[i] if i < l.size() else 0
		if rv > lv:
			return true
		if rv < lv:
			return false
	return false


func _parse_semver(ver: String) -> Array[int]:
	var clean := ver.strip_edges()
	if clean.begins_with("v") or clean.begins_with("V"):
		clean = clean.substr(1)
	var dash_idx := clean.find("-")
	if dash_idx != -1:
		clean = clean.substr(0, dash_idx)
	var out: Array[int] = []
	for part in clean.split(".", false):
		if part.is_valid_int():
			out.append(int(part))
		else:
			var digits := ""
			for i in range(part.length()):
				var ch := part[i]
				if ch >= "0" and ch <= "9":
					digits += ch
				else:
					break
			out.append(int(digits) if digits != "" else 0)
	return out


func _get_bundled_tls_options() -> TLSOptions:
	if _bundled_tls_checked:
		return _bundled_tls_options
	_bundled_tls_checked = true
	if not FileAccess.file_exists(BUNDLED_CA_PATH):
		return null
	var pem := FileAccess.get_file_as_string(BUNDLED_CA_PATH)
	if pem.strip_edges() == "":
		return null
	var cert := X509Certificate.new()
	if cert.load_from_string(pem) != OK:
		return null
	_bundled_tls_options = TLSOptions.client(cert)
	return _bundled_tls_options


func _http_get_bytes(host: Node, url: String, headers: PackedStringArray, timeout_sec: float) -> Dictionary:
	var res := await _http_get_bytes_once(host, url, headers, timeout_sec, null)
	if not res.get("ok", false) and int(res.get("result", -1)) == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
		var fallback_tls := _get_bundled_tls_options()
		if fallback_tls != null:
			res = await _http_get_bytes_once(host, url, headers, timeout_sec, fallback_tls)
	return res


func _http_get_bytes_once(
	host: Node,
	url: String,
	headers: PackedStringArray,
	timeout_sec: float,
	tls_options: TLSOptions
) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout_sec
	req.max_redirects = 8
	if tls_options != null:
		req.set_tls_options(tls_options)
	host.add_child(req)

	var state := {"done": false, "ok": false, "code": 0, "result": -1, "body": PackedByteArray(), "error": ""}
	req.request_completed.connect(func(result: int, response_code: int, _resp_headers: PackedStringArray, body: PackedByteArray):
		state["done"] = true
		state["code"] = response_code
		state["result"] = result
		if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
			state["ok"] = true
			state["body"] = body
		else:
			state["error"] = "HTTP %d (result %d)" % [response_code, result]
	, CONNECT_ONE_SHOT)

	var err := req.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		req.queue_free()
		return {"ok": false, "code": 0, "result": -1, "body": PackedByteArray(), "error": "Request error %d" % err}

	while not state["done"]:
		if not is_instance_valid(host) or not host.is_inside_tree():
			break
		await host.get_tree().process_frame

	if is_instance_valid(req):
		req.queue_free()
	return state
