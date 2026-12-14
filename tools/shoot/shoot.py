"""Pictures and GIFs for the TimePlayed+ project page, from one automatic shoot in the game.

The game side is Shoot.lua (see its header). This script puts it into a game folder, takes it out
again, and builds the pictures from the screenshots the shoot took.

    python tools/shoot/shoot.py install      game closed: adds the shoot helper to the retail game folder
                                             (once it is in, a newer Shoot.lua can be installed with
                                             the game open; /reload in the game then reads it)
    (start the game, stand somewhere you like, type /tppshoot, click "Save the shoot" at the end)
    python tools/shoot/shoot.py build        collects the screenshots and builds pictures and GIFs
    python tools/shoot/shoot.py uninstall    game closed: takes the helper out again

    python tools/shoot/shoot.py status       what is installed, and whether a finished shoot is saved
    python tools/shoot/shoot.py wait         waits until a finished shoot is saved (used to follow along)
                                             (--film: and films the character while the shoot holds
                                             the view on it; filmtest tries the filming for half a second)
    python tools/shoot/shoot.py keep         makes a run's photo of the world the standing background
                                             (--zoom N picks the photo taken at that camera distance)
    python tools/shoot/shoot.py compose      builds again from a run already collected (--fresh: with
                                             that run's own photo, not the standing background)
    python tools/shoot/shoot.py sheet [GIF]  lays a GIF's frames out in one picture beside it, to
                                             look at what moves in it without playing it (default:
                                             the GIFs of the latest run)

Everything about doing a shoot from start to finish, publishing the result, and what went wrong
on the way to this tool is in README.md beside this file.

The photo of the game world: the shoot frames it by itself and can take it at several camera
distances. Once one is kept, every later build lays the windows over that same photo, so the
pictures of every later shoot have the same background, wherever in the game that shoot was run.

The film: a photo does not move, and the game keeps one screenshot a second at most. So while
the shoot holds its view for some seconds, `wait --film` films the game's own window from outside
(ffmpeg; the game is not touched, and nothing but its window is in the film). The demo GIF has that
film as its background, picture by picture, so everything in it moves as it did: the character,
whoever walks by, the fire. The still pictures are made from the photo.

The looks: a shoot is taken with one of two cameras (LOOKS in Shoot.lua; /tppshoot takes the
standard one, /tppshoot december the other), and its notes say which. The still pictures show the
whole photo. The demo GIF shows a part of it behind its windows, enlarged, which part depending
on the look (DEMO_SHOWS): the project page's first GIF was a recording of a part of the screen.

How the pictures are made: every step of the windows was photographed over black and over white.
For any background colour c, what the game would draw is  black + (white - black) * c / 255, for
every pixel and colour channel, because the game's blending is linear. So the windows are laid over
the one photo of the game world, anywhere, exactly as the game would have drawn them there.

Needs Pillow and numpy; ffmpeg on the PATH makes better GIFs (without it Pillow writes them),
and filming needs an ffmpeg that has the "gfxcapture" source (8.0 or later, on Windows).
"""
import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import time

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = "TimePlayed_Plus"
WOW = r"C:\Program Files (x86)\World of Warcraft"
# where the screenshots and the finished pictures go: beside the repo, so outside it and outside OneDrive
MEDIA = os.environ.get("TPP_MEDIA") or os.path.join(os.path.dirname(REPO), ADDON + "_media")
MANIFEST = "TimePlayed_PlusShootDB"
TOC_MARK = "## X-TPP-Shoot: 1"
DEMO_SECONDS = 9.6                                  # the length of the demo GIF the project page has had since March 2026
# What the project page's gallery says under each of its pictures. The first two are the page's
# own words since March 2026; the third is its third with the calendar added; the fourth is new.
PAGE_CAPTIONS = (
    ("1-windows", "Live session timer with color-coded playtime, stats panel, and full session history"),
    ("2-csv-export", "One-click CSV export of your entire session history for spreadsheet analysis"),
    ("3-all-windows", "All panels at a glance: session timer, daily and weekly averages, calendar, and scrollable history with color-coded durations"),
    ("4-calendar", "Calendar: every day colored by how long you played. Click a day or drag across several to see their total"),
)
DEMO_TICK = 120                                     # and the length of each of its 80 pictures, in ms
FILM_SECONDS = 10.6                                 # how long the game is filmed: a little longer than the demo GIF runs
FILM_RATE = "25/3"                                  # pictures a second: one for each picture of the GIF
FILM_FPS = 25.0 / 3
DEMO_LEAVES_OUT = ("d06", "d07", "d09c", "d09d")    # steps of the shoot's demo that the page's GIF does not show
# What the demo GIF shows behind its windows: not the whole screen but a part of it, enlarged to
# fill the picture, because the page's first GIF (March 2026) was a recording of the upper middle
# of the screen. For each look of the shoot (LOOKS in Shoot.lua): the share of the screen's width
# and of its height that is shown, and how far down the screen that part begins (a share of the
# screen's height). It is taken from the middle of the width. "march" is the cut of the March GIF
# itself, measured on it; with "december" the character is as large as in that GIF and as low in
# the picture. A look that is not listed here gets the whole screen.
DEMO_SHOWS = {"march": (0.684, 0.068), "december": (0.78, 0.0)}
BEFORE_LOOKS = "december"                           # the look of a shoot whose notes name none: it was taken before there were looks
TOC_FILE = "Core\\Shoot.lua"


# ---------------------------------------------------------------- the game folder

class Game:
    def __init__(self, flavor="_retail_", root=WOW):
        self.root = os.path.join(root, flavor)
        self.addon = os.path.join(self.root, "Interface", "AddOns", ADDON)
        self.toc = os.path.join(self.addon, ADDON + ".toc")
        self.helper = os.path.join(self.addon, "Core", "Shoot.lua")
        self.shots = os.path.join(self.root, "Screenshots")
        self.flavor = flavor

    def saved_file(self):
        """The addon's saved file of the account that was used last."""
        found = glob.glob(os.path.join(self.root, "WTF", "Account", "*", "SavedVariables", ADDON + ".lua"))
        return max(found, key=os.path.getmtime) if found else None

    def running(self):
        try:
            out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout
        except OSError:
            return False
        names = {line.split('","')[0].strip('"').lower() for line in out.splitlines() if line}
        return bool(names & {"wow.exe", "wowclassic.exe", "wow-64.exe"})


def state_dir():
    path = os.path.join(MEDIA, "_install")
    os.makedirs(path, exist_ok=True)
    return path


def install(game):
    if not os.path.isfile(game.toc):
        sys.exit("No TimePlayed+ in " + game.addon)
    raw = open(game.toc, "rb").read()
    text = raw.decode("utf-8")
    # A running game reads the addon list only when it starts, but a file it already knows it
    # reads again at every /reload: so a newer Shoot.lua can go in while the game is open.
    running = game.running()
    if running and TOC_MARK not in text:
        sys.exit("The game is running. Close it completely first: it reads the addon list only when it starts.")
    keep = state_dir()
    if TOC_MARK in text:
        print("The helper's lines are already in the TOC; refreshing Shoot.lua only.")
    else:
        # the untouched TOC and saved history are kept, so uninstall puts back exactly what was there
        with open(os.path.join(keep, "toc_before_" + game.flavor + ".toc"), "wb") as f:
            f.write(raw)
        newline = "\r\n" if "\r\n" in text else "\n"
        lines = text.split(newline)
        done = False
        for i, line in enumerate(lines):
            if line.startswith("## SavedVariables:") and MANIFEST not in line:
                lines[i] = line.rstrip() + ", " + MANIFEST
                lines.insert(i + 1, TOC_MARK)
                done = True
                break
        if not done:
            sys.exit("The TOC has no '## SavedVariables:' line. Nothing was changed.")
        while lines and lines[-1] == "":
            lines.pop()
        lines += [TOC_FILE, ""]
        with open(game.toc, "wb") as f:
            f.write(newline.join(lines).encode("utf-8"))
    saved = game.saved_file()
    if saved:
        stamp = time.strftime("%Y%m%d-%H%M%S")
        shutil.copy2(saved, os.path.join(keep, "saved_history_before_" + game.flavor + "_" + stamp + ".lua"))
    shutil.copyfile(os.path.join(HERE, "Shoot.lua"), game.helper)
    with open(os.path.join(keep, "installed_" + game.flavor + ".json"), "w") as f:
        json.dump({"at": time.time(), "saved": saved}, f)
    print("Installed in " + game.addon)
    print("Kept aside in " + keep + ": the TOC as it was, and a copy of the saved history.")
    if running:
        print("The game is running: type /reload in it, and it reads the new Shoot.lua.")


def uninstall(game):
    if game.running():
        print("Note: the game is running. It keeps using the helper until it is closed.")
    keep = state_dir()
    before = os.path.join(keep, "toc_before_" + game.flavor + ".toc")
    if os.path.isfile(game.toc):
        text = open(game.toc, "rb").read().decode("utf-8")
        if TOC_MARK in text:
            # the helper's own lines are taken out; whatever else the TOC says now is left alone
            # (the addon may have been updated since the install)
            newline = "\r\n" if "\r\n" in text else "\n"
            lines = [l for l in text.split(newline) if l not in (TOC_MARK, TOC_FILE)]
            lines = [l.replace(", " + MANIFEST, "") if l.startswith("## SavedVariables:") else l for l in lines]
            restored = newline.join(lines).encode("utf-8")
            was = open(before, "rb").read() if os.path.isfile(before) else None
            if was is not None and was.rstrip() == restored.rstrip():
                restored = was                      # the same text: put back the very bytes that were there
            with open(game.toc, "wb") as f:
                f.write(restored)
            print("TOC put back" + (", byte for byte as it was before." if restored == was else "."))
    if os.path.isfile(game.helper):
        os.remove(game.helper)
        print("Shoot.lua removed.")
    marker = os.path.join(keep, "installed_" + game.flavor + ".json")
    if os.path.isfile(marker):
        os.remove(marker)
    print("The game folder holds the addon as it was. The shoot's notes leave the saved file by themselves")
    print("the next time the game saves, because the addon no longer lists them.")


def installed_at(game):
    marker = os.path.join(state_dir(), "installed_" + game.flavor + ".json")
    if os.path.isfile(marker):
        return json.load(open(marker)).get("at", 0)
    return 0


# ---------------------------------------------------------------- the film of the character

def film_source(size):
    """What ffmpeg is asked to film, and which piece of the screen that is (x, y, width, height):
    the game's own window, all of it and nothing else (a window lying in front of it is not in
    the film), without the mouse pointer."""
    w, h = size
    graph = ("gfxcapture=window_title='World of Warcraft':window_exe='^[Ww]ow[A-Za-z0-9-]*.exe$'"
             ":capture_cursor=0:max_framerate=30")
    return graph, (0, 0, w, h)


