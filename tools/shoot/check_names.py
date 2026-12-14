"""Looks up every game function, frame and setting that Shoot.lua uses in the game's own lists, so
that a name written from memory which the game no longer has is found before a run in the game.
(The simulator cannot find such a name: its pretend game only knows what its writer assumed.)

    python -I tools/shoot/check_names.py <folder with the lists> [Shoot.lua]

The lists are plain Lua tables of the live game version, from
https://github.com/Ketho/BlizzardInterfaceResources (branch "live", folder Resources; other
branches hold the other game versions). Four are read: GlobalAPI.lua, FrameXML.lua, Frames.lua
and CVars.lua. Put them in a folder of their own; nothing in them is run, they are only searched:

    for f in GlobalAPI FrameXML Frames CVars WidgetAPI; do
        curl -sL -o lists/$f.lua https://raw.githubusercontent.com/Ketho/BlizzardInterfaceResources/live/Resources/$f.lua
    done

Methods of frames (SetIgnoreParentAlpha and the like) are not looked up here: search for those in
WidgetAPI.lua by hand. A setting marked "secure" in CVars.lua may not be changed during a fight.
"""
import os
import re
import sys

lists = sys.argv[1]
source = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "Shoot.lua")
def text(name):
    return open(os.path.join(lists, name), encoding="utf-8", errors="replace").read()
api, fxml, frames, cvars = text("GlobalAPI.lua"), text("FrameXML.lua"), text("Frames.lua"), text("CVars.lua")
code = open(source, encoding="utf-8").read()

# settings: every quoted name in the two tables, and every name handed to GetSetting / SetSetting
names = set()
for table in ("WORLD_SETTINGS", "CAMERA_SETTINGS"):
    body = re.search(r"local " + table + r" = \{(.*?)\n\}", code, re.S).group(1)
    keyed = re.findall(r'([A-Za-z_]\w*)\s*=\s*"', body)          # name = "value" entries, or a plain list of names
    names.update(keyed if keyed else re.findall(r'"([^"]+)"', body))
names.update(re.findall(r'[GS]etSetting\("([^"]+)"', code))
print("== %d settings ==" % len(names))
bad = 0
for name in sorted(names):
    m = re.search(r'\["' + re.escape(name) + r'"\] = \{([^}]*)\}', cvars)
    if not m:
        bad += 1
        print("  MISSING  " + name)
        continue
    fields = [f.strip() for f in m.group(1).split(",")]
    secure = fields[4] if len(fields) > 4 else "?"
    if secure != "false":
        print("  %-32s secure=%s   <-- cannot be set in a fight" % (name, secure))
print("  %d missing; the rest are in the list with this exact spelling, none marked secure unless shown" % bad)

# code without comments and strings
def strip(source):
    """The code with every comment and the inside of every string taken out, read left to right
    so that a quote inside the other kind of string, or inside a comment, is not taken for a start."""
    out, i, n = [], 0, len(source)
    while i < n:
        c = source[i]
        if source.startswith("--[[", i):
            i = source.find("]]", i)
            i = n if i < 0 else i + 2
            out.append(" ")
        elif source.startswith("--", i):
            j = source.find("\n", i)
            i = n if j < 0 else j
        elif c in "\"'":
            j = i + 1
            while j < n and source[j] != c:
                j += 2 if source[j] == chr(92) else 1
            out.append(c + c)
            i = j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out)

plain = strip(code)

keywords = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())
stdlib = set("_G assert error getfenv setfenv ipairs pairs next pcall print select tonumber tostring type unpack setmetatable "
             "getmetatable rawget rawset string table math coroutine os date time loadstring".split())
declared = set()
for m in re.finditer(r"\blocal\s+function\s+([A-Za-z_]\w*)", plain):
    declared.add(m.group(1))
for m in re.finditer(r"\blocal\s+([A-Za-z_][\w\s,]*?)(?:=|\n|$)", plain):
    declared.update(n.strip() for n in m.group(1).split(",") if n.strip())
for m in re.finditer(r"\bfunction\s*[\w.:]*\s*\(([^)]*)\)", plain):
    declared.update(n.strip() for n in m.group(1).split(",") if n.strip() and n.strip() != "...")
for m in re.finditer(r"\bfor\s+([\w\s,]+?)\s+(?:in|=)", plain):
    declared.update(n.strip() for n in m.group(1).split(","))

used = set()
for m in re.finditer(r"(?<![\w.:])([A-Za-z_]\w*)((?:\.[A-Za-z_]\w*)?)", plain):
    name, member = m.group(1), m.group(2)
    if name in keywords or name in declared or name in stdlib:
        continue
    # a table key in a constructor ("name = value") is not a global
    after = plain[m.end():m.end() + 3]
    before = plain[max(0, m.start() - 2):m.start()]
    if re.match(r"\s*=[^=]", after) and re.search(r"[{,]\s*$", plain[max(0, m.start() - 40):m.start()]):
        continue
    used.add(name + member if name.startswith("C_") else name)

def known(name):
    pattern = r'(?<![\w.])' + re.escape(name) + r'(?![\w])'
    return [label for label, blob in (("api", api), ("framexml", fxml), ("frames", frames)) if re.search(pattern, blob)]

print("== %d global names used ==" % len(used))
unknown = []
for name in sorted(used):
    where = known(name)
    if not where:
        unknown.append(name)
print("  in the game's lists: %d" % (len(used) - len(unknown)))
print("  NOT in the lists (should be the addon's own, or made by this file): " + ", ".join(unknown))
