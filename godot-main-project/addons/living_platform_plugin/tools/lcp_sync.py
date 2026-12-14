#!/usr/bin/env python3
"""
LCP Sync Worker • Living Culture Platform
Companion script embedded in Godot and Unity plugins.
Queries the Omeka S LcpGateway endpoint, downloads media assets,
and generates a local offline lcp_manifest.json (JSON-LD format).

Usage:
    python lcp_sync.py --url https://omekas.livingculture.it --id 1696 --profile engine --dest ./downloaded_living_media
"""

import os
import sys
import json
import argparse
import urllib.request
import urllib.parse
import urllib.error
import base64
import time
import re
import zipfile

BROWSER_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"

def parse_args():
    parser = argparse.ArgumentParser(description="LCP Sync Worker for Godot and Unity")
    parser.add_argument("--url", required=True, help="Base URL of Omeka S (e.g. https://omekas.livingculture.it)")
    parser.add_argument("--id", type=int, required=True, help="Item ID to sync")
    parser.add_argument("--profile", default="engine", help="Target profile context (e.g. 'engine' or 'web')")
    parser.add_argument("--dest", required=True, help="Destination directory for downloaded assets")
    parser.add_argument("--password", default="", help="Optional Nextcloud password")
    return parser.parse_args()

def fetch_json(url):
    req = urllib.request.Request(url, headers={
        "User-Agent": BROWSER_USER_AGENT,
        "Accept": "application/ld+json, application/json, */*",
        "Cache-Control": "no-cache",
        "Pragma": "no-cache"
    })
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))

def resolve_webdav_url_and_auth(raw_url, password=""):
    token = ""
    target_url = raw_url.strip()
    
    # Check if Nextcloud public share URL: https://.../s/<token>
    m = re.match(r"^(https?://[^/]+)/s/([a-zA-Z0-9]+)(/.*)?$", target_url, re.IGNORECASE)
    if m:
        base_url = m.group(1)
        token = m.group(2)
        sub_file = m.group(3) or ""
        target_url = f"{base_url}/public.php/dav/files/{token}{sub_file}"
    elif "/public.php/dav/files/" in target_url:
        parts = target_url.split("/public.php/dav/files/")
        if len(parts) > 1:
            token = parts[1].split("/")[0]

    headers = {
        "User-Agent": BROWSER_USER_AGENT,
        "Cache-Control": "no-cache",
        "Pragma": "no-cache"
    }

    if token:
        auth_str = f"{token}:{password}".strip()
        b64 = base64.b64encode(auth_str.encode("utf-8")).decode("utf-8")
        headers["Authorization"] = f"Basic {b64}"

    return target_url, headers

def get_media_type(filename):
    ext = os.path.splitext(filename)[1].lower()
    types = {
        ".glb": "model/gltf-binary",
        ".gltf": "model/gltf+json",
        ".zip": "application/zip",
        ".pck": "application/octet-stream",
        ".ogg": "audio/ogg",
        ".wav": "audio/wav",
        ".mp3": "audio/mpeg",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".mp4": "video/mp4",
        ".webm": "video/webm",
        ".hdr": "application/octet-stream",
    }
    return types.get(ext, "application/octet-stream")

