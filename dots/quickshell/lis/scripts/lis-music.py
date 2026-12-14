#!/usr/bin/env python3
# lis-music: the Music panel's backend
# mpv behind an MPRIS player, plus the library scan and the downloads the panel asks for
# The panel talks to it over $XDG_RUNTIME_DIR/lis-music.sock, one JSON object per line

import fcntl
import hashlib
import html
import json
import math
import os
import queue
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse

from concurrent.futures import ThreadPoolExecutor

import dbus
import dbus.service
import dbus.mainloop.glib
from gi.repository import GLib, GLibUnix

RUNTIME = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
# A distinct socket keeps a still-running daemon from an older shell reload
# from handling jobs without the current proxy, resolver and result checks.
SOCK_PATH = os.path.join(RUNTIME, "lis-music-v13.sock")
MPV_PATH = os.path.join(RUNTIME, "lis-music-v13-mpv.sock")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "lis-music")
ART_DIR = os.path.join(CACHE, "art")
TMP_DIR = os.path.join(CACHE, "tmp")

HOME = os.path.expanduser("~")
LOCAL_YTDLP = os.path.join(HOME, ".local", "share", "lis-music", "venv", "bin", "yt-dlp")
YTDLP = LOCAL_YTDLP if os.path.isfile(LOCAL_YTDLP) else (shutil.which("yt-dlp") or "yt-dlp")
AUDIO_EXT = (".mp3", ".flac", ".opus", ".ogg", ".oga", ".m4a", ".aac", ".wav", ".wma", ".mka", ".webm", ".alac")
# Only these take an embedded cover without trouble
COVER_EXT = (".mp3", ".m4a", ".flac")

PROXY_VARS = ("https_proxy", "HTTPS_PROXY", "all_proxy", "ALL_PROXY", "http_proxy", "HTTP_PROXY")
PROXY_PORTS = ("http://127.0.0.1:10808", "http://127.0.0.1:7890", "http://127.0.0.1:2080", "socks5h://127.0.0.1:1080")
SPOTIFY = re.compile(r"(?:open\.spotify\.com/(?:intl-[a-z-]+/)?|spotify:)(track|album|playlist|artist)[/:]([A-Za-z0-9]+)")
PERCENT = re.compile(r"\[\s*(?:download|ExtractAudio)\s*\]\s*([\d.]+)%")
BROWSER_UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"


def log(*parts):
    print("[lis-music]", *parts, file=sys.stderr, flush=True)


def stop_process(process):
    try:
        if getattr(process, "_lis_process_group", False):
            os.killpg(process.pid, signal.SIGKILL)
        elif process.poll() is None:
            process.kill()
    except (OSError, ProcessLookupError):
        pass


# Use the Music setting first, then the environment and local proxy defaults.
def routes(preferred=None):
    configured = (preferred or "").strip()
    found = [configured] if configured else [None]
    for proxy in [os.environ.get(name) for name in PROXY_VARS] + list(PROXY_PORTS):
        if proxy and proxy not in found:
            found.append(proxy)
    if configured and None not in found:
        found.append(None)
    return found


def browser_cookie_header(browser, domain_suffix):
    """Read only cookies for the requested site from an explicitly selected browser."""
    from yt_dlp.cookies import extract_cookies_from_browser

    browser_name, profile = browser
    jar = extract_cookies_from_browser(browser_name, profile)
    suffix = domain_suffix.lower().lstrip(".")
    cookies = []
    for cookie in jar:
        domain = (cookie.domain or "").lower().lstrip(".")
        if domain == suffix or domain.endswith("." + suffix):
            cookies.append(cookie.name + "=" + cookie.value)
    return "; ".join(cookies)


def xdg_cookie_browser():
    """Map the XDG default browser to yt-dlp's cookie-browser identifier."""
    for command in (["xdg-settings", "get", "default-web-browser"],
                    ["xdg-mime", "query", "default", "x-scheme-handler/https"]):
        try:
            result = subprocess.run(command, capture_output=True, text=True, timeout=3)
        except (OSError, subprocess.SubprocessError):
            continue
        if result.returncode != 0:
            continue
        name = os.path.basename(result.stdout.strip()).lower()
        if "zen" in name:
            return ("firefox", os.path.expanduser("~/.zen"))
        for marker, browser in (("firefox", "firefox"), ("brave", "brave"),
                                ("chromium", "chromium"), ("chrome", "chrome"),
                                ("google", "chrome"), ("vivaldi", "vivaldi"),
                                ("opera", "opera"), ("edge", "edge")):
            if marker in name:
                return (browser, None)
    return None


def curl(url, proxy, extra=(), cookie_header="", process_hook=None, cancelled=None):
    args = ["curl", "-fsSL", "--proto", "=http,https", "--connect-timeout", "4", "--max-time", "25",
            "-A", BROWSER_UA, *extra]
    args += ["--noproxy", "*"] if proxy is None else ["--proxy", proxy]
    if cookie_header:
        args += ["--cookie", "-"]
    args += ["--url", url]
    process = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               stdin=subprocess.PIPE if cookie_header else subprocess.DEVNULL)
    if process_hook:
        process_hook(process, True)
    try:
        try:
            stdout, stderr = process.communicate(input=cookie_header.encode() if cookie_header else None,
                                                 timeout=0.2)
        except subprocess.TimeoutExpired:
            while True:
                if cancelled and cancelled():
                    process.kill()
                try:
                    stdout, stderr = process.communicate(timeout=0.2)
                    break
                except subprocess.TimeoutExpired:
                    continue
        return subprocess.CompletedProcess(args, process.returncode, stdout, stderr)
    finally:
        if process_hook:
            process_hook(process, False)


def fetch(url, extra=(), preferred_proxy=None, cookie_header="", process_hook=None, cancelled=None):
    for proxy in routes(preferred_proxy):
        if cancelled and cancelled():
            return None
        result = curl(url, proxy, extra, cookie_header, process_hook, cancelled)
        if result.returncode == 0:
            return result.stdout
    return None


def fetch_to(url, path, preferred_proxy=None, process_hook=None, cancelled=None):
    for proxy in routes(preferred_proxy):
        if cancelled and cancelled():
            return False
        if curl(url, proxy, ["-o", path], process_hook=process_hook, cancelled=cancelled).returncode == 0 \
                and os.path.getsize(path) > 0:
            return True
    return False


def md5(text):
    return hashlib.md5(text.encode("utf-8", "replace")).hexdigest()


def art_key(path):
    try:
        stamp = str(os.path.getmtime(path))
    except OSError:
        stamp = ""
    return md5(path + "|" + stamp)


def art_file(path):
    return os.path.join(ART_DIR, art_key(path) + ".jpg")


def art_url(path):
    cached = art_file(path)
    if os.path.exists(cached) and os.path.getsize(cached) > 0:
        return "file://" + cached
    return ""


def extract_art(path):
    """The cover as a cached jpg; "" when the file has none"""
    art = art_file(path)
    if os.path.exists(art):
        return "file://" + art if os.path.getsize(art) > 0 else ""
    os.makedirs(ART_DIR, exist_ok=True)
    partial = art + ".part"
    result = subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", path, "-an", "-map", "0:v:0",
                             "-vf", "scale=320:-2", "-frames:v", "1", "-c:v", "mjpeg", "-q:v", "3",
                             "-f", "image2", partial], capture_output=True)
    if result.returncode == 0 and os.path.exists(partial) and os.path.getsize(partial) > 0:
        os.replace(partial, art)
        return "file://" + art
    try:
        os.unlink(partial)
    except OSError:
        pass
    # An empty file marks "none", so it isn't tried again
    open(art, "wb").close()
    return ""


def audio_duration(path):
    """Seconds in the file, 0 when ffprobe can't tell"""
    try:
        result = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json",
                                 "-show_format", path], capture_output=True, timeout=20)
        data = json.loads(result.stdout or b"{}")
        return float((data.get("format") or {}).get("duration") or 0)
    except (subprocess.SubprocessError, ValueError, OSError, TypeError):
        return 0.0


def track_info(path, with_art=False):
    try:
        result = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", path],
                                capture_output=True, timeout=20)
        data = json.loads(result.stdout or b"{}")
    except (subprocess.SubprocessError, ValueError, OSError):
        data = {}
    fmt = data.get("format") or {}
    tags = {str(k).lower(): str(v) for k, v in (fmt.get("tags") or {}).items()}
    title = tags.get("title") or ""
    artist = tags.get("artist") or tags.get("album_artist") or ""
    album = tags.get("album") or ""
    year = (tags.get("date") or "")[:4]
    if not title:
        base = os.path.splitext(os.path.basename(path))[0]
        if " - " in base:
            first, rest = base.split(" - ", 1)
            artist = artist or first
            title = rest
        else:
            title = base
    try:
        duration = float(fmt.get("duration") or 0)
    except (TypeError, ValueError):
        duration = 0
    return {
        "path": path,
        "title": title,
        "artist": artist,
        "album": album,
        "year": year,
        "duration": round(duration, 1),
        "art": extract_art(path) if with_art else art_url(path),
    }


