"""The demo GIF's fixed address: a file on a branch of its own in the repository on GitHub.

    python tools/shoot/host.py              puts the latest run's demo GIF there (a commit and a push)
    python tools/shoot/host.py --run RUN    another run's (a run folder)
    python tools/shoot/host.py --check      only asks: does the address serve that run's GIF?

The project page's description shows the GIF from
    https://raw.githubusercontent.com/<owner>/<repository>/media/demo.gif
so a new GIF needs no change on the page. This puts the GIF on the branch "media" as demo.gif
and pushes that branch. The branch holds nothing else (a README.md that says what it is) and
shares no history with master. The working tree and the index are not touched: the commit is
made from the file directly, on top of what the branch holds on GitHub. The push is an ordinary
one: never forced, and never a tag (a tag starts a release, see .github/workflows/release.yml).

GitHub serves such a file with five minutes of caching, so the new GIF shows on the page some
minutes after the push. After a push, and with --check, this waits for the address to serve the
GIF and compares it byte for byte; the exit code is 1 if it does not within WAIT seconds.

Needs git with the right to push, and nothing else. See README.md beside this file, step 7.
"""
import argparse
import glob
import os
import re
import subprocess
import sys
import time
import urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ADDON = "TimePlayed_Plus"
MEDIA = os.environ.get("TPP_MEDIA") or os.path.join(os.path.dirname(REPO), ADDON + "_media")
BRANCH = "media"                                     # the branch that holds the GIF, and nothing of the addon
NAME = "demo.gif"                                    # its name there: both are part of the address on the project page
MOST = 10 * 1024 * 1024                              # a GIF larger than this is not put there: the page would load slowly
WAIT = 420                                           # seconds to wait for GitHub to serve a new file (it caches for 300)
ABOUT = """This branch holds one file, demo.gif: the demo shown on the TimePlayed+ project page.

It is written by tools/shoot/host.py on the master branch (see tools/shoot/README.md there)
and shares no history with master. Nothing else belongs here.
"""


def git(*args, data=None):
    done = subprocess.run(["git", "-C", REPO] + list(args), input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if done.returncode:
        sys.exit("git %s did not work: %s" % (" ".join(args[:2]), done.stderr.decode("utf-8", "replace").strip()))
    return done.stdout.decode("utf-8", "replace").strip()


def address():
    remote = git("remote", "get-url", "origin")
    found = re.search(r"github\.com[:/]([^/]+)/(.+?)(?:\.git)?/?$", remote)
    if not found:
        sys.exit("The remote 'origin' is not a repository on GitHub: " + remote)
    return "https://raw.githubusercontent.com/%s/%s/%s/%s" % (found.group(1), found.group(2), BRANCH, NAME)


def latest_gif(run):
    run = run or (sorted(glob.glob(os.path.join(MEDIA, "shoot-*"))) or [None])[-1]
    gif = os.path.join(run, "out", "for-the-page", NAME) if run else None
    if not (gif and os.path.isfile(gif)):
        sys.exit("No demo GIF to host: %s" % (gif or "the media folder holds no run"))
    if os.path.getsize(gif) > MOST:
        sys.exit("The GIF has %.1f MB; more than %d MB is not put on the page." % (os.path.getsize(gif) / 1048576.0, MOST // 1048576))
    return run, gif


def served(url):
    """What the address serves now (None if it serves nothing). It is asked for exactly as the
    project page asks for it, so an answer from GitHub's cache is the answer a visitor gets."""
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (page check)"})
    try:
        with urllib.request.urlopen(request, timeout=60) as answer:
            return answer.read(MOST + 1)
    except Exception:
        return None


def wait_for(url, gif, seconds=WAIT):
    wanted = open(gif, "rb").read()
    until = time.time() + seconds
    while True:
        if served(url) == wanted:
            return True
        if time.time() >= until:
            return False
        time.sleep(20)


def put(run, gif):
    """Commits the GIF on top of the branch as GitHub has it, and pushes. Returns False if the
    branch already holds this very file."""
    blob = git("hash-object", "-w", "--no-filters", gif)
    listed = git("ls-remote", "--heads", "origin", BRANCH)
    parent = listed.split()[0] if listed else None
    if parent:
        git("fetch", "--quiet", "origin", BRANCH)     # brings the branch's last commit here, to build on
        there = git("ls-tree", parent, NAME).split()
        if len(there) >= 3 and there[2] == blob:
            return False
    about = git("hash-object", "-w", "--no-filters", "--stdin", data=ABOUT.encode("utf-8"))
    tree = git("mktree", data=("100644 blob %s\tREADME.md\n100644 blob %s\t%s\n" % (about, blob, NAME)).encode("utf-8"))
    said = "demo GIF of the run %s" % os.path.basename(os.path.normpath(run))
    commit = git("commit-tree", tree, *(["-p", parent] if parent else []), "-m", said)
    git("push", "--quiet", "origin", "%s:refs/heads/%s" % (commit, BRANCH))
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--run", help="the run whose demo GIF is hosted (default: the latest)")
    parser.add_argument("--check", action="store_true", help="push nothing: only ask whether the address serves the run's GIF")
    args = parser.parse_args()
    run, gif = latest_gif(args.run)
    url = address()
    if args.check:
        same = served(url) == open(gif, "rb").read()
        print("%s\n%s the GIF of the run %s." % (url, "serves" if same else "does NOT serve", os.path.basename(os.path.normpath(run))))
        sys.exit(0 if same else 1)
    if put(run, gif):
        print("Pushed to the branch %s: %s, %.2f MB." % (BRANCH, gif, os.path.getsize(gif) / 1048576.0))
    else:
        print("The branch %s already holds this GIF; nothing pushed." % BRANCH)
    print("Its address, the same every time:\n    %s\nIn the project page's description it is the image with that address:\n    ![Demo](%s)" % (url, url))
    print("Waiting until GitHub serves it (up to %d s) ..." % WAIT)
    if not wait_for(url, gif):
        sys.exit("note: the address does not serve this GIF yet. Try  python tools/shoot/host.py --check  in a few minutes.")
    print("The address serves this GIF, byte for byte.")


if __name__ == "__main__":
    main()