def sanitize_and_extract_zip(zip_path, extract_dir, res_extract_dir=""):
    try:
        extract_root = os.path.abspath(extract_dir)
        res_base = res_extract_dir.rstrip("/")
        with zipfile.ZipFile(zip_path, 'r') as z:
            members = z.infolist()
            deps = []
            if res_base:
                for m in members:
                    if not m.is_dir():
                        dep = m.filename.replace("\\", "/").lstrip("./")
                        if dep:
                            deps.append(dep)
                deps.sort(key=len, reverse=True)

            total = len(members)
            print(f"  [ZIP] Extracting {total} entries from {os.path.basename(zip_path)}...", flush=True)
            last_report = time.monotonic()
            for idx, member in enumerate(members, 1):
                if member.is_dir():
                    continue
                target_path = os.path.abspath(os.path.join(extract_root, member.filename))
                if os.path.commonpath([extract_root, target_path]) != extract_root:
                    continue

                os.makedirs(os.path.dirname(target_path), exist_ok=True)
                raw_data = z.read(member.filename)

                # Rewrite uid="uid://..." and internal res:// dependency paths in scene/material files
                if target_path.endswith((".tscn", ".tres", ".material")):
                    content = raw_data.decode("utf-8", errors="ignore")
                    new_content = re.sub(r'\s+uid="uid://[^"]*"', '', content)
                    if res_base:
                        for dep in deps:
                            orig_ref = f"res://{dep}"
                            if orig_ref in new_content:
                                new_content = new_content.replace(orig_ref, f"{res_base}/{dep}")
                    raw_data = new_content.encode("utf-8")

                # Only overwrite on disk if missing or content changed (preserves Godot .import cache for unchanged assets)
                needs_write = True
                if os.path.exists(target_path) and os.path.getsize(target_path) == len(raw_data):
                    with open(target_path, "rb") as existing_f:
                        if existing_f.read() == raw_data:
                            needs_write = False

                if needs_write:
                    with open(target_path, "wb") as out_f:
                        out_f.write(raw_data)
                    import_meta = target_path + ".import"
                    if os.path.exists(import_meta):
                        try:
                            os.remove(import_meta)
                        except OSError:
                            pass

                now = time.monotonic()
                if now - last_report >= 1.0 or idx == total:
                    pct = (idx / total * 100.0) if total > 0 else 100.0
                    print(f"  [ZIP] Extracting {os.path.basename(zip_path)}: {pct:.0f}% ({idx}/{total})", flush=True)
                    last_report = now

        marker_path = os.path.join(extract_root, ".lcp_zip_extracted.json")
        zip_stat = os.stat(zip_path)
        with open(marker_path, "w", encoding="utf-8") as mf:
            json.dump({
                "zip_file": os.path.basename(zip_path),
                "zip_size": zip_stat.st_size,
                "zip_mtime": zip_stat.st_mtime,
                "rewritten": True,
            }, mf)
        print(f"  [ZIP] Extracted package to {extract_dir}", flush=True)
    except Exception as e:
        print(f"  [ZIP ERROR] Failed to extract {zip_path}: {e}", file=sys.stderr, flush=True)