def safe_name(text, fallback="Track"):
    text = re.sub(r"[/\\\x00-\x1f]", " ", text or "").strip()
    text = re.sub(r"\s+", " ", text)
    return text[:180] or fallback


def normalized_name(text):
    text = re.sub(r"\s*\(\d+\)$", "", text)
    return re.sub(r"[\W_]+", "", text.casefold())


ITUNES_SEARCH = "https://itunes.apple.com/search?"


def itunes_art(title, artist="", album=""):
    """Album art from the iTunes catalogue, "" when nothing matches closely"""
    title = (title or "").strip()
    if not title:
        return ""
    term = " ".join(part for part in ((artist or "").strip(), title) if part)
    query = urllib.parse.urlencode({"term": term, "media": "music", "entity": "song", "limit": "6"})
    try:
        data = json.loads(fetch(ITUNES_SEARCH + query) or b"{}")
    except ValueError:
        return ""
    wanted_title = normalized_name(title)
    wanted_artist = normalized_name((artist or "").split(",")[0])
    weak = ""
    for result in data.get("results") or []:
        if not isinstance(result, dict):
            continue
        found = normalized_name(result.get("trackName") or "")
        collection = normalized_name(result.get("collectionName") or "")
        url = result.get("artworkUrl100") or ""
        if not url:
            continue
        close = bool(found) and (found == wanted_title or found.startswith(wanted_title)
                                 or wanted_title.startswith(found))
        # A playlist entry can name the album rather than one of its tracks
        if not close and collection != wanted_title:
            continue
        url = re.sub(r"/\d+x\d+bb\.", "/600x600bb.", url)
        if not wanted_artist or wanted_artist in normalized_name(result.get("artistName") or ""):
            return url
        # A wrong artist is still better than no cover, but only on an exact title
        if found == wanted_title and not weak:
            weak = url
    return weak


def catalogue_art(path, title, artist="", album=""):
    """Fills the art cache for a file that has no embedded cover"""
    cached = art_file(path)
    if os.path.exists(cached) and os.path.getsize(cached) > 0:
        return "file://" + cached
    url = itunes_art(title, artist, album)
    if not url:
        return ""
    os.makedirs(ART_DIR, exist_ok=True)
    partial = cached + ".part"
    if fetch_to(url, partial):
        os.replace(partial, cached)
        return "file://" + cached
    try:
        os.unlink(partial)
    except OSError:
        pass
    return ""


MATCH_NOISE = {"official", "audio", "video", "lyrics", "lyric", "visualizer", "visualiser",
               "hd", "hq", "4k", "topic", "audioonly", "officialaudio", "officialvideo",
               "music", "mv", "feat", "ft"}
# Something other than the studio recording the entry names. Kept out of the score:
# a cover or a live take is the wrong audio however good its title match is.
NON_ORIGINAL_MARKERS = (
    "live", "cover", "karaoke", "tribute", "nightcore", "slowed", "sped up", "speed up",
    "playthrough", "play through", "drum", "reaction", "rocksmith", "gameplay", "fan made",
    "fanmade", "remix", "mashup", "8d audio", "instrumental", "acoustic", "guitar", "piano",
    "pitched", "bass boosted", "ai cover", "backing track", "minus", "vocals only", "vs",
    "comparison", "tab", "tutorial", "lesson", "teaser", "preview", "outtake", "demo",
    "rehearsal", "in session", "shorts", "extended", "loop", "orchestral", "replay", "replays",
    "osu", "chiptune", "8-bit", "lullaby", "music box", "ringtone", "react", "reacts", "at home",
)
# How far an upload may run from the entry's own length before it's another
# recording: a couple of seconds of intro/outro, but not another song.
DURATION_SLACK = 0.012
DURATION_LIMIT = 5.0
# A concert recording usually carries its date, e.g. "As Icicles Fall (Baltimore, MD) 8/02/16"
LIVE_DATE = re.compile(
    r"\b\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}\b"
    r"|\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{1,2}(?:st|nd|rd|th)?,? \d{2,4}\b")
ACCEPT_SCORE = 0.15


def duration_close(wanted, actual):
    """True when a file can plausibly hold the entry's own recording"""
    if not (wanted > 0 and actual > 0):
        return True
    limit = duration_limit(wanted)
    return abs(wanted - actual) <= limit


def duration_limit(wanted):
    return min(DURATION_LIMIT, max(2.5, wanted * DURATION_SLACK))


def match_text(value):
    words = re.findall(r"[\w]+", (value or "").casefold())
    return [word for word in words if word not in MATCH_NOISE]


def artist_names(entry):
    return [part.strip() for part in re.split(r",|&", entry.get("artist") or "") if part.strip()]


def artist_present(entry, candidate):
    """The upload has to name the entry's artist somewhere"""
    names = artist_names(entry)
    if not names:
        return True
    text = normalized_name((candidate.get("title") or "") + " "
                           + (candidate.get("channel") or candidate.get("uploader") or ""))
    return any(key and key in text for key in (normalized_name(name) for name in names))


def upload_authority(entry, candidate):
    """How official the upload is; only used to rank candidates that pass the checks"""
    channel = (candidate.get("channel") or candidate.get("uploader") or "").strip()
    if channel.casefold().endswith("- topic"):
        return 3
    text = normalized_name(channel)
    if any(key and key == text for key in (normalized_name(name) for name in artist_names(entry))):
        return 2
    if candidate.get("channel_is_verified"):
        return 1
    return 0


def match_score(entry, candidate):
    """How likely the candidate is the entry's own recording; None when it can't be."""
    title = entry.get("title") or ""
    wanted = match_text(title)
    if not wanted:
        return None
    name = candidate.get("title") or ""
    artist_words = set(match_text(entry.get("artist") or ""))
    words = [word for word in match_text(name) if word not in artist_words]
    # Every word of the entry's title has to be in the upload, so an album
    # version can't stand in for a remix or a remaster.
    if not set(wanted) <= set(words):
        if normalized_name(title) not in normalized_name(name):
            return None
    if not artist_present(entry, candidate):
        return None

    # Only the title and the channel say what the upload is; a description
    # mentioning a live album says nothing about the audio in the file.
    wanted_text = (title + " " + (entry.get("artist") or "")).casefold()
    upload_text = (name + " " + (candidate.get("channel") or candidate.get("uploader") or "")).casefold()
    for marker in NON_ORIGINAL_MARKERS:
        pattern = r"\b" + re.escape(marker) + r"\b"
        if re.search(pattern, upload_text) and not re.search(pattern, wanted_text):
            return None
    if LIVE_DATE.search(name) and not LIVE_DATE.search(title):
        return None

    wanted_duration = entry.get("duration") or 0
    candidate_duration = candidate.get("duration") or 0
    if not duration_close(wanted_duration, candidate_duration):
        return None
    score = upload_authority(entry, candidate) * 0.2
    if wanted_duration > 0 and candidate_duration > 0:
        limit = duration_limit(wanted_duration)
        score += 0.6 * (1 - abs(wanted_duration - candidate_duration) / limit)
    views = candidate.get("view_count") or 0
    if views > 0:
        score += 0.1 * min(1.0, math.log10(1 + views) / 7.0)
    return score


def soundcloud_own_upload(entry, candidate):
    """True when the SoundCloud uploader is the entry's artist, not a reupload"""
    uploader = normalized_name(candidate.get("uploader") or candidate.get("channel") or "")
    if not uploader:
        return False
    return any(uploader == normalized_name(name) for name in artist_names(entry))


def existing_library_track(tracks, entry):
    wanted = normalized_name(entry.get("artist", "") + " - " + entry.get("title", ""))
    if not wanted:
        return None
    for track in tracks:
        path = track.get("path") or ""
        if not path or not os.path.isfile(path):
            continue
        key = normalized_name((track.get("artist") or "") + " - " + (track.get("title") or ""))
        if key == wanted:
            return path
    return None


def existing_download(folder, entry):
    """Find a same-title audio file already in the destination, across formats."""
    wanted = normalized_name(safe_name((entry.get("artist", "") + " - " + entry.get("title", "")).strip()))
    if not wanted or not os.path.isdir(folder):
        return None
    try:
        for item in os.scandir(folder):
            if not item.is_file() or os.path.splitext(item.name)[1].lower() not in AUDIO_EXT:
                continue
            if normalized_name(os.path.splitext(item.name)[0]) == wanted:
                return item.path
    except OSError:
        return None
    return None


CD_SUFFIX = re.compile(r"\s*\(?\s*(?:\d{4}\s+)?(?:digital )?remaster(?:ed)?(?:\s+\d{4})?\s*\)?\s*$", re.I)
VERSION_JUNK = re.compile(r"\b(?:official (?:music )?video|official audio|lyric(?:s)? video|audio only|"
                          r"hd|hq|4k|m/?v|visuali[sz]er|full (?:song|album)|explicit)\b", re.I)


