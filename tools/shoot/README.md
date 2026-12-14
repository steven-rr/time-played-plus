# The picture shoot

This folder makes the pictures and the demo GIF on the TimePlayed+ project page (CurseForge). The
game takes them itself: one command in chat, about two minutes with hands off, one click to save.
Nothing here is part of the addon that players download (`.pkgmeta`, `package.py` and `deploy.py`
all leave `tools` out).

This file is written for whoever does it next without having been there the first time, a person
or an AI assistant. It says how to do a shoot from start to finish, how the pieces work, how to
change them, and what went wrong on the way to this tool, so that none of it has to be found out
twice.

## In short

    python tools/shoot/shoot.py install                            # game closed
    python -u tools/shoot/shoot.py wait --film --timeout 259200    # the recorder: leave it running
        in the game:  /reload,  stand well,  /tppshoot,  hands off,  click "Save the shoot (reloads)"
                      (/tppshoot december: the same shoot with the other camera, see "The look of the page's pictures")
    python tools/shoot/shoot.py build                              # over the kept background; --fresh: over this shoot's own photo
    python tools/shoot/shoot.py sheet                              # see what the GIFs show
    python tools/shoot/compare.py --open                           # the new set beside the March one, for the owner to look at
    python tools/shoot/shoot.py keep                               # only after build --fresh: makes that photo the kept background
    python tools/shoot/host.py                                     # the new GIF to its fixed address: the page then shows it by itself
        the four pictures in  ..\TimePlayed_Plus_media\shoot-<time>\out\for-the-page  into the gallery;  then published.json
    python tools/shoot/compare.py --public --open                  # is the page showing that set?
    python tools/shoot/shoot.py uninstall                          # game closed, when no more shoots follow

Each step is explained under "Doing a shoot". If the addon's windows have changed since the last
pictures, read "When to do it again" first. Who has to do which of these, and what only a person
can do, is under "Who does what".

## What comes out

One shoot gives, in `..\TimePlayed_Plus_media\shoot-<time>\out\`:

| File | What it is |
|---|---|
| `for-the-page\1-windows.jpg` | the main window, Stats and History around the character |
| `for-the-page\2-csv-export.jpg` | the main window, History and the CSV export box |
| `for-the-page\3-all-windows.jpg` | all four windows |
| `for-the-page\4-calendar.jpg` | the calendar with a run of days picked, and their total |
| `for-the-page\demo.gif` | the demo: 960 x 540, 80 pictures of 120 ms (9.6 s), the whole scene moving, the time counting up |
| `for-the-page\captions.txt` | the line that goes with each gallery picture |
| `demo.gif`, `recovered-day.gif` | the demo again (the page folder holds a copy), and a close-up GIF of the "?" on recovered time |
| `calendar`, `calendar-month`, `recovered-day`, `recovered-explained`, `edit-history`, `csv-export` | close-ups of single windows, not on the page at present |
| `world` | the photo of the game world by itself |
| `_all-steps.jpg`, `_report.json` | every step at a glance, and what the build measured |

A picture is saved as a PNG if that fits into 2 MB, which is CurseForge's limit for an image, and
otherwise as the best JPEG that does (never below quality 80). With a real photo of the game
behind the windows that is always a JPEG, at 1920 x 1080.

The folder `TimePlayed_Plus_media` lies beside the repository on purpose: outside the repository
and outside any synced folder. It is not in git and exists only on the computer the shoot was run
on. The environment variable `TPP_MEDIA` puts it elsewhere. Besides the shoots it holds `world\`
(the kept background), `_install\` and `_film\` (the tool's own), `reference-march-2026\` (what
the page showed before), `compare-<run>\` (a run's set beside the older ones, made by
`compare.py`: `index.html`), `compare-gif-march-vs-december\` (the March GIF and the two of
14 December 2026 side by side, made by hand that day: `compare.html`), `page\` (drafts of text
for the page, and the description's text before it was last changed) and `preview-first-run\`
(a retouched preview of the first shoot, not for publishing).

## The pieces

| File | Runs | Does |
|---|---|---|
| `Shoot.lua` | inside the game, as part of the addon's game copy | `/tppshoot`: frames and takes the photo of the world, then shows the addon's windows with made-up play time and photographs every step |
| `shoot.py` | on the PC | puts the helper into the game folder and takes it out, films the game window during the shoot, collects the screenshots, builds the pictures and GIFs |
| `sim_shoot.py` | on the PC, without the game | runs the real `Shoot.lua` and the real addon files against a stand-in game, then the real build: the test |
| `check_names.py` | on the PC | looks up every game function and setting `Shoot.lua` uses in the game's own lists |
| `host.py` | on the PC | puts a run's demo GIF at its fixed address: a commit to the branch `media` of the repository on GitHub, and a push |
| `compare.py` | on the PC | puts a run's pictures and GIF beside the older sets on one page, and checks that the project page serves that run's set |
| `published.json` | | what the project page shows: the run, its look, the GIF's address and the addresses of the four gallery pictures. Written by hand after publishing; `compare.py --public` reads it |

Needed: Windows, the retail game in `C:\Program Files (x86)\World of Warcraft` (`WOW` at the top
of `shoot.py`; `--flavor _classic_` and the like pick another game version's folder, `_retail_`
is the default), Python 3 with `pillow` and `numpy`, and `ffmpeg` on the PATH. Filming needs an
ffmpeg that has the `gfxcapture` source (version 8 or later; 8.1.2, the full build from
gyan.dev, is what was used). The simulator also needs `lupa`. Everything was written against
game version 12.1.7 (December 2026).

## Words used here

- **The owner**: the person at the game. **The assistant**: whoever runs the commands on the PC.
- **The helper**: `Shoot.lua`, once it is copied into the game's copy of the addon.
- **The TOC**: `TimePlayed_Plus.toc`, the addon's list of files. The game reads it when it starts.
- **The notes**: what the helper writes down about a shoot, as one JSON text. They live in a
  saved variable, which is a value the game keeps for an addon in its saved file
  (`WTF\Account\<account>\SavedVariables\TimePlayed_Plus.lua`; the tool reads the one written
  last). The game writes that file at a reload or a logout, not before.
- **A run**: the folder `shoot-<time>` in the media folder that one shoot's files are collected
  into, named after the moment the shoot started. Collecting is the first thing `build` does;
  `python tools/shoot/shoot.py collect` does only that.
- **The recorder**: `shoot.py wait --film`.
- **The repository on GitHub**: `https://github.com/steven-rr/time-played-plus`. **The project
  page**: the CurseForge link at the top of the repository's `README.md`.

