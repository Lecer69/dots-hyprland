#!/usr/bin/env python3
# Manages the wallpaper library in ~/.config/lis/wallpapers
# scan: migrates old per-monitor copies and legacy presets, prints library and previews as JSON
# add <paths...>: copies media files into the library (reusing identical files) and prints the paths as JSON
# previews [paths...]: makes missing previews in parallel and prints them as JSON
# save-preset [--old <path>] [--disabled|--enabled] [--group <name>] <name> <monitor> <path>...: writes a preset JSON file
# delete-preset <path>: removes a preset JSON file
# save-order <path>...: saves the order presets are shown in
# dedupe [--apply]: reports identical library files and, with --apply, merges and rewrites paths
# remove-media <path...>: deletes unused library images
# migrate-monitors: rewrites legacy connector keys as descriptions from hyprctl
# watch: prints a line when the library folder changes

import concurrent.futures
import ctypes
import hashlib
import json
import os
import re
import select
import shutil
import subprocess
import sys
import threading
import time

HOME = os.path.expanduser("~")
LIB_DIR = os.path.join(HOME, ".config", "lis", "wallpapers")
LEGACY_PRESETS = os.path.join(HOME, ".config", "lis", "wallpaper-presets.json")
PREVIEW_DIR = os.path.join(HOME, ".cache", "lis", "wallpaper-previews")
ORDER_FILE = os.path.join(HOME, ".config", "lis", "wallpaper-order.json")
STATE_FILE = os.path.join(HOME, ".config", "lis", "wallpaper-state.json")
PREVIEW_SIZE = "1920x1920"
PREVIEW_VERSION = "4"
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".jxl", ".bmp"}
MEDIA_EXTS = IMAGE_EXTS
OLD_COPY = re.compile(r"^[A-Za-z0-9-]+\.\d{10,}\.(.+)$")
DRAWN_BY = re.compile(r"original[ _-]*drawn[ _-]*by", re.I)


def expand(path):
    return os.path.abspath(os.path.expanduser(path)) if isinstance(path, str) and path else ""


def clean_media_name(name):
    name = name.replace(",", "_").replace("\n", "_").replace("\r", "_")
    return name.strip() or "wallpaper"


def clean_preset_stem(name):
    stem = name.strip()
    stem = re.sub(r"[/\\\x00-\x1f,]+", "_", stem)
    stem = stem.strip().strip(".")
    return stem or "preset"


def unique_path(directory, name):
    base, ext = os.path.splitext(name)
    path = os.path.join(directory, name)
    n = 2
    while os.path.exists(path):
        path = os.path.join(directory, "%s-%d%s" % (base, n, ext))
        n += 1
    return path


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp, path)


