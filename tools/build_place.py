"""
Builds build/LOCKDOWN.rbxlx from src/ WITHOUT Rojo (alternative install path).

  python3 tools/build_place.py            -> build/LOCKDOWN.rbxlx

Mapping (same as default.project.json):
  src/shared  -> ReplicatedStorage.LockdownShared   (Folder)
  src/server  -> ServerScriptService.LockdownServer (Folder)
  src/client  -> StarterPlayer.StarterPlayerScripts.LockdownClient (Folder)
  *.server.luau -> Script, *.client.luau -> LocalScript, *.luau -> ModuleScript,
  folder/init.luau -> ModuleScript named after the folder (children inside),
  *.json -> ModuleScript returning HttpService:JSONDecode(<json>)

Workspace streaming and Lighting.Technology = Future are written as properties.
Attributes of LockdownServer are NOT written (binary format); Bootstrap uses the defaults.
Only the Python standard library is used.
"""
import json
import os
import sys
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_ref = [0]


def ref():
    _ref[0] += 1
    return "RBX%08X" % _ref[0]


def cdata(text):
    # split any "]]>" so the CDATA section stays valid
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def item(cls, name, props="", children=""):
    return ('<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>%s</Properties>%s</Item>'
            % (cls, ref(), escape(name), props, children))


def script_item(path, name):
    with open(path, "r", encoding="utf-8") as f:
        src = f.read()
    if path.endswith(".server.luau"):
        cls = "Script"
    elif path.endswith(".client.luau"):
        cls = "LocalScript"
    else:
        cls = "ModuleScript"
    return cls, '<ProtectedString name="Source">%s</ProtectedString>' % cdata(src)


def json_item(path, name):
    with open(path, "r", encoding="utf-8") as f:
        data = f.read()
    json.loads(data)  # validate
    if "]==]" in data:
        raise SystemExit("json contains ]==]: " + path)
    src = 'return game:GetService("HttpService"):JSONDecode([==[%s]==])\n' % data
    return item("ModuleScript", name, '<ProtectedString name="Source">%s</ProtectedString>' % cdata(src))


def base_name(fname):
    for suf in (".server.luau", ".client.luau", ".luau", ".lua", ".json"):
        if fname.endswith(suf):
            return fname[: -len(suf)]
    return fname


def folder(path, name, cls="Folder"):
    entries = sorted(os.listdir(path))
    children = []
    init = None
    for e in entries:
        full = os.path.join(path, e)
        if os.path.isdir(full):
            if e.startswith("__"):
                continue
            children.append(folder(full, e))
        elif e in ("init.luau", "init.lua"):
            init = full
        elif e.endswith(".json"):
            children.append(json_item(full, base_name(e)))
        elif e.endswith(".luau") or e.endswith(".lua"):
            c, props = script_item(full, base_name(e))
            children.append(item(c, base_name(e), props))
    if init:
        c, props = script_item(init, name)
        return item("ModuleScript", name, props, "".join(children))
    return item(cls, name, "", "".join(children))


def main():
    out_dir = os.path.join(ROOT, "build")
    os.makedirs(out_dir, exist_ok=True)
    shared = folder(os.path.join(ROOT, "src", "shared"), "LockdownShared")
    server = folder(os.path.join(ROOT, "src", "server"), "LockdownServer")
    client = folder(os.path.join(ROOT, "src", "client"), "LockdownClient")
    ws_props = ('<bool name="StreamingEnabled">true</bool>'
                '<float name="StreamingTargetRadius">320</float>'
                '<float name="StreamingMinRadius">128</float>')
    lighting_props = ('<token name="Technology">4</token>'  # Enum.Technology.Future
                      '<float name="Brightness">0</float>'
                      '<float name="ClockTime">0</float>'
                      '<bool name="GlobalShadows">true</bool>')
    body = "".join([
        item("Workspace", "Workspace", ws_props),
        item("Lighting", "Lighting", lighting_props),
        item("ReplicatedStorage", "ReplicatedStorage", "", shared),
        item("ServerScriptService", "ServerScriptService", "", server),
        item("StarterPlayer", "StarterPlayer", "", item("StarterPlayerScripts", "StarterPlayerScripts", "", client)),
    ])
    xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
           'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">%s</roblox>' % body)
    out = os.path.join(out_dir, "LOCKDOWN.rbxlx")
    with open(out, "w", encoding="utf-8") as f:
        f.write(xml)
    print("wrote", os.path.relpath(out, ROOT), "(%d KB, %d instances)" % (len(xml) // 1024, _ref[0]))


if __name__ == "__main__":
    sys.exit(main())