def screen_size(game):
    """The size of the game's screen, from the notes of the last shoot (the film is cut by it)."""
    manifest = read_manifest(game.saved_file())
    if manifest and manifest.get("screen"):
        return int(manifest["screen"]["w"]), int(manifest["screen"]["h"])
    return 1920, 1080


def record_film(game, seconds=FILM_SECONDS, keep=True):
    """Films the game's window for this long. Returns the film's note, or None."""
    size = screen_size(game)
    graph, box = film_source(size)
    folder = os.path.join(MEDIA, "_film")
    os.makedirs(folder, exist_ok=True)
    started = time.time()
    base = os.path.join(folder, "film-" + time.strftime("%Y%m%d-%H%M%S", time.localtime(started)))
    try:
        run = subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", graph, "-t", "%.2f" % seconds,
                              "-vf", "hwdownload,format=bgra,fps=" + FILM_RATE, "-c:v", "ffv1", base + ".mkv"],
                             capture_output=True, text=True, timeout=seconds + 30)
        problem = run.stderr.strip() if run.returncode != 0 else None
    except (OSError, subprocess.TimeoutExpired) as e:
        problem = str(e)
    if problem or not os.path.isfile(base + ".mkv"):
        print("The character could not be filmed: %s" % (problem or "no file was written"))
        return None
    note = {"started": started, "took": time.time() - started, "seconds": seconds, "fps": FILM_FPS,
            "box": list(box), "screen": list(size), "file": os.path.basename(base + ".mkv")}
    if not keep:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", base + ".mkv", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                             capture_output=True).stdout
        os.remove(base + ".mkv")
        note["pictures"] = len(raw) // (box[2] * box[3] * 3)
        return note
    with open(base + ".json", "w", encoding="utf-8") as f:
        json.dump(note, f, indent=1)
    return note


def calm_run(flags):
    """The longest run of yes in a list of yes and no: (its length, where it starts)."""
    best, start = (0, 0), None
    for k in range(len(flags) + 1):
        if k < len(flags) and flags[k]:
            start = k if start is None else start
        elif start is not None:
            best, start = max(best, (k - start, start)), None
    return best


def read_scene(mkv, info, world, size, seconds):
    """A film of the whole screen, made ready to be the demo GIF's background. Of the film only
    the pictures of the photo's view are used (it may have begun before the view was reached, or
    run on after it was left). If those are fewer than the GIF needs, the stretch of them that
    best ends where it begins is played in a loop. `frames` are read from a file as they are
    needed: all of them at once would not fit in memory."""
    w, h = size
    fps = float(info.get("fps", FILM_FPS))
    sw, sh = 240, int(round(240.0 * h / w)) // 2 * 2
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", mkv, "-vf", "scale=%d:%d,format=gray" % (sw, sh), "-f", "rawvideo", "-"],
                         capture_output=True).stdout
    count = len(raw) // (sw * sh)
    if count < 2 * fps:
        return None, "The film of the game holds %d pictures; it is not used." % count
    small = np.frombuffer(raw[:count * sw * sh], np.uint8).reshape(count, sh, sw).astype(np.float32)
    photo = np.asarray(to_image(world).convert("L").resize((sw, sh), Image.BILINEAR), dtype=np.float32)
    off = np.array([float(np.median(np.abs(small[k] - photo))) for k in range(count)])
    length, first = calm_run(off < 8)
    if length < 2 * fps:
        return None, ("The film of the game does not show the photo's view for two seconds on end (at best it is %.0f of 255 away "
                      "from the photo); it is not used." % off.min())
    need = int(round(seconds * fps))
    said = None
    if length >= need:
        a, span, seam = first, need, None
    else:
        flat = small[first:first + length].reshape(length, -1)
        found = None
        for width in range(int(2 * fps), length - 1):
            gap = np.abs(flat[width:-1] - flat[:-width - 1]).mean(axis=1) + np.abs((flat[width + 1:] - flat[width:-1]) - (flat[1:-width] - flat[:-width - 1])).mean(axis=1)
            k = int(gap.argmin())
            if found is None or gap[k] < found[0]:
                found = (float(gap[k]), k, width)
        if found is None:
            return None, "The film of the game is too short to run in a loop; it is not used."
        seam, a, span = found[0], first + found[1], found[2]
        said = ("Only %.1f s of the film show the photo's view, less than the %.1f s the demo GIF runs: %.1f s of it are played in a loop."
                % (length / fps, seconds, span / fps))
    file = mkv[:-4] + ".pictures"
    made = subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", mkv, "-vf", "trim=start_frame=%d:end_frame=%d" % (a, a + span),
                           "-f", "rawvideo", "-pix_fmt", "rgb24", file], capture_output=True, text=True)
    if made.returncode != 0 or not os.path.isfile(file) or os.path.getsize(file) != span * h * w * 3:
        return None, "The film of the game could not be read (%s); it is not used." % (made.stderr.strip() or "its pictures have another size")
    return {"frames": np.memmap(file, dtype=np.uint8, mode="r", shape=(span, h, w, 3)), "file": file, "whole": True, "fade": None,
            "box": (0, 0, w, h), "fps": fps, "seconds": span / fps, "seam": seam, "filmed": length / fps, "passed": False,
            "away": float(off[first:first + length].min())}, said