## Doing a shoot

Steps 1, 2, 4, 5 and 6 are the assistant's, from a terminal in the repository; step 3 is the
owner's; step 7 is the assistant's too, but its part on CurseForge happens in the owner's
browser and on the owner's yes. "Who does what" has it as a table.

**1. Put the helper into the game folder.**

    python tools/shoot/shoot.py install

The game must be closed whenever the helper is not in the game copy yet: the first time, after
an `uninstall`, and after every `deploy.py`. The game reads an addon's list of files only when
it starts. The install changes the game copy's TOC (the notes' saved variable on the
`## SavedVariables:` line, a line `## X-TPP-Shoot: 1`, and `Core\Shoot.lua` at the end) and
copies `Shoot.lua` to `Core\Shoot.lua` there. The TOC as it was, and a copy of the saved play
history, go to `TimePlayed_Plus_media\_install\`. Once the helper is in, a changed `Shoot.lua`
can be installed with the game open; `/reload` in the game then reads it.
`python tools/shoot/shoot.py status` says what is installed and whether a shoot is saved.

The shoot photographs the addon as it is in the game folder. `deploy.py` deletes that copy and
writes it afresh from the repository, which takes the helper out with it: so deploy first, then
install, both with the game closed.

**2. Start the recorder, in the background, before the owner types `/tppshoot`.**

    python -u tools/shoot/shoot.py wait --film --timeout 259200

(`-u` makes its lines appear at once; 259200 seconds are three days.) It watches the game's
Screenshots folder. When a shoot takes its photo of the world (a lossless screenshot, far larger
than the ones of the windows), it films the game's own window for 10.6 seconds. Without the
recorder the build still works, but the background of the GIF stands still (or, if a background
is kept, the kept film plays).

It ends when a shoot has been saved, and says which:

- **Exit code 0**: a finished shoot is saved. Go on with step 4. (If it says 5 screenshots, the
  owner saved a `/tppshoot test`; a full shoot has about 91.)
- **Exit code 2**: a shoot that did not finish (Esc, a fight, an error in the helper) had its
  notes written by a later reload or logout. The line it prints gives the reason.
- **Exit code 1**: the time ran out.

Only a shoot that started after the last `install` and has not been collected yet counts. That
has a consequence: after exit code 2, or after a saved test, the recorder ends at once when it
is started again, because that saved shoot still counts. First run
`python tools/shoot/shoot.py collect` (it moves that shoot's screenshots into a run folder and
builds nothing), then start the recorder again, before the owner types `/tppshoot`. A shoot
that is stopped and started again without a reload in between needs none of this.

`python tools/shoot/shoot.py filmtest` films half a second and says whether filming works on
this computer; it reads only the number of pictures and deletes the film. It needs the game
running, so its place is between the owner starting the game and step 3.

**3. The owner, in the game:**

1. Stand with the character's back to the scenery that should be in the picture, close in front
   of it. The page's pictures have stairs and banners rising behind the character. About 9 yards
   of open ground are needed in front of the character: the camera goes there. (None of this
   matters when a kept background is used: see "When to do it again".)
2. Move a step if the game has marked the character Away (the helper refuses to start then,
   because the game would write `<Away>` before the name).
3. `/reload` if the helper was installed or changed since the game last loaded. About half a
   minute after loading, a chat line starting with `TimePlayed+ shoot:` says that it is ready
   (or that the last shoot is saved). Before that line `/tppshoot` is refused. If the line never
   comes, the helper did not load: the game was not restarted after the install, or a deploy
   took the helper out.
4. Type `/tppshoot` and let go of mouse and keyboard for about 1 minute 50 seconds.
   (`/tppshoot december` takes the same shoot with the other camera; a word that is no look is
   refused with a line that lists the looks.)
5. Click **Save the shoot (reloads)** when it appears.

What the owner sees, so that nothing alarms them: the camera jumps behind the character, swings
to its front, sinks a little, and stays there for 13 seconds with the game's UI gone (that is
the filming); then the screen switches between black and white about once a second. Afterwards
the camera is behind the character, a little above it, at the distance the owner had: which way
the owner's camera was turned and tilted before cannot be read from the game, so that is not put
back.

**Esc is meant to stop the shoot at any moment** and put everything back. It has only been tried
in the simulator so far; if it does nothing, wait: the shoot ends by itself in under two
minutes. A fight starting, or leaving the game, also ends it. `/tppshoot stop` does the same,
but the chat line cannot be seen while the UI is hidden. After a stop, `/tppshoot` starts again
from the beginning. `/tppshoot test` is a short trial of 25 seconds: the photo and one window.

Better not in the first five days of a month: the run of days picked in the calendar ends
yesterday and stays inside the month on screen, so it is shorter then.

**4. Build.**

    python tools/shoot/shoot.py build            # the usual case
    python tools/shoot/shoot.py build --fresh    # when this shoot is to give a NEW background

`build` moves the shoot's screenshots out of the game's Screenshots folder into a new run (each
lossless one is turned into a PNG, read back, and deleted there only if the copy is the same
pixel for pixel; the one JPEG is moved as it is) and builds everything. Read what it prints:

- The first line about the picture says which background was used: `Background: the kept photo
  (taken ..., camera distance ...)` or `Background: this shoot's own photo ...`. If a background
  is kept (`TimePlayed_Plus_media\world\kept.png` exists), a plain build lays the windows over
  that one and ignores this shoot's own photo and film; `--fresh` uses this shoot's own. Where
  nothing is kept, a plain build uses the shoot's own without saying more.
- `The whole scene moves: 9.6 s out of 10.6 s of film ... (the film is N of 255 away from the
  photo)`: the film is used. N was 1 to 2 in the real runs. Without this line the GIF's
  background stands still.