def read_order():
    try:
        with open(ORDER_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return []
    if isinstance(data, dict):
        data = data.get("presets")
    if not isinstance(data, list):
        return []
    return [name for name in data if isinstance(name, str) and name.endswith(".json")]


def write_order(names):
    write_json(ORDER_FILE, names)


def rewrite(path, transform):
    try:
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return
    updated = transform(text)
    if updated is not None and updated != text:
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(updated)
        os.replace(tmp, path)


def migrate_files():
    changed = {}
    if not os.path.isdir(LIB_DIR):
        return changed
    for name in sorted(os.listdir(LIB_DIR)):
        if name.startswith("."):
            continue
        m = OLD_COPY.match(name)
        if not m:
            continue
        src = os.path.join(LIB_DIR, name)
        if not os.path.isfile(src):
            continue
        dst = unique_path(LIB_DIR, clean_media_name(m.group(1)))
        os.rename(src, dst)
        changed[src] = dst
    if not changed:
        return changed

    def preset_transform(text):
        try:
            data = json.loads(text)
        except ValueError:
            return None
        wallpapers = data.get("wallpapers")
        if isinstance(wallpapers, dict):
            for key, value in list(wallpapers.items()):
                if isinstance(value, str) and value in changed:
                    wallpapers[key] = changed[value]
        return json.dumps(data, indent=2) + "\n"

    rewrite(LEGACY_PRESETS, preset_transform)
    for name in os.listdir(LIB_DIR):
        if name.endswith(".json") and not name.startswith("."):
            rewrite(os.path.join(LIB_DIR, name), preset_transform)
    return changed


def migrate_legacy_presets():
    if not os.path.isfile(LEGACY_PRESETS):
        return 0
    try:
        with open(LEGACY_PRESETS, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return 0
    presets = data.get("presets") if isinstance(data, dict) else None
    if not isinstance(presets, list):
        return 0
    migrated = 0
    for preset in presets:
        if not isinstance(preset, dict):
            continue
        name = str(preset.get("name", "")).strip()
        wallpapers = preset.get("wallpapers")
        if not name or not isinstance(wallpapers, dict):
            continue
        clean = {}
        for monitor, path in wallpapers.items():
            if isinstance(monitor, str) and isinstance(path, str) and path:
                clean[monitor] = expand(path)
        if not clean:
            continue
        dst = os.path.join(LIB_DIR, clean_preset_stem(name) + ".json")
        if os.path.exists(dst):
            continue
        write_json(dst, {"name": name, "wallpapers": clean})
        migrated += 1
    try:
        os.remove(LEGACY_PRESETS)
    except OSError:
        pass
    return migrated


def title_for(name):
    base = os.path.splitext(name)[0]
    if DRAWN_BY.search(base):
        return ""
    base = re.sub(r"_+", " ", base)
    base = re.sub(r"\s+", " ", base).strip()
    return base or name


def read_preset(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    name = data.get("name")
    wallpapers = data.get("wallpapers")
    if not isinstance(name, str) or not name.strip() or not isinstance(wallpapers, dict):
        return None
    clean = {}
    for monitor, wallpaper in wallpapers.items():
        if isinstance(monitor, str) and isinstance(wallpaper, str) and wallpaper:
            clean[monitor] = expand(wallpaper)
    group = data.get("group", "")
    if not isinstance(group, str):
        group = ""
    return {
        "name": name.strip(),
        "group": group.strip(),
        "wallpapers": clean,
        "enabled": data.get("enabled", True) is not False,
    }


def preview_key(source):
    return hashlib.md5(source.encode("utf-8")).hexdigest()


def stamp_for(source):
    st = os.stat(source)
    return "%s:%d:%d" % (PREVIEW_VERSION, int(st.st_mtime), st.st_size)


def preview_paths(source):
    key = preview_key(source)
    return (
        os.path.join(PREVIEW_DIR, key + ".jpg"),
        os.path.join(PREVIEW_DIR, key + ".json"),
    )


def read_preview_meta(source):
    if not source or not os.path.isfile(source):
        return None
    out, meta_path = preview_paths(source)
    try:
        with open(meta_path, "r", encoding="utf-8") as f:
            meta = json.load(f)
        stamp = stamp_for(source)
    except (OSError, ValueError):
        return None
    if not isinstance(meta, dict) or meta.get("stamp") != stamp:
        return None
    if not os.path.isfile(out) or os.path.getsize(out) == 0:
        return None
    return {
        "path": out,
        "stamp": stamp,
        "width": int(meta.get("width") or 0),
        "height": int(meta.get("height") or 0),
    }


def magick_command():
    tool = shutil.which("magick")
    if tool:
        return [tool]
    tool = shutil.which("convert")
    return [tool] if tool else []


def identify_command():
    tool = shutil.which("magick")
    if tool:
        return [tool, "identify"]
    tool = shutil.which("identify")
    if tool:
        return [tool]
    return []


def image_dimensions(path):
    cmd = identify_command()
    if not cmd:
        return None
    try:
        out = subprocess.run(cmd + ["-format", "%w %h", path],
                             stdin=subprocess.DEVNULL, capture_output=True, text=True,
                             timeout=20, check=True).stdout.strip()
        parts = out.split()
        if len(parts) >= 2:
            return int(parts[0]), int(parts[1])
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return None


def generate_preview(source):
    if not source or not os.path.isfile(source):
        return None
    cmd = magick_command()
    if not cmd:
        return None
    out, meta_path = preview_paths(source)
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    tmp = "%s.%d.%d.tmp" % (out, os.getpid(), threading.get_ident())
    try:
        subprocess.run(cmd + [
            source, "-auto-orient",
            "-resize", PREVIEW_SIZE,
            "-strip", "-quality", "92",
            "jpg:" + tmp,
        ], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=60, check=True)
        dims = image_dimensions(tmp) or (0, 0)
        os.replace(tmp, out)
        stamp = stamp_for(source)
        tmp_meta = meta_path + "." + str(os.getpid()) + "." + str(threading.get_ident())
        with open(tmp_meta, "w", encoding="utf-8") as f:
            json.dump({"stamp": stamp, "width": dims[0], "height": dims[1]}, f)
        os.replace(tmp_meta, meta_path)
        return {"path": out, "stamp": stamp, "width": dims[0], "height": dims[1]}
    except (OSError, subprocess.SubprocessError):
        for p in (tmp, meta_path + "." + str(os.getpid()) + "." + str(threading.get_ident())):
            try:
                os.remove(p)
            except OSError:
                pass
        return None


def prepare_previews(sources):
    unique = []
    seen = set()
    for source in sources:
        source = expand(source)
        if not source or source in seen or not os.path.isfile(source):
            continue
        seen.add(source)
        unique.append(source)
    todo = [source for source in unique if read_preview_meta(source) is None]
    if not todo or not magick_command():
        return 0
    workers = max(1, min(8, (os.cpu_count() or 2)))
    made = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        for result in pool.map(generate_preview, todo):
            if result is not None:
                made += 1
    return made


def remove_preview_cache(source):
    out, meta_path = preview_paths(source)
    for path in (out, meta_path, os.path.splitext(out)[0] + ".stamp"):
        try:
            os.remove(path)
        except OSError:
            pass


def prune_previews(sources):
    if not os.path.isdir(PREVIEW_DIR):
        return
    valid = {preview_key(source) for source in sources}
    for name in os.listdir(PREVIEW_DIR):
        base, ext = os.path.splitext(name)
        path = os.path.join(PREVIEW_DIR, name)
        if not os.path.isfile(path):
            continue
        if ext in (".jpg", ".json", ".stamp") and base in valid and ext != ".stamp":
            continue
        try:
            os.remove(path)
        except OSError:
            pass


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def media_files():
    if not os.path.isdir(LIB_DIR):
        return []
    out = []
    for name in sorted(os.listdir(LIB_DIR)):
        if name.startswith("."):
            continue
        path = os.path.join(LIB_DIR, name)
        if os.path.isfile(path) and os.path.splitext(name)[1].lower() in MEDIA_EXTS:
            out.append(path)
    return out


def preset_files():
    if not os.path.isdir(LIB_DIR):
        return []
    return [os.path.join(LIB_DIR, name) for name in sorted(os.listdir(LIB_DIR))
            if name.endswith(".json") and not name.startswith(".")
            and os.path.isfile(os.path.join(LIB_DIR, name))]


def read_wallpapers(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or not isinstance(data.get("wallpapers"), dict):
        return None
    return data


def referenced_paths():
    refs = {}
    for preset_path in preset_files():
        data = read_wallpapers(preset_path)
        if data is None:
            continue
        for key, value in data["wallpapers"].items():
            if not isinstance(value, str) or not value:
                continue
            path = expand(value)
            refs.setdefault(path, {"presets": [], "state": False})
            refs[path]["presets"].append((preset_path, key))
    if os.path.isfile(STATE_FILE):
        try:
            with open(STATE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            data = None
        if isinstance(data, dict):
            for value in data.values():
                if isinstance(value, str) and value:
                    path = expand(value)
                    refs.setdefault(path, {"presets": [], "state": False})["state"] = True
    return refs


def scan():
    os.makedirs(LIB_DIR, exist_ok=True)
    changed = migrate_files()
    migrate_legacy_presets()
    entries = []
    sources = []
    for name in sorted(os.listdir(LIB_DIR)):
        if name.startswith("."):
            continue
        path = os.path.join(LIB_DIR, name)
        if not os.path.isfile(path):
            continue
        ext = os.path.splitext(name)[1].lower()
        try:
            mtime = int(os.path.getmtime(path))
        except OSError:
            mtime = 0
        if ext == ".json":
            preset = read_preset(path)
            if preset is None:
                continue
            missing = []
            valid_sources = []
            for key, value in preset["wallpapers"].items():
                if os.path.isfile(value):
                    sources.append(value)
                    valid_sources.append(value)
                else:
                    missing.append(key)
            entries.append({
                "path": path,
                "name": name,
                "title": preset["name"],
                "group": preset["group"],
                "preset": True,
                "enabled": preset["enabled"],
                "wallpapers": preset["wallpapers"],
                "missing": missing,
                "mtime": mtime,
            })
        elif ext in MEDIA_EXTS:
            info = read_preview_meta(path)
            width = info["width"] if info else 0
            height = info["height"] if info else 0
            try:
                size = os.path.getsize(path)
            except OSError:
                size = 0
            sources.append(path)
            entries.append({
                "path": path,
                "name": name,
                "title": title_for(name),
                "preset": False,
                "width": width,
                "height": height,
                "size": size,
                "mtime": mtime,
            })
    order = read_order()
    rank = {name: i for i, name in enumerate(order)}
    presets = [e for e in entries if e["preset"]]
    media = [e for e in entries if not e["preset"]]
    presets.sort(key=lambda e: (rank.get(e["name"], len(order)), (e["title"] or "").lower(), e["name"].lower()))
    media.sort(key=lambda e: ((e["title"] or "").lower(), e["name"].lower()))
    entries = presets + media

    unique_sources = []
    seen = set()
    for source in sources:
        if source not in seen:
            seen.add(source)
            unique_sources.append(source)
    previews = {}
    needs = []
    for source in unique_sources:
        info = read_preview_meta(source)
        if info is not None:
            previews[source] = info
        else:
            needs.append(source)
    prune_previews(unique_sources)
    missing_paths = []
    for entry in presets:
        for key in entry["missing"]:
            path = entry["wallpapers"].get(key, "")
            if path and path not in missing_paths:
                missing_paths.append(path)
    if os.path.isfile(STATE_FILE):
        try:
            with open(STATE_FILE, "r", encoding="utf-8") as f:
                state = json.load(f)
        except (OSError, ValueError):
            state = None
        if isinstance(state, dict):
            for value in state.values():
                if isinstance(value, str) and value:
                    path = expand(value)
                    if not os.path.isfile(path) and path not in missing_paths:
                        missing_paths.append(path)
    print(json.dumps({
        "entries": entries,
        "previews": previews,
        "needsPreviews": needs,
        "missing": missing_paths,
        "migrated": len(changed),
    }))


def add(paths):
    os.makedirs(LIB_DIR, exist_ok=True)
    lib_real = os.path.realpath(LIB_DIR)
    candidates = []
    for source in paths:
        src = expand(source)
        if not src:
            continue
        if os.path.isdir(src):
            for folder, dirs, files in os.walk(src):
                dirs[:] = sorted(d for d in dirs if not d.startswith("."))
                for name in sorted(files):
                    if os.path.splitext(name)[1].lower() in MEDIA_EXTS:
                        candidates.append(os.path.join(folder, name))
        elif os.path.isfile(src):
            candidates.append(src)
    existing_by_size = {}
    hash_cache = {}
    for path in media_files():
        try:
            existing_by_size.setdefault(os.path.getsize(path), []).append(path)
        except OSError:
            pass

    def file_hash(path):
        if path not in hash_cache:
            try:
                hash_cache[path] = sha256_file(path)
            except OSError:
                hash_cache[path] = None
        return hash_cache[path]

    added = []
    for source in candidates:
        src = expand(source)
        if not os.path.isfile(src):
            continue
        ext = os.path.splitext(src)[1].lower()
        if ext not in MEDIA_EXTS:
            continue
        if os.path.realpath(os.path.dirname(src)) == lib_real:
            added.append(os.path.realpath(src))
            continue
        try:
            size = os.path.getsize(src)
            digest = file_hash(src)
        except OSError:
            continue
        dst = ""
        for candidate in existing_by_size.get(size, []):
            if file_hash(candidate) == digest:
                dst = candidate
                break
        if not dst:
            dst = unique_path(LIB_DIR, clean_media_name(os.path.basename(src)))
            shutil.copy2(src, dst)
            existing_by_size.setdefault(size, []).append(dst)
            hash_cache[dst] = digest
        added.append(dst)
    prepare_previews(added)
    print(json.dumps(added))


def previews_command(args):
    sources = list(args)
    if not sources:
        sources.extend(media_files())
        for preset_path in preset_files():
            preset = read_preset(preset_path)
            if preset is None:
                continue
            for value in preset["wallpapers"].values():
                if os.path.isfile(value):
                    sources.append(value)
    prepare_previews(sources)
    out = {}
    seen = set()
    for source in sources:
        source = expand(source)
        if not source or source in seen:
            continue
        seen.add(source)
        info = read_preview_meta(source)
        if info is not None:
            out[source] = info
    print(json.dumps({"previews": out}))


def save_preset(args):
    old_path = ""
    enabled = None
    group = None
    while args and args[0].startswith("--"):
        if args[0] == "--old":
            if len(args) < 2:
                print("missing --old path", file=sys.stderr)
                return 2
            old_path = args[1]
            args = args[2:]
        elif args[0] == "--disabled":
            enabled = False
            args = args[1:]
        elif args[0] == "--enabled":
            enabled = True
            args = args[1:]
        elif args[0] == "--group":
            if len(args) < 2:
                print("missing --group name", file=sys.stderr)
                return 2
            group = args[1].strip()
            args = args[2:]
        else:
            break
    if len(args) < 1:
        print("missing preset name", file=sys.stderr)
        return 2
    name = args[0].strip()
    if not name:
        print("empty preset name", file=sys.stderr)
        return 2
    wallpapers = {}
    rest = args[1:]
    for i in range(0, len(rest) - 1, 2):
        monitor = rest[i]
        path = rest[i + 1]
        if monitor and path:
            wallpapers[monitor] = expand(path)
    os.makedirs(LIB_DIR, exist_ok=True)
    dst = os.path.join(LIB_DIR, clean_preset_stem(name) + ".json")
    if os.path.exists(dst):
        same_old = bool(old_path) and os.path.realpath(old_path) == os.path.realpath(dst)
        if not same_old:
            print("Another preset is called " + name, file=sys.stderr)
            return 3
    prior = None
    if enabled is None or group is None:
        prior = read_preset(dst)
        if prior is None and old_path:
            prior = read_preset(old_path)
    if enabled is None:
        enabled = True if prior is None else prior.get("enabled", True) is not False
    if group is None:
        group = "" if prior is None else (prior.get("group") or "").strip()
    data = {"name": name, "wallpapers": wallpapers, "enabled": bool(enabled)}
    if group:
        data["group"] = group
    write_json(dst, data)
    if old_path and os.path.realpath(old_path) != os.path.realpath(dst):
        if os.path.dirname(os.path.realpath(old_path)) == os.path.realpath(LIB_DIR) and old_path.endswith(".json"):
            try:
                os.remove(old_path)
            except OSError:
                pass
    if os.path.isfile(ORDER_FILE):
        old_name = os.path.basename(old_path) if old_path else ""
        new_name = os.path.basename(dst)
        updated = []
        replaced = False
        for entry in read_order():
            if old_name and entry == old_name:
                if not replaced and new_name not in updated:
                    updated.append(new_name)
                replaced = True
            elif entry != new_name:
                updated.append(entry)
        if old_name == "" and new_name not in updated:
            updated.append(new_name)
        write_order(updated)
    print(json.dumps({"path": dst}))


def delete_preset(args):
    if len(args) < 1:
        print("missing preset path", file=sys.stderr)
        return 2
    path = args[0]
    real = os.path.realpath(path)
    if os.path.dirname(real) != os.path.realpath(LIB_DIR) or not real.endswith(".json"):
        print("not a preset in the library", file=sys.stderr)
        return 2
    try:
        os.remove(real)
    except OSError as e:
        print("could not delete preset:", e, file=sys.stderr)
        return 1
    if os.path.isfile(ORDER_FILE):
        name = os.path.basename(real)
        order = read_order()
        filtered = [entry for entry in order if entry != name]
        if filtered != order:
            write_order(filtered)
    print(json.dumps({"deleted": path}))


def save_order(args):
    lib_real = os.path.realpath(LIB_DIR)
    names = []
    seen = set()
    for path in args:
        real = os.path.realpath(path)
        if os.path.dirname(real) != lib_real or not real.endswith(".json") or not os.path.isfile(real):
            continue
        name = os.path.basename(real)
        if name in seen:
            continue
        seen.add(name)
        names.append(name)
    write_json(ORDER_FILE, names)
    print(json.dumps({"order": names}))


def human_size(n):
    if n >= 1024 * 1024:
        return "%.1f MB" % (n / (1024.0 * 1024.0))
    if n >= 1024:
        return "%.0f KB" % (n / 1024.0)
    return "%d bytes" % n


def dedupe(apply):
    files = media_files()
    by_size = {}
    for path in files:
        try:
            by_size.setdefault(os.path.getsize(path), []).append(path)
        except OSError:
            pass
    refs = referenced_paths()
    groups = []
    for size, same_size in sorted(by_size.items(), key=lambda item: -item[0]):
        if len(same_size) < 2:
            continue
        by_hash = {}
        for path in same_size:
            try:
                by_hash.setdefault(sha256_file(path), []).append(path)
            except OSError:
                pass
        for digest, dupes in by_hash.items():
            if len(dupes) < 2:
                continue

            def score(path):
                info = refs.get(expand(path), {})
                return (0 if info.get("state") else 1, len(os.path.basename(path)), os.path.basename(path))

            ordered = sorted(dupes, key=score)
            canonical = ordered[0]
            others = ordered[1:]
            rewrites = []
            for other in others:
                info = refs.get(expand(other), {})
                for preset_path, key in info.get("presets", []):
                    rewrites.append((preset_path, key, other, canonical))
                if info.get("state"):
                    rewrites.append((STATE_FILE, "*", other, canonical))
            state_keys = []
            if os.path.isfile(STATE_FILE):
                try:
                    with open(STATE_FILE, "r", encoding="utf-8") as f:
                        state = json.load(f)
                except (OSError, ValueError):
                    state = None
                if isinstance(state, dict):
                    for key, value in state.items():
                        if isinstance(value, str) and any(expand(value) == expand(other) for other in others):
                            state_keys.append((key, value, canonical))
            groups.append({
                "canonical": canonical,
                "others": others,
                "size": size,
                "rewrites": rewrites,
                "stateKeys": state_keys,
                "hash": digest,
            })

    if not groups:
        print("No duplicate images found.")
        return 0

    total_dupes = 0
    total_bytes = 0
    for group in groups:
        total_dupes += len(group["others"])
        total_bytes += group["size"] * len(group["others"])
        print("keep %s (%s)" % (os.path.basename(group["canonical"]), human_size(group["size"])))
        for other in group["others"]:
            print("  remove %s" % os.path.basename(other))
        for preset_path, key, other, canonical in group["rewrites"]:
            print("  rewrite %s %s: %s -> %s" % (
                os.path.basename(preset_path), key,
                os.path.basename(other), os.path.basename(canonical)))

    if not apply:
        print("Dry run: %d duplicate file%s, %s could be freed. Run with --apply." % (
            total_dupes, "" if total_dupes == 1 else "s", human_size(total_bytes)))
        return 0

    moved = {}
    for group in groups:
        canonical = group["canonical"]
        for other in group["others"]:
            moved[expand(other)] = canonical

    def rewrite_map(path, is_preset):
        if is_preset:
            try:
                with open(path, "r", encoding="utf-8") as f:
                    data = json.load(f)
            except (OSError, ValueError):
                return False
            wallpapers = data.get("wallpapers") if isinstance(data, dict) else None
            if not isinstance(wallpapers, dict):
                return False
            changed = False
            for key, value in list(wallpapers.items()):
                if isinstance(value, str) and expand(value) in moved:
                    wallpapers[key] = moved[expand(value)]
                    changed = True
            if changed:
                write_json(path, data)
            return changed
        try:
            with open(path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            return False
        if not isinstance(data, dict):
            return False
        changed = False
        for key, value in list(data.items()):
            if isinstance(value, str) and expand(value) in moved:
                data[key] = moved[expand(value)]
                changed = True
        if changed:
            write_json(path, data)
        return changed

    for preset_path in preset_files():
        rewrite_map(preset_path, True)
    rewrite_map(STATE_FILE, False)
    removed = 0
    for other, canonical in moved.items():
        try:
            os.remove(other)
            removed += 1
            remove_preview_cache(other)
        except OSError as e:
            print("could not remove %s: %s" % (other, e), file=sys.stderr)
    print("Removed %d duplicate file%s (%s freed)." % (
        removed, "" if removed == 1 else "s", human_size(total_bytes)))
    return 0


def remove_media(args):
    if not args:
        print("missing media path", file=sys.stderr)
        return 2
    lib_real = os.path.realpath(LIB_DIR)
    refs = referenced_paths()
    targets = []
    for raw in args:
        real = os.path.realpath(expand(raw))
        if os.path.dirname(real) != lib_real or os.path.splitext(real)[1].lower() not in MEDIA_EXTS:
            print("not a library image: " + raw, file=sys.stderr)
            return 2
        if not os.path.isfile(real):
            print("missing file: " + raw, file=sys.stderr)
            return 1
        if real in refs:
            print("image is in use: " + os.path.basename(real), file=sys.stderr)
            return 1
        targets.append(real)
    removed = []
    for real in targets:
        try:
            os.remove(real)
            remove_preview_cache(real)
            removed.append(real)
        except OSError as e:
            print("could not remove %s: %s" % (real, e), file=sys.stderr)
            return 1
    print(json.dumps({"removed": removed}))
    return 0


def detect_monitors():
    try:
        out = subprocess.run(["hyprctl", "monitors", "-j"], stdin=subprocess.DEVNULL,
                             capture_output=True, text=True, timeout=3, check=True).stdout
        data = json.loads(out)
    except (OSError, ValueError, subprocess.SubprocessError):
        return []
    monitors = []
    if not isinstance(data, list):
        return monitors
    for item in data:
        if not isinstance(item, dict):
            continue
        name = str(item.get("name", "")).strip()
        description = str(item.get("description", "")).strip()
        transform = int(item.get("transform", 0) or 0)
        width = int(item.get("width", 0) or 0)
        height = int(item.get("height", 0) or 0)
        portrait = (transform % 2 == 1) or (width > 0 and height > width)
        monitors.append({
            "name": name,
            "description": description,
            "orientation": "portrait" if portrait else "landscape",
        })
    return monitors


def migrate_monitors():
    monitors = detect_monitors()
    if not monitors:
        print(json.dumps({"rewritten": []}))
        return 0
    by_name = {m["name"]: m for m in monitors if m["name"]}

    def stable_key(key):
        if not isinstance(key, str):
            return key
        if key.startswith("desc:") or key.startswith("orient:"):
            return key
        name = key[5:] if key.startswith("conn:") else key
        monitor = by_name.get(name)
        if monitor is None:
            return key
        if monitor["description"]:
            return "desc:" + monitor["description"]
        if monitor["name"]:
            return "conn:" + monitor["name"]
        return "orient:" + monitor["orientation"]

    def rewrite_map(data):
        if not isinstance(data, dict):
            return None
        out = {}
        changed = False
        for key, value in data.items():
            new_key = stable_key(key)
            if new_key != key:
                changed = True
            if new_key in out:
                changed = True
                if not out[new_key] and isinstance(value, str) and value:
                    out[new_key] = value
            else:
                out[new_key] = value
        return out if changed else None

    rewritten = []
    for preset_path in preset_files():
        try:
            with open(preset_path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            continue
        if not isinstance(data, dict):
            continue
        wallpapers = rewrite_map(data.get("wallpapers"))
        if wallpapers is not None:
            data["wallpapers"] = wallpapers
            write_json(preset_path, data)
            rewritten.append(preset_path)
    if os.path.isfile(STATE_FILE):
        try:
            with open(STATE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            data = None
        if isinstance(data, dict):
            updated = rewrite_map(data)
            if updated is not None:
                write_json(STATE_FILE, updated)
                rewritten.append(STATE_FILE)
    print(json.dumps({"rewritten": rewritten}))
    return 0


def watch():
    os.makedirs(LIB_DIR, exist_ok=True)
    try:
        libc = ctypes.CDLL("libc.so.6", use_errno=True)
        init = libc.inotify_init1
        init.argtypes = [ctypes.c_int]
        init.restype = ctypes.c_int
        fd = init(os.O_CLOEXEC)
        if fd >= 0:
            add_watch = libc.inotify_add_watch
            add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
            add_watch.restype = ctypes.c_int
            mask = 0x00000002 | 0x00000004 | 0x00000008 | 0x00000040 | 0x00000080 | 0x00000100 | 0x00000200 | 0x00000400 | 0x00000800
            if add_watch(fd, LIB_DIR.encode(), mask) >= 0:
                print("ready", flush=True)
                while True:
                    try:
                        ready, _, _ = select.select([fd], [], [], 1.0)
                        if not ready:
                            continue
                        os.read(fd, 4096)
                    except InterruptedError:
                        continue
                    except OSError:
                        break
                    print("changed", flush=True)
                return 0
            os.close(fd)
    except Exception:
        pass

    def snapshot():
        items = []
        try:
            for name in sorted(os.listdir(LIB_DIR)):
                try:
                    st = os.stat(os.path.join(LIB_DIR, name))
                    items.append((name, st.st_mtime_ns, st.st_size))
                except OSError:
                    pass
        except OSError:
            pass
        return tuple(items)

    print("ready", flush=True)
    last = snapshot()
    while True:
        time.sleep(1.0)
        current = snapshot()
        if current != last:
            last = current
            print("changed", flush=True)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else "scan"
    args = sys.argv[2:]
    if command == "scan":
        scan()
        return 0
    if command == "add":
        add(args)
        return 0
    if command == "previews":
        previews_command(args)
        return 0
    if command == "save-preset":
        return save_preset(args)
    if command == "delete-preset":
        return delete_preset(args)
    if command == "save-order":
        save_order(args)
        return 0
    if command == "dedupe":
        return dedupe("--apply" in args)
    if command == "remove-media":
        return remove_media(args)
    if command == "migrate-monitors":
        return migrate_monitors()
    if command == "watch":
        return watch()
    print("unknown command: " + command, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