def read_film(folder, world, size, seconds=None):
    """The film that lies in this folder, made ready to stand in the photo of the world. Returns
    (film, what is to be said about it). A film of the whole screen: see read_scene. A film of the
    middle of the screen only (the shoots of 13 December 2026): `frames`, a run of pictures that
    ends where it begins, cut to the piece of the screen in which the character moves; `box`, that
    piece (x0, y0, x1, y1); `fps`."""
    mkv, note = os.path.join(folder, "film.mkv"), os.path.join(folder, "film.json")
    if not (os.path.isfile(mkv) and os.path.isfile(note)):
        return None, None
    info = json.load(open(note, encoding="utf-8"))
    x, y, bw, bh = info["box"]
    fps = int(round(info.get("fps", 30)))
    if list(info.get("screen", size)) != list(size):
        return None, "The film was made at another screen size (%s) than the photo; it is not used." % (info.get("screen"),)
    if (x, y, bw, bh) == (0, 0, size[0], size[1]):
        return read_scene(mkv, info, world, size, seconds or DEMO_SECONDS)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", mkv, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True).stdout
    count = len(raw) // (bw * bh * 3)
    if count < fps:
        return None, "The film of the character holds %d pictures; it is not used." % count
    film = np.frombuffer(raw[:count * bw * bh * 3], np.uint8).reshape(count, bh, bw, 3)
    # While the view was held, the film looks like the photo everywhere but where the character
    # is: half of its pixels at least are the photo's. Pictures from before or after are left out.
    piece = world[y:y + bh, x:x + bw]
    off = np.array([float(np.median(np.abs(film[k].astype(np.float32) - piece))) for k in range(count)])
    best, start = (0, 0), None
    for k in range(count + 1):
        if k < count and off[k] < 6:
            start = k if start is None else start
        elif start is not None:
            best, start = max(best, (k - start, start)), None
    length, first = best
    if length < 2 * fps:
        return None, ("The film of the character does not show the photo's view for two seconds on end (at best it is %.0f of 255 "
                      "away from the photo); it is not used." % off.min())
    film = film[first:first + length]
    # Somebody walking or riding through: much more of such a picture differs from the photo than
    # of the others, at the film's edge first. The longest stretch without that is used, less half
    # a second at an end where it began or ended (a shadow runs ahead of whoever comes).
    rim = np.zeros((bh, bw), bool)
    rim[:20] = rim[-20:] = rim[:, :20] = rim[:, -20:] = True
    whole, edge = [], []
    for k in range(length):
        d = np.abs(film[k].astype(np.int16) - piece.astype(np.int16)).max(axis=2)
        whole.append(float((d > 30).mean()))
        edge.append(float((d[rim] > 25).mean()))
    whole, edge = np.array(whole), np.array(edge)
    quiet = (whole < np.median(np.sort(whole)[:max(1, length // 2)]) + 0.02) & (edge < np.median(np.sort(edge)[:max(1, length // 2)]) + 0.03)
    best, start = (0, 0), None
    for k in range(length + 1):
        if k < length and quiet[k]:
            start = k if start is None else start
        elif start is not None:
            best, start = max(best, (k - start, start)), None
    calm, begin = best
    end = begin + calm
    passed = calm < length
    if begin > 0:
        begin = min(end, begin + fps // 2)
    if end < length:
        end = max(begin, end - fps // 2)
    said = []
    if end - begin < 2.5 * fps:
        return None, ("Somebody came through the picture while the character was filmed, and only %.1f s of the film are without them; "
                      "it is not used. Taking the shoot again gives a new film." % ((end - begin) / float(fps)))
    film = film[begin:end]
    length = len(film)
    # the piece of the film in which the character moves: what changes in the middle of it, with a
    # margin. Leaves falling elsewhere and the flames at the back stay as the photo has them.
    spread = (film.max(axis=0).astype(np.int16) - film.min(axis=0).astype(np.int16)).max(axis=2)
    parts = [b for b in boxes_of(spread > 40, gap=14, most=200)
             if b[2] * b[3] >= 36 and b[0] < bw * 0.65 and b[0] + b[2] > bw * 0.35 and b[1] + b[3] > bh * 0.25]
    if not parts:
        return None, "Nothing moves in the middle of the film of the character; it is not used."
    mx, my = min(b[0] for b in parts), min(b[1] for b in parts)
    mw, mh = max(b[0] + b[2] for b in parts) - mx, max(b[1] + b[3] for b in parts) - my
    x0, y0, x1, y1 = max(0, mx - 22), max(0, my - 22), min(bw, mx + mw + 22), min(bh, my + mh + 22)
    if x0 == 0 or y0 == 0 or x1 == bw or y1 == bh:
        said.append("What moves in the film of the character reaches the film's edge; something may be cut off there.")
    film = film[:, y0:y1, x0:x1]
    # a run that ends where it begins: the two pictures at least two seconds apart that are most alike
    small = film[:, ::2, ::2].astype(np.float32).mean(axis=3)
    flat = small.reshape(len(small), -1)
    found = None
    for span in range(2 * fps, len(flat) - 1):
        gap = np.abs(flat[span:-1] - flat[:-span - 1]).mean(axis=1) + np.abs((flat[span + 1:] - flat[span:-1]) - (flat[1:-span] - flat[:-span - 1])).mean(axis=1)
        k = int(gap.argmin())
        if found is None or gap[k] < found[0]:
            found = (float(gap[k]), k, span)
    if found is None:
        return None, "The film of the character is too short to run in a loop; it is not used."
    seam, a, span = found
    loop = film[a:a + span].astype(np.float32)
    blend = min(4, a)                                   # its last pictures lean toward those before its first
    for n in range(blend):
        part = (n + 1) / float(blend + 1)
        loop[span - blend + n] = loop[span - blend + n] * (1 - part) + film[a - blend + n].astype(np.float32) * part
    # toward its edge the film gives way to the photo, so that where the two meet cannot be seen
    yy, xx = np.mgrid[0:y1 - y0, 0:x1 - x0]
    fade = np.clip(np.minimum(np.minimum(xx + 1, x1 - x0 - xx), np.minimum(yy + 1, y1 - y0 - yy)) / 12.0, 0, 1).astype(np.float32)
    return {"frames": np.clip(loop + 0.5, 0, 255).astype(np.uint8), "box": (x + x0, y + y0, x + x1, y + y1), "fps": fps, "fade": fade[:, :, None],
            "seconds": span / float(fps), "seam": seam, "filmed": length / float(fps), "passed": bool(passed),
            "away": float(off[first:first + len(off[first:])].min())}, " ".join(said) or None


# ---------------------------------------------------------------- the shoot's notes

def read_manifest(saved_path):
    """The JSON text the game saved, or None. It is one Lua string on one line."""
    if not saved_path or not os.path.isfile(saved_path):
        return None
    text = open(saved_path, "r", encoding="utf-8", errors="replace").read()
    match = re.search(r'^' + MANIFEST + r' = "(.*)"\s*$', text, re.M)
    if not match:
        return None
    body = match.group(1)
    out, i = [], 0
    while i < len(body):                      # undo the game's escaping of the string
        c = body[i]
        if c == "\\" and i + 1 < len(body):
            n = body[i + 1]
            out.append({"n": "\n", "r": "\r", "t": "\t"}.get(n, n))
            i += 2
        else:
            out.append(c)
            i += 1
    try:
        return json.loads("".join(out))
    except ValueError as e:
        print("The shoot's notes could not be read: %s" % e)
        return None


def claim(stamp, files, used):
    """The file of the screenshot asked for at this stamp; it may be named a moment after that."""
    base = time.mktime(time.strptime(stamp, "%m%d%y_%H%M%S"))
    for offset in (0, 1, 2, -1):
        name = time.strftime("%m%d%y_%H%M%S", time.localtime(base + offset))
        if name in files and name not in used:
            used.add(name)
            return files[name]
    return None


def find_shots(manifest, shots_dir):
    """Match each screenshot the notes list to its file. The game names files after the clock.
    Returns the screenshots that have no file, and the files that earlier shoots left behind
    (a shoot stopped half way, or taken again before it was saved)."""
    files = {}
    for path in glob.glob(os.path.join(shots_dir, "WoWScrnShot_*.*")):
        m = re.match(r"WoWScrnShot_(\d{6}_\d{6})\.(png|jpg|jpeg|tga)$", os.path.basename(path), re.I)
        if m:
            files[m.group(1)] = path
    used, missing = set(), []
    for shot in manifest["shots"]:
        shot["file"] = None
        if not (shot.get("ok") or shot.get("asked")):      # "asked": cut short before the game answered
            continue
        shot["file"] = claim(shot["stamp"], files, used)
        if not shot["file"]:
            missing.append(shot)
    left_behind = [path for path in (claim(stamp, files, used) for stamp in manifest.get("earlier", [])) if path]
    return missing, left_behind


def bring(source, target_base, keep):
    """One screenshot into the run's folder; returns the file name it got there. A TGA file is
    many megabytes, so it becomes a PNG, which loses nothing either. The game's own file is only
    deleted once the PNG has been read back and found the same, pixel for pixel."""
    ext = os.path.splitext(source)[1].lower()
    if ext == ".tga":
        try:
            need_imaging()
            with Image.open(source) as img:
                pixels = np.asarray(img.convert("RGB"))
            Image.fromarray(pixels).save(target_base + ".png", compress_level=3)
            with Image.open(target_base + ".png") as copy:
                same = np.array_equal(np.asarray(copy.convert("RGB")), pixels)
            if not same:
                print("  %s: its PNG copy is not the same picture; the game's file is left where it is" % os.path.basename(source))
            elif not keep:
                os.remove(source)
            return os.path.basename(target_base) + ".png"
        except Exception as e:                # a file Pillow cannot read stays as it is, to look at by hand
            print("  %s could not be turned into a PNG (%s)" % (os.path.basename(source), e))
    (shutil.copy2 if keep else shutil.move)(source, target_base + ext)
    return os.path.basename(target_base) + ext


# ---------------------------------------------------------------- pictures

def need_imaging():
    global np, Image, ImageDraw, ImageFont
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont


class Shoot:
    """One finished shoot: its notes, and its screenshots as arrays."""

    def __init__(self, manifest, raw_dir):
        self.m = manifest
        self.raw = raw_dir
        self.states = {s["id"]: s for s in manifest["states"]}
        self.order = [s["id"] for s in manifest["states"]]
        self.by_state = {}
        for shot in manifest["shots"]:
            if shot.get("local"):
                self.by_state.setdefault(shot["state"], {}).setdefault(shot["backdrop"], []).append(shot["local"])
        self._cache = {}
        self.size = None

    def image(self, name):
        if name not in self._cache:
            if len(self._cache) > 6:
                self._cache.pop(next(iter(self._cache)))
            img = Image.open(os.path.join(self.raw, name)).convert("RGB")
            self.size = img.size
            self._cache[name] = np.asarray(img, dtype=np.float32)
        return self._cache[name]

    def pair(self, state):
        """(over black, over white) of a step, as float arrays; None if a screenshot is missing."""
        shots = self.by_state.get(state, {})
        if "black" not in shots or "white" not in shots:
            return None
        return self.image(shots["black"][0]), self.image(shots["white"][0])

    def any_image(self):
        """Loads one screenshot, which tells the size of them all."""
        for shot in self.m["shots"]:
            if shot.get("local"):
                return self.image(shot["local"])
        return None

    def worlds(self):
        """The notes of the photos of the game world, in the order they were taken."""
        return [s for s in self.m["shots"] if s["state"] == "world" and s["backdrop"] == "world" and s.get("local")]

    def world_shot(self, zoom=None):
        """The photo taken nearest to this camera distance; unless one is given, the distance the
        shoot was set to use."""
        shots = self.worlds()
        if not shots:
            return None
        if zoom is None:
            zoom = (self.m.get("camera") or {}).get("use")
        if zoom is None or any(s.get("zoom") is None for s in shots):
            return shots[0]
        return min(shots, key=lambda s: abs(s["zoom"] - zoom))

    def scale_to_image(self):
        """Screenshot pixels per pixel the game reported, in case the two differ."""
        if not self.size:
            self.any_image()
        return self.size[0] / float(self.m["screen"]["w"]), self.size[1] / float(self.m["screen"]["h"])

    def rect(self, r, pad=0):
        sx, sy = self.scale_to_image()
        x0 = int(round(r["x"] * sx)) - pad
        y0 = int(round(r["y"] * sy)) - pad
        x1 = int(round((r["x"] + r["w"]) * sx)) + pad
        y1 = int(round((r["y"] + r["h"]) * sy)) + pad
        w, h = self.size
        return max(0, x0), max(0, y0), min(w, x1), min(h, y1)


def lay_over(background, black, white):
    """What the game would draw over this background: exact, because its blending is linear."""
    return black + (white - black) * (background / 255.0)


def check_exactness(shoot):
    """Predict the grey screenshot of the check step from its black and white ones."""
    shots = shoot.by_state.get("check", {})
    pair = shoot.pair("check")
    if not pair or "gray" not in shots:
        return None
    black, white = pair
    gray = shoot.image(shots["gray"][0])
    k = (white - black) / 255.0
    plain = (k.min(axis=2) > 0.995)                     # pixels where nothing of the windows is
    level = float(np.median(gray[plain])) if plain.any() else 127.5
    predicted = black + (white - black) * (level / 255.0)
    error = np.abs(predicted - gray)
    covered = ~plain
    return {
        "gray_level": level,
        "mean_error_all": float(error.mean()),
        "mean_error_on_windows": float(error[covered].mean()) if covered.any() else 0.0,
        "max_error": float(error.max()),
        "window_pixels": int(covered.sum()),
        "white_below_black": float((white < black - 2).mean()),
    }


def boxes_of(mask, gap=12, most=40):
    """The separate things in a yes/no picture, each as (x, y, width, height). Things less than
    `gap` pixels apart count as one."""
    out = []

    def cut(x0, y0, x1, y1):
        part = mask[y0:y1, x0:x1]
        rows, cols = np.flatnonzero(part.any(axis=1)), np.flatnonzero(part.any(axis=0))
        if not len(rows) or len(out) >= most:
            return
        x0, x1, y0, y1 = x0 + cols[0], x0 + cols[-1] + 1, y0 + rows[0], y0 + rows[-1] + 1
        part = mask[y0:y1, x0:x1]
        for down in (True, False):
            filled = np.flatnonzero(part.any(axis=1 if down else 0))
            wide = np.flatnonzero(np.diff(filled) > gap)
            if len(wide):
                end, start = filled[wide[0]] + 1, filled[wide[0] + 1]
                if down:
                    cut(x0, y0, x1, y0 + end)
                    cut(x0, y0 + start, x1, y1)
                else:
                    cut(x0, y0, x0 + end, y1)
                    cut(x0 + start, y0, x1, y1)
                return
        out.append((int(x0), int(y0), int(x1 - x0), int(y1 - y0)))

    cut(0, 0, mask.shape[1], mask.shape[0])
    return out


def find_strays(shoot, margin=6):
    """What is on the screenshots of the steps besides the addon's own windows: something the game
    or another addon drew above the backdrop, which is then in the pictures too. Each as its place
    on the screen and the steps it is in."""
    lossy = any(s.get("local", "").lower().endswith((".jpg", ".jpeg")) for s in shoot.m["shots"] if s["backdrop"] in ("black", "white"))
    limit = 40 if lossy else 6
    strays = []
    for state_id in shoot.order:
        pair = shoot.pair(state_id)
        if not pair:
            continue
        black, white = pair
        drawn = (black.max(axis=2) > limit) | (white.min(axis=2) < 255 - limit)
        for r in shoot.states[state_id]["frames"].values():
            x0, y0, x1, y1 = shoot.rect(r, margin)
            drawn[y0:y1, x0:x1] = False
        for x, y, w, h in boxes_of(drawn):
            for stray in strays:                    # the same thing as in an earlier step, if they touch
                if x < stray["x"] + stray["w"] and stray["x"] < x + w and y < stray["y"] + stray["h"] and stray["y"] < y + h:
                    right, bottom = max(stray["x"] + stray["w"], x + w), max(stray["y"] + stray["h"], y + h)
                    stray["x"], stray["y"] = min(stray["x"], x), min(stray["y"], y)
                    stray["w"], stray["h"] = right - stray["x"], bottom - stray["y"]
                    if state_id not in stray["steps"]:
                        stray["steps"].append(state_id)
                    break
            else:
                strays.append({"x": x, "y": y, "w": w, "h": h, "steps": [state_id]})
    return strays


def to_image(array):
    return Image.fromarray(np.clip(array + 0.5, 0, 255).astype(np.uint8), "RGB")


def resize(array, size):
    """Resize a float picture (h, w, 3) to (width, height) with a sharp filter."""
    if (array.shape[1], array.shape[0]) == tuple(size):
        return array
    channels = [np.asarray(Image.fromarray(array[:, :, c], "F").resize(size, Image.LANCZOS)) for c in range(3)]
    return np.stack(channels, axis=2)


def world_crop(world, width, height, focus=(0.5, 0.5)):
    """A piece of the world photo of this shape, as large as fits, around the focus point."""
    h, w = world.shape[:2]
    scale = min(w / float(width), h / float(height))
    cw, ch = int(width * scale), int(height * scale)
    x0 = int(round((w - cw) * focus[0]))
    y0 = int(round((h - ch) * focus[1]))
    return resize(world[y0:y0 + ch, x0:x0 + cw], (width, height))


def area_of(shoot, state_ids, pad):
    """The part of the screen the windows of these steps take up, with a margin: x0, y0, x1, y1."""
    boxes = [shoot.rect(r) for sid in state_ids for r in shoot.states[sid]["frames"].values()]
    w, h = shoot.size
    x0 = max(0, min(b[0] for b in boxes) - pad)
    y0 = max(0, min(b[1] for b in boxes) - pad)
    x1 = min(w, max(b[2] for b in boxes) + pad)
    y1 = min(h, max(b[3] for b in boxes) + pad)
    return x0, y0, x1 - (x1 - x0) % 2, y1 - (y1 - y0) % 2      # even sizes suit the GIF writer


def canvas_of(shoot, state_id, world, area=None, focus=(0.5, 0.35)):
    """A step laid over the world photo, cut to the area given (default: its own windows and a margin)."""
    pair = shoot.pair(state_id)
    if not pair:
        return None
    x0, y0, x1, y1 = area or area_of(shoot, [state_id], 48)
    black, white = pair[0][y0:y1, x0:x1], pair[1][y0:y1, x0:x1]
    back = world_crop(world, x1 - x0, y1 - y0, focus)
    return lay_over(back, black, white)


def sprite(shoot, state_id, frame):
    """One window of a step, cut out: (over black, over white)."""
    state = shoot.states[state_id]
    pair = shoot.pair(state_id)
    if not pair or frame not in state["frames"]:
        return None
    x0, y0, x1, y1 = shoot.rect(state["frames"][frame], pad=2)
    return pair[0][y0:y1, x0:x1], pair[1][y0:y1, x0:x1]


def place(picture, spr, x, y, scale=1.0):
    """Lay a cut-out window over the picture with its top left corner at (x, y)."""
    black, white = spr
    if scale != 1.0:
        size = (max(1, int(round(black.shape[1] * scale))), max(1, int(round(black.shape[0] * scale))))
        black, white = resize(black, size), resize(white, size)
    h, w = black.shape[:2]
    x, y = int(round(x)), int(round(y))
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(picture.shape[1], x + w), min(picture.shape[0], y + h)
    if x1 <= x0 or y1 <= y0:
        return
    b = black[y0 - y:y1 - y, x0 - x:x1 - x]
    wt = white[y0 - y:y1 - y, x0 - x:x1 - x]
    picture[y0:y1, x0:x1] = lay_over(picture[y0:y1, x0:x1], b, wt)


def save_picture(array, path, limit=2 * 1024 * 1024):
    """PNG if it is small enough for the project page (2 MB), else the best JPEG that is."""
    img = to_image(array)
    png = path + ".png"
    img.save(png, optimize=True)
    if os.path.getsize(png) <= limit:
        return png
    os.remove(png)
    jpg = path + ".jpg"
    low, high, best = 80, 100, 80
    while low <= high:
        mid = (low + high) // 2
        img.save(jpg, "JPEG", quality=mid, subsampling=0, optimize=True)
        if os.path.getsize(jpg) <= limit:
            best, low = mid, mid + 1
        else:
            high = mid - 1
    img.save(jpg, "JPEG", quality=best, subsampling=0, optimize=True)
    return jpg


def overview_spots(shoot, state_id, width, height):
    """Where each window stands in the overview, on a photo of this size: the top left corner of
    its cut-out. Arranged as in the project page's first pictures (March 2026): the main window
    above the character, Stats below it on the left, History on the right; and the calendar, which
    did not exist then, under Stats. A lane down the middle stays free for the character, and the
    height the three stacked windows leave over is shared out around them."""
    cut = {name: sprite(shoot, state_id, name) for name in ("Main", "Stats", "History", "Calendar")}
    wide = {name: (spr[0].shape[1] if spr else 0) for name, spr in cut.items()}
    tall = {name: (spr[0].shape[0] if spr else 0) for name, spr in cut.items()}
    spare = max(0, height - tall["Main"] - tall["Stats"] - tall["Calendar"])
    lane = 0.0573 * width                              # from the middle to the windows on either side
    row = 0.46 * spare + tall["Main"]                  # the top of Stats and History
    left = width / 2.0 - lane - wide["Stats"]
    spots = {
        "Main": ((width - wide["Main"]) / 2.0, 0.28 * spare),
        "Stats": (left, row),
        "History": (width / 2.0 + lane, row),
        "Calendar": (left, row + tall["Stats"] + 0.11 * spare),
    }
    return {name: (int(round(x)), int(round(y))) for name, (x, y) in spots.items() if cut[name]}


# ---------------------------------------------------------------- GIFs

def demo_cut(look, size):
    """The part of the photo the demo GIF shows behind its windows, for a look (see DEMO_SHOWS):
    x0, y0, x1, y1 in the photo's pixels. None: all of it."""
    shows = DEMO_SHOWS.get(look or BEFORE_LOOKS)
    if not shows:
        return None
    w, h = size
    share, top = shows
    cw, ch = int(round(w * share)), int(round(h * share))
    x0, y0 = (w - cw) // 2, min(int(round(h * top)), h - ch)
    return x0, y0, x0 + cw, y0 + ch


def pointer_sprite(shoot):
    spr = sprite(shoot, "pointer", "Pointer")
    if spr is not None:
        black, white = spr
        covered = ((white - black) / 255.0 < 0.5).mean()
        # the pointer covers a part of its square; nothing, or all of it, is a picture that did not load
        if 0.02 < covered < 0.85 and black.shape[0] >= 16:
            return spr
    # the game's pointer could not be photographed: a plain light arrow with a dark edge instead,
    # drawn four times too large and reduced so its edge is smooth
    big, size = 4, 28
    shape = [(2 * big, 2 * big), (2 * big, 22 * big), (8 * big, 17 * big), (12 * big, 26 * big),
             (15 * big, 24 * big), (11 * big, 16 * big), (19 * big, 16 * big)]
    fill_img = Image.new("L", (size * big, size * big), 0)
    ImageDraw.Draw(fill_img).polygon(shape, fill=255)
    edge_img = Image.new("L", (size * big, size * big), 0)
    ImageDraw.Draw(edge_img).line(shape + [shape[0]], fill=255, width=2 * big, joint="curve")
    fill = np.asarray(fill_img.resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    edge = np.asarray(edge_img.resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    cover = np.clip(np.maximum(fill, edge), 0, 1)                    # how much of the background it hides
    light = np.clip(fill - edge, 0, 1) * 235.0                       # the edge itself is black
    black = np.stack([light] * 3, axis=2)
    white = black + (1.0 - cover)[:, :, None] * 255.0
    return black, white


def build_gif(shoot, seq_name, world, out_path, out_width=960, fps=12.5, focus=(0.5, 0.35), colors=256, spots=None,
              leave_out=(), carry=(), seconds=None, tick=None, whole=False, film=None, clock=None, cut=None):
    """A sequence as a GIF: the pointer travels to each step's target, then the step appears.
    With `spots` (window name: top left corner on the photo) the windows do not stay where the
    shoot had them on the screen: each is taken out of its step and set at its spot on the whole
    photo, so the GIF has the overview picture's arrangement. The pointer's targets move along.
    Steps whose names begin with one of `leave_out` are not shown. A window named in `carry` then
    stays as it was before them (the calendar keeps its picked days when the month arrows, which
    would have cleared them, are not shown). With `seconds` the rests are made longer or shorter
    by one factor until the GIF is that long; the pointer keeps its speed.
    With `tick` every picture of the GIF lasts that many ms (a rest is then many pictures), and
    with `seconds` it is that long to the picture. `whole` shows the whole photo, not only the part
    the windows stand in. A `film` (see read_film) then plays in its place in the photo, picture by
    picture, under the windows. A `clock` (a window's name and the steps that show it one second
    after the other) makes that window's time run: in each picture the part of the window that
    differs between those steps is taken from the step of that second. With `cut` (x0, y0, x1, y1
    in the photo's pixels, see demo_cut) a `whole` GIF shows only that part of the photo and of
    the film behind its windows, enlarged to the photo's size; the windows stay as they are."""
    every = [i for i in shoot.order if shoot.states[i]["seq"] == seq_name and shoot.pair(i)]
    ids = [i for i in every if not i.startswith(tuple(leave_out))] if leave_out else every
    if not ids:
        return None
    taken_from, kept_as, before, gap = {}, {}, None, False     # (step, window) -> the step its picture comes from
    for i in every:
        if i not in ids:
            gap = True
            continue
        for name in shoot.states[i]["frames"]:
            if gap and name in carry and before and name in shoot.states[before]["frames"]:
                kept_as.setdefault(name, before)
            taken_from[(i, name)] = kept_as.get(name, i)
        before, gap = i, False
    home = {}                                      # where each window stands in the screenshots
    if spots:
        for i in ids:
            for name, r in shoot.states[i]["frames"].items():
                if name in spots:
                    home.setdefault(name, shoot.rect(r, pad=2))
        left = [name for i in ids for name in shoot.states[i]["frames"] if name not in spots]
        if left or not home:
            print("The %s GIF keeps the shoot's own arrangement: %s has no place in the overview's." % (seq_name, ", ".join(sorted(set(left))) or "nothing"))
            spots, home = None, {}
    if spots:
        w, h = shoot.size
        x0 = max(0, min(spots[n][0] for n in home) - 28)
        y0 = max(0, min(spots[n][1] for n in home) - 28)
        x1 = min(w, max(spots[n][0] + home[n][2] - home[n][0] for n in home) + 28)
        y1 = min(h, max(spots[n][1] + home[n][3] - home[n][1] for n in home) + 28)
        area = (x0, y0, x1 - (x1 - x0) % 2, y1 - (y1 - y0) % 2)
        if whole:
            area = (0, 0, w - w % 2, h - h % 2)
    else:
        area = area_of(shoot, ids, 28)
    if film and not (spots and tick and (film.get("whole") or (area[0] <= film["box"][0] and area[1] <= film["box"][1]
                                                               and film["box"][2] <= area[2] and film["box"][3] <= area[3]))):
        film = None                                 # it has its place in the whole photo only
    if not (spots and whole):
        cut = None                                  # only the whole photo is cut; a close-up shows the windows where the shoot had them
    if cut and film and not film.get("whole"):
        film = None                                 # a film of a piece of the screen has its place in the uncut photo only
    out_width = min(out_width, area[2] - area[0])
    factor = out_width / float(area[2] - area[0])
    out_height = int(round((area[3] - area[1]) * factor))
    out_height -= out_height % 2
    pointer = pointer_sprite(shoot)

    # the running time: which part of its window changes from second to second
    clock_name, clock_steps, clock_part = None, [], None
    if clock and spots and tick:
        clock_name = clock[0]
        clock_steps = [k for k in clock[1] if sprite(shoot, k, clock_name)]
        faces = [sprite(shoot, k, clock_name) for k in clock_steps]
        like = sprite(shoot, ids[0], clock_name) if clock_name in shoot.states[ids[0]]["frames"] else None
        if len(faces) > 1 and like and all(f[0].shape == like[0].shape for f in faces):
            differs = np.zeros(like[0].shape[:2], bool)
            for black, white in faces[1:]:
                differs |= (np.abs(black - faces[0][0]).max(axis=2) > 1) | (np.abs(white - faces[0][1]).max(axis=2) > 1)
            rows, cols = np.flatnonzero(differs.any(axis=1)), np.flatnonzero(differs.any(axis=0))
            if len(rows):
                clock_part = (int(max(0, cols[0] - 2)), int(max(0, rows[0] - 2)),
                              int(min(differs.shape[1], cols[-1] + 3)), int(min(differs.shape[0], rows[-1] + 3)))
        if not clock_part:
            clock_steps = []

    faces_at = {}
    def window(i, name, n):
        """One window of a step as it is cut out; the clock's window with the time of picture n."""
        cut = sprite(shoot, taken_from[(i, name)], name)
        if name != clock_name or not clock_steps:
            return cut
        second = clock_steps[int(n * tick / 1000.0) % len(clock_steps)]
        if (i, second) not in faces_at:
            if len(faces_at) > 4:
                faces_at.pop(next(iter(faces_at)))
            x0, y0, x1, y1 = clock_part
            black, white = cut[0].copy(), cut[1].copy()
            black[y0:y1, x0:x1], white[y0:y1, x0:x1] = sprite(shoot, second, name)[0][y0:y1, x0:x1], sprite(shoot, second, name)[1][y0:y1, x0:x1]
            faces_at[(i, second)] = (black, white)
        return faces_at[(i, second)]

    def moment(n):
        """What tells one picture's windows from another's of the same step: the second it shows."""
        return int(n * tick / 1000.0) % len(clock_steps) if clock_steps else 0

    def backdrop(picture):
        """The photo, or one picture of the film, as the GIF shows it: all of it, or the part `cut` names, at the photo's size."""
        if not cut:
            return picture
        return resize(picture[cut[1]:cut[3], cut[0]:cut[2]], (picture.shape[1], picture.shape[0]))

    back = backdrop(world)
    stills = {}
    def still(i, n=0):
        if (i, moment(n)) not in stills:
            if spots:
                picture = back.copy()
                for name in shoot.states[i]["frames"]:
                    place(picture, window(i, name, n), spots[name][0], spots[name][1])
                picture = picture[area[1]:area[3], area[0]:area[2]]
            else:
                picture = canvas_of(shoot, i, world, area, focus)
            stills[(i, moment(n))] = resize(picture, (out_width, out_height))
        return stills[(i, moment(n))]

    def target_of(state, fallback):
        """Where the tip of the pointer is for a step, in the GIF's pixels."""
        at = state.get("at")
        if not at:
            return fallback
        x0, y0, x1, y1 = shoot.rect(at)
        x, y = (x0 + x1) * 0.5, y0 + (y1 - y0) * 0.55
        if spots:                                  # it moves with the window it is in
            inside = [n for n, r in home.items() if r[0] <= x <= r[2] and r[1] <= y <= r[3]]
            if not inside:
                return fallback
            x, y = x - home[inside[0]][0] + spots[inside[0]][0], y - home[inside[0]][1] + spots[inside[0]][1]
        return ((x - area[0]) * factor, (y - area[1]) * factor)

    frame_ms = float(tick) if tick else 1000.0 / fps
    frames = []                                    # [picture id, pointer position, ring 0..1 or None, ms, a rest?]
    position = (out_width * 0.62, out_height * 0.80)
    current = ids[0]
    frames.append([current, position, None, shoot.states[current].get("hold", 800), True])
    for i in ids[1:]:
        state = shoot.states[i]
        target = target_of(state, position)
        distance = ((target[0] - position[0]) ** 2 + (target[1] - position[1]) ** 2) ** 0.5
        if distance > 3:
            # the pointer covers about 690 pixels a second and is never longer than 0.72 s on its way
            steps = max(2, min(int(round(720.0 / frame_ms)), int(round(distance / (0.6875 * frame_ms)))))
            for s in range(1, steps + 1):
                t = s / float(steps)
                t = t * t * (3 - 2 * t)             # ease in and out
                frames.append([current, (position[0] + (target[0] - position[0]) * t,
                                         position[1] + (target[1] - position[1]) * t), None, frame_ms, False])
            position = target
        if state.get("click"):
            frames.append([current, position, 0.35, frame_ms, False])
            frames.append([i, position, 0.8, frame_ms, False])
        current = i
        frames.append([current, position, None, state.get("hold", 800), True])
    frames[-1][3] = shoot.states[every[-1]].get("hold", frames[-1][3])      # it ends on the sequence's last, long rest
    if seconds and tick:
        # so many pictures in all; the rests share those the pointer's travels leave, each in
        # proportion to its length and none with less than one
        rests = [f for f in frames if f[4]]
        free = max(len(rests), int(round(seconds * 1000.0 / tick)) - (len(frames) - len(rests)))
        share = [f[3] * free / sum(f[3] for f in rests) for f in rests]
        counts = [max(1, int(s)) for s in share]
        order = sorted(range(len(rests)), key=lambda n: share[n] - int(share[n]), reverse=True)
        n = 0
        while sum(counts) != free and n < 10 * len(rests):
            pick = order[n % len(rests)]
            if sum(counts) < free:
                counts[pick] += 1
            elif counts[pick] > 1:
                counts[pick] -= 1
            n += 1
        for f, c in zip(rests, counts):
            f[3] = c * float(tick)
    elif seconds:
        moving = sum(f[3] for f in frames if not f[4])
        resting = sum(f[3] for f in frames if f[4])
        k = max(0.3, min(2.0, (seconds * 1000.0 - moving) / resting))
        for f in frames:
            if f[4]:
                f[3] = max(60.0, round(f[3] * k / 10.0) * 10.0)             # a GIF counts in hundredths of a second
    if tick:                                       # a rest becomes as many pictures as it is long
        frames = [[i, pos, ring, float(tick), rest] for i, pos, ring, ms, rest in frames for _ in range(max(1, int(round(ms / tick))))]

    whole_stills = {}
    def with_film(i, n):
        """The step with the film's picture for this moment in its place in the photo."""
        piece = np.array(film["frames"][int(round(n * tick / 1000.0 * film["fps"])) % len(film["frames"])], dtype=np.float32)
        if film.get("whole"):                       # the film is the whole background: the windows go straight onto its picture
            piece = backdrop(piece)
            for name in shoot.states[i]["frames"]:
                place(piece, window(i, name, n), spots[name][0], spots[name][1])
            return resize(piece[area[1]:area[3], area[0]:area[2]], (out_width, out_height))
        if (i, moment(n)) not in whole_stills:
            if len(whole_stills) > 1:
                whole_stills.pop(next(iter(whole_stills)))
            picture = world.copy()
            for name in shoot.states[i]["frames"]:
                place(picture, window(i, name, n), spots[name][0], spots[name][1])
            whole_stills[(i, moment(n))] = picture
        picture = whole_stills[(i, moment(n))].copy()
        x0, y0, x1, y1 = film["box"]
        for name in shoot.states[i]["frames"]:      # a window that reaches into the film lies over it
            black, white = window(i, name, n)
            sx, sy = spots[name]
            ix0, iy0, ix1, iy1 = max(x0, sx), max(y0, sy), min(x1, sx + black.shape[1]), min(y1, sy + black.shape[0])
            if ix1 > ix0 and iy1 > iy0:
                piece[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0] = lay_over(
                    piece[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0],
                    black[iy0 - sy:iy1 - sy, ix0 - sx:ix1 - sx], white[iy0 - sy:iy1 - sy, ix0 - sx:ix1 - sx])
        picture[y0:y1, x0:x1] += (piece - picture[y0:y1, x0:x1]) * film["fade"]
        return resize(picture[area[1]:area[3], area[0]:area[2]], (out_width, out_height))

    work = out_path + "_frames"
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    listing, images = [], []
    shown = None
    for n, (i, pos, ring, ms, _) in enumerate(frames):
        picture = with_film(i, n) if film else still(i, n).copy()
        if film and film.get("whole"):
            # A filmed picture flickers by a level or two where nothing moves. Such pixels stay
            # as they were in the picture before, and so cost nothing in the file.
            if shown is not None:
                same = np.abs(picture - shown).max(axis=2) < 6
                picture[same] = shown[same]
            shown = picture.copy()
        if ring is not None:
            draw_ring(picture, pos, ring)
        place(picture, pointer, pos[0] - 3, pos[1] - 3)     # the tip of the pointer is its top left
        name = os.path.join(work, "f%04d.png" % n)
        img = to_image(picture)
        img.save(name)
        images.append((img, ms))
        listing.append("file '%s'\nduration %.3f" % (name.replace("\\", "/"), ms / 1000.0))
    listing.append("file '%s'" % os.path.join(work, "f%04d.png" % (len(frames) - 1)).replace("\\", "/"))
    seconds = sum(ms for _, ms in images) / 1000.0

    made = None
    if shutil.which("ffmpeg"):
        concat = os.path.join(work, "frames.txt")
        with open(concat, "w") as f:
            f.write("\n".join(listing) + "\n")
        palette = os.path.join(work, "palette.png")
        if tick:
            # every picture is as long as the next. The dots that stand in for missing colours are
            # laid by place, not by what came before them, so what does not change in the pictures
            # does not change in the file either: only the film and the pointer cost anything.
            source = ["-framerate", "1000/%d" % tick, "-i", os.path.join(work, "f%04d.png")]
            how = "paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle"
        else:
            # each picture keeps its own length (a rest is one long frame), which keeps the file small
            source = ["-f", "concat", "-safe", "0", "-i", concat]
            how = "paletteuse=dither=sierra2_4a:diff_mode=rectangle"
        a = subprocess.run(["ffmpeg", "-v", "error", "-y"] + source + ["-vf", "palettegen=max_colors=%d:stats_mode=full" % colors, palette],
                           capture_output=True, text=True)
        b = subprocess.run(["ffmpeg", "-v", "error", "-y"] + source + ["-i", palette, "-lavfi", "[0:v][1:v] " + how,
                            "-fps_mode", "passthrough" if tick else "vfr", "-loop", "0", out_path], capture_output=True, text=True)
        if a.returncode == 0 and b.returncode == 0 and os.path.isfile(out_path):
            made = "ffmpeg"
        else:
            print("ffmpeg could not write the GIF (%s %s); Pillow writes it instead." % (a.stderr.strip(), b.stderr.strip()))
    if not made:
        mosaic = Image.new("RGB", (out_width, out_height * min(4, len(images))))
        for n, (img, _) in enumerate(images[::max(1, len(images) // 4)][:4]):
            mosaic.paste(img, (0, n * out_height))
        pal = mosaic.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        quantized = [img.quantize(palette=pal, dither=Image.Dither.NONE) for img, _ in images]
        quantized[0].save(out_path, save_all=True, append_images=quantized[1:],
                          duration=[int(ms) for _, ms in images], loop=0, optimize=True)
        made = "Pillow"
    shutil.rmtree(work, ignore_errors=True)
    return {"path": out_path, "frames": len(frames), "seconds": seconds, "by": made, "film": bool(film),
            "clock": ([spots[clock_name][0] + clock_part[0], spots[clock_name][1] + clock_part[1],
                       spots[clock_name][0] + clock_part[2], spots[clock_name][1] + clock_part[3]] if clock_steps else None),
            "bytes": os.path.getsize(out_path), "size": (out_width, out_height)}


def draw_ring(picture, pos, strength):
    """A small light ring where a click lands."""
    h, w = picture.shape[:2]
    radius = 7 + 9 * strength
    yy, xx = np.mgrid[max(0, int(pos[1] - 30)):min(h, int(pos[1] + 30)), max(0, int(pos[0] - 30)):min(w, int(pos[0] + 30))]
    d = np.sqrt((xx - pos[0]) ** 2 + (yy - pos[1]) ** 2)
    alpha = np.clip(1.6 - np.abs(d - radius), 0, 1) * (1.0 - strength * 0.6) * 0.9
    region = picture[yy.min():yy.max() + 1, xx.min():xx.max() + 1]
    region += (255.0 - region) * alpha[:, :, None]


# ---------------------------------------------------------------- collect and build

def collect(game, saved_path=None, shots_dir=None, keep_originals=False):
    saved_path = saved_path or game.saved_file()
    manifest = read_manifest(saved_path)
    if not manifest:
        sys.exit("No saved shoot in %s. Run /tppshoot in the game and click 'Save the shoot' at the end." % saved_path)
    print("Shoot of %s: %s, %d screenshots noted, %d steps." % (
        manifest.get("startedText"), manifest.get("status"), len(manifest["shots"]), len(manifest["states"])))
    if manifest.get("problem"):
        print("  it ended with: %s" % manifest["problem"])
    for line in manifest.get("log", []):
        print("  note from the game: " + line)
    missing, left_behind = find_shots(manifest, shots_dir or game.shots)
    run = os.path.join(MEDIA, "shoot-" + time.strftime("%Y%m%d-%H%M%S", time.localtime(manifest["started"])))
    raw = os.path.join(run, "raw")
    os.makedirs(raw, exist_ok=True)
    here = {os.path.splitext(name)[0]: name for name in os.listdir(raw)}      # collected before
    moved = 0
    for shot in manifest["shots"]:
        base = "%03d_%s_%s" % (shot["i"], shot["state"], shot["backdrop"])
        if base in here:
            shot["local"] = here[base]
        elif shot.get("file"):
            # the shoot's own screenshots leave the game's Screenshots folder, which is full of the player's own
            shot["local"] = bring(shot["file"], os.path.join(raw, base), keep_originals)
            moved += 1
        shot.pop("file", None)
    missing = [s for s in missing if not s.get("local")]
    if missing:
        print("  %d screenshot(s) have no file: %s" % (len(missing), ", ".join("%s/%s" % (s["state"], s["backdrop"]) for s in missing[:8])))
    with open(os.path.join(run, "shoot.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)
    print("  %d screenshot(s) %s to %s" % (moved, "copied" if keep_originals else "moved", raw))
    for note in sorted(glob.glob(os.path.join(MEDIA, "_film", "film-*.json"))):
        info = json.load(open(note, encoding="utf-8"))
        if manifest["started"] - 3 <= info["started"] <= manifest.get("finished", manifest["started"]) + 3:
            shutil.move(note[:-5] + ".mkv", os.path.join(run, "film.mkv"))          # filmed while this shoot ran
            shutil.move(note, os.path.join(run, "film.json"))
            print("  the film of the character (%.1f s) moved to %s" % (info["seconds"], run))
        elif info["started"] < manifest["started"] - 3:
            for old in (note[:-5] + ".mkv", note):                                  # of a shoot that was stopped before this one
                if os.path.isfile(old):
                    os.remove(old)
            print("  the film of an earlier shoot that was stopped (%s) was deleted" % os.path.basename(note)[:-5])
    if left_behind:
        aside = os.path.join(run, "earlier")
        os.makedirs(aside, exist_ok=True)
        for path in left_behind:
            (shutil.copy2 if keep_originals else shutil.move)(path, os.path.join(aside, os.path.basename(path)))
        print("  %d screenshot(s) that earlier shoots left behind %s to %s" % (
            len(left_behind), "copied" if keep_originals else "moved", aside))
    return run


def latest_run():
    runs = sorted(glob.glob(os.path.join(MEDIA, "shoot-*")))
    return runs[-1] if runs else None


def kept_files():
    folder = os.path.join(MEDIA, "world")
    return os.path.join(folder, "kept.png"), os.path.join(folder, "kept.json")


def keep_world(run, zoom=None):
    """Makes one photo of this run the standing background of every later build."""
    need_imaging()
    manifest = json.load(open(os.path.join(run, "shoot.json"), encoding="utf-8"))
    shot = Shoot(manifest, os.path.join(run, "raw")).world_shot(zoom)
    if not shot:
        sys.exit("That run has no photo of the game world.")
    picture, note = kept_files()
    os.makedirs(os.path.dirname(picture), exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    for path in (picture, note):                    # a photo kept before is put aside, not written over
        if os.path.isfile(path):
            name, ext = os.path.splitext(path)
            os.replace(path, "%s-until-%s%s" % (name, stamp, ext))
    with Image.open(os.path.join(run, "raw", shot["local"])) as img:
        img.convert("RGB").save(picture)
    folder = os.path.dirname(picture)
    for name in ("film.mkv", "film.json"):          # the film of the character belongs to its photo
        kept = os.path.join(folder, name)
        if os.path.isfile(kept):
            os.replace(kept, os.path.join(folder, "film-until-%s%s" % (stamp, os.path.splitext(name)[1])))
        if os.path.isfile(os.path.join(run, name)) and abs((shot.get("zoom") or 0) - ((manifest.get("camera") or {}).get("use") or 0)) <= 0.1:
            shutil.copy2(os.path.join(run, name), kept)
    with open(note, "w", encoding="utf-8") as f:
        json.dump({"run": os.path.basename(run), "taken": manifest.get("startedText"), "zoom": shot.get("zoom"),
                   "where": manifest.get("where"), "camera": manifest.get("camera")}, f, indent=1)
    print("Kept as the standing background: the photo of %s at camera distance %s" % (manifest.get("startedText"), shot.get("zoom")))
    print("  " + picture)
    return picture


def choices_sheet(shoot, used, path):
    """Every photo of the world a shoot took, side by side with its camera distance, to choose from."""
    tiles = [(s, "distance %.1f%s" % (s.get("zoom") or 0, "   (used)" if s is used else "")) for s in shoot.worlds()]
    tiles += [(s, "from behind, before the turn") for s in shoot.m["shots"]
              if s["state"] == "world" and s["backdrop"] == "behind" and s.get("local")]
    cell_w, cols, label_h = 640, 3, 26
    rows = (len(tiles) + cols - 1) // cols
    shoot.any_image()
    cell_h = int(cell_w * shoot.size[1] / float(shoot.size[0]))
    sheet = Image.new("RGB", (cell_w * cols, (cell_h + label_h) * rows), (30, 30, 30))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arial.ttf", 18)
    except OSError:
        font = ImageFont.load_default()
    for n, (shot, label) in enumerate(tiles):
        x, y = (n % cols) * cell_w, (n // cols) * (cell_h + label_h)
        with Image.open(os.path.join(shoot.raw, shot["local"])) as img:
            sheet.paste(img.convert("RGB").resize((cell_w, cell_h), Image.LANCZOS), (x, y + label_h))
        draw.text((x + 6, y + 3), "%s  %s" % (chr(65 + n), label), fill=(240, 240, 240), font=font)
    sheet.save(path, quality=90)
    return path


def build(run, out_width=960, fresh=False):
    need_imaging()
    manifest = json.load(open(os.path.join(run, "shoot.json"), encoding="utf-8"))
    shoot = Shoot(manifest, os.path.join(run, "raw"))
    out = os.path.join(run, "out")
    os.makedirs(out, exist_ok=True)
    report = {"run": run, "pictures": [], "gifs": [], "notes": []}

    # the background: the photo that is kept for all shoots, or else this shoot's own
    own = shoot.world_shot()
    kept_picture, kept_note = kept_files()
    if shoot.any_image() is None:
        sys.exit("The run has no screenshots.")
    if os.path.isfile(kept_picture) and not fresh:
        with Image.open(kept_picture) as img:
            world = np.asarray(img.convert("RGB"), dtype=np.float32)
        if (world.shape[1], world.shape[0]) != tuple(shoot.size):
            world = world_crop(world, shoot.size[0], shoot.size[1])
        note = json.load(open(kept_note, encoding="utf-8")) if os.path.isfile(kept_note) else {}
        report["world"] = {"kept": True, "from": note.get("run"), "zoom": note.get("zoom")}
        film_folder = os.path.dirname(kept_picture)
        look = (note.get("camera") or {}).get("look")
        print("Background: the kept photo (taken %s, camera distance %s)" % (note.get("taken"), note.get("zoom")))
    elif own:
        world = shoot.image(own["local"])
        report["world"] = {"kept": False, "zoom": own.get("zoom"), "file": own["local"]}
        film_folder = run
        look = (manifest.get("camera") or {}).get("look")
        print("Background: this shoot's own photo%s" % (" at camera distance %.2f" % own["zoom"] if own.get("zoom") is not None else ""))
    else:
        sys.exit("The shoot has no photo of the game world, and none is kept.")
    report["screenshot_size"] = list(shoot.size)
    if len(shoot.worlds()) > 1:
        report["world_choices"] = choices_sheet(shoot, None if report["world"]["kept"] else own, os.path.join(out, "_world-choices.jpg"))
        print("photos to choose from: " + report["world_choices"])
    camera = manifest.get("camera") or {}
    if not report["world"]["kept"]:
        if not manifest.get("uiHidden", True):
            report["notes"].append("The game's UI could not be hidden for the world photo; it shows the UI.")
        for shot in shoot.worlds():
            if shot.get("want") is not None and shot.get("zoom") is not None and abs(shot["zoom"] - shot["want"]) > 0.1:
                report["notes"].append("The camera did not reach distance %s for a photo of the world; it was at %.2f." % (shot["want"], shot["zoom"]))
        if camera.get("view") == 2 and camera.get("viewZoom") is not None and abs(camera["viewZoom"] - 5.55) > 0.1:
            report["notes"].append("The game's second camera view put the camera at distance %.2f, not at the 5.55 it has when "
                                   "nobody has changed it; the photo may be framed differently." % camera["viewZoom"])
    if any(s.get("local", "").lower().endswith((".jpg", ".jpeg")) for s in manifest["shots"] if s["backdrop"] != "untilted"):
        report["notes"].append("The game wrote JPEG screenshots, not the lossless format it was asked for; fine detail is a little noisy.")
    untilted = [s for s in manifest["shots"] if s["state"] == "world" and s["backdrop"] == "untilted" and s.get("local")]
    if untilted and own and not report["world"]["kept"]:
        # Did the camera tilt at all, and roughly as far as asked? What is far away sinks in the
        # picture when the camera sinks toward level: by the difference of the two tilts'
        # tangents, times the picture's focal length (1102 pixels at 1080 pixels of height, which
        # is a field of view of 90 degrees from corner to corner). Only the middle of the width
        # is looked at, where the scenery behind the character is far away: the camera also moves
        # down as it tilts, so what is near sinks less, and with trees and banners at the sides
        # the whole width read 5.8 degrees on 14 December 2026 where the camera was at about 4.
        # It stays a rough reading, good to a degree or so.
        before = np.asarray(Image.open(os.path.join(run, "raw", untilted[0]["local"])).convert("L"), dtype=np.float32)
        after = np.asarray(to_image(world).convert("L"), dtype=np.float32)
        h, w = after.shape[:2]
        top, low, left, right = int(0.04 * h), int(0.26 * h), w // 3, 2 * w // 3
        best = None
        for sink in range(-int(0.12 * h), int(0.30 * h)):
            if top + sink < 0:
                continue
            gap = float(np.abs(before[top:low:2, left:right:2] - after[top + sink:low + sink:2, left:right:2]).mean())
            if best is None or gap < best[0]:
                best = (gap, sink)
        focal = 1102.0 * h / 1080.0
        was = float(camera.get("viewTilt", 10))
        now = float(np.degrees(np.arctan(np.tan(np.radians(was)) - best[1] / focal)))
        report["tilt"] = {"wanted": camera.get("tilt"), "measured": now, "sank": best[1], "from": was}
        print("The camera's tilt, roughly: the scenery in the middle sank by %d pixels, which makes about %.1f degrees down (asked for: %s; the view's own: %s)"
              % (best[1], now, camera.get("tilt"), was))
    exact = check_exactness(shoot)
    report["exactness"] = exact
    if exact:
        print("Exactness check (grey predicted from black and white): mean error %.2f of 255 on the windows, max %.0f"
              % (exact["mean_error_on_windows"], exact["max_error"]))
        display = manifest.get("display") or {}
        bent = ["%s %s" % (name, display[name]) for name, usual in (("Contrast", 50), ("Brightness", 50), ("Gamma", 1))
                if display.get(name) is not None and abs(float(display[name]) - usual) > 1e-6]
        if bent and exact["mean_error_on_windows"] > 0.75:
            print("  (the game's display settings bend its colours a little, which is what that error is: %s)" % ", ".join(bent))
    report["strays"] = find_strays(shoot)
    steps = sum(1 for i in shoot.order if shoot.pair(i))
    for stray in report["strays"][:6]:
        report["notes"].append("Something that is not the addon's own was on the screen in %d of the %d steps, at x %d, y %d "
                               "(%d x %d pixels). It is in the pictures made from those steps." % (
                                   len(stray["steps"]), steps, stray["x"], stray["y"], stray["w"], stray["h"]))
    save_picture(world, os.path.join(out, "world"))

    def picture(name, state_id, focus=(0.5, 0.35)):
        if state_id in shoot.states and shoot.pair(state_id):
            path = save_picture(canvas_of(shoot, state_id, world, None, focus), os.path.join(out, name))
            report["pictures"].append(path)
            print("picture: " + path)
        else:
            report["notes"].append("no step %s for picture %s" % (state_id, name))

    # What goes on the project page, in a folder of its own: four pictures of one scene, the whole
    # photo with the windows around the character (see overview_spots), as the page has shown it
    # since March 2026. 1: the three windows it has always shown. 2: History with the CSV export.
    # 3: all four windows. 4: the calendar with a run of days picked, where History stands otherwise.
    last_demo = [i for i in shoot.order if shoot.states[i]["seq"] == "demo" and i.startswith("d08") and shoot.pair(i)]
    spots = None
    page = os.path.join(out, "for-the-page")
    shutil.rmtree(page, ignore_errors=True)
    report["page"] = []
    if last_demo:
        os.makedirs(page)
        sid = last_demo[-1]
        spots = overview_spots(shoot, sid, world.shape[1], world.shape[0])
        picked = [i for i in shoot.order if shoot.states[i]["seq"] == "demo" and i.startswith(("d04", "d05")) and shoot.pair(i)]

        def scene(name, parts):
            canvas = world.copy()
            for step, window, spot in parts:
                cut = sprite(shoot, step, window) if step in shoot.states else None
                if cut is None:
                    report["notes"].append("The page's picture %s was not made: step %s has no %s window." % (name, step, window))
                    return
                place(canvas, cut, spot[0], spot[1])
            made = save_picture(canvas, os.path.join(page, name))
            report["page"].append(made)
            print("for the page: " + made)

        scene("1-windows", [(sid, name, spots[name]) for name in ("Main", "Stats", "History") if name in spots])
        box = sprite(shoot, "v01", "CSV") if "v01" in shoot.states else None
        if box and "History" in spots:                # the export box lies across the bottom, under the character's feet
            scene("2-csv-export", [(sid, "Main", spots["Main"]), ("v01", "History", spots["History"]),
                                   ("v01", "CSV", ((world.shape[1] - box[0].shape[1]) / 2.0, world.shape[0] - box[0].shape[0] - 4))])
        scene("3-all-windows", [(sid, name, spots[name]) for name in spots])
        if picked and "History" in spots:
            scene("4-calendar", [(picked[-1], "Main", spots["Main"]), (picked[-1], "Stats", spots["Stats"]),
                                 (picked[-1], "Calendar", spots["History"])])

    picture("calendar", "c03")
    picture("calendar-month", "c01")
    picture("recovered-day", "r03")
    picture("recovered-explained", "r06")
    picture("edit-history", "e02")
    picture("csv-export", "v01")

    # The demo has the format of the project page's first GIF (March 2026): 960 x 540, 80 pictures
    # of 120 ms (9.6 s), the windows at half the size they have on the screen. It plays in the
    # overview's arrangement and leaves out the month arrows and the last two scrolls of History.
    # Behind the windows it shows a part of the screen, enlarged, as that GIF did (DEMO_SHOWS).
    # The scene moves in it if it was filmed. The recovered-day one is a close-up of History.
    film, said = read_film(film_folder, world, shoot.size, DEMO_SECONDS)
    if said:
        report["notes"].append(said)
    if film:
        report["film"] = {"seconds": film["seconds"], "box": list(film["box"]), "seam": film["seam"], "filmed": film["filmed"],
                          "away": film["away"], "passed": film["passed"], "whole": bool(film.get("whole"))}
        if film.get("whole"):
            print("The whole scene moves: %.1f s out of %.1f s of film of the photo's view%s (the film is %.1f of 255 away from the photo)" % (
                film["seconds"], film["filmed"], "" if film["seam"] is None else ", played in a loop whose ends differ by %.1f" % film["seam"], film["away"]))
        else:
            print("The character moves: a loop of %.1f s out of %.1f s of film%s, in the %d x %d pixels at %d, %d (the film is %.1f of 255 "
                  "away from the photo where nothing moves; its ends differ by %.1f)" % (
                      film["seconds"], film["filmed"], " (the rest had somebody else in it)" if film["passed"] else "",
                      film["box"][2] - film["box"][0], film["box"][3] - film["box"][1], film["box"][0], film["box"][1], film["away"], film["seam"]))
    running = [i for i in shoot.order if shoot.states[i]["seq"] == "clock" and shoot.pair(i)]      # the main window, second by second
    # behind its windows the demo shows the part of the screen that suits the look of its background
    look = look or BEFORE_LOOKS
    cut = demo_cut(look, shoot.size)
    if look not in DEMO_SHOWS:
        report["notes"].append("The look \"%s\" has no entry in DEMO_SHOWS: the demo GIF shows the whole screen behind its windows." % look)
    elif film and not film.get("whole"):
        cut = None
        report["notes"].append("The film covers only a piece of the screen (a shoot of 13 December 2026), so the demo GIF shows the whole screen behind its windows.")
    report["demo_shows"] = {"look": look, "part": list(cut) if cut else None}
    if cut:
        print("The demo GIF, look \"%s\": behind its windows the part of the screen from %d, %d to %d, %d, enlarged %.2f times" % (
            look, cut[0], cut[1], cut[2], cut[3], shoot.size[0] / float(cut[2] - cut[0])))
    for name, seq_name, how in (
            ("demo", "demo", dict(spots=spots, leave_out=DEMO_LEAVES_OUT, carry=("Calendar",), seconds=DEMO_SECONDS,
                                  tick=DEMO_TICK, whole=True, film=film, clock=("Main", running), cut=cut)),
            ("recovered-day", "recovered", {})):
        made = build_gif(shoot, seq_name, world, os.path.join(out, name + ".gif"), out_width=out_width, **how)
        if made:
            report["gifs"].append(made)
            print("gif: %s  %dx%d, %.1f s, %d frames, %.2f MB (%s)%s%s" % (
                made["path"], made["size"][0], made["size"][1], made["seconds"], made["frames"], made["bytes"] / 1048576.0, made["by"],
                ", the scene moves" if made.get("film") else "", ", the time runs" if made.get("clock") else ""))
        else:
            report["notes"].append("no steps for the %s GIF" % seq_name)
    if film and film.get("file"):                   # the film's pictures at full size were laid out in a file for the GIF
        film["frames"]._mmap.close()
        del film["frames"]
        os.remove(film["file"])
    if report["page"]:
        if os.path.isfile(os.path.join(out, "demo.gif")):
            shutil.copy2(os.path.join(out, "demo.gif"), os.path.join(page, "demo.gif"))
        made = {os.path.splitext(os.path.basename(p))[0]: os.path.basename(p) for p in report["page"]}
        with open(os.path.join(page, "captions.txt"), "w", encoding="utf-8") as f:
            f.write("Gallery pictures for the project page, in this order. Title and description are the same line.\n\n")
            for name, line in PAGE_CAPTIONS:
                if name in made:
                    f.write("%s\n    %s\n\n" % (made[name], line))
            f.write("demo.gif\n    goes into the description (host it first, e.g. as a GitHub issue attachment), not into the gallery\n")

    # every step over mid grey, small, to look the whole shoot over at once
    sheet_ids = [i for i in shoot.order if shoot.pair(i)]
    if sheet_ids:
        cell_w, cols = 480, 4
        rows = (len(sheet_ids) + cols - 1) // cols
        cell_h = int(cell_w * shoot.size[1] / float(shoot.size[0]))
        sheet = Image.new("RGB", (cell_w * cols, (cell_h + 18) * rows), (30, 30, 30))
        draw = ImageDraw.Draw(sheet)
        for n, i in enumerate(sheet_ids):
            black, white = shoot.pair(i)
            small = to_image(lay_over(np.float32(96), black, white)).resize((cell_w, cell_h), Image.BILINEAR)
            x, y = (n % cols) * cell_w, (n // cols) * (cell_h + 18)
            sheet.paste(small, (x, y + 18))
            draw.text((x + 4, y + 3), "%s (%s)" % (i, shoot.states[i]["seq"]), fill=(230, 230, 230))
        sheet.save(os.path.join(out, "_all-steps.jpg"), quality=85)
    with open(os.path.join(out, "_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=1)
    for note in report["notes"]:
        print("note: " + note)
    print("Everything is in " + out)
    return report


def new_shots(game, known):
    """The lossless screenshots that have appeared in the game's folder (only a shoot makes those)."""
    try:
        now = {e.name for e in os.scandir(game.shots) if e.name.lower().endswith(".tga")}
    except OSError:
        return set()
    new = now - known
    known |= new
    return new


def photo_of_the_world(path, size):
    """Is this lossless screenshot a photo of the game world? Such a file is larger than the
    screen's bare pixels (1.26 times, measured), while the windows over a plain backdrop pack down
    to under a tenth. The file is looked at once the game has finished writing it."""
    last = -1
    for _ in range(40):
        try:
            now = os.path.getsize(path)
        except OSError:
            now = -1
        if now == last and now > 0:
            break
        last = now
        time.sleep(0.02)
    return last >= 0.6 * size[0] * size[1] * 3


def sheet_of(gif, pictures=12, across=4):
    """A GIF's frames, evenly spread over its length, in one picture beside it: for looking at what
    moves in it (a model reading this cannot watch a GIF play). Returns the picture's path."""
    need_imaging()
    with Image.open(gif) as img:
        frames, times, at = [], [], 0
        for k in range(img.n_frames):
            img.seek(k)
            times.append(at)
            at += img.info.get("duration", 0)
            frames.append(img.convert("RGB"))
    wanted = [at * (k + 0.5) / pictures for k in range(pictures)]
    chosen = sorted({max(n for n, t in enumerate(times) if t <= w) for w in wanted})
    width = 640
    height = int(width * frames[0].height / float(frames[0].width))
    rows = (len(chosen) + across - 1) // across
    sheet = Image.new("RGB", (width * across, (height + 18) * rows), (20, 20, 20))
    draw = ImageDraw.Draw(sheet)
    for n, k in enumerate(chosen):
        x, y = (n % across) * width, (n // across) * (height + 18)
        sheet.paste(frames[k].resize((width, height), Image.LANCZOS), (x, y + 18))
        draw.text((x + 4, y + 3), "frame %d of %d, at %.1f s" % (k, len(frames), times[k] / 1000.0), fill=(235, 235, 235))
    out = os.path.splitext(gif)[0] + "-sheet.jpg"
    sheet.save(out, quality=88)
    print("%s: %d frames, %.1f s, %d x %d, %.2f MB; laid out in %s" % (
        os.path.basename(gif), len(frames), at / 1000.0, frames[0].width, frames[0].height, os.path.getsize(gif) / 1048576.0, out))
    return out


def wait_for_shoot(game, timeout, film=False):
    since = installed_at(game)
    deadline = time.time() + timeout
    last = None
    known, latest = set(), 0.0
    new_shots(game, known)
    size = screen_size(game)
    if film:
        print("Waiting. The game's window is filmed for %.0f s when a shoot takes its photo of the world." % FILM_SECONDS, flush=True)
    while time.time() < deadline:
        if film:
            # A shoot takes its photo of the world and then holds that view: that is when the
            # film is made. A shoot that was stopped and started again is filmed again.
            for name in sorted(new_shots(game, known)):
                if time.time() - latest > 8 and photo_of_the_world(os.path.join(game.shots, name), size):
                    latest = time.time()
                    note = record_film(game)
                    if note:
                        print("Filmed the game: %.1f s, starting %.1f s after the photo was seen." % (note["seconds"], note["took"] - note["seconds"]), flush=True)
        saved = game.saved_file()
        if saved and os.path.getmtime(saved) != last:
            last = os.path.getmtime(saved)
            manifest = read_manifest(saved)
            if manifest and os.path.isfile(os.path.join(MEDIA, "shoot-" + time.strftime(
                    "%Y%m%d-%H%M%S", time.localtime(manifest.get("started", 0))), "shoot.json")):
                manifest = None                     # that shoot has been collected already: it is not the one waited for
            if manifest and manifest.get("started", 0) >= since - 5 and manifest.get("status") == "complete":
                print("A finished shoot is saved: %s, %d screenshots." % (manifest.get("startedText"), len(manifest["shots"])))
                return 0
            if manifest and manifest.get("started", 0) >= since - 5:
                print("A shoot was saved but it did not finish: %s (%s)." % (manifest.get("status"), manifest.get("problem")))
                return 2
        time.sleep(0.04 if film else 3)
    print("No finished shoot was saved within the time given.")
    return 1


def status(game):
    text = open(game.toc, "rb").read().decode("utf-8") if os.path.isfile(game.toc) else ""
    print("game folder: " + game.addon)
    print("helper lines in the TOC: %s; Shoot.lua present: %s; game running: %s" % (
        TOC_MARK in text, os.path.isfile(game.helper), game.running()))
    saved = game.saved_file()
    manifest = read_manifest(saved)
    if manifest:
        print("saved shoot: %s, %s, %d screenshots, %d steps" % (
            manifest.get("startedText"), manifest.get("status"), len(manifest["shots"]), len(manifest["states"])))
    else:
        print("saved shoot: none in " + str(saved))
    print("latest collected run: " + str(latest_run()))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("command", choices=["install", "uninstall", "status", "wait", "filmtest", "collect", "compose", "build", "keep", "sheet"])
    parser.add_argument("paths", nargs="*", help="sheet: the GIFs to lay out (default: those of the latest run)")
    parser.add_argument("--flavor", default="_retail_")
    parser.add_argument("--timeout", type=float, default=4 * 3600)
    parser.add_argument("--saved", help="read the shoot's notes from this file instead of the game's saved file")
    parser.add_argument("--shots", help="look for the screenshots in this folder instead of the game's")
    parser.add_argument("--run", help="a collected run to build from (default: the latest)")
    parser.add_argument("--keep", action="store_true", help="copy the screenshots instead of moving them")
    parser.add_argument("--width", type=int, default=960, help="width of the GIFs")
    parser.add_argument("--zoom", type=float, help="keep: the photo taken at this camera distance (default: the one in use)")
    parser.add_argument("--fresh", action="store_true", help="build with the run's own photo of the world, not the kept one")
    parser.add_argument("--film", action="store_true", help="wait: film the character when a shoot takes its photo of the world")
    args = parser.parse_args()
    game = Game(args.flavor)
    if args.command == "install":
        install(game)
    elif args.command == "uninstall":
        uninstall(game)
    elif args.command == "status":
        status(game)
    elif args.command == "wait":
        sys.exit(wait_for_shoot(game, args.timeout, args.film))
    elif args.command == "filmtest":
        # half a second of film, of which only the number of pictures is read before it is deleted
        note = record_film(game, 0.5, keep=False)
        print("Filming works: %d pictures of %d x %d in %.1f s." % (note["pictures"], note["box"][2], note["box"][3], note["took"])
              if note and note["pictures"] else "Filming does not work here.")
    elif args.command == "collect":
        collect(game, args.saved, args.shots, args.keep)
    elif args.command == "compose":
        build(args.run or latest_run(), args.width, args.fresh)
    elif args.command == "build":
        build(collect(game, args.saved, args.shots, args.keep), args.width, args.fresh)
    elif args.command == "keep":
        keep_world(args.run or latest_run(), args.zoom)
    elif args.command == "sheet":
        for gif in args.paths or sorted(glob.glob(os.path.join(args.run or latest_run(), "out", "*.gif"))):
            sheet_of(gif)


if __name__ == "__main__":
    main()