- `Exactness check ... mean error`: about 2 of 255 in the owner's game (see "Things that are
  simply so").
- With the shoot's own photo: `The camera's tilt, roughly: ...`. It is a rough reading, good to
  a degree or so, and tends to come out high (see "The look of the page's pictures"); it is
  there to show that the camera tilted at all.
- `The demo GIF, look "...": behind its windows the part of the screen from ... to ...`: which
  look the background has, and so which part of the screen the demo GIF shows.
- Every line that starts with `note:` is something that went wrong or is missing.

A build needs about half a gigabyte of free disk space for a moment, beside the film.

`python tools/shoot/shoot.py compose` builds again from a run already collected, so a change to
the build can be tried without the game. `--run <path>` names the run by its path, for example
`--run ..\TimePlayed_Plus_media\shoot-20261214-003544`; without it the latest run is taken.
`compose` uses the kept background unless `--fresh` is given, and it replaces what is in that
run's `out`: copy the folder first if it holds what is published.

(The option `--keep`, on `build` and `collect`, copies the screenshots and leaves the game's
files where they are. It has nothing to do with the command `keep` in step 6.)

**5. Look at the result.**

    python tools/shoot/shoot.py sheet

lays the frames of each GIF out in one picture beside it (`out\demo-sheet.jpg`). An assistant
cannot watch a GIF play; this shows what moves. Look at the four gallery pictures too, at
`_all-steps.jpg` (no window may lie over another). Then

    python tools/shoot/compare.py --open

puts the new set beside what the page had in March 2026 on one page and opens it in the
browser (`--before <run folder>` adds an earlier run's set; see "Comparing and checking"). The
owner judges by eye: show that page, and send the pictures it prints as `to show:`, which are
the same comparison as single files.

**6. Keep the background, if this shoot's photo is the one to use from now on.**

    python tools/shoot/shoot.py keep

`keep` takes the latest run (`--run <path>` names another) and makes its photo and its film the
kept background. Keep only a run whose `build --fresh` said `The whole scene moves`: the film
kept before is put aside in any case, and a run without a film leaves the background without
one, without saying so. `--zoom N` matters only for a shoot that took photos at several camera
distances: it picks the one nearest N. Afterwards run `compose` and look for `Background: the
kept photo` and `The whole scene moves`.

**7. Publish** (the owner's accounts; the assistant prepares and checks, and does the clicks
only in the owner's browser and on the owner's yes, see "Publishing through the owner's
browser"):

1. CurseForge, the project's image gallery: take the old pictures out and put in `1-` to `4-`,
   each with its line from `captions.txt` as title and as description.
2. The GIF does not go into the gallery (2 MB limit there). It has one fixed address, a file on
   the branch `media` of the repository on GitHub, and the page's description shows it from
   there:

       python tools/shoot/host.py

   commits the run's `demo.gif` to that branch, pushes the branch, and waits until the address
   serves the new file (GitHub caches such a file for five minutes). Nothing on the page has to
   change. `python tools/shoot/host.py --check` only asks whether the address serves it.
3. Only if the description does not show the GIF from that address (it does since 14 December
   2026): the GIF is the image at the very end of the description, with the alternative text
   `Demo`; give it the address `host.py` prints. Written as Markdown that is `![Demo](address)`.
4. Put the new date, run, place and character into "The newest set" below, and the run, its
   look and the addresses of the four pictures into `published.json`. A gallery picture's
   address cannot be made up from the one before (the folder number in it counts every upload
   to CurseForge): read the four from the public page in a browser.
5. `python tools/shoot/compare.py --public` fetches the five from the page and says whether
   they are the run's (see "Comparing and checking").

No script can do step 1, or step 3. CurseForge's API for authors uploads and updates the
addon's files, lists the game's versions and takes translations; it has nothing for the gallery
or for the description (`https://support.curseforge.com/en/support/solutions/articles/9000197321-curseforge-api`,
read on 14 December 2026). An assistant that controls the owner's browser can do them: see
"Publishing through the owner's browser".

The branch `media` holds `demo.gif` and a `README.md` that says what the branch is, and shares
no history with master. `host.py` makes its commit from the file directly, on top of what the
branch holds on GitHub, without touching the working tree; it never forces a push and never
makes a tag (a tag starts a release). The address is
`https://raw.githubusercontent.com/steven-rr/time-played-plus/media/demo.gif`; GitHub answers
it with the type `image/gif` and lets other sites show it, and a picture from it loads on the
project page (tried there before the description was changed).

Until 14 December 2026 the GIF was an attachment of an issue of the repository: the file
dragged into a new issue's text box, the issue submitted and closed, never deleted. Every new
GIF then had a new address, which had to be put into the description. Issues #8, #9 and #10
hold the three GIFs of that time.

**8. Take the helper out** when no more shoots are planned, with the game closed:

    python tools/shoot/shoot.py uninstall

This takes the helper's lines out of the TOC (byte for byte as it was, if nothing else changed
in it) and removes `Core\Shoot.lua`. If the last shoot was stopped and none followed it, have
the owner reload once and run `collect` before this, so that its screenshots do not stay in the
owner's Screenshots folder.

## When to do it again

A change to how the addon's windows look or are laid out makes the published pictures out of
date. With a background kept, the new shoot can be run anywhere in the game, since its own photo
is not used, and the pictures get the same background as before:

1. Run the simulator first (see "Testing without the game"). It drives the changed windows with
   the real `Shoot.lua`, which finds buttons and lines by how the windows are built and stops
   with an error if one is gone. If a window changed size, give the arrangements in `Shoot.lua`
   room again (`Begin(...)`: the windows stand 12 screenshot pixels apart, and nothing reports
   windows that lie over each other), and correct the two window sizes the simulator checks.