def derive_meta(entry, title):
    """Fills in the artist and the album from a YouTube title, which is all yt-dlp gives"""
    artist = (entry.get("artist") or "").strip()
    title = (title or "").strip()
    album = (entry.get("album") or "").strip()
    if not artist and " - " in title:
        first, rest = title.split(" - ", 1)
        if len(first) < 60:
            artist, title = first.strip(), rest.strip()
    title = VERSION_JUNK.sub("", title)
    title = CD_SUFFIX.sub("", title).strip(" -–|")
    return artist, title or (entry.get("title") or "").strip(), album


# ---------------------------------------------------------------- mpv


class Mpv:
    def __init__(self, daemon):
        self.daemon = daemon
        self.proc = None
        self.sock = None
        self.lock = threading.Lock()
        self._id = 0
        self._pending = {}
        # Old readers and old property events are ignored once this moves on
        self.generation = 0

    def running(self):
        return self.proc is not None and self.proc.poll() is None and self.sock is not None

    def start(self, volume):
        if self.running():
            return True
        self.stop_process()
        try:
            os.unlink(MPV_PATH)
        except OSError:
            pass
        args = ["mpv", "--no-video", "--idle=yes", "--force-window=no", "--really-quiet",
                "--input-ipc-server=" + MPV_PATH, "--no-osc", "--osd-level=0", "--audio-display=no",
                "--gapless-audio=yes", "--prefetch-playlist=yes", "--term-status-msg=",
                "--volume=" + str(int(volume))]
        try:
            self.proc = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                         stderr=subprocess.DEVNULL)
        except OSError as error:
            log("can't start mpv:", error)
            self.proc = None
            return False
        self.generation += 1
        generation = self.generation
        for _ in range(120):
            if self.proc.poll() is not None:
                break
            try:
                sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                sock.connect(MPV_PATH)
                self.sock = sock
                break
            except OSError:
                time.sleep(0.05)
        if self.sock is None:
            log("mpv never opened its socket")
            self.stop_process()
            return False
        threading.Thread(target=self._read, args=(self.sock, generation), daemon=True).start()
        for index, prop in enumerate(("pause", "time-pos", "duration", "media-title", "metadata", "volume",
                                      "mute", "playlist-pos", "playlist-count", "idle-active")):
            self.command("observe_property", index + 1, prop)
        return True

    def stop_process(self):
        self.generation += 1
        sock = self.sock
        self.sock = None
        if sock is not None:
            try:
                sock.close()
            except OSError:
                pass
        proc = self.proc
        self.proc = None
        if proc is not None:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(2)
                except subprocess.TimeoutExpired:
                    proc.kill()
            try:
                proc.wait(timeout=1)
            except (subprocess.TimeoutExpired, OSError):
                pass

    def quit(self):
        if self.running():
            self.command("quit")
            time.sleep(0.1)
        self.stop_process()

    def command(self, *args):
        with self.lock:
            sock = self.sock
            if sock is None:
                return False
            self._id += 1
            payload = json.dumps({"command": list(args), "request_id": self._id})
            try:
                sock.sendall(payload.encode() + b"\n")
            except OSError:
                return False
            self._last_id = self._id
            return True

    def set(self, prop, value):
        return self.command("set_property", prop, value)

    def _read(self, sock, generation):
        stream = sock.makefile("r", encoding="utf-8", errors="replace")
        try:
            for line in stream:
                line = line.strip()
                if not line:
                    continue
                try:
                    message = json.loads(line)
                except ValueError:
                    continue
                GLib.idle_add(self.daemon.on_mpv, message, generation)
        except (OSError, ValueError):
            pass
        GLib.idle_add(self.daemon.on_mpv_exit, generation)


# ---------------------------------------------------------------- MPRIS

ROOT_IFACE = "org.mpris.MediaPlayer2"
PLAYER_IFACE = "org.mpris.MediaPlayer2.Player"
PROPS_IFACE = "org.freedesktop.DBus.Properties"
BUS_NAME = "org.mpris.MediaPlayer2.lis_music_v7"
OBJECT_PATH = "/org/mpris/MediaPlayer2"
MPRIS_PATH = "/org/mpris/MediaPlayer2/lis_music_v7"


