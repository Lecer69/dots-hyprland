#!/usr/bin/env python3
# Prints the image picked in the portal's file chooser
# After the title: "any" for any file, a pattern like "*.lisc", "save:<name>" to pick where to save,
# "folder" for a folder, "wallpaper" for several images, or "wallpaper-one" for one image
# Exit 1 is cancelled, 2 an error
# The call and its answer share one D-Bus connection, or the portal closes the dialog

import os
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

PORTAL = "org.freedesktop.portal.Desktop"
PORTAL_PATH = "/org/freedesktop/portal/desktop"


def main():
    title = sys.argv[1] if len(sys.argv) > 1 else "Choose an image"
    loop = GLib.MainLoop()
    result = {"code": 2}

    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    except GLib.Error as e:
        print("no session bus:", e.message, file=sys.stderr)
        return 2

    def on_response(_bus, _sender, _path, _iface, _signal, params):
        response, results = params.unpack()
        if response == 0:
            uris = results.get("uris") or []
            paths = [Gio.File.new_for_uri(uri).get_path() for uri in uris]
            paths = [path for path in paths if path]
            if paths:
                for path in paths:
                    print(path)
                result["code"] = 0
        elif response == 1:
            result["code"] = 1
        loop.quit()

    def subscribe(path):
        bus.signal_subscribe(PORTAL, "org.freedesktop.portal.Request", "Response", path,
                             None, Gio.DBusSignalFlags.NONE, on_response)

    # The request path is known up front, so the answer can't beat the subscription
    token = "lis%d" % os.getpid()
    sender = bus.get_unique_name()[1:].replace(".", "_")
    expected = "%s/request/%s/%s" % (PORTAL_PATH, sender, token)
    subscribe(expected)

    mode = sys.argv[2] if len(sys.argv) > 2 else ""
    method = "OpenFile"
    image_types = ["image/png", "image/jpeg", "image/webp", "image/jxl", "image/bmp"]
    options = {
        "handle_token": GLib.Variant("s", token),
        "modal": GLib.Variant("b", True),
    }
    if mode.startswith("save:"):
        method = "SaveFile"
        options["current_name"] = GLib.Variant("s", mode[len("save:"):])
    elif mode == "folder":
        options["directory"] = GLib.Variant("b", True)
        folder = os.path.expanduser("~/Pictures/Wallpaper")
        if os.path.isdir(folder):
            options["current_folder"] = GLib.Variant("ay", folder.encode() + b"\0")
    elif mode in ("wallpaper", "wallpaper-one"):
        if mode == "wallpaper":
            options["multiple"] = GLib.Variant("b", True)
        options["filters"] = GLib.Variant("a(sa(us))", [
            ("Images", [(1, t) for t in image_types]),
        ])
        folder = os.path.expanduser("~/Pictures/Wallpaper")
        if os.path.isdir(folder):
            options["current_folder"] = GLib.Variant("ay", folder.encode() + b"\0")
    elif mode.startswith("*."):
        options["filters"] = GLib.Variant("a(sa(us))", [(mode, [(0, mode)])])
    elif mode != "any":
        options["filters"] = GLib.Variant("a(sa(us))", [("Images", [(1, t) for t in image_types])])
        pictures = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES)
        if pictures and os.path.isdir(pictures):
            options["current_folder"] = GLib.Variant("ay", pictures.encode() + b"\0")

    try:
        reply = bus.call_sync(PORTAL, PORTAL_PATH, "org.freedesktop.portal.FileChooser", method,
                              GLib.Variant("(ssa{sv})", ("", title, options)), GLib.VariantType("(o)"),
                              Gio.DBusCallFlags.NONE, -1, None)
    except GLib.Error as e:
        print("file chooser portal failed:", e.message, file=sys.stderr)
        return 2

    # Portals older than 0.9 pick the path themselves
    handle = reply.unpack()[0]
    if handle != expected:
        subscribe(handle)

    loop.run()
    return result["code"]


if __name__ == "__main__":
    sys.exit(main())