2. With the game closed: `python deploy.py`, then step 1 above, in this order.
3. Steps 2 to 5 with a plain `build`, on the character the kept photo shows (see "The newest
   set"): the windows list the name of whoever runs the shoot, and the photo has a name over the
   character's head. The build must say `Background: the kept photo`.
4. Step 7, and step 8 if no more shoots follow.

## What the shoot does in the game

`Shoot.lua` is one coroutine, moved along from the `OnUpdate` of a frame without a parent (so it
keeps running while the UI is hidden). Everything it changes is put on a list (`Later`) and
undone when the shoot ends, however it ends: finished, stopped, a fight starting, the game being
left.

1. **The photo of the world.** Names, health bars and speech bubbles over everybody else are
   switched off; the character's own name is switched on, with title and guild as the owner has
   them. The camera takes up the game's second view (`SetView(2)`: behind the character, 5.55
   away, 10 degrees down), the UI is hidden (`UIParent:Hide()`), the camera turns 180 degrees to
   the front (`FlipCameraYaw`), goes to the distance of the shoot's look, and sinks to the
   look's tilt (`LOOKS`). One JPEG is taken before the tilt, for the build's rough reading of
   the tilt; then the photo, as a lossless TGA; then the view is held for 13 seconds for the
   film.
2. **The windows.** The whole UI is made see-through (`UIParent:SetAlpha(0)`), and only a
   backdrop, the addon's windows, the tooltip and a picture of the mouse pointer are told not to
   follow (`SetIgnoreParentAlpha`). `TPP.db` is swapped for a stand-in with made-up play time, so
   every picture shows the same numbers and the real history is never written to. The windows are
   driven through their own handlers (`button:Click()`, a part's `OnEnter`, the calendar's
   `OnMouseDown` with a stand-in for the Shift key); nothing is clicked for real. Every step is
   photographed twice, over black and over white.
3. **The steps**, in eight sequences:

   | Sequence | Steps | Shows |
   |---|---|---|
   | `check` | `check` | the main window over black, white and grey: the build's test of itself |
   | `pointer` | `pointer` | the game's mouse pointer by itself, for the GIFs |
   | `demo` | `d01` to `d09d` | the main window; Stats (`d02`); the calendar (`d03`), a day (`d04`), a run of days (`d05`), a month back and forward (`d06`, `d07`); History (`d08`); four scrolls (`d09a` to `d09d`) |
   | `clock` | `k00` to `k09` | the main window at ten seconds one after the other |
   | `recovered` | `r01` to `r06` | the "?" on recovered time and its list of days |
   | `calendar` | `c01` to `c03` | the calendar close up |
   | `edit` | `e01`, `e02` | Edit Session History |
   | `csv` | `v01` | the CSV export |

4. **The notes.** What was photographed, where every window stood, where the pointer points in
   each step, how the camera was set and where in the game the photo was taken go as one JSON
   text into the saved variable `TimePlayed_PlusShootDB`. The game writes saved variables at a
   reload, and a reload needs a real click: hence the button at the end.

A full shoot is 91 screenshots in about 109 seconds (a few fewer in the first five days of a
month, when the run of days is shorter).

## What the build does

- **The windows over any background.** For a background colour c the game draws
  `black + (white - black) * c / 255`, for every pixel and channel, because its blending is
  linear. With the two screenshots of a step the windows can therefore be laid over the photo,
  anywhere, as the game would have drawn them there, see-through parts included. The `check`
  step tests this: the grey screenshot is predicted from the black and the white one.
- **The gallery pictures** are the whole photo with single windows cut out of the steps and set
  around the character (`overview_spots`): the main window above it, Stats to the left, History
  to the right, the calendar under Stats. This is the arrangement the page has had since March
  2026; the owner asked for it to stay. Where the windows stand is decided here, in the build,
  not in the game: it can be changed and built again (`compose`) without a new shoot.
- **The demo GIF** uses the same arrangement. Each window is taken out of its step and set at
  its place, and the pointer's targets move along. It has the format of the GIF it replaced:
  960 x 540, 80 pictures of 120 ms, the windows at half the size they have on the screen. Behind
  the windows it does not show the whole screen but a part of it, enlarged, as that GIF did;
  which part depends on the look of the background (`DEMO_SHOWS`, and "The look of the page's
  pictures"). To fit 9.6 seconds it leaves out the month
  arrows and the last two scrolls (`DEMO_LEAVES_OUT`); the calendar then keeps its picked days,
  as it would have without the arrows. The three lines of time in the main window are taken from
  the `clock` step of each picture's second, so the time runs. The background of each picture is
  the film's picture for that moment, so the whole scene moves. Pixels that change by less than
  6 levels from one picture to the next keep their value: filmed pictures flicker a little, and
  this keeps the file small (2 to 3 MB; GitHub takes 10).
- **Checks.** `find_strays` reports anything on a step's screenshots outside the addon's own
  windows. The build also says when the film does not match the photo, and when it is too short
  (it is then played in a loop). It does not notice two of the addon's windows lying over each
  other.

## The standing background

`keep` copies a run's photo and film to `TimePlayed_Plus_media\world\` (`kept.png`, `kept.json`,
`film.mkv`, `film.json`; what was kept before is put aside beside them, not written over). From
then on every build uses them, so later shoots can be run anywhere in the game and still give
pictures with the same background. `--fresh` builds with the shoot's own. The film is about a
quarter of a gigabyte, and the ones put aside stay until someone deletes them. `kept.json` says
when and where in the game the photo was taken and with which look; it does not say which
character it shows. The demo GIF is cut to suit the look of the background it is built over, so
a plain build after a shoot with another look still gives the kept look's GIF: to change the
look of what is published, build that shoot with `--fresh` and `keep` it.

On another computer nothing is kept until the `world` folder is copied there or a shoot is kept
there.

## The newest set, 14 December 2026