class Mpris(dbus.service.Object):
    def __init__(self, bus_name, daemon):
        super().__init__(bus_name, OBJECT_PATH)
        self.daemon = daemon

    def _root(self):
        return {
            "Identity": dbus.String("Lis Music"),
            "DesktopEntry": dbus.String("lis-music"),
            "CanQuit": dbus.Boolean(True),
            "CanRaise": dbus.Boolean(False),
            "HasTrackList": dbus.Boolean(False),
            "SupportedUriSchemes": dbus.Array(["file"], signature="s"),
            "SupportedMimeTypes": dbus.Array(["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-m4a"],
                                            signature="s"),
        }

    def _player(self):
        daemon = self.daemon
        return {
            "PlaybackStatus": dbus.String(daemon.playback_status()),
            "LoopStatus": dbus.String(daemon.loop_status()),
            "Rate": dbus.Double(1.0),
            "Shuffle": dbus.Boolean(daemon.shuffle),
            "Metadata": daemon.metadata(),
            "Volume": dbus.Double(daemon.mpris_volume()),
            "Position": dbus.Int64(daemon.position_us()),
            "MinimumRate": dbus.Double(1.0),
            "MaximumRate": dbus.Double(1.0),
            "CanGoNext": dbus.Boolean(daemon.can_go(True)),
            "CanGoPrevious": dbus.Boolean(daemon.can_go(False)),
            "CanPlay": dbus.Boolean(True),
            "CanPause": dbus.Boolean(True),
            "CanSeek": dbus.Boolean(daemon.duration > 0),
            "CanControl": dbus.Boolean(True),
        }

    def _props(self, interface):
        if interface == ROOT_IFACE:
            return self._root()
        if interface == PLAYER_IFACE:
            return self._player()
        return {}

    @dbus.service.method(PROPS_IFACE, in_signature="ss", out_signature="v")
    def Get(self, interface, prop):
        props = self._props(interface)
        if prop not in props:
            raise dbus.exceptions.DBusException(
                "org.freedesktop.DBus.Error.InvalidArgs", "No such property")
        return props[prop]

    @dbus.service.method(PROPS_IFACE, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        return dbus.Dictionary(self._props(interface), signature="sv")

    @dbus.service.method(PROPS_IFACE, in_signature="ssv")
    def Set(self, interface, prop, value):
        if interface != PLAYER_IFACE:
            raise dbus.exceptions.DBusException("org.freedesktop.DBus.Error.InvalidArgs", "Not writable")
        if prop == "LoopStatus":
            self.daemon.set_repeat({"None": "off", "Track": "one", "Playlist": "all"}.get(str(value), "off"))
        elif prop == "Shuffle":
            self.daemon.set_shuffle(bool(value))
        elif prop == "Volume":
            self.daemon.set_volume(round(float(value) ** (1 / 3) * 100))
        else:
            raise dbus.exceptions.DBusException("org.freedesktop.DBus.Error.InvalidArgs", "Not writable")

    @dbus.service.signal(PROPS_IFACE, signature="sa{sv}as")
    def PropertiesChanged(self, interface, changed, invalidated):
        pass

    # MPRIS root
    @dbus.service.method(ROOT_IFACE, in_signature="", out_signature="")
    def Raise(self):
        pass

    @dbus.service.method(ROOT_IFACE, in_signature="", out_signature="")
    def Quit(self):
        GLib.idle_add(self.daemon.shutdown)

    # MPRIS player
    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def Play(self):
        GLib.idle_add(self.daemon.resume)

    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def Pause(self):
        GLib.idle_add(self.daemon.pause)

    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def PlayPause(self):
        GLib.idle_add(self.daemon.toggle)

    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def Stop(self):
        GLib.idle_add(self.daemon.stop)

    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def Next(self):
        GLib.idle_add(self.daemon.next)

    @dbus.service.method(PLAYER_IFACE, in_signature="", out_signature="")
    def Previous(self):
        GLib.idle_add(self.daemon.previous)

    @dbus.service.method(PLAYER_IFACE, in_signature="x", out_signature="")
    def Seek(self, offset):
        GLib.idle_add(self.daemon.seek_offset, int(offset) / 1e6)

    @dbus.service.method(PLAYER_IFACE, in_signature="ox", out_signature="")
    def SetPosition(self, track_id, position):
        GLib.idle_add(self.daemon.seek_to, int(position) / 1e6)

    @dbus.service.method(PLAYER_IFACE, in_signature="s", out_signature="")
    def OpenUri(self, uri):
        path = uri[7:] if uri.startswith("file://") else uri
        GLib.idle_add(self.daemon.play_paths, [path], 0)

    @dbus.service.signal(PLAYER_IFACE, signature="x")
    def Seeked(self, position):
        pass


# ---------------------------------------------------------------- daemon


class Daemon:
    def __init__(self):
        self.mpv = Mpv(self)
        self.mpris = None
        # The panel uses one socket connection. Keep it explicitly initialized so
        # the initial queue/state events can be sent as soon as it connects.
        self.client = None
        self.client_lock = threading.Lock()
        self.loop = None
        self.started = False

        self.items = []          # track dicts as given by the panel
        self.order = []          # indices into items, the playing order
        self.index = -1          # into order
        self.shuffle = False
        self.repeat = "off"
        self.volume = 70
        self.position = 0.0
        self.duration = 0.0
        self.paused = True
        self.metadata_tags = {}
        self.current_art = ""
        self._last_time_push = 0.0
        self._mpv_recovery_token = 0
        self._scan_lock = threading.Lock()
        self._scan_generation = 0
        self._art_changed = []
        self.roots = []          # the folders last scanned, the only ones a delete may touch

        self.jobs = {}
        self._job_processes = {}
        self._job_process_lock = threading.Lock()
        self.job_queue = queue.Queue()
        self._job_id = 0
        self._art_pool = ThreadPoolExecutor(max_workers=4, thread_name_prefix="art")
        threading.Thread(target=self._download_worker, daemon=True).start()

    # --- client

    def send(self, payload):
        client = self.client
        if client is None:
            return
        with self.client_lock:
            try:
                self.client.conn.sendall((json.dumps(payload) + "\n").encode())
            except OSError:
                self.drop_client()

    def drop_client(self):
        client = self.client
        self.client = None
        if client is not None:
            try:
                client.conn.close()
            except OSError:
                pass

    def on_client(self, conn):
        with self.client_lock:
            old = self.client
            self.client = type("Client", (), {"conn": conn})()
        if old is not None:
            try:
                old.conn.close()
            except OSError:
                pass
        self.send({"event": "hello", "version": 1})
        self.send(self.queue_event())
        self.send(self.state_event())
        threading.Thread(target=self._read_client, args=(conn,), daemon=True).start()

    def _read_client(self, conn):
        stream = conn.makefile("r", encoding="utf-8", errors="replace")
        try:
            for line in stream:
                line = line.strip()
                if not line:
                    continue
                try:
                    message = json.loads(line)
                except ValueError:
                    continue
                GLib.idle_add(self.on_command, message)
        except (OSError, ValueError):
            pass
        GLib.idle_add(self.drop_client)

    def on_command(self, message):
        command = message.get("cmd")
        handler = {
            "ping": lambda: self.send({"event": "pong", "version": 1}),
            "scan": lambda: self.scan(message.get("roots") or []),
            "remove": lambda: self.remove_track(message.get("path") or ""),
            "play": lambda: self.play_paths(message.get("paths") or [], message.get("index", 0),
                                            message.get("items")),
            "enqueue": lambda: self.enqueue(message.get("items") or []),
            "toggle": self.toggle,
            "pause": self.pause,
            "resume": self.resume,
            "next": self.next,
            "previous": self.previous,
            "seek": lambda: self.seek_to(float(message.get("position") or 0)),
            "volume": lambda: self.set_volume(round(float(message.get("value") or 0))),
            "shuffle": lambda: self.set_shuffle(bool(message.get("on"))),
            "repeat": lambda: self.set_repeat(message.get("mode") or "off"),
            "stop": self.stop,
            "download": lambda: self.start_download(message),
            "cancel-download": lambda: self.cancel_download(message.get("id")),
            "clear-downloads": self.clear_downloads,
            "downloads": lambda: self.send({"event": "downloads", "jobs": list(self.jobs.values())}),
            "quit": self.shutdown,
        }.get(command)
        if handler is not None:
            handler()
        return False

    # --- state

    def current_item(self):
        if 0 <= self.index < len(self.order):
            return self.items[self.order[self.index]]
        return None

    def current_track(self):
        item = self.current_item()
        if item is None:
            return None
        track = dict(item)
        tags = self.metadata_tags
        if tags:
            if not track.get("title") and tags.get("title"):
                track["title"] = tags["title"]
            if not track.get("artist") and tags.get("artist"):
                track["artist"] = tags["artist"]
            if not track.get("album") and tags.get("album"):
                track["album"] = tags["album"]
        if self.current_art:
            track["art"] = self.current_art
        elif not track.get("art"):
            track["art"] = art_url(track.get("path", ""))
        track["duration"] = self.duration or track.get("duration") or 0
        return track

    def playback_status(self):
        if self.index < 0 or self.duration <= 0 and not self.current_item():
            return "Stopped"
        if self.paused:
            return "Paused"
        return "Playing"

    def loop_status(self):
        return {"off": "None", "all": "Playlist", "one": "Track"}.get(self.repeat, "None")

    def can_go(self, forward):
        if len(self.order) == 0:
            return False
        if self.repeat == "all":
            return True
        return self.index < len(self.order) - 1 if forward else self.index > 0

    def position_us(self):
        return int(max(0.0, self.position) * 1e6)

    def mpris_volume(self):
        return (max(0.0, min(100.0, self.volume)) / 100.0) ** 3

    def metadata(self):
        track = self.current_track()
        if track is None:
            return dbus.Dictionary({"mpris:trackid": dbus.ObjectPath("/org/mpris/MediaPlayer2/TrackList/NoTrack")},
                                   signature="sv")
        path = track.get("path") or ""
        art = track.get("art") or ""
        values = {
            "mpris:trackid": dbus.ObjectPath("/org/mpris/MediaPlayer2/TrackList/" + md5(path)[:12]),
            "mpris:length": dbus.Int64(int((track.get("duration") or 0) * 1e6)),
            "xesam:title": dbus.String(track.get("title") or ""),
            "xesam:artist": dbus.Array([track.get("artist") or ""], signature="s"),
            "xesam:album": dbus.String(track.get("album") or ""),
            "xesam:url": dbus.String("file://" + path),
        }
        if track.get("year"):
            values["xesam:contentCreated"] = dbus.String(track["year"])
        if art:
            values["mpris:artUrl"] = dbus.String(art)
        return dbus.Dictionary(values, signature="sv")

    def state_event(self):
        return {
            "event": "state",
            "playing": self.playback_status() == "Playing",
            "status": self.playback_status(),
            "position": round(self.position, 2),
            "duration": round(self.duration, 2),
            "volume": round(self.volume),
            "shuffle": self.shuffle,
            "repeat": self.repeat,
            "index": self.index,
            "count": len(self.order),
            "track": self.current_track(),
        }

    def queue_event(self):
        return {
            "event": "queue",
            "items": [self.items[i] for i in self.order],
            "index": self.index,
        }

    def push_state(self):
        self.send(self.state_event())
        self.notify_mpris(["PlaybackStatus", "Metadata", "Position", "CanGoNext", "CanGoPrevious", "CanSeek"])

    def push_queue(self):
        self.send(self.queue_event())

    def notify_mpris(self, changed=None):
        if self.mpris is None:
            return
        try:
            values = {key: value for key, value in self.mpris._player().items()
                      if changed is None or key in changed}
            self.mpris.PropertiesChanged(PLAYER_IFACE, dbus.Dictionary(values, signature="sv"), [])
        except dbus.exceptions.DBusException as error:
            log("mpris:", error)

    # --- mpv events

    def on_mpv(self, message, generation=None):
        # The reader thread tags events so a dead mpv process cannot overwrite
        # the state of a newer player instance.
        if generation is not None and generation != self.mpv.generation:
            return False
        if "event" not in message:
            return False
        event = message["event"]
        if event == "property-change":
            self.on_property(message.get("name"), message.get("data"))
        elif event == "file-loaded":
            self.on_loaded()
        elif event == "end-file":
            if message.get("reason") in ("error", "stop"):
                self.position = 0
                self.push_state()
        return False

    def on_property(self, name, data):
        if name == "pause":
            self.paused = bool(data)
            self.push_state()
        elif name == "time-pos":
            if data is None:
                return False
            self.position = float(data)
            now = time.monotonic()
            if now - self._last_time_push > 0.5:
                self._last_time_push = now
                self.send(self.state_event())
        elif name == "duration":
            self.duration = float(data or 0)
            self.send(self.state_event())
        elif name == "metadata":
            self.metadata_tags = {str(k): str(v) for k, v in (data or {}).items()}
        elif name == "volume":
            self.volume = float(data or 0)
            self.send(self.state_event())
            self.notify_mpris(["Volume"])
        elif name == "playlist-pos":
            if data is not None and data >= 0 and data != self.index:
                self.index = int(data)
                self.position = 0
                self.load_current()
        elif name == "playlist-count":
            pass
        elif name == "idle-active" and data:
            self.index = -1
            self.position = 0
            self.duration = 0
            self.push_state()
        return False

    def on_loaded(self):
        self.position = 0
        self.metadata_tags = {}
        track = self.current_track()
        self.duration = float(track.get("duration") or 0) if track else 0
        if track is not None and not track.get("art"):
            self.ensure_art(track.get("path", ""))
        self.push_state()

    def on_mpv_exit(self, generation=None):
        if generation is not None and generation != self.mpv.generation:
            return False
        log("mpv exited")
        resume_playing = not self.paused
        self.started = False
        self.mpv.stop_process()
        self.paused = True
        self.push_state()
        if self.order and 0 <= self.index < len(self.order):
            self._schedule_mpv_recovery(resume_playing)
        return False

    def _schedule_mpv_recovery(self, resume_playing):
        self._mpv_recovery_token += 1
        GLib.timeout_add(1000, self._recover_mpv, self._mpv_recovery_token, resume_playing)

    def _recover_mpv(self, token, resume_playing):
        if token != self._mpv_recovery_token:
            return False
        if not self.order or not 0 <= self.index < len(self.order):
            return False
        if not (self.started and self.mpv.running()):
            self.started = self.mpv.start(self.volume)
            if not self.started:
                log("mpv restart failed; retrying")
                return True
        self.position = 0
        self.paused = not resume_playing
        self._replace_mpv_queue(paused=not resume_playing)
        self.load_current()
        return False

    def load_current(self):
        self.metadata_tags = {}
        item = self.current_item()
        if item is None:
            return
        path = item.get("path", "")
        self.current_art = item.get("art") or art_url(path)
        if item is not None and self.current_art:
            item["art"] = self.current_art
        if not self.current_art:
            self.ensure_art(path)
        self.position = 0
        self.duration = float(item.get("duration") or 0)
        self.push_state()
        self.push_queue()

    def ensure_art(self, path):
        if not path:
            return
        self._art_pool.submit(self._art_task, path)

    def _art_task(self, path):
        art = extract_art(path)
        if art:
            GLib.idle_add(self._art_ready, path, art)

    def _art_ready(self, path, art):
        for item in self.items:
            if item.get("path") == path and not item.get("art"):
                item["art"] = art
        track = self.current_track()
        if track is not None and track.get("path") == path and not self.current_art:
            self.current_art = art
            self.push_state()
            self.notify_mpris(["Metadata"])
        self._art_changed.append({"path": path, "art": art})
        self._flush_art()
        return False

    def _flush_art(self):
        if not self._art_changed:
            return
        batch = self._art_changed
        self._art_changed = []
        self.send({"event": "art", "art": {entry["path"]: entry["art"] for entry in batch}})

    # --- playback

    def ensure_mpv(self, restore=True):
        if self.started and self.mpv.running():
            return True
        was_started = self.started
        self.started = self.mpv.start(self.volume)
        if self.started and was_started and restore and self.order and 0 <= self.index < len(self.order):
            self._replace_mpv_queue(paused=self.paused)
            self.load_current()
        elif not self.started and restore and self.order and 0 <= self.index < len(self.order):
            self._schedule_mpv_recovery(not self.paused)
        return self.started

    def _replace_mpv_queue(self, paused):
        self.mpv.set("pause", True)
        paths = [self.items[i].get("path", "") for i in self.order]
        if paths:
            self.mpv.command("loadfile", paths[0], "replace")
            for path in paths[1:]:
                self.mpv.command("loadfile", path, "append")
            self.apply_loop()
            if self.index >= 0:
                self.mpv.set("playlist-pos", self.index)
            self.mpv.set("pause", paused)
        else:
            self.mpv.command("playlist-clear")

    def set_queue(self, items, index, order=None):
        self._mpv_recovery_token += 1
        self.items = [dict(item) for item in items]
        self.order = order if order is not None else list(range(len(self.items)))
        self.index = max(-1, min(index, len(self.order) - 1))
        self.current_art = ""
        self.metadata_tags = {}
        self.position = 0
        if not self.ensure_mpv(restore=False):
            self.paused = True
            self._schedule_mpv_recovery(True)
            self.push_state()
            self.push_queue()
            return
        self._replace_mpv_queue(paused=self.index < 0)
        self.load_current()

    # Adds to the end of the queue without touching what's playing
    def enqueue(self, items):
        if not items:
            return
        start = len(self.items)
        self.items.extend(dict(item) for item in items)
        self.order.extend(range(start, start + len(items)))
        if self.mpv.running():
            for i in range(start, len(self.items)):
                self.mpv.command("loadfile", self.items[i].get("path", ""), "append")
        self.push_queue()
        self.send(self.state_event())

    def play_paths(self, paths, index, items=None):
        if items:
            self.set_queue(items, int(index))
            return
        self.set_queue([{"path": path, "title": os.path.splitext(os.path.basename(path))[0]} for path in paths],
                       int(index))

    def toggle(self):
        if self.playback_status() == "Stopped":
            if self.index >= 0 and self.ensure_mpv():
                self.mpv.set("playlist-pos", self.index)
                self.mpv.set("pause", False)
            return
        if self.ensure_mpv():
            # Ask mpv to toggle its own current value. The property-change
            # notification updates self.paused asynchronously.
            self.mpv.command("cycle", "pause")

    def pause(self):
        if self.ensure_mpv():
            self.mpv.set("pause", True)

    def resume(self):
        if self.index >= 0 and self.ensure_mpv():
            self.mpv.set("pause", False)

    def _select_queue_index(self, index):
        if not 0 <= index < len(self.order) or not self.ensure_mpv():
            return
        self.index = index
        self.position = 0
        self.duration = float(self.current_item().get("duration") or 0)
        self.current_art = self.current_item().get("art") or ""
        self.mpv.set("playlist-pos", index)
        self.mpv.set("pause", False)
        self.load_current()

    def next(self):
        if not self.order:
            return
        if self.index + 1 < len(self.order):
            self._select_queue_index(self.index + 1)
        elif self.repeat == "all":
            self._select_queue_index(0)

    def previous(self):
        if not self.order:
            return
        if self.index > 0:
            self._select_queue_index(self.index - 1)
        elif self.repeat == "all":
            self._select_queue_index(len(self.order) - 1)

    def stop(self):
        self.index = -1
        self.position = 0
        self.duration = 0
        if self.ensure_mpv():
            self.mpv.command("playlist-clear")
            self.mpv.set("pause", True)
        self.push_state()
        self.push_queue()

    def seek_to(self, position):
        if not self.ensure_mpv() or self.duration <= 0:
            return
        position = max(0.0, min(self.duration, float(position)))
        self.position = position
        self.mpv.command("seek", position, "absolute")
        self.send(self.state_event())
        self.notify_mpris(["Position"])
        try:
            self.mpris.Seeked(self.position_us())
        except (dbus.exceptions.DBusException, AttributeError):
            pass

    def seek_offset(self, offset):
        self.seek_to(self.position + offset)

    def set_volume(self, value):
        self.volume = max(0.0, min(130.0, float(value)))
        if self.ensure_mpv():
            self.mpv.set("volume", self.volume)
        self.send(self.state_event())
        self.notify_mpris(["Volume"])

    def apply_loop(self):
        if not self.mpv.running():
            return
        self.mpv.set("loop-file", "inf" if self.repeat == "one" else "no")
        self.mpv.set("loop-playlist", "inf" if self.repeat == "all" else "no")

    def set_repeat(self, mode):
        self.repeat = mode if mode in ("off", "all", "one") else "off"
        self.apply_loop()
        self.send(self.state_event())
        self.notify_mpris(["LoopStatus", "CanGoNext", "CanGoPrevious"])

    def set_shuffle(self, on):
        if bool(on) == self.shuffle:
            return
        self.shuffle = bool(on)
        if self.order:
            current = self.order[self.index] if 0 <= self.index < len(self.order) else -1
            others = [i for i in self.order if i != current]
            if self.shuffle:
                import random
                random.shuffle(others)
            else:
                others.sort()
            order = (others[:max(0, self.index)] + ([current] if current >= 0 else [])
                     + others[max(0, self.index):]) if current >= 0 else others
            if current >= 0:
                index = order.index(current)
            else:
                index = 0
            self.order = order
            self.index = index
            if self.ensure_mpv():
                was_paused = self.paused
                self.mpv.set("pause", True)
                self.mpv.command("playlist-clear")
                for i in self.order:
                    self.mpv.command("loadfile", self.items[i].get("path", ""), "append")
                if index >= 0:
                    self.mpv.set("playlist-pos", index)
                self.mpv.set("pause", was_paused)
        self.push_queue()
        self.send(self.state_event())
        self.notify_mpris(["Shuffle"])

    # --- library

    def scan(self, roots):
        self.roots = [os.path.abspath(os.path.expanduser(root)) for root in roots if root]
        generation = self._scan_generation + 1
        self._scan_generation = generation
        threading.Thread(target=self._scan_task, args=(list(roots), generation), daemon=True).start()

    def _scan_task(self, roots, generation):
        paths = []
        for root in roots:
            root = os.path.expanduser(root)
            if not os.path.isdir(root):
                continue
            for folder, dirs, files in os.walk(root):
                dirs[:] = sorted(d for d in dirs if not d.startswith("."))
                for name in sorted(files):
                    if name.startswith("."):
                        continue
                    if name.lower().endswith(AUDIO_EXT):
                        paths.append(os.path.join(folder, name))
                if self._scan_generation != generation:
                    return
        tracks = []
        batch = []
        with ThreadPoolExecutor(max_workers=8) as pool:
            for track in pool.map(lambda p: track_info(p, with_art=True), paths):
                if self._scan_generation != generation:
                    return
                batch.append(track)
                if len(batch) >= 120:
                    tracks.extend(batch)
                    GLib.idle_add(self._scan_batch, list(batch), False)
                    batch = []
        tracks.extend(batch)
        GLib.idle_add(self._scan_batch, list(batch), True, len(tracks))
        self._scan_art(tracks, generation)

    def _scan_art(self, tracks, generation):
        """Looks up covers for the files that carry none"""
        missing = [track for track in tracks if not track.get("art") and track.get("title")]
        batch = {}
        with ThreadPoolExecutor(max_workers=3) as pool:
            covers = pool.map(lambda track: catalogue_art(track["path"], track["title"],
                                                          track.get("artist", ""),
                                                          track.get("album", "")), missing)
            for track, art in zip(missing, covers):
                if self._scan_generation != generation:
                    return
                if not art:
                    continue
                batch[track["path"]] = art
                if len(batch) >= 8:
                    GLib.idle_add(self._art_batch, dict(batch))
                    batch.clear()
        if batch:
            GLib.idle_add(self._art_batch, dict(batch))

    def _art_batch(self, art):
        self.send({"event": "art", "art": art})
        return False

    def _scan_batch(self, batch, done, total=0):
        if batch or done:
            self.send({"event": "scan", "tracks": batch, "done": done, "total": total or len(batch)})
        return False

    # --- removing

    def remove_track(self, path):
        threading.Thread(target=self._remove_task, args=(path or "",), daemon=True).start()

    def _remove_task(self, path):
        """Moves one library file to the trash and reports what happened"""
        path = os.path.abspath(os.path.expanduser(path))
        error = ""
        art = art_file(path)
        if not path.lower().endswith(AUDIO_EXT):
            error = "That is not a music file"
        elif not any(path.startswith(root.rstrip(os.sep) + os.sep) for root in self.roots):
            error = "That file is outside the library folders"
        elif not os.path.isfile(path):
            error = "The file is already gone"
        else:
            gio = shutil.which("gio")
            result = None
            if gio:
                try:
                    result = subprocess.run([gio, "trash", "--", path],
                                            capture_output=True, timeout=30)
                except (OSError, subprocess.SubprocessError):
                    result = None
            if result is None or result.returncode != 0:
                error = "The file could not be moved to the trash"
            else:
                try:
                    if art:
                        os.unlink(art)
                except OSError:
                    pass
                GLib.idle_add(self.drop_from_queue, path)
        if error:
            log("remove failed", path, error)
        self.send({"event": "removed", "path": path, "ok": not error, "error": error})

    def drop_from_queue(self, path):
        """Forgets a path in the queue, keeping the rest of it as it was"""
        if not any(item.get("path") == path for item in self.items):
            return False
        current = self.current_item()
        position = self.position
        paused = self.playback_status() != "Playing"
        playing_path = current.get("path", "") if current else ""
        order_items = [self.items[i] for i in self.order if 0 <= i < len(self.items)]
        kept = [item for item in order_items if item.get("path") != path]
        index = -1
        if current is not None and playing_path != path:
            for i, item in enumerate(kept):
                if item is current:
                    index = i
                    break
        self.items = kept
        self.order = list(range(len(kept)))
        self.index = index
        if self.mpv.running() and self.started and kept:
            self._replace_mpv_queue(paused=paused or index < 0)
            if index >= 0 and position > 0:
                self.seek_to(position)
        elif index < 0:
            self.position = 0
            self.duration = 0
            if self.mpv.running():
                self.mpv.command("playlist-clear")
                self.mpv.set("pause", True)
        self.push_queue()
        self.push_state()
        return False

    # --- downloads

    def start_download(self, message):
        try:
            requested_id = int(message.get("id") or 0)
        except (TypeError, ValueError):
            requested_id = 0
        if requested_id > 0 and requested_id not in self.jobs:
            job_id = requested_id
            self._job_id = max(self._job_id, job_id)
        else:
            self._job_id += 1
            job_id = self._job_id
        job = {
            "id": job_id,
            "name": message.get("url") or "",
            "url": message.get("url") or "",
            "dir": os.path.expanduser(message.get("dir") or os.path.join(HOME, "Music", "Downloads")),
            "format": (message.get("format") or "best").lower(),
            "proxy": (message.get("proxy") or "").strip(),
            "youtube_login": bool(message.get("youtubeLogin")),
            "spotify_login": bool(message.get("spotifyLogin")),
            "library_tracks": message.get("libraryTracks") or [],
            "state": "queued",
            "progress": 0,
            "message": "Waiting for a download slot",
            "done": 0,
            "saved": 0,
            "failed": 0,
            "total": 1,
            "files": [],
        }
        self.jobs[job_id] = job
        self.send({"event": "download", "job": job})
        self.job_queue.put(job)
        return False

    def update_job(self, job, **change):
        if job.get("cancel") and change.get("state") != "cancelled":
            return
        job.update(change)
        self.send({"event": "download", "job": job})

    # For the worker threads, which can't give idle_add keywords
    def update_job_main(self, job, change):
        self.update_job(job, **change)

    def cancel_download(self, job_id):
        job_id = int(job_id or 0)
        job = self.jobs.get(job_id)
        if job is None:
            return
        if job.get("state") not in ("queued", "resolving", "downloading", "tagging"):
            return
        job["cancel"] = True
        with self._job_process_lock:
            processes = list(self._job_processes.get(job_id, set()))
        for process in processes:
            stop_process(process)
        # Stays in the list as "Cancelled" until Clear finished drops it, so the
        # row doesn't vanish under the pointer.
        self.update_job(job, state="cancelled", message="Cancelled")

    def _job_process_hook(self, job):
        job_id = job["id"]

        def track(process, started):
            with self._job_process_lock:
                processes = self._job_processes.setdefault(job_id, set())
                if started:
                    processes.add(process)
                    should_kill = bool(job.get("cancel"))
                else:
                    processes.discard(process)
                    should_kill = False
                if not processes:
                    self._job_processes.pop(job_id, None)
            if should_kill:
                stop_process(process)
        return track

    def clear_downloads(self):
        self.jobs = {key: job for key, job in self.jobs.items()
                     if job["state"] in ("queued", "resolving", "downloading", "tagging")}
        self.send({"event": "downloads", "jobs": list(self.jobs.values())})

    def _download_worker(self):
        while True:
            job = self.job_queue.get()
            if job.get("state") == "cancelled":
                continue
            try:
                self.run_download(job)
            except Exception as error:  # noqa: BLE001 - one bad job must not kill the worker
                log("download failed:", error)
                self.update_job(job, state="error", message=str(error))

    def run_download(self, job):
        self.update_job(job, state="resolving", message="Reading the link and finding track details")
        browser = xdg_cookie_browser() if job.get("youtube_login") or job.get("spotify_login") else None
        if (job.get("youtube_login") or job.get("spotify_login")) and not browser:
            job["last_error"] = "Could not identify the XDG default browser for its login session."
        tracks = resolve(job["url"], job.get("proxy"), browser if job.get("spotify_login") else None,
                         process_hook=self._job_process_hook(job), cancelled=lambda: bool(job.get("cancel")))
        if job.get("cancel"):
            return
        if not tracks:
            self.update_job(job, state="error", message="Nothing found for that link")
            return
        job["total"] = len(tracks)
        self.update_job(job, message="Track list ready", total=len(tracks))
        os.makedirs(job["dir"], exist_ok=True)
        saved = 0
        failed = 0
        skipped = 0
        saved_files = []
        saved_tracks = []
        for position, entry in enumerate(tracks):
            if job.get("cancel"):
                return
            self.update_job(job, state="resolving", done=position, progress=0,
                            saved=saved, failed=failed,
                            message="Finding the closest match: " + entry["title"])
            path = existing_library_track(job.get("library_tracks", []), entry)
            if not path:
                path = existing_download(job["dir"], entry)
            if path:
                skipped += 1
                self.update_job(job, state="downloading", done=position + 1, progress=1,
                                saved=saved, failed=failed,
                                message="Already in library: " + entry["title"])
            else:
                path = self.download_one(job, entry, browser if job.get("youtube_login") else None)
            if path is None:
                failed += 1
                continue
            track = track_info(path, with_art=True)
            saved += 1
            saved_files.append(path)
            saved_tracks.append(track)
            self.send({"event": "downloaded", "track": track})
        if job.get("cancel"):
            # cancel_download already reported it; a cancelled job keeps the
            # progress it had instead of jumping to 100%.
            return
        if saved == 0:
            state = "error"
            message = job.get("last_error") or "No tracks were saved. Check yt-dlp and ffmpeg, then try again."
        else:
            state = "done"
            parts = []
            if skipped == saved:
                parts.append("Already downloaded")
            elif skipped > 0:
                parts.append("Already downloaded tracks were skipped")
            if failed > 0:
                parts.append(str(failed) + " of " + str(len(tracks)) + " tracks failed"
                             if len(tracks) > 1 else "Could not be downloaded")
            message = ", ".join(parts)
        self.update_job(job, state=state, progress=1, done=saved, files=saved_files,
                        tracks=saved_tracks, message=message)

    def search_tracks(self, job, search, query, browser=None, limit=20):
        """Results from a yt-dlp site search, [] when none of the routes work"""
        args = [YTDLP, "--dump-single-json", "--flat-playlist", "--skip-download",
                "--no-warnings", "--playlist-end", str(limit)]
        if browser:
            browser_name, profile = browser
            args += ["--cookies-from-browser", browser_name + (":" + profile if profile else "")]
        for proxy in routes(job.get("proxy")):
            if job.get("cancel"):
                return []
            attempt = list(args)
            attempt += ["--proxy", proxy] if proxy else ["--no-proxy"]
            attempt.append(search + ":" + query)
            process = subprocess.Popen(attempt, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                       stdin=subprocess.DEVNULL, start_new_session=True)
            process._lis_process_group = True
            self._job_process_hook(job)(process, True)
            stdout, _ = process.communicate()
            self._job_process_hook(job)(process, False)
            if job.get("cancel"):
                return []
            if process.returncode != 0:
                continue
            try:
                data = json.loads(stdout or b"{}")
            except ValueError:
                continue
            return [candidate for candidate in (data.get("entries") or [data]) if candidate]
        return []

    def find_soundcloud_matches(self, job, entry, limit=2):
        """The artist's own SoundCloud uploads, best first"""
        query = (entry.get("artist", "") + " " + entry["title"]).strip()
        self.update_job(job, state="resolving", progress=0,
                        message="Searching SoundCloud for: " + query)
        ranked = []
        for candidate in self.search_tracks(job, "scsearch10", query, limit=10):
            if not soundcloud_own_upload(entry, candidate):
                continue
            score = match_score(entry, candidate)
            if score is None or score < ACCEPT_SCORE:
                continue
            url = candidate.get("webpage_url") or candidate.get("url") or ""
            if url:
                ranked.append((score, url, candidate.get("title") or entry["title"]))
        ranked.sort(key=lambda match: -match[0])
        return [(url, title) for _score, url, title in ranked[:limit]]

    def find_youtube_matches(self, job, entry, browser=None, limit=3):
        """The uploads that hold the entry's own recording, best first"""
        query = entry.get("query") or (entry["artist"] + " " + entry["title"]).strip()
        queries = [query]
        if "official" not in query.casefold():
            queries.append(query + " official audio")
        for search in dict.fromkeys(queries):
            self.update_job(job, state="resolving", progress=0,
                            message="Searching YouTube for: " + search)
            ranked = []
            for candidate in self.search_tracks(job, "ytsearch20", search, browser):
                if not candidate.get("title"):
                    continue
                score = match_score(entry, candidate)
                if score is None or score < ACCEPT_SCORE:
                    continue
                url = candidate.get("webpage_url") or candidate.get("original_url") or candidate.get("url") or ""
                if candidate.get("id") and (not url or url == candidate["id"] or url.startswith("/")):
                    url = "https://www.youtube.com/watch?v=" + candidate["id"]
                if url:
                    ranked.append((score, url, candidate.get("title") or entry["title"]))
            ranked.sort(key=lambda match: -match[0])
            if ranked:
                return [(url, title) for _score, url, title in ranked[:limit]]
        job["last_error"] = ("No upload of " + entry["title"]
                             + " matched its title and length. Nothing was downloaded.")
        return []

    def fetch_audio(self, job, entry, source_url, work, browser=None):
        target = os.path.join(work, "audio.%(ext)s")
        for proxy in routes(job.get("proxy")):
            if job.get("cancel"):
                return None
            args = [YTDLP, "--newline", "--no-warnings", "-f", "bestaudio/best", "-S", "abr,asr",
                    "--extract-audio", "--audio-format", job["format"]]
            if job["format"] == "mp3":
                args += ["--audio-quality", "0"]
            args += ["-o", target]
            if browser:
                browser_name, profile = browser
                browser_arg = browser_name + (":" + profile if profile else "")
                args += ["--cookies-from-browser", browser_arg]
            args += ["--proxy", proxy] if proxy else ["--noproxy", "*"]
            args += [source_url]
            process = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                       stdin=subprocess.DEVNULL, text=True, encoding="utf-8", errors="replace",
                                       start_new_session=True)
            process._lis_process_group = True
            self._job_process_hook(job)(process, True)
            last_error = ""
            last_share = -1
            for line in process.stdout:
                if job.get("cancel"):
                    stop_process(process)
                    process.wait()
                    self._job_process_hook(job)(process, False)
                    return None
                if line.lstrip().startswith("ERROR:"):
                    last_error = line.strip()[6:].strip()
                match = PERCENT.search(line)
                if match:
                    share = int(min(1.0, float(match.group(1)) / 100) * 100)
                    if share != last_share:
                        last_share = share
                        self.update_job(job, progress=round(share / 100, 2))
            code = process.wait()
            self._job_process_hook(job)(process, False)
            if job.get("cancel"):
                return None
            files = [name for name in os.listdir(work)
                     if os.path.splitext(name)[1].lower() in AUDIO_EXT]
            if code == 0 and files:
                return os.path.join(work, files[0])
            if last_error:
                job["last_error"] = last_error
        return None

    def try_matches(self, job, entry, matches, work, browser=None):
        wanted = float(entry.get("duration") or 0)
        for source_url, label in matches:
            if job.get("cancel"):
                return None
            for name in os.listdir(work):
                try:
                    os.unlink(os.path.join(work, name))
                except OSError:
                    pass
            self.update_job(job, state="downloading", progress=0,
                            message="Downloading: " + label)
            candidate = self.fetch_audio(job, entry, source_url, work, browser)
            if candidate is None:
                continue
            length = audio_duration(candidate)
            if not duration_close(wanted, length):
                # The title matched but the audio is another take or another
                # song, so it is worth trying the next candidate.
                log("rejected", label, "length", round(length, 1), "wanted", wanted)
                job["last_error"] = ("The matching upload of " + entry["title"]
                                     + " was the wrong length. Nothing was saved.")
                continue
            return candidate
        return None

    def download_one(self, job, entry, browser=None):
        os.makedirs(TMP_DIR, exist_ok=True)
        work = tempfile.mkdtemp(dir=TMP_DIR)
        try:
            source = self.try_matches(job, entry, self.find_youtube_matches(job, entry, browser),
                                      work, browser)
            youtube_error = job.get("last_error") or ""
            if source is None and entry.get("spotify") and not job.get("cancel"):
                job["last_error"] = ""
                source = self.try_matches(job, entry, self.find_soundcloud_matches(job, entry), work)
                if source is None and not job.get("last_error"):
                    job["last_error"] = youtube_error
            if source is None or job.get("cancel"):
                return None
            extension = os.path.splitext(source)[1].lower()
            self.update_job(job, state="tagging", progress=1, message="Tagging audio and artwork")
            if not entry.get("art"):
                entry["art"] = itunes_art(entry["title"], entry.get("artist", ""),
                                          entry.get("album", ""))
            cover = None
            if entry.get("art"):
                cover = os.path.join(work, "cover.jpg")
                if not fetch_to(entry["art"], cover, job.get("proxy"),
                                process_hook=self._job_process_hook(job),
                                cancelled=lambda: bool(job.get("cancel"))):
                    cover = None
            if job.get("cancel"):
                return None
            final = os.path.join(job["dir"], safe_name(entry["artist"] + " - " + entry["title"]) + extension)
            counter = 2
            while os.path.exists(final):
                final = os.path.join(job["dir"], safe_name(entry["artist"] + " - " + entry["title"])
                                     + " (" + str(counter) + ")" + extension)
                counter += 1
            args = ["ffmpeg", "-y", "-v", "error", "-i", source]
            embed_cover = bool(cover and extension in COVER_EXT)
            if embed_cover:
                args += ["-i", cover]
            args += ["-map", "0:a"]
            if embed_cover:
                args += ["-map", "1:v", "-disposition:v", "attached_pic"]
            args += ["-c", "copy", "-metadata", "title=" + entry["title"],
                     "-metadata", "artist=" + entry["artist"]]
            if entry.get("album"):
                args += ["-metadata", "album=" + entry["album"]]
            if entry.get("year"):
                args += ["-metadata", "date=" + entry["year"]]
            if embed_cover and extension == ".mp3":
                args += ["-id3v2_version", "3"]
            args.append(final)
            process = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            self._job_process_hook(job)(process, True)
            process.communicate()
            self._job_process_hook(job)(process, False)
            if job.get("cancel"):
                try:
                    os.unlink(final)
                except OSError:
                    pass
                return None
            if process.returncode != 0 or not os.path.exists(final):
                shutil.move(source, final)
            if not os.path.isfile(final) or os.path.getsize(final) == 0:
                return None
            if cover and not embed_cover:
                os.makedirs(ART_DIR, exist_ok=True)
                shutil.copyfile(cover, art_file(final))
            return final
        finally:
            shutil.rmtree(work, ignore_errors=True)

    # --- lifecycle

    def shutdown(self):
        log("shutting down")
        with self.client_lock:
            client = self.client
        if client is not None:
            try:
                client.conn.close()
            except OSError:
                pass
        self.mpv.quit()
        loop = getattr(self, "loop", None)
        if loop is not None:
            loop.quit()
        return False


