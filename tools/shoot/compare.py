"""Side by side: the project page's pictures and GIF now, before, and as they were in March 2026.

    python tools/shoot/compare.py                 the latest run's set beside the March 2026 set
    python tools/shoot/compare.py --before RUN    and beside an earlier run's set (a run folder)
    python tools/shoot/compare.py --public        also fetches what the page serves now (the addresses
                                                  in published.json) and checks that it is the run's set
    python tools/shoot/compare.py --open          opens the page in the browser when it is built

It writes a page, index.html, into  <media>\\compare-<run>  and prints what it measured. The page
shows each picture in all its versions, a piece of each at full size, the GIFs playing, their
frames laid out, and a piece around the character with a pixel ruler, to read its size off. Lines
that start with "note:" say that something is not as it should be; with --public the exit code is
1 when the page does not serve the run's set.

The same comparison is also written as single pictures, side-by-side-*.jpg and one
side-by-side-demo.gif (that one needs ffmpeg), each with every version in it under its name.
They are printed as "to show:" and are what to send to somebody who is not at this computer.

What cannot be measured is written by whoever looked: a file notes.txt in the page's folder is put
on the page as "What was found" (one paragraph a line; "- " starts a list item, "## " a heading).
Build once, look, write notes.txt, build again.

The page's pictures cannot be compared byte for byte: CurseForge stores a gallery picture smaller
than it was sent (about 250 KB for one of 1.6 MB). So a picture counts as the run's when it has the
same size in pixels and differs by less than SAME_PICTURE on average. The GIF is served as it was
uploaded and must be the same file.

Needs Pillow and numpy. See README.md beside this file, "Comparing and checking".
"""
import argparse
import glob
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import webbrowser

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = "TimePlayed_Plus"
MEDIA = os.environ.get("TPP_MEDIA") or os.path.join(os.path.dirname(REPO), ADDON + "_media")
PUBLISHED = os.path.join(HERE, "published.json")     # what the page shows: written by hand after publishing
PICTURES = ("1-windows", "2-csv-export", "3-all-windows", "4-calendar")
GIF = "demo"
# The set the page had from March to December 2026, in the media folder: which file is which picture.
# (It had three pictures; the calendar did not exist yet.) Another reference folder may simply hold
# files with the page's own names, 1-windows.jpg and so on.
REFERENCE = os.path.join(MEDIA, "reference-march-2026")
MARCH = {"1-windows": "screenshot-2026-03-28-120143-jpg.jpg", "2-csv-export": "screenshot-2026-03-28-120157-jpg.jpg",
         "3-all-windows": "screenshot-2026-03-28-121239-jpg.jpg", GIF: "demo-march-2026.gif"}
SAME_PICTURE = 3.0                                   # of 255: a stored-smaller copy measured 0.4, another shoot's picture 18
MOST = 20 * 1024 * 1024                              # the largest file that is fetched
DETAIL = (0.28, 0.02, 0.72, 0.70)                    # the piece of a picture shown at full size: main window and character
AROUND = (0.36, 0.30, 0.64, 0.80)                    # the piece of a picture around the character, for the ruler
AROUND_GIF = (0.34, 0.40, 0.66, 1.0)                 # and of a GIF, where the character stands lower
MOMENTS = (0.05, 0.33, 0.60, 0.95)                   # the shares of a GIF's length whose pictures are set side by side
CALM = 10                                            # of 255: in the side-by-side GIF a pixel that changes by less keeps its value,
                                                     # which keeps the file small (the March GIF flickers all over)

try:
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit("This needs Pillow and numpy:  python -m pip install pillow numpy")


# ---------------------------------------------------------------- the sets

def latest_run():
    runs = sorted(glob.glob(os.path.join(MEDIA, "shoot-*")))
    return runs[-1] if runs else None


def set_of_run(run):
    """The files a run made for the page: picture name -> path."""
    folder = os.path.join(run, "out", "for-the-page")
    found = {name: os.path.join(folder, name + ".jpg") for name in PICTURES}
    found[GIF] = os.path.join(folder, GIF + ".gif")
    return {name: path for name, path in found.items() if os.path.isfile(path)}


def set_of_reference(folder):
    found = {}
    for name in PICTURES + (GIF,):
        for candidate in (name + (".gif" if name == GIF else ".jpg"), MARCH.get(name) or ""):
            if candidate and os.path.isfile(os.path.join(folder, candidate)):
                found[name] = os.path.join(folder, candidate)
                break
    return found