def download_file(url, dest_path, password=""):
    os.makedirs(os.path.dirname(dest_path), exist_ok=True)
    target_url, headers = resolve_webdav_url_and_auth(url, password)
    filename = os.path.basename(dest_path)
    
    # Cache verification: check HEAD request if local file already exists
    if os.path.exists(dest_path) and os.path.getsize(dest_path) > 0:
        try:
            head_req = urllib.request.Request(target_url, headers=headers, method="HEAD")
            with urllib.request.urlopen(head_req, timeout=10) as head_resp:
                remote_size = int(head_resp.headers.get("Content-Length", -1))
                if remote_size > 0 and os.path.getsize(dest_path) == remote_size:
                    print(f"  [Cache hit] {filename} up to date ({remote_size} bytes).", flush=True)
                    return "cached"
        except Exception:
            # If HEAD is rejected or fails, retain existing valid local file
            print(f"  [Cache hit] Retaining existing local file {filename}.", flush=True)
            return "cached"

    part_path = dest_path + ".part"
    req = urllib.request.Request(target_url, headers=headers)
    with urllib.request.urlopen(req, timeout=120) as resp:
        content_type = (resp.headers.get("Content-Type") or "").lower()
        cl_header = resp.headers.get("Content-Length")
        total_size = int(cl_header) if cl_header and cl_header.isdigit() else -1

        downloaded = 0
        start_time = time.monotonic()
        last_report = start_time
        last_pct = -1

        with open(part_path, "wb") as f:
            chunk_size = 64 * 1024
            while True:
                chunk = resp.read(chunk_size)
                if not chunk:
                    break
                f.write(chunk)
                downloaded += len(chunk)

                now = time.monotonic()
                elapsed = max(now - start_time, 0.001)
                speed_mb = (downloaded / (1024 * 1024)) / elapsed
                dl_mb = downloaded / (1024 * 1024)

                if total_size > 0:
                    pct = int((downloaded * 100) / total_size)
                    if (now - last_report >= 1.0) or (pct >= last_pct + 5 and now - last_report >= 0.25):
                        tot_mb = total_size / (1024 * 1024)
                        print(f"  [Download] {filename}: {pct}% ({dl_mb:.1f} / {tot_mb:.1f} MB) @ {speed_mb:.2f} MB/s", flush=True)
                        last_report = now
                        last_pct = pct
                else:
                    if now - last_report >= 1.0:
                        print(f"  [Download] {filename}: {dl_mb:.1f} MB @ {speed_mb:.2f} MB/s", flush=True)
                        last_report = now

        if downloaded == 0 and content_type.startswith("text/html"):
            try:
                os.remove(part_path)
            except OSError:
                pass
            print(f"  [Skip] {filename}: remote endpoint returned empty HTML folder share.", flush=True)
            return "skipped"

        if total_size > 0 and downloaded != total_size:
            raise IOError(f"Incomplete download for {filename}: got {downloaded} of {total_size} bytes")

        if downloaded > 0:
            elapsed = max(time.monotonic() - start_time, 0.001)
            speed_mb = (downloaded / (1024 * 1024)) / elapsed
            dl_mb = downloaded / (1024 * 1024)
            if total_size > 0:
                print(f"  [Download] {filename}: 100% ({dl_mb:.1f} / {dl_mb:.1f} MB) @ {speed_mb:.2f} MB/s", flush=True)
            else:
                print(f"  [Download] {filename}: done ({dl_mb:.1f} MB) @ {speed_mb:.2f} MB/s", flush=True)

        os.replace(part_path, dest_path)
    return "downloaded"

def collect_items(node, items_map=None):
    """Recursively walks the nested JSON-LD structure to collect all items."""
    if items_map is None:
        items_map = {}
    if not isinstance(node, dict):
        return items_map

    node_id = node.get("id") or node.get("o:id")
    if node_id:
        items_map[str(node_id)] = node

    for k, v in node.items():
        if isinstance(v, list):
            for child in v:
                if isinstance(child, dict):
                    collect_items(child, items_map)
        elif isinstance(v, dict):
            collect_items(v, items_map)

    return items_map

def find_media_uri(item):
    """Detects medium URI field inside an item dict."""
    candidates = ["Medium URI", "medium_uri", "has_URI", "URI", "url", "medium"]
    for c in candidates:
        for k, v in item.items():
            if c.lower() == k.lower() or c.lower() in k.lower():
                if isinstance(v, str) and (v.startswith("http://") or v.startswith("https://")):
                    return v
                elif isinstance(v, list) and len(v) > 0 and isinstance(v[0], str) and (v[0].startswith("http://") or v[0].startswith("https://")):
                    return v[0]
    return None

def find_thumbnail_uri(item):
    """Detects thumbnail URI inside an item dict."""
    candidates = ["Thumbnail URI", "thumbnail_uri", "thumbnail"]
    for c in candidates:
        for k, v in item.items():
            if c.lower() in k.lower():
                if isinstance(v, str) and (v.startswith("http://") or v.startswith("https://")):
                    return v
                elif isinstance(v, list) and len(v) > 0 and isinstance(v[0], str) and (v[0].startswith("http://") or v[0].startswith("https://")):
                    return v[0]
    return None

def first_string(val, default=""):
    if isinstance(val, list):
        for v in val:
            if isinstance(v, str) and v.strip():
                return v.strip()
        return default
    if isinstance(val, str):
        return val.strip()
    if val is not None:
        return str(val).strip()
    return default