# ---------------------------------------------------------------- spotify


class LinkError(Exception):
    """A link whose page could not be read at all"""


def resolve(text, proxy=None, spotify_browser=None, process_hook=None, cancelled=None):
    """Search text, or the tracks a Spotify link holds"""
    text = (text or "").strip()
    if not text:
        return []
    match = SPOTIFY.search(text)
    if not match:
        return [{"title": text, "artist": "", "query": text, "art": ""}]
    kind, spotify_id = match.group(1), match.group(2)
    cookie_header = ""
    if spotify_browser:
        try:
            cookie_header = browser_cookie_header(spotify_browser, "spotify.com")
        except Exception as error:  # noqa: BLE001 - a locked cookie store must not end the job
            log("can't read Spotify cookies:", error)
    page_url = "https://open.spotify.com/embed/" + kind + "/" + spotify_id

    def read_entity(use_cookies):
        page = fetch(page_url, preferred_proxy=proxy,
                     cookie_header=cookie_header if use_cookies else "",
                     process_hook=process_hook, cancelled=cancelled)
        return page, spotify_entity(page)

    # The embed page comes back without its bootstrap now and then, so a
    # failure is worth a couple more tries, the last ones without the login
    # cookies, before the link counts as unreadable.
    entity = None
    body = b""
    for attempt in range(3):
        if attempt:
            if cancelled and cancelled():
                return []
            time.sleep(1.5)
        body, entity = read_entity(bool(cookie_header) and attempt == 0)
        if entity is not None:
            break
    if entity is None:
        log("unreadable Spotify page:", len(body or b""), "bytes")
        # Spotify changes its page bootstrap regularly. Its oEmbed endpoint is
        # a smaller fallback for a single track and still provides a searchable
        # title when the embedded page no longer has the old NEXT_DATA shape.
        if kind != "track":
            raise LinkError("Could not read the Spotify link. Check the download proxy and try again.")
        oembed = fetch("https://open.spotify.com/oembed?url=https%3A%2F%2Fopen.spotify.com%2Ftrack%2F" + spotify_id,
                       preferred_proxy=proxy, cookie_header=cookie_header,
                       process_hook=process_hook, cancelled=cancelled)
        try:
            data = json.loads(oembed or b"{}")
        except ValueError:
            data = {}
        title = (data.get("title") or "").strip()
        if not title:
            iframe = re.search(r'<iframe\b[^>]*\btitle=["\']Spotify Embed:\s*(.*?)["\']',
                               data.get("html") or "", re.I)
            if iframe:
                title = html.unescape(iframe.group(1)).strip()
        artist = (data.get("author_name") or "").strip()
        if not title:
            raise LinkError("Could not read the Spotify link. Check the download proxy and try again.")
        return [{"title": title, "artist": artist, "album": "", "year": "", "spotify": True,
                 "art": data.get("thumbnail_url") or itunes_art(title, artist)}]
    cover = spotify_art(entity)
    if kind == "track" or entity.get("type") == "track":
        artists = ", ".join(a.get("name", "") for a in (entity.get("artists") or []))
        title = entity.get("title") or entity.get("name") or ""
        if not cover:
            cover = itunes_art(title, artists)
        return [{
            "title": title,
            "artist": artists,
            "album": "",
            "spotify": True,
            "year": ((entity.get("releaseDate") or {}).get("isoString") or "")[:4],
            "duration": spotify_duration_seconds(entity.get("duration")),
            "art": cover,
        }]
    entries = [entry for entry in entity.get("trackList") or []
               if entry.get("isPlayable") is not False]
    tracks = []
    lookup = []
    for entry in entries:
        artist = entry.get("subtitle") or ""
        album = ""
        if kind == "album" or entity.get("type") == "album":
            album = entity.get("name") or ""
            artist = entity.get("subtitle") or artist or ", ".join(
                a.get("name", "") for a in (entity.get("artists") or []))
        track_cover = spotify_art(entry)
        track_id = spotify_track_id(entry)
        if track_id and (kind == "playlist" or not track_cover):
            lookup.append((len(tracks), track_id))
        tracks.append({
            "title": entry.get("title") or "",
            "artist": artist,
            "album": album,
            "spotify": True,
            "year": ((entry.get("releaseDate") or {}).get("isoString") or "")[:4],
            "duration": spotify_duration_seconds(entry.get("duration")),
            # A playlist's artwork belongs to the playlist. Use the album
            # image from this track (looked up below) instead of reusing it.
            "art": (track_cover if kind != "playlist" else "")
            or (cover if kind == "album" or entity.get("type") == "album" else ""),
        })
    if lookup:
        def find_track_art(item):
            index, track_id = item
            track_body = fetch("https://open.spotify.com/embed/track/" + track_id,
                               preferred_proxy=proxy, cookie_header=cookie_header,
                               process_hook=process_hook, cancelled=cancelled)
            track_entity = spotify_entity(track_body)
            return index, spotify_art(track_entity) if track_entity else ""

        with ThreadPoolExecutor(max_workers=8) as pool:
            for index, art in pool.map(find_track_art, lookup):
                if art:
                    tracks[index]["art"] = art
    # Spotify's track pages drop out now and then, so the ones left without a
    # cover get the album image from the catalogue instead.
    missing = [track for track in tracks if track["title"] and not track["art"]]
    if missing:
        def find_catalogue_cover(track):
            return track, itunes_art(track["title"], track.get("artist", ""), track.get("album", ""))

        with ThreadPoolExecutor(max_workers=4) as pool:
            for track, art in pool.map(find_catalogue_cover, missing):
                if art:
                    track["art"] = art
    return [track for track in tracks if track["title"]]