def fetch(address, path):
    if not address.lower().startswith("https://"):
        raise ValueError("not an https address")
    request = urllib.request.Request(address, headers={"User-Agent": "Mozilla/5.0 (page check)"})
    with urllib.request.urlopen(request, timeout=60) as answer:
        data = answer.read(MOST + 1)
    if len(data) > MOST:
        raise ValueError("larger than %d MB" % (MOST // 1048576))
    with open(path, "wb") as f:
        f.write(data)


def set_of_page(record, folder, notes):
    """Fetches what the page serves, by the addresses of published.json, into a folder of its own."""
    os.makedirs(folder, exist_ok=True)
    wanted = {name: (record.get("gallery") or {}).get(name + ".jpg") for name in PICTURES}
    wanted[GIF] = (record.get("gif") or {}).get("address")
    found = {}
    for name, address in wanted.items():
        if not address:
            notes.append("published.json has no address for %s." % name)
            continue
        path = os.path.join(folder, name + (".gif" if name == GIF else ".jpg"))
        try:
            fetch(address, path)
            found[name] = path
        except Exception as problem:                 # a page that is down must not stop the comparison
            notes.append("%s could not be fetched from the page: %s" % (name, problem))
    return found


# ---------------------------------------------------------------- measuring

def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def grey(path, size=(480, 270)):
    with Image.open(path) as img:
        return np.asarray(img.convert("L").resize(size, Image.LANCZOS), dtype=np.float32)


def facts(path):
    with Image.open(path) as img:
        found = {"width": img.width, "height": img.height, "bytes": os.path.getsize(path), "frames": getattr(img, "n_frames", 1)}
        if found["frames"] > 1:
            length = 0
            for k in range(found["frames"]):
                img.seek(k)
                length += img.info.get("duration", 0)
            found["ms"] = length
    return found


def words(found):
    text = "%d x %d, %s" % (found["width"], found["height"],
                             "%.2f MB" % (found["bytes"] / 1048576.0) if found["bytes"] >= 1048576 else "%d KB" % (found["bytes"] // 1024))
    if found["frames"] > 1:
        text += ", %d pictures in %.1f s" % (found["frames"], found["ms"] / 1000.0)
    return text


def frame(path, share=0.0):
    """One picture of a GIF (the one playing at that share of its length), or the picture itself."""
    with Image.open(path) as img:
        count = getattr(img, "n_frames", 1)
        if count > 1:
            img.seek(min(count - 1, int(share * count)))
        return img.convert("RGB")


def piece(picture, box):
    w, h = picture.size
    return picture.crop((int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)))


def ruled(picture, box, times=2, every=10):
    """A piece of a picture, enlarged, with the picture's own pixel rows written down its left side."""
    w, h = picture.size
    x0, y0, x1, y1 = int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)
    part = picture.crop((x0, y0, x1, y1)).resize(((x1 - x0) * times, (y1 - y0) * times), Image.NEAREST)
    margin = 44
    sheet = Image.new("RGB", (part.width + margin, part.height), (0, 0, 0))
    sheet.paste(part, (margin, 0))
    draw = ImageDraw.Draw(sheet)
    for y in range((y0 // every + 1) * every, y1, every):
        at = (y - y0) * times
        strong = y % (every * 5) == 0
        draw.line([(margin - (10 if strong else 5), at), (margin, at)], fill=(255, 221, 51))
        if strong:
            draw.line([(margin, at), (sheet.width, at)], fill=(110, 96, 20))
            draw.text((2, at - 6), str(y), fill=(255, 221, 51))
    return sheet


def sheet(path, out, pictures=8, across=4, width=480):
    """A GIF's frames, evenly spread over its length, in one picture."""
    with Image.open(path) as img:
        frames, times, at = [], [], 0
        for k in range(img.n_frames):
            img.seek(k)
            times.append(at)
            at += img.info.get("duration", 0)
            frames.append(img.convert("RGB"))
    wanted = [at * (k + 0.5) / pictures for k in range(pictures)]
    chosen = sorted({max(n for n, t in enumerate(times) if t <= w) for w in wanted})
    height = int(width * frames[0].height / float(frames[0].width))
    rows = (len(chosen) + across - 1) // across
    laid = Image.new("RGB", (width * across, (height + 18) * rows), (20, 20, 20))
    draw = ImageDraw.Draw(laid)
    for n, k in enumerate(chosen):
        x, y = (n % across) * width, (n // across) * (height + 18)
        laid.paste(frames[k].resize((width, height), Image.LANCZOS), (x, y + 18))
        draw.text((x + 4, y + 3), "picture %d of %d, at %.1f s" % (k + 1, len(frames), times[k] / 1000.0), fill=(235, 235, 235))
    laid.save(out, quality=88)


# ---------------------------------------------------------------- side by side, as plain pictures

def font(size):
    for name in ("segoeuib.ttf", "arialbd.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def when(run):
    """A run folder's name as a date: shoot-20261214-101521 -> 14 Dec 2026, 10:15."""
    found = re.search(r"(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)", os.path.basename(os.path.normpath(run)))
    if not found:
        return os.path.basename(os.path.normpath(run))
    months = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split()
    return "%d %s %s, %s:%s" % (int(found.group(3)), months[int(found.group(2)) - 1], found.group(1), found.group(4), found.group(5))


def row(pictures, titles, width=1920, gap=8, bar=40):
    """Pictures side by side, all at one width, each under its title."""
    each = (width - gap * (len(pictures) - 1)) // len(pictures)
    sized = [p.resize((each, max(1, round(each * p.height / float(p.width)))), Image.LANCZOS) for p in pictures]
    out = Image.new("RGB", (width, bar + max(p.height for p in sized)), (21, 22, 26))
    draw, letters = ImageDraw.Draw(out), font(max(12, bar * 11 // 20))
    for k, (picture, title) in enumerate(zip(sized, titles)):
        draw.text((k * (each + gap) + 8, bar // 5), title, fill=(255, 213, 74), font=letters)
        out.paste(picture, (k * (each + gap), bar))
    return out


def stacked(parts, gap=14):
    out = Image.new("RGB", (max(p.width for p in parts), sum(p.height for p in parts) + gap * (len(parts) - 1)), (21, 22, 26))
    at = 0
    for part in parts:
        out.paste(part, (0, at))
        at += part.height + gap
    return out


def beside_picture(columns, out):
    """One picture in all its versions: the whole of each, and under it the middle of each, larger."""
    pictures = [frame(path) for _, path in columns]
    stacked([row(pictures, [title for title, _ in columns]),
             row([piece(p, DETAIL) for p in pictures], ["%s: the middle, larger" % title.split(":")[0].split(" (")[0] for title, _ in columns])]
            ).save(out, quality=90)
    return out


def beside_moments(columns, out):
    """The GIFs' pictures at the same moments, one moment a row."""
    rows = []
    for share in MOMENTS:
        seconds = [facts(path)["ms"] * share / 1000.0 for _, path in columns]
        rows.append(row([frame(path, share) for _, path in columns],
                        ["%s, at %.1f s" % (title.split(":")[0].split(" (")[0], s) for (title, _), s in zip(columns, seconds)], bar=34))
    stacked(rows).save(out, quality=88)
    return out


def beside_gif(columns, out, widest=1440):
    """The GIFs playing side by side in one GIF. Needs ffmpeg; returns None without it."""
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return None
    gifs = [Image.open(path) for _, path in columns]
    count = max(g.n_frames for g in gifs)
    tick = gifs[0].info.get("duration", 120) or 120
    width = min(widest, 640 * len(gifs) + 8 * (len(gifs) - 1))
    folder, held = tempfile.mkdtemp(prefix="tpp_compare_"), None
    try:
        for k in range(count):
            pictures = []
            for g in gifs:
                g.seek(min(g.n_frames - 1, k * g.n_frames // count))
                pictures.append(g.convert("RGB"))
            now = np.asarray(row(pictures, [title.split(":")[0].split(" (")[0] for title, _ in columns], width=width, bar=30), dtype=np.int16)
            if held is not None:
                calm = np.abs(now - held).max(axis=2) < CALM
                now = np.where(calm[:, :, None], held, now)
            held = now
            Image.fromarray(now.astype(np.uint8)).save(os.path.join(folder, "%03d.png" % k))
        done = subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-framerate", "1000/%d" % tick, "-i", os.path.join(folder, "%03d.png"),
                               "-filter_complex", "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle", out],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return out if done.returncode == 0 and os.path.isfile(out) else None
    finally:
        for g in gifs:
            g.close()
        shutil.rmtree(folder, ignore_errors=True)


# ---------------------------------------------------------------- the page

STYLE = """
body { margin: 0; padding: 24px; background: #15161a; color: #e8e6e1; font: 16px/1.5 "Segoe UI", Arial, sans-serif; }
h1 { font-size: 22px; margin: 0 0 4px; }
h2 { font-size: 18px; margin: 38px 0 6px; color: #ffd54a; font-weight: 600; }
h3 { font-size: 16px; margin: 22px 0 6px; color: #b9b6ae; font-weight: 600; }
p, li { max-width: 70em; }
p.lead { margin: 0 0 14px; color: #b9b6ae; }
.grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(420px, 1fr)); gap: 16px; }
figure { margin: 0; background: #1e2026; border: 1px solid #33363f; border-radius: 6px; overflow: hidden; }
figure img { display: block; width: 100%; height: auto; }
figcaption { padding: 8px 12px 10px; }
figcaption b { display: block; color: #ffd54a; }
figcaption span { color: #cfccc4; font-size: 14px; }
figure.missing { display: flex; align-items: center; justify-content: center; min-height: 120px; color: #8d8a83; border-style: dashed; }
table { border-collapse: collapse; margin: 8px 0; }
th, td { text-align: left; padding: 4px 14px 4px 0; border-bottom: 1px solid #33363f; vertical-align: top; }
th { color: #b9b6ae; font-weight: 600; }
.bad { color: #ff8a80; }
.good { color: #9ccc65; }
.found { background: #1e2026; border: 1px solid #33363f; border-radius: 6px; padding: 6px 18px 12px; }
"""


def link(path, base):
    return urllib.parse.quote(os.path.relpath(path, base).replace("\\", "/"))


def figure(path, base, title, under, full=None):
    if not path:
        return '<figure class="missing">%s: none</figure>' % html.escape(title)
    picture = '<img src="%s" alt="%s" loading="lazy">' % (link(path, base), html.escape(title))
    if full:
        picture = '<a href="%s">%s</a>' % (link(full, base), picture)
    return '<figure>%s<figcaption><b>%s</b><span>%s</span></figcaption></figure>' % (picture, html.escape(title), html.escape(under))


def found_part(path):
    """notes.txt as HTML: a paragraph a line, "- " a list item, "## " a heading."""
    parts, listing = [], False
    for line in open(path, encoding="utf-8").read().splitlines():
        line = line.strip()
        item = line.startswith("- ")
        if listing and not item:
            parts.append("</ul>")
        if item and not listing:
            parts.append("<ul>")
        listing = item
        if item:
            parts.append("<li>%s</li>" % html.escape(line[2:]))
        elif line.startswith("## "):
            parts.append("<h3>%s</h3>" % html.escape(line[3:]))
        elif line:
            parts.append("<p>%s</p>" % html.escape(line))
    if listing:
        parts.append("</ul>")
    return "\n".join(parts)


def build(run, before=None, reference=REFERENCE, public=False):
    notes = []
    stamp = os.path.basename(os.path.normpath(run)).replace("shoot-", "")
    out = os.path.join(MEDIA, "compare-" + stamp)
    os.makedirs(out, exist_ok=True)
    record = json.load(open(PUBLISHED, encoding="utf-8")) if os.path.isfile(PUBLISHED) else None

    sets = []                                        # key, title, what it is, its files
    if reference and os.path.isdir(reference):
        sets.append(("reference", "March 2026" if os.path.normpath(reference) == os.path.normpath(REFERENCE) else os.path.basename(reference),
                     "what the page showed from March to December 2026", set_of_reference(reference)))
    if before:
        sets.append(("before", "Before", "the set of the run %s" % os.path.basename(os.path.normpath(before)), set_of_run(before)))
    now = set_of_run(run)
    if not now:
        sys.exit("The run has no pictures for the page: %s" % run)
    sets.append(("now", "Now", "the set of the run %s" % os.path.basename(os.path.normpath(run)), now))
    page = None
    if public:
        if not record:
            sys.exit("published.json is missing: it holds the addresses of what the page shows.")
        if record.get("run") and record["run"] != os.path.basename(os.path.normpath(run)):
            notes.append("published.json says the page shows the run %s, not the one compared here." % record["run"])
        page = set_of_page(record, os.path.join(out, "page"), notes)
        sets.append(("page", "On the page", "fetched from the page just now", page))

    # is what the page serves the run's set?
    verdicts = []
    if page is not None:
        for name in PICTURES + (GIF,):
            mine, theirs = now.get(name), page.get(name)
            if not (mine and theirs):                # why it is missing is already among the notes, if it was the page's
                verdicts.append((name, False, "not fetched" if mine else "the run has none"))
                continue
            if name == GIF:
                same = sha(mine) == sha(theirs)
                verdicts.append((name, same, "the run's file, byte for byte" if same else "NOT the run's file"))
            else:
                a, b = facts(mine), facts(theirs)
                gap = float(np.abs(grey(mine) - grey(theirs)).mean())
                same = (a["width"], a["height"]) == (b["width"], b["height"]) and gap < SAME_PICTURE
                verdicts.append((name, same, "%s: differs from the run's by %.1f of 255 on average, stored at %d%% of its size"
                                 % ("the run's picture" if same else "NOT the run's picture", gap, round(100.0 * b["bytes"] / a["bytes"]))))
        for name, same, text in verdicts:
            print("on the page, %s: %s" % (name, text))
            if not same and now.get(name) and page.get(name):
                notes.append("The page's %s is not the run's: %s." % (name, text))
            elif not now.get(name):
                notes.append("The run has no %s to compare the page's with." % name)

    # the GIFs' format against the reference's
    gifs = [(title, files[GIF]) for key, title, _, files in sets if files.get(GIF)]
    reference_gif = next((files.get(GIF) for key, _, _, files in sets if key == "reference"), None)
    if reference_gif and now.get(GIF):
        a, b = facts(reference_gif), facts(now[GIF])
        same = (a["width"], a["height"], a["frames"], a["ms"]) == (b["width"], b["height"], b["frames"], b["ms"])
        print("the GIF's format: %s; the reference's: %s" % (words(b), words(a)))
        if not same:
            notes.append("The GIF does not have the reference GIF's format (%s against %s)." % (words(b), words(a)))

    # the same as plain pictures, to show or send without the page: every version of a picture in
    # one picture. What the page serves stands for the run's own files where it was fetched.
    shown = []
    for key, title, _, files in sets:
        if key == "page":
            continue
        if key == "before":
            title = "Before: shoot of %s" % when(before)
        elif key == "now":
            title = "%s: shoot of %s" % ("On the page now" if page is not None else "Now", when(run))
            files = dict(files, **(page or {}))
        shown.append((title, files))
    plain = []
    for name in PICTURES:
        columns = [(title, files[name]) for title, files in shown if files.get(name)]
        if len(columns) > 1:
            plain.append(beside_picture(columns, os.path.join(out, "side-by-side-%s.jpg" % name)))
    columns = [(title, files[GIF]) for title, files in shown if files.get(GIF)]
    if len(columns) > 1:
        plain.append(beside_moments(columns, os.path.join(out, "side-by-side-%s-moments.jpg" % GIF)))
        moving = beside_gif(columns, os.path.join(out, "side-by-side-%s.gif" % GIF))
        if moving:
            plain.append(moving)
        else:
            notes.append("The GIFs were not set side by side in one GIF: that needs ffmpeg on the PATH.")

    body = ["<h1>The project page's pictures, side by side</h1>",
            '<p class="lead">%s</p>' % html.escape("; ".join("%s: %s" % (title, what) for _, title, what, _ in sets) + ".")]
    if os.path.isfile(os.path.join(out, "notes.txt")):
        body += ["<h2>What was found</h2>", '<div class="found">', found_part(os.path.join(out, "notes.txt")), "</div>"]
    if verdicts:
        body += ["<h2>Is the page showing this set?</h2>", "<table>"]
        body += ['<tr><td>%s</td><td class="%s">%s</td></tr>' % (html.escape(name), "good" if same else "bad", html.escape(text))
                 for name, same, text in verdicts]
        body.append("</table>")
    if notes:
        body += ["<h2>Notes</h2>", "<ul>"] + ['<li class="bad">%s</li>' % html.escape(n) for n in notes] + ["</ul>"]
    if plain:
        body.append("<h2>Side by side, as single pictures</h2>")
        body += [figure(path, out, os.path.basename(path), "every version in one picture: a file to show or send by itself", full=path) for path in plain]

    for name in PICTURES:
        body.append("<h2>%s</h2>" % html.escape(name))
        whole, close, rule = [], [], []
        for key, title, _, files in sets:
            path = files.get(name)
            whole.append(figure(path, out, title, words(facts(path)) if path else "", full=path))
            if not path:
                continue
            picture = frame(path)
            detail = os.path.join(out, "%s-%s-detail.png" % (name, key))
            piece(picture, DETAIL).save(detail)
            close.append(figure(detail, out, title, "a piece at full size"))
            if key != "page":
                ruler = os.path.join(out, "%s-%s-ruler.png" % (name, key))
                ruled(picture, AROUND).save(ruler)
                rule.append(figure(ruler, out, title, "around the character, twice the size, with the picture's pixel rows"))
        body += ['<div class="grid">', "\n".join(whole), "</div>", "<h3>At full size</h3>", '<div class="grid">', "\n".join(close), "</div>"]
        if name == PICTURES[0]:
            body += ["<h3>The character's size</h3>", '<div class="grid">', "\n".join(rule), "</div>"]

    body.append("<h2>The GIF</h2>")
    playing, laid, rule = [], [], []
    for key, title, _, files in sets:
        path = files.get(GIF)
        playing.append(figure(path, out, title, words(facts(path)) if path else ""))
        if not path or key == "page":
            continue
        frames = os.path.join(out, "%s-%s-frames.jpg" % (GIF, key))
        sheet(path, frames)
        laid.append(figure(frames, out, title, "eight of its pictures, evenly spread", full=frames))
        ruler = os.path.join(out, "%s-%s-ruler.png" % (GIF, key))
        ruled(frame(path), AROUND_GIF).save(ruler)
        rule.append(figure(ruler, out, title, "its first picture around the character, twice the size, with pixel rows"))
    body += ['<div class="grid">', "\n".join(playing), "</div>", "<h3>Its pictures</h3>", '<div class="grid">', "\n".join(laid), "</div>",
             "<h3>The character's size and place</h3>", '<div class="grid">', "\n".join(rule), "</div>"]

    body += ["<h2>The files</h2>", "<table>", "<tr><th></th>" + "".join("<th>%s</th>" % html.escape(title) for _, title, _, _ in sets) + "</tr>"]
    for name in PICTURES + (GIF,):
        cells = "".join("<td>%s</td>" % (html.escape(words(facts(files[name]))) if files.get(name) else "none") for _, _, _, files in sets)
        body.append("<tr><td>%s</td>%s</tr>" % (html.escape(name), cells))
        print("%-14s %s" % (name, "   |   ".join("%s: %s" % (title, words(facts(files[name])) if files.get(name) else "none") for _, title, _, files in sets)))
    body.append("</table>")

    index = os.path.join(out, "index.html")
    with open(index, "w", encoding="utf-8") as f:
        f.write('<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
                '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
                "<title>The project page's pictures, side by side</title>\n<style>%s</style>\n</head>\n<body>\n%s\n</body>\n</html>\n"
                % (STYLE, "\n".join(body)))
    for note in notes:
        print("note: " + note)
    for path in plain:
        print("to show: " + path)
    print("The page: " + index)
    return index, notes, [same for _, same, _ in verdicts]


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--run", help="the run whose set is checked (default: the one published.json names with --public, else the latest)")
    parser.add_argument("--before", help="an earlier run, to show its set beside it")
    parser.add_argument("--reference", default=REFERENCE, help="a folder with an older set (default: the March 2026 set)")
    parser.add_argument("--public", action="store_true", help="fetch what the page serves and check that it is the run's set")
    parser.add_argument("--open", action="store_true", help="open the page in the browser")
    args = parser.parse_args()
    run = args.run
    if not run and args.public and os.path.isfile(PUBLISHED):
        named = json.load(open(PUBLISHED, encoding="utf-8")).get("run")
        run = os.path.join(MEDIA, named) if named and os.path.isdir(os.path.join(MEDIA, named)) else None
    run = run or latest_run()
    if not run or not os.path.isdir(run):
        sys.exit("No run to compare: %s" % (run or "the media folder holds none"))
    index, notes, verdicts = build(run, args.before, args.reference, args.public)
    if args.open:
        webbrowser.open("file:///" + index.replace("\\", "/"))
    sys.exit(1 if args.public and not all(verdicts) else 0)


if __name__ == "__main__":
    main()