def normalize_item_meta(item, item_id, local_media_path, media_type, local_thumb_path):
    title = first_string(item.get("Title") or item.get("title") or item.get("dcterms:title") or item.get("o:title"), f"Item #{item_id}")
    desc = first_string(item.get("Description") or item.get("description") or item.get("dcterms:description"), "")
    short_desc = first_string(item.get("Testo breve VR") or item.get("short_description"), desc)
    long_desc = first_string(item.get("Testo lungo VR") or item.get("long_description"), desc)
    ptype = first_string(item.get("Tipologia elemento di piattaforma digitale") or item.get("participatory_item_type") or item.get("lcp_form:has_participatory_item_type_f"), "")

    comp_ids = []
    if "components" in item and isinstance(item["components"], list):
        comp_ids = [int(c) for c in item["components"] if isinstance(c, (int, str)) and str(c).isdigit()]

    area_ids = []
    if "areas" in item and isinstance(item["areas"], list):
        area_ids = [int(a) for a in item["areas"] if isinstance(a, (int, str)) and str(a).isdigit()]

    # Also detect from relational nested fields
    for k, v in item.items():
        k_lower = k.lower()
        if "area" in k_lower and isinstance(v, list):
            for child in v:
                if isinstance(child, dict):
                    cid = child.get("id") or child.get("o:id")
                    if cid and int(cid) not in area_ids:
                        area_ids.append(int(cid))
        elif ("componente" in k_lower or "oggetto" in k_lower or "composed" in k_lower) and isinstance(v, list):
            for child in v:
                if isinstance(child, dict):
                    cid = child.get("id") or child.get("o:id")
                    if cid and int(cid) not in comp_ids:
                        comp_ids.append(int(cid))

    return {
        "item_id": item_id,
        "title": title,
        "description": desc,
        "short_description": short_desc,
        "long_description": long_desc,
        "catalog_description": desc,
        "participatory_item_type": ptype,
        "medium_uri": find_media_uri(item) or "",
        "thumbnail_uri": find_thumbnail_uri(item) or "",
        "media_path": local_media_path,
        "media_type": media_type,
        "media_filename": os.path.basename(local_media_path) if local_media_path else "",
        "thumbnail_path": local_thumb_path,
        "components": comp_ids,
        "areas": area_ids,
    }

