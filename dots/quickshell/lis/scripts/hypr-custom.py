#!/usr/bin/env python3
# The plain statements of Hyprland's custom env.lua, execs.lua and keybinds.lua, for the Hyprland panel.
#   hypr-custom.py read              prints JSON: { env, execs, keybinds }, each { path, shown, hash, entries, skipped, error }
#   hypr-custom.py write <json>      { <file>: { hash, entries } }; checks the changes with Hyprland, writes them,
#                                    reloads it and prints JSON: { ok, error, configErrors, files }
#   hypr-custom.py run <command>     runs it the way Hyprland's exec_cmd does
# Only changed statements are rewritten, the rest of each file stays byte for byte. Statements in loops or
# with computed values aren't entries, and execs are the hl.exec_cmd calls of hl.on("hyprland.start").

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

FILES = {"env": "env.lua", "execs": "execs.lua", "keybinds": "keybinds.lua"}
CALLS = {"env": ("env",), "execs": ("exec_cmd",), "keybinds": ("bind", "unbind")}
FIELDS = {
    "env": ("name", "value"),
    "execs": ("command",),
    "keybinds": ("keys", "type", "action", "description", "locked", "repeating"),
}
# A call after one of these is part of an expression, not a statement
EXPRESSION = {
    "=", "(", ",", "{", "[", ".", ":", "..", "+", "-", "*", "/", "//", "%", "^", "#", "&", "|", "~", "<<", ">>",
    "==", "~=", "<", ">", "<=", ">=", "return", "local", "and", "or", "not", "in", "until", "if", "elseif", "while",
}
ESCAPES = {"a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11, "\\": 92, '"': 34, "'": 39, "\n": 10}
OPS = ("...", "..", "==", "~=", "<=", ">=", "//", "::", "<<", ">>")
OPEN = {"(", "[", "{"}
CLOSE = {")", "]", "}"}
NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
NUMBER = re.compile(r"0[xX][0-9a-fA-F.]*(?:[pP][+-]?[0-9]+)?|(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?")
LONG = re.compile(r"\[(=*)\[")
HOME = os.path.expanduser("~")

custom_dir = os.path.join(HOME, ".config/hypr/custom")


class LuaError(Exception):
    pass


class Token:
    __slots__ = ("kind", "text", "start", "end", "value")

    def __init__(self, kind, text, start, end, value=None):
        self.kind, self.text, self.start, self.end, self.value = kind, text, start, end, value


def line_at(text, pos):
    return text.count("\n", 0, pos) + 1


def lua_str(value):
    quote = "'" if '"' in value and "'" not in value else '"'
    out = []
    for ch in value:
        if ch in ("\\", quote):
            out.append("\\" + ch)
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif ord(ch) < 32 or ord(ch) == 127:
            out.append("\\%03d" % ord(ch))
        else:
            out.append(ch)
    return quote + "".join(out) + quote


# None for a value that isn't UTF-8, which can't be edited
def short_string(text, start):
    quote, out, i = text[start], bytearray(), start + 1
    while True:
        if i >= len(text) or text[i] == "\n":
            raise LuaError(f"line {line_at(text, start)}: unfinished string")
        ch = text[i]
        if ch == quote:
            break
        if ch != "\\":
            out += ch.encode()
            i += 1
            continue
        esc = text[i + 1:i + 2]
        digits = re.match(r"[0-9]{1,3}", text[i + 1:i + 4])
        unicode = re.compile(r"u\{([0-9a-fA-F]{1,6})\}").match(text, i + 1)
        if esc in ESCAPES:
            out.append(ESCAPES[esc])
            i += 2
        elif esc == "\r":
            out.append(10)
            i += 3 if text[i + 2:i + 3] == "\n" else 2
        elif esc == "z":
            i += 2
            while i < len(text) and text[i] in " \t\r\n\f\v":
                i += 1
        elif esc == "x" and re.fullmatch(r"[0-9a-fA-F]{2}", text[i + 2:i + 4]):
            out.append(int(text[i + 2:i + 4], 16))
            i += 4
        elif digits and int(digits.group()) < 256:
            out.append(int(digits.group()))
            i += 1 + len(digits.group())
        elif unicode and int(unicode.group(1), 16) <= 0x10FFFF:
            out += chr(int(unicode.group(1), 16)).encode("utf-8", "surrogatepass")
            i = unicode.end()
        else:
            raise LuaError(f"line {line_at(text, i)}: invalid escape in a string")
    try:
        return out.decode(), i + 1
    except UnicodeDecodeError:
        return None, i + 1


def long_end(text, match, start):
    close = "]" + match.group(1) + "]"
    end = text.find(close, match.end())
    if end < 0:
        raise LuaError(f"line {line_at(text, start)}: unfinished long string or comment")
    return end + len(close)


# The tokens, and the comments as (start, end)
def lex(text):
    tokens, comments, i = [], [], 0
    while i < len(text):
        ch = text[i]
        if ch in " \t\r\n\f\v":
            i += 1
        elif text.startswith("--", i):
            long = LONG.match(text, i + 2)
            if long:
                end = long_end(text, long, i)
            else:
                end = text.find("\n", i)
                end = len(text) if end < 0 else end
            comments.append((i, end))
            i = end
        elif ch == "[" and LONG.match(text, i):
            long = LONG.match(text, i)
            end = long_end(text, long, i)
            body = text[long.end():end - len(long.group(0))]
            for newline in ("\r\n", "\n\r", "\n", "\r"):
                if body.startswith(newline):
                    body = body[len(newline):]
                    break
            tokens.append(Token("string", text[i:end], i, end, body))
            i = end
        elif ch in "\"'":
            value, end = short_string(text, i)
            tokens.append(Token("string", text[i:end], i, end, value))
            i = end
        elif NAME.match(text, i):
            end = NAME.match(text, i).end()
            tokens.append(Token("name", text[i:end], i, end))
            i = end
        elif NUMBER.match(text, i):
            end = NUMBER.match(text, i).end()
            tokens.append(Token("number", text[i:end], i, end))
            i = end
        else:
            op = next((o for o in OPS if text.startswith(o, i)), ch)
            tokens.append(Token("op", op, i, i + len(op)))
            i += len(op)
    return tokens, comments


def matching(text, tokens, i):
    depth = 0
    for j in range(i, len(tokens)):
        if tokens[j].kind == "op" and tokens[j].text in OPEN:
            depth += 1
        elif tokens[j].kind == "op" and tokens[j].text in CLOSE:
            depth -= 1
            if depth == 0:
                return j
    raise LuaError(f"line {line_at(text, tokens[i].start)}: unclosed bracket")


def is_call(tokens, i):
    return (i + 3 < len(tokens) and tokens[i + 1].text == "." and tokens[i + 2].kind == "name"
            and tokens[i + 3].text == "(" and not (i > 0 and tokens[i - 1].text in (".", ":")))


def starts_handler(tokens, i):
    return (i >= 6 and [t.text for t in tokens[i - 6:i - 2]] == ["hl", ".", "on", "("]
            and tokens[i - 2].kind == "string" and tokens[i - 2].value == "hyprland.start"
            and tokens[i - 1].text == ",")


def is_statement(tokens, i, close):
    if i > 0 and tokens[i - 1].kind in ("op", "name") and tokens[i - 1].text in EXPRESSION:
        return False
    after = tokens[close + 1] if close + 1 < len(tokens) else None
    return not after or (after.kind != "string" and after.text not in (".", ":", "(", "[", "{"))


def split_args(tokens, start, end):
    args, depth, first = [], 0, start
    for j in range(start, end):
        tok = tokens[j]
        if tok.kind == "op" and tok.text in OPEN:
            depth += 1
        elif tok.kind == "op" and tok.text in CLOSE:
            depth -= 1
        elif tok.kind == "op" and tok.text == "," and depth == 0:
            args.append((first, j))
            first = j + 1
    if end > start:
        args.append((first, end))
    return args


def single_string(tokens, arg):
    start, end = arg
    if end - start == 1 and tokens[start].kind == "string":
        return tokens[start].value
    return None


# [key, source text, value] for a table of literals, else None
def literal_table(text, tokens, arg):
    start, end = arg
    if end - start < 2 or tokens[start].text != "{" or tokens[end - 1].text != "}":
        return None
    options, j = [], start + 1
    while j < end - 1:
        if j + 2 >= end - 1 or tokens[j].kind != "name" or tokens[j + 1].text != "=":
            return None
        tok = tokens[j + 2]
        if tok.kind == "string" and tok.value is not None:
            value = tok.value
        elif tok.kind == "name" and tok.text in ("true", "false"):
            value = tok.text == "true"
        elif tok.kind == "number":
            value = ("number", tok.text)
        else:
            return None
        options.append([tokens[j].text, text[tok.start:tok.end], value])
        j += 3
        if j < end - 1:
            if tokens[j].text not in (",", ";"):
                return None
            j += 1
    return options


def make_entry(text, tokens, comments, i, close):
    start, end = tokens[i].start, tokens[close].end
    if close + 1 < len(tokens) and tokens[close + 1].text == ";":
        end = tokens[close + 1].end
    if any(start < c[0] < end for c in comments):
        return None
    name = tokens[i + 2].text
    args = split_args(tokens, i + 4, close)
    strings = [single_string(tokens, arg) for arg in args]
    before = text[text.rfind("\n", 0, start) + 1:start]
    entry = {"start": start, "end": end, "indent": before if before.strip() == "" else ""}
    if name == "env" and len(args) == 2 and None not in strings:
        return {**entry, "name": strings[0], "value": strings[1]}
    if name == "exec_cmd" and len(args) == 1 and strings[0] is not None:
        return {**entry, "command": strings[0]}
    if name == "unbind" and len(args) == 1 and strings[0] is not None:
        return {**entry, "keys": strings[0], "type": "unbind", "action": "", "description": "",
                "locked": False, "repeating": False, "options": []}
    if name != "bind" or len(args) not in (2, 3) or strings[0] is None:
        return None
    action = tokens[args[1][0]:args[1][1]]
    if not action:
        return None
    if (len(action) == 8 and [t.text for t in action[:6]] == ["hl", ".", "dsp", ".", "exec_cmd", "("]
            and action[6].kind == "string" and action[6].value is not None and action[7].text == ")"):
        kind, action = "cmd", action[6].value
    else:
        kind, action = "lua", text[action[0].start:action[-1].end]
        if "\n" in action:
            return None
    options = literal_table(text, tokens, args[2]) if len(args) == 3 else []
    if options is None:
        return None
    values = {o[0]: o[2] for o in options}
    description = values.get("description", "")
    locked, repeating = values.get("locked", False), values.get("repeating", False)
    if not isinstance(description, str) or not isinstance(locked, bool) or not isinstance(repeating, bool):
        return None
    return {**entry, "keys": strings[0], "type": kind, "action": action, "description": description,
            "locked": locked, "repeating": repeating, "options": options}


# The editable statements, how many others there are, and where each start handler's `end` is
def parse(kind, text):
    tokens, comments = lex(text)
    entries, skipped, handler_ends, blocks, i = [], 0, [], [], 0
    while i < len(tokens):
        tok = tokens[i]
        word = tok.text if tok.kind == "name" else None
        if word in ("function", "if", "do", "repeat"):
            blocks.append("start" if word == "function" and starts_handler(tokens, i) else "block")
        elif word in ("end", "until"):
            if not blocks:
                raise LuaError(f"line {line_at(text, tok.start)}: '{word}' outside a block")
            if blocks.pop() == "start":
                handler_ends.append(tok.start)
                for entry in entries:
                    entry.setdefault("handler_end", tok.start)
        elif word == "hl" and is_call(tokens, i) and tokens[i + 2].text in CALLS[kind]:
            close = matching(text, tokens, i + 3)
            inside = blocks == (["start"] if kind == "execs" else [])
            entry = inside and is_statement(tokens, i, close) and make_entry(text, tokens, comments, i, close)
            if entry:
                entry["id"] = len(entries)
                entries.append(entry)
            else:
                skipped += 1
            i = close + 1
            continue
        i += 1
    if blocks:
        raise LuaError("a block isn't closed with 'end'")
    return entries, skipped, handler_ends, comments


def public(kind, entry):
    return {"id": entry["id"], **{field: entry[field] for field in FIELDS[kind]}}


def path_of(kind):
    return os.path.join(custom_dir, FILES[kind])


# The text, or None when there's no file, and its hash
def read_text(kind):
    try:
        with open(path_of(kind), "rb") as f:
            raw = f.read()
    except FileNotFoundError:
        return None, ""
    try:
        return raw.decode(), hashlib.sha256(raw).hexdigest()
    except UnicodeDecodeError:
        raise LuaError("it isn't UTF-8 text")


def state(kind):
    path = path_of(kind)
    shown = "~" + path[len(HOME):] if path.startswith(HOME + "/") else path
    out = {"path": path, "shown": shown, "hash": "", "entries": [], "skipped": 0, "error": ""}
    try:
        text, out["hash"] = read_text(kind)
        entries, out["skipped"], _, _ = parse(kind, text or "")
        out["entries"] = [public(kind, e) for e in entries]
    except LuaError as e:
        out["error"] = f"Couldn't read {FILES[kind]}: {e}"
    return out


def clean(kind, item, errors):
    if kind == "env":
        name = str(item.get("name", "")).strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
            errors.append(f'Env: "{name}" isn\'t a variable name' if name else "Env: a variable has no name")
        return {"name": name, "value": str(item.get("value", ""))}
    if kind == "execs":
        command = str(item.get("command", "")).strip()
        if not command:
            errors.append("Execs: a command is empty")
        return {"command": command}
    out = {"keys": str(item.get("keys", "")).strip(), "type": item.get("type"), "action": "", "description": "",
           "locked": False, "repeating": False}
    if out["type"] not in ("cmd", "lua", "unbind"):
        errors.append(f"Keybinds: {out['keys']} has an unknown type")
    elif out["type"] != "unbind":
        out.update(action=str(item.get("action", "")).strip(), description=str(item.get("description", "")).strip(),
                   locked=bool(item.get("locked")), repeating=bool(item.get("repeating")))
        if not out["action"]:
            errors.append(f"Keybinds: {out['keys'] or 'a keybind'} has no {'command' if out['type'] == 'cmd' else 'action'}")
    if not out["keys"]:
        errors.append("Keybinds: a keybind has no keys")
    return out


def set_option(options, key, source):
    for option in options:
        if option[0] == key:
            if source is None:
                options.remove(option)
            else:
                option[1] = source
            return
    if source is not None:
        options.append([key, source, None])


# The arguments of hl.bind; options the panel doesn't show stay as they were
def bind_args(item, original, action):
    options = [list(o) for o in (original or {}).get("options", [])]
    set_option(options, "description", lua_str(item["description"]) if item["description"] else None)
    set_option(options, "locked", "true" if item["locked"] else None)
    set_option(options, "repeating", "true" if item["repeating"] else None)
    table = ", { " + ", ".join(f"{o[0]} = {o[1]}" for o in options) + " }" if options else ""
    return f"{lua_str(item['keys'])}, {action}{table}"


def render(kind, item, original):
    if kind == "env":
        return f"hl.env({lua_str(item['name'])}, {lua_str(item['value'])})"
    if kind == "execs":
        return f"hl.exec_cmd({lua_str(item['command'])})"
    if item["type"] == "unbind":
        return f"hl.unbind({lua_str(item['keys'])})"
    action = f"hl.dsp.exec_cmd({lua_str(item['action'])})" if item["type"] == "cmd" else item["action"]
    return f"hl.bind({bind_args(item, original, action)})"


# Where the line holding `pos` ends, past a comment that starts on it, and whether only blanks and comments follow
def line_after(text, pos, comments):
    starts = dict(comments)
    while True:
        while pos < len(text) and text[pos] in " \t\r":
            pos += 1
        if pos not in starts:
            break
        pos = starts[pos]
    newline = text.find("\n", pos)
    return (len(text) if newline < 0 else newline + 1), pos == len(text) or text[pos] == "\n"


# The new text and the binds Hyprland should check
def rebuild(kind, text, wanted, errors):
    entries, _, handler_ends, comments = parse(kind, text)
    by_id = {e["id"]: e for e in entries}
    edits, checks, added, kept = [], [], [], set()
    for item in wanted:
        new = clean(kind, item, errors)
        original = by_id.get(item.get("id"))
        if original is not None and original["id"] not in kept:
            kept.add(original["id"])
            if all(new[field] == original[field] for field in FIELDS[kind]):
                continue
            edits.append((original["start"], original["end"], render(kind, new, original)))
        else:
            original = None
            added.append(new)
        if kind == "keybinds" and new["type"] != "unbind":
            checks.append(bind_args(new, original, "hl.dsp.no_op()"))
    for entry in entries:
        if entry["id"] not in kept:
            line_start = text.rfind("\n", 0, entry["start"]) + 1
            line_end, alone = line_after(text, entry["end"], comments)
            first = text[line_start:entry["start"]].strip() == ""
            if alone and first:
                edits.append((line_start, line_end, ""))
            else:
                end = entry["end"]
                while first and text[end:end + 1] in (" ", "\t"):
                    end += 1
                edits.append((entry["start"], end, ""))
    if added:
        newline = "\r\n" if "\r\n" in text else "\n"
        last = entries[-1] if entries else None
        pos = line_after(text, last["end"], comments)[0] if last else 0
        if last and pos > last.get("handler_end", len(text)):
            # The handler ends on the same line
            edits.append((last["end"], last["end"], "".join(" " + render(kind, a, None) for a in added)))
        elif last:
            lines = "".join(last["indent"] + render(kind, a, None) + newline for a in added)
            joined = pos == len(text) and not text.endswith("\n") and last["id"] in kept
            edits.append((pos, pos, (newline if joined else "") + lines))
        elif kind == "execs" and handler_ends:
            end = handler_ends[0]
            line_start = text.rfind("\n", 0, end) + 1
            lines = "".join("    " + render(kind, a, None) + newline for a in added)
            if text[line_start:end].strip() == "":
                edits.append((line_start, line_start, lines))
            else:
                edits.append((end, end, newline + lines))
        else:
            lines = "".join(render(kind, a, None) + newline for a in added)
            if kind == "execs":
                lines = ("hl.on(\"hyprland.start\", function ()" + newline
                         + "".join("    " + line + newline for line in lines.splitlines()) + "end)" + newline)
                if text.strip():
                    lines = newline + lines
            edits.append((len(text), len(text), ("" if text == "" or text.endswith("\n") else newline) + lines))
    for start, end, replacement in sorted(edits, key=lambda e: (e[0], e[1]), reverse=True):
        text = text[:start] + replacement + text[end:]
    return text, checks


def hyprctl(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=15)


# Syntax by compiling each file, keys by binding them to nothing in a submap that's never entered.
# hl.bind doesn't raise a bad key, Hyprland lists it after the eval.
def hypr_check(plans):
    lines = ["local errs = {}"]
    for kind, plan in plans.items():
        lines.append(f"do local f, e = load({lua_str(plan['new'])}, {lua_str('=' + FILES[kind])}) "
                     "if not f then errs[#errs + 1] = e end end")
    lines.append('if #errs > 0 then error(table.concat(errs, "\\n"), 0) end')
    checks = [args for plan in plans.values() for args in plan["checks"]]
    if checks:
        lines.append('hl.define_submap("lis-check", function ()')
        lines += [f"hl.bind({args})" for args in checks]
        lines.append("end)")
    try:
        # A short chunk name, else Hyprland puts the whole code before each error
        result = hyprctl("eval", f"assert(load({lua_str(chr(10).join(lines))}, '=check'))()")
    except (OSError, subprocess.SubprocessError) as e:
        return [f"Couldn't ask Hyprland to check the changes: {e}"]
    out = (result.stdout + result.stderr).strip()
    if result.returncode == 0 and out == "ok":
        return []
    errors = []
    for line in out.splitlines():
        line = re.sub(r"^(?:[Ee]rror:\s*)?(?:=?check:\d+:\s*)?(?:hl\.bind: failed to create bind:\s*)?", "", line)
        if line.strip() and line not in errors:
            errors.append(line)
    return errors or ["Hyprland couldn't check the changes"]


def write_file(path, text):
    target = os.path.realpath(path)
    if text is None:
        os.remove(target)
        return
    folder = os.path.dirname(target)
    os.makedirs(folder, exist_ok=True)
    if os.path.exists(target):
        mode = os.stat(target).st_mode & 0o7777
    else:
        umask = os.umask(0)
        os.umask(umask)
        mode = 0o666 & ~umask
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=".lis-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, target)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def config_errors():
    try:
        return [e for e in json.loads(hyprctl("configerrors", "-j").stdout) if isinstance(e, str) and e.strip()]
    except (ValueError, TypeError, OSError, subprocess.SubprocessError):
        return []


def write(payload, reload):
    plans, errors = {}, []
    for kind, change in payload.items():
        if kind not in FILES:
            continue
        try:
            old, digest = read_text(kind)
            if digest != change.get("hash", ""):
                errors.append(f"{FILES[kind]} changed outside the panel, Discard to read it again")
                continue
            new, checks = rebuild(kind, old or "", change.get("entries", []), errors)
        except LuaError as e:
            errors.append(f"Couldn't read {FILES[kind]}: {e}")
            continue
        if new != (old or ""):
            plans[kind] = {"old": old, "new": new, "checks": checks}
    if not errors and plans:
        errors = hypr_check(plans)
    if errors:
        return {"ok": False, "error": "\n".join(errors)}
    before = config_errors() if reload else []
    for kind, plan in plans.items():
        write_file(path_of(kind), plan["new"])
    after = []
    if reload and plans:
        hyprctl("reload")
        after = config_errors()
        added = [e for e in after if e not in before]
        if added:
            for kind, plan in plans.items():
                write_file(path_of(kind), plan["old"])
            hyprctl("reload")
            return {"ok": False, "error": "Hyprland couldn't load the changes, so the files were put back:\n"
                    + "\n".join(added)}
    return {"ok": True, "error": "", "configErrors": after, "files": {kind: state(kind) for kind in FILES}}


def main():
    global custom_dir
    parser = argparse.ArgumentParser()
    parser.add_argument("--dir", help="read and write here instead of ~/.config/hypr/custom")
    parser.add_argument("--no-reload", action="store_true")
    parser.add_argument("command", choices=("read", "write", "run"))
    parser.add_argument("arg", nargs="?", default="")
    args = parser.parse_args()
    if args.dir:
        custom_dir = os.path.abspath(args.dir)
    if args.command == "read":
        print(json.dumps({kind: state(kind) for kind in FILES}))
    elif args.command == "write":
        print(json.dumps(write(json.loads(args.arg), not args.no_reload)))
    else:
        result = hyprctl("dispatch", f"hl.dsp.exec_cmd({lua_str(args.arg)})")
        if result.stdout.strip() != "ok":
            sys.exit((result.stdout + result.stderr).strip() or "Hyprland didn't run it")


if __name__ == "__main__":
    main()