def spotify_entity(body):
    if not body:
        return None
    found = re.search(rb'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', body, re.S)
    if not found:
        return None
    try:
        return json.loads(found.group(1))["props"]["pageProps"]["state"]["data"]["entity"]
    except (ValueError, KeyError, TypeError):
        return None


def spotify_track_id(entry):
    for value in (entry.get("uri"), entry.get("id")):
        if not value:
            continue
        match = SPOTIFY.search(str(value))
        if match and match.group(1) == "track":
            return match.group(2)
        if re.fullmatch(r"[A-Za-z0-9]+", str(value)):
            return str(value)
    return ""


def spotify_art(entity):
    if not isinstance(entity, dict):
        return ""
    candidates = [
        (entity.get("visualIdentity") or {}).get("image"),
        ((entity.get("coverArt") or {}).get("sources") or []),
        (((entity.get("albumOfTrack") or {}).get("coverArt") or {}).get("sources") or []),
        (((entity.get("album") or {}).get("coverArt") or {}).get("sources") or []),
        (entity.get("album") or {}).get("images"),
    ]
    for images in candidates:
        if isinstance(images, list):
            for image in images:
                if isinstance(image, dict) and image.get("url"):
                    return image["url"]
    return ""


def spotify_duration_seconds(value):
    try:
        value = float(value or 0)
    except (TypeError, ValueError):
        return 0
    return value / 1000 if value > 1000 else value