def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(line_buffering=True)
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(line_buffering=True)
    args = parse_args()
    base_url = args.url.strip().rstrip("/")
    if not base_url.startswith("http://") and not base_url.startswith("https://"):
        base_url = f"https://{base_url}"
    api_url = f"{base_url}/api/lcp/{args.id}?profile={args.profile}"
    
    print(f"[LCP Sync] Querying JSON-LD from {api_url} ...")
    try:
        data = fetch_json(api_url)
    except urllib.error.HTTPError as e:
        print(f"[LCP Sync ERROR] HTTP Error {e.code}: {e.reason}", file=sys.stderr)
        try:
            body = e.read().decode("utf-8", errors="replace")
            print(f"[LCP Sync ERROR Body] {body[:500]}", file=sys.stderr)
        except Exception:
            pass
        sys.exit(1)
    except Exception as e:
        print(f"[LCP Sync ERROR] Failed to connect: {e}", file=sys.stderr)
        sys.exit(1)

    if not isinstance(data, dict):
        print(f"[LCP Sync ERROR] Unexpected response format (expected dict): {type(data)}", file=sys.stderr)
        sys.exit(1)

    if "error" in data:
        print(f"[LCP Sync ERROR] Omeka S returned error: {data['error']}", file=sys.stderr)
        sys.exit(1)

    items_map = collect_items(data)
    total_items = len(items_map)
    print(f"[LCP Sync] Connected! Found {total_items} items in the JSON-LD tree.")

    dest_dir = os.path.abspath(args.dest)
    os.makedirs(dest_dir, exist_ok=True)

    normalized_items = {}
    download_count = 0

    for item_id_str, item in items_map.items():
        item_id = int(item_id_str)
        media_uri = find_media_uri(item)
        thumb_uri = find_thumbnail_uri(item)

        local_media_res = ""
        media_type = ""
        local_thumb_res = ""

        item_folder = os.path.join(dest_dir, str(item_id))

        if media_uri:
            parsed_path = urllib.parse.urlparse(media_uri).path
            orig_filename = os.path.basename(parsed_path) or f"media_{item_id}.dat"
            
            # Match existing file convention: {item_id}-{orig_filename} or orig_filename
            prefixed_name = f"{item_id}-{orig_filename}"
            if os.path.exists(os.path.join(item_folder, prefixed_name)):
                filename = prefixed_name
            elif os.path.exists(os.path.join(item_folder, orig_filename)):
                filename = orig_filename
            else:
                filename = prefixed_name

            target_file = os.path.join(item_folder, filename)

            title = item.get("Title") or item.get("title") or f"Item #{item_id}"
            if isinstance(title, list) and len(title) > 0:
                title = title[0]

            print(f"[{download_count + 1}/{total_items}] Checking media for #{item_id} '{title}' -> {filename}...", flush=True)
            try:
                dl_status = download_file(media_uri, target_file, args.password)
                if dl_status in ("cached", "downloaded"):
                    local_media_res = f"res://downloaded_living_media/{item_id}/{filename}"
                    media_type = get_media_type(filename)
                    download_count += 1

                    # If zip, extract/rewrite package if newly downloaded, missing entry scene, or zip marker is missing/outdated
                    if filename.lower().endswith(".zip"):
                        entry_scene = os.path.join(item_folder, "LivingEnvironmentTemplate.tscn")
                        marker_path = os.path.join(item_folder, ".lcp_zip_extracted.json")
                        marker_ok = False
                        if os.path.exists(marker_path) and os.path.exists(entry_scene):
                            try:
                                with open(marker_path, "r", encoding="utf-8") as mf:
                                    mdata = json.load(mf)
                                zstat = os.stat(target_file)
                                marker_ok = (
                                    mdata.get("rewritten") is True
                                    and mdata.get("zip_size") == zstat.st_size
                                    and mdata.get("zip_mtime") == zstat.st_mtime
                                )
                            except Exception:
                                marker_ok = False
                        if dl_status == "downloaded" or not marker_ok:
                            sanitize_and_extract_zip(target_file, item_folder, f"res://downloaded_living_media/{item_id}")

            except Exception as e:
                print(f"  [Warning] Download failed for media of #{item_id}: {e}", file=sys.stderr, flush=True)

        if thumb_uri:
            orig_thumb = os.path.basename(urllib.parse.urlparse(thumb_uri).path) or f"thumb_{item_id}.jpg"
            prefixed_thumb = f"{item_id}-thumbnail-{orig_thumb}"
            if os.path.exists(os.path.join(item_folder, prefixed_thumb)):
                thumb_filename = prefixed_thumb
            elif os.path.exists(os.path.join(item_folder, orig_thumb)):
                thumb_filename = orig_thumb
            else:
                thumb_filename = prefixed_thumb

            target_thumb = os.path.join(item_folder, thumb_filename)
            try:
                thumb_status = download_file(thumb_uri, target_thumb, args.password)
                if thumb_status in ("cached", "downloaded"):
                    local_thumb_res = f"res://downloaded_living_media/{item_id}/{thumb_filename}"
            except Exception as e:
                print(f"  [Warning] Download failed for thumbnail of #{item_id}: {e}", file=sys.stderr, flush=True)

        # Build normalized friendly meta for Godot
        meta = normalize_item_meta(item, item_id, local_media_res, media_type, local_thumb_res)
        normalized_items[str(item_id)] = meta

    # Attach normalized map and events to manifest
    data["items"] = normalized_items
    if "events" not in data and isinstance(data.get("events"), list):
        data["events"] = data["events"]

    manifest_path = os.path.join(dest_dir, "lcp_manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)

    print(f"\n[LCP Sync SUCCESS] Completed! {download_count} media files processed.")
    print(f"Manifest written to: {manifest_path}")

if __name__ == "__main__":
    main()