The four gallery pictures and the GIF were built from the shoot of 14 December 2026, 10:15 (run
folder `shoot-20261214-101521`), taken in Silvermoon City with the character Woldorogue and the
look `march`; it is the kept background. Its GIF is at the fixed address (the branch `media`,
see step 7 of "Doing a shoot"), which is what the page's description shows since that day:

    ![Demo](https://raw.githubusercontent.com/steven-rr/time-played-plus/media/demo.gif)

Both are on the page since 14 December 2026, about 15:15: the four pictures in the gallery, in
order, each with its line from `captions.txt` as title and as description and with the star
that features it, and the GIF in the description. This was done through the owner's browser
and read back on the public page; `compare.py --public` then fetched all five and found them
to be the run's. Their addresses are in `published.json`. What the comparison with the March
set showed is under "Comparing and checking". (For a few hours that day the description showed
the same GIF as the attachment of issue #10,
`https://github.com/user-attachments/assets/6a4599de-8e3d-47a1-a222-cda07e75b6d4`.)

The set before it was built from the shoot of the same day, 00:35 (run folder
`shoot-20261214-003544`), on the same spot. That shoot was taken before there were looks, with
the camera that is now the look `december`, and its GIF, attached to issue #9
(`https://github.com/user-attachments/assets/a480a1df-ca17-4748-a02e-bc72ede02569`), shows the
whole screen behind its windows, as the build did then. A build of that run today cuts the GIF's
background (see "The look of the page's pictures"); the four pictures come out the same, byte
for byte. The run has its own photo and film, so `compose --run <its folder> --fresh` builds
that set again and `keep --run <its folder>` makes it the background again. What `keep` put
aside of it is in `TimePlayed_Plus_media\world\` (`kept-until-20261214-113247` and
`film-until-20261214-113247`).

What the page had before (March 2026: three ordinary screenshots and a screen recording) is kept
for comparison in `TimePlayed_Plus_media\reference-march-2026\`. That GIF is also still at
`https://github.com/user-attachments/assets/71e1da8b-2fb6-4b8c-adda-0e8e26598ead`.

## Publishing through the owner's browser

Done once, on 14 December 2026, with the Claude in Chrome extension (in VS Code: `/chrome`),
which works in the owner's own Chrome with the owner signed in. It is the owner's live author
account. Look first without changing anything, tell the owner the plan with every change and
every deletion in it, and start only on a yes. The first time it was much slower than the
owner doing it by hand.

The author console is `https://authors.curseforge.com/#/projects/1489820/media` (the gallery)
and `.../description`. The public page, `https://www.curseforge.com/wow/addons/timeplayed-plus`,
answers a browser (not a script), so the result can be read there.

**The gallery.**

1. `Add media`, then `Upload or Drag Image`, opens the file picker of Windows, which the
   extension cannot use: the page makes a file input that is not on the page and clicks it.
   Before pressing the two buttons, run this in the page once, so that such an input is put on
   the page instead:

       const click = HTMLInputElement.prototype.click
       HTMLInputElement.prototype.click = function () {
           if (this.type !== 'file') return click.apply(this, arguments)
           document.querySelectorAll('input[data-from-click]').forEach(e => e.remove())
           this.setAttribute('data-from-click', '1')
           this.style.cssText = 'position:fixed;left:8px;bottom:60px;z-index:99999'
           document.body.appendChild(this)
       }

   Then find the file input and attach one picture to it with the extension's file upload,
   which takes the picture from the media folder as it is. The site uploads at once and says
   `Images uploaded successfully`. A reload of the page takes the change to `click` away.
   It is worth trying this on a page of one's own first: a button that makes a file input and
   clicks it, served from this computer.
2. One picture at a time, in the order `1-` to `4-`. New pictures go to the end of the gallery
   in the order they arrive, and the old ones are deleted afterwards, so nothing has to be put
   in order.
3. A new picture is called `image-attachment_<letters>.jpg` and has no description and no
   star. The pencil on a picture (it shows while the mouse is over the picture, beside the
   bin) opens a view with Title (128 characters at most), Description (256) and the star
   `Feature Media`, which puts the picture into the gallery at the top of the page. Set all
   three, press `Apply` (`Edit successful`), and go on with the arrow at the right. Select
   what is in the Description field before typing: for a picture without a description the
   field still shows the text of the picture before it.
4. Reload and read the four back. Then delete the old ones: tick them (the box at a picture's
   top left), `Delete (4)`, and confirm in the site's own dialog. The site then said `There was
   an error when deleting the image` and had deleted all four: reload before believing either.

CurseForge stores the pictures smaller (about 250 KB), so a picture on the page can be compared
with a local one by how it looks, not byte for byte.

**The GIF.** This is needed only when the GIF's address changes, which it no longer does (it
was done twice on 14 December 2026: to the attachment of issue #10, and then to the fixed
address). The description's editor is in the mode WYSIWYG (the other is Markdown, which was
not tried). The GIF is the image at the very end. Click it and press the toolbar's image
button: `Insert image URL` opens with the address and the alternative description `Demo`. Put
the new address in and press `Insert` (it changes the picked image and adds none), then `Save`
(`Changes saved successfully`). Right after saving, a reload of the console showed the old
description once more while the public page already had the new one; a minute later the
console had it too.

The text of the description before that change is in
`TimePlayed_Plus_media\page\description-before-2026-12-14.txt`. The extension does not hand
out a page's HTML in encoded form, so that file holds the text with its structure marked, not
the HTML.

Two more things to run in a page. Whether only the address changed in the description, in the
console's page before `Save`:

    const editor = document.querySelector('.tiptap.ProseMirror').editor
    window.before = editor.getHTML()                    // before the image dialog is opened
    editor.getHTML() === window.before.split(OLD_ADDRESS).join(NEW_ADDRESS)   // after Insert: must be true

And the addresses of the gallery pictures, for `published.json`, on the public page:

    JSON.stringify([...new Set([...document.querySelectorAll('img')].map(i => i.getAttribute('src') || '')
        .filter(s => /forgecdn\.net\/attachments\//.test(s)))])

## Comparing and checking

    python tools/shoot/compare.py [--run <run folder>] [--before <run folder>] [--public] [--open]

builds one page, `TimePlayed_Plus_media\compare-<run>\index.html`, that shows the run's four
pictures and its GIF beside the set of March 2026 (`reference-march-2026` in the media folder;
`--reference <folder>` names another), beside an earlier run's with `--before`, and with
`--public` beside what the project page serves at that moment. For every picture it shows the
whole, a piece at full size, and (for the first picture and the GIF) a piece around the
character with the picture's pixel rows written beside it, to read the character's size off.
The GIFs play on the page, and eight pictures of each are laid out beside them. Without `--run`
it takes the latest run, or with `--public` the run `published.json` names.

It also writes the comparison as single pictures into that folder, each showing every version
side by side under its name: `side-by-side-1-windows.jpg` to `side-by-side-4-calendar.jpg` (the
whole of each version, and under it the middle of each, larger), `side-by-side-demo.gif` (the
GIFs playing beside each other in one GIF; this one needs ffmpeg) and
`side-by-side-demo-moments.jpg` (the GIFs at four moments). These are what to send the owner:
the page opens only on the PC, and the owner is not always at it. On 14 December 2026 the
owner asked for comparison pictures, was given the page and the findings in words, and had to
ask again for the pictures.

`--public` answers one question: is the page showing this set? It fetches the five addresses of
`published.json` into the page's own folder `page\`. CurseForge stores a gallery picture
smaller than it was sent (about a sixth of the size, the same 1920 x 1080 pixels), so a picture
counts as the run's when it has the same size in pixels and differs by less than 3 of 255 on
average (`SAME_PICTURE`; a stored-smaller copy measured 0.5, a picture of another shoot at the
same spot 18). The GIF is served as it was uploaded and must be the same file. Every miss is a
line starting with `note:`, and the exit code is then 1.

What the tool cannot measure, whoever looks writes into `notes.txt` in that folder (a line is a
paragraph, `- ` starts a list item, `## ` a heading); the next build puts it at the top of the
page as "What was found". So: build, look at the page's pictures, write `notes.txt`, build
again, show the owner. The lines of 14 December 2026 are an example.

What that comparison found, so that it is not a surprise the next time:

- **The GIF matches the March GIF** in format and in the character's size and place (head at
  row 330 and feet at row 471 of 540, against 331 and 473). The March GIF has black bars in
  every picture, 10 rows at the top and 58 at the bottom; the new one shows the scene there.
