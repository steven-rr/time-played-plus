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
    python tools/shoot/shoot.py build                              # over the kept background; --fresh: over this shoot's own photo
    python tools/shoot/shoot.py sheet                              # see what the GIFs show
    python tools/shoot/shoot.py keep                               # only after build --fresh: makes that photo the kept background
        publish what is in  ..\TimePlayed_Plus_media\shoot-<time>\out\for-the-page
    python tools/shoot/shoot.py uninstall                          # game closed, when no more shoots follow

Each step is explained under "Doing a shoot". If the addon's windows have changed since the last
pictures, read "When to do it again" first.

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
the page showed before), `page\` (drafts of text for the page) and `preview-first-run\` (a
retouched preview of the first shoot, not for publishing).

## The pieces

| File | Runs | Does |
|---|---|---|
| `Shoot.lua` | inside the game, as part of the addon's game copy | `/tppshoot`: frames and takes the photo of the world, then shows the addon's windows with made-up play time and photographs every step |
| `shoot.py` | on the PC | puts the helper into the game folder and takes it out, films the game window during the shoot, collects the screenshots, builds the pictures and GIFs |
| `sim_shoot.py` | on the PC, without the game | runs the real `Shoot.lua` and the real addon files against a stand-in game, then the real build: the test |
| `check_names.py` | on the PC | looks up every game function and setting `Shoot.lua` uses in the game's own lists |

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
owner's; step 7 is the owner's with the assistant's help.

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
   of it. The page's pictures have stairs and banners rising behind the character. About 8 yards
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
- With the shoot's own photo: how far down the camera looks.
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
`_all-steps.jpg` (no window may lie over another), and compare with what the page had before if
the look matters (see "The look of the page's pictures"). Show the owner: open the folder and
the GIF for them (a GIF plays in a browser).

**6. Keep the background, if this shoot's photo is the one to use from now on.**

    python tools/shoot/shoot.py keep

`keep` takes the latest run (`--run <path>` names another) and makes its photo and its film the
kept background. Keep only a run whose `build --fresh` said `The whole scene moves`: the film
kept before is put aside in any case, and a run without a film leaves the background without
one, without saying so. `--zoom N` matters only for a shoot that took photos at several camera
distances: it picks the one nearest N. Afterwards run `compose` and look for `Background: the
kept photo` and `The whole scene moves`.

**7. Publish** (the owner's accounts; the assistant can only prepare and check):

1. CurseForge, the project's image gallery: take the old pictures out and put in `1-` to `4-`,
   each with its line from `captions.txt` as title and as description.
2. The GIF does not go into the gallery (2 MB limit there). Open a new issue at the repository
   on GitHub (any title), drag `demo.gif` into its text box, wait until a line starting with
   `![demo](https://github.com/user-attachments/assets/` appears, submit the issue, then close
   it. Close, do not delete: a closed issue keeps its attachment.
   `gh issue list --state all --limit 3 --json number,title,body` shows the address.
3. In the CurseForge description, which is written in Markdown, the GIF is the line
   `![Demo](https://github.com/user-attachments/assets/...)`: put the new address into it.
4. It is worth downloading the address once and comparing the file with the local one, byte for
   byte.
5. Put the new date, run, place, character, issue number and address into "The newest set"
   below.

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
   the front (`FlipCameraYaw`), goes to distance 7.3, and sinks to a lower tilt. One JPEG is
   taken before the tilt, to measure the tilt from afterwards; then the photo, as a lossless
   TGA; then the view is held for 13 seconds for the film.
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
  its place, and the pointer's targets move along. It has the format of the GIF it replaced: the
  whole screen at half size, 80 pictures of 120 ms. To fit 9.6 seconds it leaves out the month
  arrows and the last two scrolls (`DEMO_LEAVES_OUT`); the calendar then keeps its picked days,
  as it would have without the arrows. The three lines of time in the main window are taken from
  the `clock` step of each picture's second, so the time runs. The background of each picture is
  the film's picture for that moment, so the whole scene moves. Pixels that change by less than
  6 levels from one picture to the next keep their value: filmed pictures flicker a little, and
  this keeps the file small (about 2 MB; GitHub takes 10).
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
when and where in the game the photo was taken; it does not say which character it shows.

On another computer nothing is kept until the `world` folder is copied there or a shoot is kept
there.

## The newest set, 14 December 2026

The four gallery pictures and the GIF were built from the shoot of 14 December 2026, 00:35 (run
folder `shoot-20261214-003544`), taken in Silvermoon City with the character Woldorogue; it is
the kept background. Its GIF is attached to issue #9 of the repository:

    ![Demo](https://github.com/user-attachments/assets/a480a1df-ca17-4748-a02e-bc72ede02569)

What the page had before (March 2026: three ordinary screenshots and a screen recording) is kept
for comparison in `TimePlayed_Plus_media\reference-march-2026\`. That GIF is also still at
`https://github.com/user-attachments/assets/71e1da8b-2fb6-4b8c-adda-0e8e26598ead`.

## Settings

In `Shoot.lua`:

| Name | Now | Meaning |
|---|---|---|
| `CAMERA.distances`, `CAMERA.use` | `{ 7.3 }`, `7.3` | camera distance for the photo. Several distances give several photos to choose from (`_world-choices.jpg`); filming and tilting only happen with a single one |
| `CAMERA.tilt` | `4` | how far down the camera should look, in degrees. What it really reaches is less: see below |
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

The page's first pictures (March 2026) were ordinary screenshots: the camera almost at the
character's own height, the character close in front of stairs and banners, the whole game UI
on screen. The demo GIF was a screen recording, so everything in it moved and the addon's time
counted up. The owner wants the new ones to look like those, without the game UI:

- **Distance 7.3.** The character's height on a 1080-pixel screen is about 1609 / distance
  pixels; it was about 220 in March.
- **A low camera.** The game's view looks 10 degrees down, which shows much floor and the
  character from above. March was about 3 to 4 degrees, judged by how flat the rings of the
  paving look. The shoot asks for 4 and reaches about 5.5: the tilt moves roughly three quarters
  of what is asked. To go lower, ask for more (or put that factor into `TiltBy`), and read the
  measured tilt after the next run with `build --fresh`. The measurement takes the picture's
  focal length as 1102 pixels at 1080 pixels of height, which is an assumption: trust it for
  comparing runs more than for the number itself.
- **Close in front of scenery that rises behind the character.** A wide open square looks empty.
- **Everything alive in the GIF**, and the time running.
- **The character's own name, title and guild** over its head, nobody else's.

The character's size and place on the screen say nothing about the tilt: the camera turns about
the character's head.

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
it checked: 67 for a full shoot and up to 18 more for the build. Its options are different ways
for a shoot to go; the top of `sim_shoot.py` lists them. After any change, to the tool or to the
addon's windows, run at least:

    sim_shoot.py --keep --tga          a full shoot, lossless screenshots, keeping a background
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
- Whether GitHub keeps an attachment when its issue is deleted. Closed issues keep theirs.
- The close-ups have the character and its name behind the window's text. They are not on the
  page; if they are ever wanted there, look at them first.
- The camera is still about 2 degrees higher than in March.