# ---------------------------------------------------------------- startup


def main():
    if not shutil.which("mpv"):
        log("mpv isn't installed")
        return 1
    os.makedirs(ART_DIR, exist_ok=True)

    # The panel's retry timer can start this twice within a second; the lock
    # makes sure only one of them ends up serving the socket.
    lock = open(SOCK_PATH + ".lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        log("another one is already running")
        return 0

    daemon = Daemon()

    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        server.bind(SOCK_PATH)
    except OSError:
        # Another one is running, or a socket was left behind
        probe = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            probe.connect(SOCK_PATH)
            probe.close()
            return 0
        except OSError:
            pass
        try:
            os.unlink(SOCK_PATH)
        except OSError:
            return 1
        server.bind(SOCK_PATH)
    os.chmod(SOCK_PATH, 0o600)
    server.listen(4)

    def accept():
        while True:
            try:
                conn, _ = server.accept()
            except OSError:
                return
            GLib.idle_add(daemon.on_client, conn)

    threading.Thread(target=accept, daemon=True).start()

    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    try:
        bus = dbus.SessionBus()
        name = dbus.service.BusName(BUS_NAME, bus)
        daemon.mpris = Mpris(name, daemon)
    except dbus.exceptions.DBusException as error:
        log("can't take the MPRIS name:", error)

    loop = GLib.MainLoop()
    daemon.loop = loop
    for signum in (signal.SIGTERM, signal.SIGINT):
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signum, lambda: (daemon.shutdown(), False)[1])

    log("ready")
    loop.run()
    try:
        os.unlink(SOCK_PATH)
    except OSError:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