- **The still pictures do not match the March stills in the camera's distance.** The look
  `march` is the March GIF's camera, 8.4 yards away, and the March stills were taken from 7.3.
  The character is 192 rows tall of 1080 in the new pictures and 220 in March's (222 in the
  set of the look `december`). To have both, the photo for the still pictures would have to be
  taken from 7.3 yards and the film from 8.4. `Shoot.lua` can take photos at several distances
  in one shoot (`distances` in a look), but the build lays the still pictures over the same
  photo as the GIF, so that would be a change to the build as well. The owner was told on
  14 December 2026.
- The CSV window stands below the character; in March it lay over the character. The Stats
  window stands further right in the GIF than in March's, where the stills have it.

## Who does what

Most of a new set is a command. Two things need the owner, and one more needs the owner's
browser and yes:

| Step | Who | How |
|---|---|---|
| Put the helper into the game folder, take it out | the assistant | `install`, `uninstall`; the owner has to have the game closed |
| The recorder | the assistant | `wait --film` |
| The shoot | **the owner** | in the game: stand well, `/tppshoot`, hands off for two minutes, click the button. Nothing outside the game presses keys in it, on purpose (see "Rules the tool keeps") |
| Build, look, compare | the assistant | `build`, `sheet`, `compare.py` |
| Say that it is right | **the owner** | looks at the comparison page |
| Keep the background | the assistant | `keep` |
| The GIF onto the page | the assistant | `host.py`: the page shows the GIF from a fixed address, so a push is all it takes |
| The four gallery pictures on CurseForge | the assistant in the owner's browser, on the owner's yes | "Publishing through the owner's browser"; CurseForge has no other way |
| Check the page, write it down, commit | the assistant | `compare.py --public`, `published.json`, "The newest set" |

So of a whole new set the owner does this: closes the game for the install, does the shoot,
looks at the comparison page, and says yes to the pictures going into the gallery. Until
14 December 2026 the owner also dragged each new GIF into an issue on GitHub, and the GIF's
new address had to be put into the description; the fixed address, which the owner agreed to
that day, ended both.

## Settings

In `Shoot.lua`:

| Name | Now | Meaning |
|---|---|---|
| `LOOKS` | `march`: 8.4 away, 2.2 down; `december`: 7.3 away, 4 down | the camera's distance and tilt (degrees down) for the photo and the film, by name: see "The look of the page's pictures". A look may list several `distances` instead: photos to choose from (`_world-choices.jpg`), and then no tilt and no film |
| `STANDARD_LOOK` | `march` | the look of a plain `/tppshoot`; `/tppshoot december` takes the other |
| `TILT_SPEED` | `8` | degrees a second at which the camera is tilted |
| `CAMERA.film` | `13` | seconds the view is held after the photo |
| `FROZEN_SESSION` | 47 m 12 s | what "Session:" shows in every picture |
| `WORLD_SETTINGS` | | what stands over heads in the photo |
| `MakeHistory` | | the made-up play time: eleven weeks, the character's own name and three others |

In `shoot.py`:

| Name | Now | Meaning |
|---|---|---|
| `DEMO_SECONDS`, `DEMO_TICK` | `9.6`, `120` | length of the demo GIF and of each of its pictures |
| `DEMO_LEAVES_OUT` | month arrows, two scrolls | steps the demo GIF does not show (by the start of their names) |
| `DEMO_SHOWS` | `march`: 0.684 of the screen, from 0.068 down; `december`: 0.78, from the top | the part of the screen the demo GIF shows behind its windows, for each look: the share of the screen's width and height, and how far down it begins. It is taken from the middle of the width. A look that is not listed gets the whole screen |
| `BEFORE_LOOKS` | `december` | the look of a run whose notes name none |
| `FILM_SECONDS`, `FILM_RATE` | `10.6`, `25/3` | how long and how fast the game is filmed |
| `PAGE_CAPTIONS` | | the gallery captions |
| `overview_spots` | | where the windows stand in the gallery pictures and the GIF |

## Changing what is shot

A sequence is a function in `Shoot.lua` (`SeqDemo`, `SeqCalendar` and so on), called from `Run`.

- `Begin(name, px, width, height, layout)` starts one: every window closed, the made-up history
  fresh. `px` is how many screenshot pixels one unit of the windows gets (1.5 in the demo and
  the CSV export, 2 in the other close-ups); `width` and `height` are the piece of the screen
  the arrangement needs; `layout` gives the top left corner of each window in it, by its short
  name (`Main`, `Stats`, `History`, `Calendar`, `CSV`). The corners are fitted to the windows'
  sizes as they are now, 12 pixels apart.
- `Capture(id, options)` is one step: it puts the windows in place, notes where each one is, and
  takes the black and the white screenshot. `at` is the part the pointer points at in the GIF
  (`spot`: a rectangle, when the part is gone after the click), `click` says the step is the
  result of a click, `hold` how many milliseconds the GIF rests on it.
- The build refers to steps by their ids: `d04`/`d05` (picture 4), `d08` (the other gallery
  pictures), `v01`, `c01`, `c03`, `r03`, `r06`, `e02`, `k00` to `k09`, `check`, `pointer`. A new
  step that should become a picture needs a line in `build` (`picture(...)` or `scene(...)`).
- Each step costs two seconds of the shoot, because the game keeps one screenshot a second.
- Then: the simulator (add the new step's windows to its `want` table), `check_names.py`, and a
  run in the game.

## The look of the page's pictures

The page's first pictures (March 2026) were ordinary screenshots with the whole game UI on
screen, and its demo GIF was a screen recording, so everything in it moved and the addon's time
counted up. The owner wants the new ones to look like those, without the game UI, and the demo
GIF "just like the old gif". What that takes:

- **The camera of the March GIF: the look `march`, the standard.** 8.4 yards from the character
  and 2.2 degrees down, both measured on that GIF on 14 December 2026 (below). The game's own
  view looks 10 degrees down, which shows much floor and the character from above.
- **The cut of the March GIF.** That GIF did not show the whole screen. It was a recording of
  the upper middle of it: 68.4% of the screen's width and height, beginning 7% down. So the
  character is large in it and stands low, and stairs and banners fill the picture. The build
  does the same to the demo GIF's background (`DEMO_SHOWS`): the film and the photo are cut to
  that part and enlarged, and the windows are laid over the result at the size they always had.
  The still pictures show the whole photo, as the March screenshots showed the whole screen.
- **Close in front of scenery that rises behind the character.** A wide open square looks empty.
- **Everything alive in the GIF**, and the time running.
- **The character's own name, title and guild** over its head, nobody else's.

The other look, `december`, is the camera of the shoot of 14 December 2026, 00:35, whose set
was on the page before the newest one: 7.3 yards away, which is where the March screenshots (not the GIF) were taken from, and 4 degrees down.
Its demo GIF is cut so that the character is as large in it, and as low, as in the March GIF.
The owner finds this look good too and wants it kept: `/tppshoot december`. A shoot's notes name
its look, and so does `kept.json`. A run from before there were looks counts as `december`.

How the March GIF was measured, so that it can be done again for another picture:

- **Which part of the screen it shows.** Pieces of the game's own UI stand at fixed places: the
  player frame, an action button, the head of the quest list. Finding the same three in a
  screenshot of that day and in a frame of the GIF gives the scale (0.735 GIF pixels for one
  pixel of the screen) and where the middle of the screen is in the GIF. The camera turns about
  the character's head, so the head is at the middle of the screen; in the March GIF that is
  almost two thirds of the way down the picture.
- **The distance.** The character's height on the screen is about 1626 / distance pixels at
  1080 pixels of height (223 pixels at 7.29). In the March GIF it is 142 pixels, which are 193
  of the screen: 8.4 yards.
- **The tilt.** Somebody who walks over level ground toward the camera, or away from it, grows
  and shrinks in the picture. A line through their feet and a line through the tops of their
  heads, over all the frames, meet at the height the camera looks from, where a figure would
  have no height left: the picture's horizon. How far that lies above the middle of the screen,
  divided by the focal length (1102 pixels at 1080 pixels of height), is the tangent of the
  tilt. The March GIF: 43 pixels of the screen, 2.2 degrees. The film of 14 December 2026,
  00:35: 74 pixels, 3.8 degrees, for the 4 that were asked. It has to be one figure in different frames.
  Two different figures do not do, because they differ in height: the owner's character is
  shorter than the city's guards and residents.
- The March screenshots, measured more roughly, were taken from 7.3 yards with the camera level.

The first shoot with the look `march` (14 December 2026, 10:15, run `shoot-20261214-101521`,
on the same spot as the shoot before it) came out as measured: camera distance 8.39; in the
demo GIF the top of the character's head at 330 and its feet at 471 of 540 pixels, where the
March GIF has 331 and 473; the horizon on the same line, 310. The tilt was checked against
things that stand still: the two guards at the foot of the stairs were in the photo of the
shoot before, whose tilt was known from the walking figure, so how far away they stand was
known, and their feet are in the new photo where a tilt of 2.2 degrees puts them, to 1 pixel.
The build's rough reading said 2.8.

The character's size and place on the screen say nothing about the tilt: the camera turns about
the character's head.

The build's own reading of the tilt (from the picture before the tilt and the photo) is rough,
good to a degree or so. The camera also moves down as it tilts, so what is near it sinks less
in the picture than what is far, and the reading comes out high. At first it looked at the
whole width of the picture, read 5.8 for a camera at 3.8, and led to the belief that the camera
only moves three quarters of what is asked. That was wrong: it moves what is asked.

## What went wrong on the way, and what handles it now

Each of these cost a run in the game. They are the reason for parts of the code that might look
unnecessary.

| What happened | Why | What handles it |
|---|---|---|
| A white ring in every window picture | Another addon draws a ring at the mouse pointer on the topmost layer (`TOOLTIP`, level 9999), above any backdrop | The whole UI goes see-through for the window pictures and only what belongs in them stays solid; `find_strays` reports whatever is left |
| The camera on the ground, looking up | `MoveViewDownStart(speed)` jumps as far as it would have come since the game last heard of tilting. It must be announced with a speed of 0 and started in the next frame | `TiltBy` in `Shoot.lua`; the simulator's camera has the same quirk |
| `<Away>` before the name | The game had marked the character AFK | `/tppshoot` refuses to start and says why |
| The owner stopped a good run | The camera first goes behind the character, which looked like a photo of its back | The start line in chat says so; say it to the owner too |
| The GIF looked lifeless | Windows over one photo: nothing moved | The film as the GIF's background, and the `clock` steps |
| Somebody rode through the picture | The world is alive | In the GIF that is welcome now. If someone blocks the character, Esc and again |
| The film showed the editor, not the game | Filming the screen films whatever lies in front | Only the game's own window is filmed (`gfxcapture`) |
| The recorder announced a shoot that was already built | It did not know the shoot had been collected | `wait` ignores a saved shoot whose folder already holds `shoot.json` |
| A setting name the game no longer has | Written from memory | `check_names.py` |
| The instructions said the camera tilts only three quarters of what is asked | The build read the tilt from the whole width of the picture, where trees and banners near the camera sink less than far scenery | The reading looks at the middle only and says it is rough; a walking figure in the film gives the real tilt ("The look of the page's pictures") |
| The new GIF looked unlike the March one although the camera was nearly the same | The March GIF was a recording of a part of the screen, the new one showed all of it | `DEMO_SHOWS`: the demo GIF's background is cut the same way |

Things that are simply so, and that the code is built around:

- The game names screenshots by the second and keeps one per second at most. Hence one step a
  second, and hence the film for anything that has to move.
- Nothing reads the camera's tilt or turn. The setting `cameraSavedPitch` is not a live reading.
  Zooming is relative and takes a moment (`ServeZoom` asks, waits for the camera to rest, and
  looks again). An addon cannot move or turn the character, so the owner chooses where it stands.
- Filming is done with ffmpeg's `gfxcapture`, which films one window. The sources that film the
  screen (`ddagrab`, `gdigrab`) must not be used: see the table.
- The owner's game has Contrast at 60, which bends the colours of screenshots a little. That is
  why the exactness check reads about 2 of 255 in the real game and 0.35 in the simulator. It is
  harmless.
- `UIParent:Hide()` and `:Show()` are not allowed during a fight. A fight therefore ends the
  shoot at the moment it starts, while showing is still allowed.
- The game writes TGA when the setting `screenshotFormat` is `tga`. The picture before the tilt
  is a JPEG on purpose: the recorder starts filming at a lossless photo of the world, and must
  not start at that one.

## Rules the tool keeps

Keep them when changing it.

- Nothing outside the game sends it clicks or keys. The windows are driven by the addon's own
  Lua, the screenshots are the game's own `Screenshot()`, and the film only looks at the window.
- The real play history is never written to, and a copy of it is put aside at every install.
- Of the game's Screenshots folder, which holds the owner's own pictures, only the shoot's files
  are touched: those whose time stamps stand in the shoot's notes.
- What the shoot changes in the game is put back when it ends, however it ends. The one
  exception is which way the camera looks: it ends behind the character, 10 degrees down, at
  the distance the owner had.
- The media folder stays out of the repository and out of synced folders.

## Testing without the game

    python -m venv ..\tpp-venv
    ..\tpp-venv\Scripts\pip install lupa pillow numpy
    ..\tpp-venv\Scripts\python tools/shoot/sim_shoot.py

(lupa 2.x, whose `lupa.lua51` is the game's Lua version; ffmpeg is needed here too.)

The simulator loads the addon's real `Core` files and the real `Shoot.lua` into Lua 5.1, gives
them a stand-in game (frames, anchors, a clock, a camera, settings, another addon's ring), draws
every `Screenshot()` as a simple picture, makes a pretend film, and runs the real `collect`,
`build` and `keep` on the result, in the system's temp folder. It prints one line for each thing
it checked: 68 for a full shoot and up to 20 more for the build. Its options are different ways
for a shoot to go; the top of `sim_shoot.py` lists them. After any change, to the tool or to the
addon's windows, run at least:

    sim_shoot.py --keep --tga          a full shoot, lossless screenshots, keeping a background
    sim_shoot.py --look december --keep    the same with the other look
    sim_shoot.py --quick --keep        the short trial
    sim_shoot.py --refusals            the cases in which a shoot must not start
    sim_shoot.py --fight-at 30         a fight in the middle
    sim_shoot.py --stop-at 20          /tppshoot stop
    sim_shoot.py --esc-at 40           the Esc key
    sim_shoot.py --short-film          a film too short, played in a loop
    sim_shoot.py --no-film             no recorder
    sim_shoot.py --stubborn-ring       something the build has to report

What it cannot show: anything about the game it was not told. Its camera does what its writer
believed the game's does. The ring and the camera on the ground, in the table above, both passed
the simulator before they failed in the game, and were then built into it. So after a change to
what the shoot asks of the game, look the calls up (`check_names.py`, and the game's
documentation at warcraft.wiki.gg), and treat the first real run as the test: tell the owner
beforehand that it is one, and what they will see.

    python -I tools/shoot/check_names.py <folder with the lists>

Its header says where the lists come from. After a game patch, run it against the new lists.

## Not verified

- The Esc key has only run in the simulator.
- The shoot has only run on retail, at 1920 x 1080, with the owner's UI addons. The addon's
  other game versions have no `Shoot.lua` run behind them.
- Whether GitHub keeps an attachment when its issue is deleted. Closed issues keep theirs. (The
  page has not shown an issue's attachment since 14 December 2026.)
- The fixed address has served one GIF so far. That a second one reaches visitors within
  minutes rests on GitHub's five minutes of caching, and on each browser keeping its copy no
  longer than that; it has not been seen yet. `host.py` waits for the address and says so if
  the new GIF is not served in time.
- The close-ups have the character and its name behind the window's text. They are not on the
  page; if they are ever wanted there, look at them first.
- `/tppshoot december` has only run in the simulator. The camera it sets is the one the shoot of
  14 December 2026, 00:35 (the set before the newest) was taken with.
- Publishing through the owner's browser has been done once. The editor's Markdown mode and a
  gallery that needs its pictures put in order have not been tried.
- `compare.py` has run on the sets of 14 December 2026 only, and has no test of its own. A
  page that cannot be reached, or an address that is wrong, shows as a `note:` (that has
  happened: a wrong folder number in an address gave 404).
- The look `march` has run in the game once, on one spot. How it compares with the March GIF
  is in `TimePlayed_Plus_media\compare-gif-march-vs-december\compare.html`.
- What the windows show changes with the day and the hour of a shoot: the made-up play time is
  laid out by weekday, and a made-up session of today is left out while it could not have
  happened yet. A shoot in the morning shows only the running session as today's play time.
