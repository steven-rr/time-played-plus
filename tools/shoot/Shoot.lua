-- Picture shoot for TimePlayed+. A development tool: it is never part of a release.
-- tools/shoot/shoot.py copies this file into a game folder and takes it out again.
--
-- /tppshoot takes everything the project page's pictures and GIFs are made from, in about two
-- minutes: it shows the addon's windows with made-up play time in a fixed arrangement, steps them
-- through what a player would click, and takes a screenshot of every step.
-- /tppshoot december is the same shoot with another camera (see LOOKS), /tppshoot test a short
-- trial, /tppshoot stop (or Esc) ends a shoot.
--
-- How the pictures come out clean:
--   * One photo of the game world is taken first, with the whole game UI hidden and no name on
--     screen but the character's own.
--     The script frames it by itself (see CAMERA and LOOKS): from the character's front, at a set
--     distance and tilt, so it looks the same wherever and whenever it is taken. The camera's
--     distance is put back afterwards.
--   * Every step of the windows is photographed twice, once over black and once over white. From
--     those two, how the windows look over ANY background can be worked out exactly, so shoot.py
--     lays them over the world photo wherever it likes, without a second visit to the game.
--   * While the windows are photographed nothing else of the game's UI can be seen, whatever layer
--     another addon draws on (see OnlyTheWindows).
--   * The play time shown is made up. While the shoot runs TPP.db is swapped for a stand-in; the
--     real history is never written to, and it is put back before anything can be saved.
--   * Nothing is clicked for real: the windows are driven through their own handlers.
--
-- What it wrote down about each screenshot goes into the saved variable TimePlayed_PlusShootDB
-- (one JSON text), which the game saves at the reload that ends the shoot.

local addonName, TPP = ...
if not TPP or not TPP.Data or not TPP.MainUI then return end

local Data, Utils, L = TPP.Data, TPP.Utils, TPP.L
local MANIFEST = "TimePlayed_PlusShootDB"
local FROZEN_SESSION = 47 * 60 + 12 -- what "Session:" shows in every picture
local ahead = 0 -- seconds the made-up session is ahead of that, for the pictures of the running time (SeqClock)

local runner = CreateFrame("Frame") -- no parent, so it keeps running while the game's UI is hidden
local co, waitFor, stopAsked
local manifest, undo, t0
local stage, shade, catcher, cursorFrame, doneFrame
local uiHeldUp -- the game's UI is still hidden, because a fight kept it from being brought back
local zoomGoal -- the camera distance being worked toward (see ServeZoom)
local cam -- what the shoot did to the camera and has still to undo
local loadedAt = GetTime()

-- ===== small things =====

local function Say(text)
    print("|cffffd100TimePlayed+ shoot|r: " .. text)
end

local function Log(text)
    if manifest then
        manifest.log[#manifest.log + 1] = string.format("%.2f %s", GetTime() - t0, text)
    end
end

-- an action that must be undone when the shoot ends, however it ends
local function Later(fn)
    undo[#undo + 1] = fn
end

local function RestoreAll()
    if not undo then return end
    for i = #undo, 1, -1 do
        local ok, err = pcall(undo[i])
        if not ok then Log("restore step failed: " .. tostring(err)) end
    end
    undo = nil
end

-- JSON, enough of it for the notes: numbers, text, true/false, lists and tables with text keys
local function Json(value, out)
    local kind = type(value)
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            out[#out + 1] = "null"
        elseif value == math.floor(value) and math.abs(value) < 1e15 then
            out[#out + 1] = string.format("%d", value)
        else
            out[#out + 1] = string.format("%.4f", value)
        end
    elseif kind == "boolean" then
        out[#out + 1] = value and "true" or "false"
    elseif kind == "string" then
        out[#out + 1] = '"' .. value:gsub('[%c"\\]', function(c)
            if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
            return string.format("\\u%04x", c:byte())
        end) .. '"'
    elseif kind == "table" then
        local n = #value
        local list = n > 0 or next(value) == nil
        if list then
            for k in pairs(value) do
                if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then list = false break end
            end
        end
        if list then
            out[#out + 1] = "["
            for i = 1, n do
                if i > 1 then out[#out + 1] = "," end
                Json(value[i], out)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for k in pairs(value) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            out[#out + 1] = "{"
            for i, k in ipairs(keys) do
                if i > 1 then out[#out + 1] = "," end
                Json(k, out)
                out[#out + 1] = ":"
                local v = value[k]
                if v == nil then v = value[tonumber(k)] end
                Json(v, out)
            end
            out[#out + 1] = "}"
        end
    else
        out[#out + 1] = "null"
    end
end

local function WriteManifest(status, problem)
    if not manifest then return end
    manifest.status = status
    manifest.problem = problem
    manifest.finished = time()
    local out = {}
    local ok, err = pcall(Json, manifest, out)
    _G[MANIFEST] = ok and table.concat(out) or ('{"status":"error","problem":"notes could not be written: ' .. tostring(err):gsub('[%c"\\]', " ") .. '"}')
end

-- ===== waiting (the shoot is one coroutine, resumed from the runner's OnUpdate) =====

local function Wait(condition)
    waitFor = condition
    coroutine.yield()
    if stopAsked then error("stopped", 0) end
end

local function WaitFrames(count)
    local left = count
    Wait(function() left = left - 1; return left < 0 end)
end

local function WaitSeconds(seconds)
    local untilTime = GetTime() + seconds
    Wait(function() return GetTime() >= untilTime end)
end

-- ===== where things are, in screenshot pixels =====

local physW, physH, pxPerRoot

local function Measure()
    physW, physH = GetPhysicalScreenSize()
    -- UIParent covers the screen; its height in root units is what the screen's pixels are spread over
    local rootH = UIParent:GetHeight() * UIParent:GetEffectiveScale()
    pxPerRoot = physH / rootH
end

-- left, top, width, height of anything on screen, measured from the screenshot's top left corner
local function RectOf(region)
    if not region then return nil end
    local left, bottom, width, height
    if region.GetScaledRect then
        left, bottom, width, height = region:GetScaledRect()
    end
    if not left then
        local scale = (region.GetEffectiveScale and region:GetEffectiveScale())
            or (region.GetParent and region:GetParent() and region:GetParent():GetEffectiveScale()) or 1
        local l, b, w, h = region:GetRect()
        if not l then return nil end
        left, bottom, width, height = l * scale, b * scale, w * scale, h * scale
    end
    return {
        x = left * pxPerRoot,
        y = physH - (bottom + height) * pxPerRoot,
        w = width * pxPerRoot,
        h = height * pxPerRoot,
    }
end

-- ===== the addon's windows and their parts =====

local function Window(name)
    return _G["TimePlayed+" .. name .. "Frame"]
end

-- the list of days is the one styled frame without a name; it exists once it has been opened
local function DayList()
    for _, frame in ipairs(TPP.frames) do
        if not frame:GetName() then return frame end
    end
end

local function Children(frame)
    return { frame:GetChildren() }
end

local function ButtonWithText(frame, text)
    for _, child in ipairs(Children(frame)) do
        if child:IsObjectType("Button") and child.GetText and child:GetText() == text then
            return child
        end
    end
    error("no button '" .. tostring(text) .. "' in " .. tostring(frame:GetName()), 0)
end

-- a calendar arrow, by its sign
local function Arrow(frame, sign)
    for _, child in ipairs(Children(frame)) do
        if child.label and child.label.GetText and child.label:GetText() == sign then return child end
    end
    error("no arrow " .. sign, 0)
end

-- a day of the month on screen, by its key "YYYY-MM-DD"
local function CalendarCell(key)
    for _, child in ipairs(Children(Window("Calendar"))) do
        if child.number and child.key == key and child:IsShown() then return child end
    end
end

-- a day in the list of days, by the moment that day starts
local function ListCell(dayStart)
    local list = DayList()
    if not list then return nil end
    for _, child in ipairs(Children(list)) do
        if child.weekday and child.day == dayStart and child:IsShown() then return child end
    end
end

-- The parts of the History lines are not kept anywhere the shoot can reach, but each is anchored
-- to its line's text: the date button to the date, the "recovered" hover area to the Start text.
-- Returns the lines that have such a part, top line first.
local function HistoryParts()
    local history = Window("History")
    local byTop = {}
    for _, child in ipairs(Children(history)) do
        local _, anchor = child:GetPoint(1)
        if anchor and anchor ~= history and anchor.IsObjectType and anchor:IsObjectType("FontString")
            and child:IsShown() and anchor:GetTop() then
            local top = math.floor(anchor:GetTop() + 0.5)
            local line
            for _, known in ipairs(byTop) do
                if math.abs(known.top - top) <= 3 then line = known end
            end
            if not line then
                line = { top = top }
                byTop[#byTop + 1] = line
            end
            if child:IsObjectType("Button") then
                line.day, line.date = child, anchor
            else
                line.why, line.start = child, anchor
            end
        end
    end
    table.sort(byTop, function(a, b) return a.top > b.top end)
    return byTop
end

local function LineWith(part)
    for _, line in ipairs(HistoryParts()) do
        if line[part] then return line end
    end
    error("no History line with a " .. part .. " part is on screen", 0)
end

-- the small "x" controls of the edit view, top line first
local function DeleteControls()
    local history = Window("History")
    local found = {}
    for _, child in ipairs(Children(history)) do
        if child:IsObjectType("Button") and child:IsShown() and child:GetWidth() < 20 then
            local label = child:GetRegions()
            if label and label.GetText and label:GetText() == "x" then found[#found + 1] = child end
        end
    end
    table.sort(found, function(a, b) return a:GetTop() > b:GetTop() end)
    return found
end

-- ===== made-up play time =====

local story -- what the made-up history holds that the steps refer to

local function MakeHistory(now)
    local seed = 20261213
    local function rnd()
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
    end
    local function between(low, high)
        return low + math.floor(rnd() * (high - low + 1))
    end

    -- the day that "today" is for the addon starts at 6 AM
    local t = date("*t", now)
    local today = time({ year = t.year, month = t.month, day = t.day, hour = 6 })
    if now < today then
        t = date("*t", today - 12 * 3600)
        today = time({ year = t.year, month = t.month, day = t.day, hour = 6 })
    end
    local base = date("*t", today)
    local function dayStart(ago)
        return time({ year = base.year, month = base.month, day = base.day - ago, hour = 6 })
    end
    local function at(ago, hour, minute, second)
        -- a clock time of that day; hours before 6 belong to the night that follows
        local shift = hour < 6 and 86400 or 0
        return dayStart(ago) + shift + (hour - 6) * 3600 + minute * 60 + second
    end

    local main = Utils.GetCharacterKey()
    local realm = main:match(" %- (.+)$")
    local alts = {}
    for _, name in ipairs({ "Woldomage", "Wchi", "Woldosauros", "Woldorogue" }) do
        local key = realm and (name .. " - " .. realm) or name
        if key ~= main and #alts < 3 then alts[#alts + 1] = key end
    end
    local function who()
        local roll = rnd()
        if roll < 0.62 then return main elseif roll < 0.82 then return alts[1] elseif roll < 0.94 then return alts[2] end
        return alts[3]
    end

    local sessions = {}
    local function add(start, duration, character, afk, extra)
        local session = { startTime = start, duration = duration, afkDuration = afk or 0, character = character }
        if extra then for k, v in pairs(extra) do session[k] = v end end
        sessions[#sessions + 1] = session
        return session
    end

    -- eleven weeks of ordinary play: most evenings, longer at the weekend, some afternoons
    for ago = 75, 6, -1 do
        if ago ~= 16 then
            local weekday = date("*t", dayStart(ago) + 6 * 3600).wday
            local weekend = weekday == 1 or weekday == 7
            if rnd() < (weekend and 0.94 or 0.78) then
                local start = dayStart(ago) + between(12 * 3600 + 600, 15 * 3600 + 2400)
                local duration = between(35 * 60, (weekend and 260 or 170) * 60)
                if rnd() < 0.07 then duration = math.floor(duration * 1.7) end
                add(start, duration, who(), rnd() < 0.3 and between(120, 840) or 0)
                if rnd() < (weekend and 0.55 or 0.18) then
                    local early = dayStart(ago) + between(5 * 3600, 8 * 3600)
                    local room = start - early - 1800
                    add(early, math.min(between(25 * 60, (weekend and 190 or 75) * 60), room), who(), 0)
                end
            end
        end
    end

    -- sixteen days ago: time lost to a crash and found the same day, so its day is certain
    add(at(16, 13, 20, 15), 6120, main, 0)
    add(at(16, 18, 42, 8), 3484, main, 0, { recovered = true, from = at(16, 15, 2, 15), found = at(16, 19, 40, 12) })
    add(at(16, 19, 40, 12), 4831, main, 180)

    -- The last six days tell the story of the "?": an evening of play that was lost (the PC was
    -- switched off with the game open), found three days later. Nothing of the main character is
    -- on record in between, so it could have been on any of those days.
    local lastSaved = add(at(5, 20, 5, 11), 6689, main, 0)
    local from = lastSaved.startTime + lastSaved.duration
    add(at(3, 19, 41, 3), 2892, alts[1], 0)
    local found = at(2, 20, 18, 57)
    local lost = add(found - 9678, 9678, main, 0, { recovered = true, from = from, found = found })
    add(found, 3764, main, 0)
    add(at(1, 19, 22, 40), 7985, main, 360)
    add(at(1, 22, 5, 18), 2091, alts[2], 0)

    -- today, before the session that is running
    local free = now - FROZEN_SESSION - 900
    if at(0, 10, 14, 22) + 2289 < free then add(at(0, 10, 14, 22), 2289, main, 0) end
    if at(0, 14, 31, 47) + 5253 + 240 < free then add(at(0, 14, 31, 47), 5253, main, 240) end

    table.sort(sessions, function(a, b) return a.startTime < b.startTime end)
    story = { lost = lost, moveTo = dayStart(4), today = today, dayStart = dayStart, main = main }
    return sessions
end

-- the made-up history replaces what the addon reads; the real one is never written to
local realDb, realDuration, realSave, realSavePending

local function PutBackData()
    if realDb then
        TPP.db = realDb
        realDb = nil
    end
    if realDuration then Data.GetSessionDuration, realDuration = realDuration, nil end
    if realSave then Data.SaveSession, realSave = realSave, nil end
    if realSavePending then Data.SavePendingSession, realSavePending = realSavePending, nil end
    Data.InvalidateCache()
end

local function FreshData()
    local real = realDb or TPP.db
    local global = {}
    for key, value in pairs(real.global) do global[key] = value end
    global.sessions = MakeHistory(time())
    global.serverCheckpoints = {}
    global.pendingSession = nil
    if not realDb then
        realDb = TPP.db
        -- a logout in the middle of the shoot must save the real session into the real history
        realSave, realSavePending, realDuration = Data.SaveSession, Data.SavePendingSession, Data.GetSessionDuration
        Data.SaveSession = function(_, ...)
            local save, db = realSave, realDb
            PutBackData()
            return save(db, ...)
        end
        Data.SavePendingSession = function(_, ...)
            local save, db = realSavePending, realDb
            PutBackData()
            return save(db, ...)
        end
        Data.GetSessionDuration = function() return FROZEN_SESSION + ahead end
    end
    TPP.db = setmetatable({ global = global }, { __index = realDb })
    TPP.characterFilter = nil
    if TPPCharCheckbox then TPPCharCheckbox:SetChecked(false) end
    Data.InvalidateCache()
end

-- ===== the stage =====

local seq -- the sequence being shot: name, pixels per window unit, where its windows stand

local function BuildStage()
    if stage then return end
    -- everything of the game is behind this; the addon's windows are lifted above it
    stage = CreateFrame("Frame", nil, UIParent)
    stage:SetFrameStrata("FULLSCREEN")
    stage:SetFrameLevel(0)
    stage:SetAllPoints(UIParent)
    shade = stage:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 1)
    stage:Hide()

    -- keeps the real mouse from pointing at anything while the windows are driven by the script
    catcher = CreateFrame("Frame", nil, UIParent)
    catcher:SetFrameStrata("TOOLTIP")
    catcher:SetFrameLevel(9000)
    catcher:SetAllPoints(UIParent)
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    catcher:SetScript("OnMouseWheel", function() end)
    catcher:Hide()

    -- the game's own pointer, photographed once so the GIFs can show it moving
    cursorFrame = CreateFrame("Frame", nil, UIParent)
    cursorFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    local pointer = cursorFrame:CreateTexture(nil, "ARTWORK")
    pointer:SetAllPoints()
    pointer:SetTexture("Interface\\Cursor\\Point")
    cursorFrame:Hide()
end

-- Other addons draw above everything else: a ring around the mouse pointer, for one, sits on the
-- topmost layer there is, where no backdrop can be put in front of it. So for the pictures of the
-- windows the whole of the game's UI is made see-through, and only what belongs in the pictures is
-- told not to follow: the backdrop, the addon's windows, the explanation box and the pointer.
local solid -- what was told so, each with how it was before

local function Solid(frame)
    if solid and solid[frame] == nil then
        solid[frame] = frame:IsIgnoringParentAlpha()
        frame:SetIgnoreParentAlpha(true)
    end
end

local function OnlyTheWindows()
    local alpha = UIParent:GetAlpha()
    solid = {}
    Later(function()
        UIParent:SetAlpha(alpha)
        for frame, was in pairs(solid) do frame:SetIgnoreParentAlpha(was) end
        solid = nil
    end)
    UIParent:SetAlpha(0)
    Solid(stage)
    Solid(cursorFrame)
    Solid(GameTooltip)
end

local function SetShade(level)
    shade:SetColorTexture(level, level, level, 1)
end

-- The windows' own scale is set so that one of their units is exactly this many screenshot pixels
local function ScaleFor(px)
    return px / (pxPerRoot * UIParent:GetEffectiveScale())
end

-- puts every window of the sequence where it belongs, at its size, above the stage
local function Arrange()
    local scale = ScaleFor(seq.px)
    Utils.ApplyScale(scale) -- also reaches windows that were only just made (the list of days, the CSV box)
    for _, frame in ipairs(TPP.frames) do
        Solid(frame)
        local name = frame:GetName()
        local spot = name and seq.layout[name:match("^TimePlayed%+(%a+)Frame$") or ""]
        if spot and frame:IsShown() then
            frame:ClearAllPoints()
            local unit = frame:GetEffectiveScale() * pxPerRoot
            frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (seq.x + spot[1]) / unit, -(seq.y + spot[2]) / unit)
        end
        if name then
            -- the edit view moves History to another layer by itself; keep all of them above the stage
            frame:SetFrameStrata("FULLSCREEN")
            frame:SetFrameLevel(20)
        end
    end
    local list = DayList()
    if list then
        -- a real click elsewhere would close the list (the addon listens for that while it is open)
        list:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end
end

local function Begin(name, px, width, height, layout)
    -- a sequence that is too big for this screen is shot a little smaller
    local fit = math.min(1, (physW - 48) / width, (physH - 48) / height)
    if fit < 1 then
        Log(name .. " does not fit at " .. px .. " px per unit; shot at " .. string.format("%.3f", px * fit))
        px, width, height = px * fit, width * fit, height * fit
        local scaled = {}
        for key, spot in pairs(layout) do scaled[key] = { spot[1] * fit, spot[2] * fit } end
        layout = scaled
    end
    seq = { name = name, px = px, x = 24, y = 24, w = math.floor(width), h = math.floor(height), layout = layout }
    manifest.sequences[name] = { px = px, x = seq.x, y = seq.y, w = seq.w, h = seq.h }

    -- every sequence starts from the same made-up history and with every window closed
    ahead = 0
    GameTooltip:Hide()
    for _, frame in ipairs(TPP.frames) do frame:Hide() end
    FreshData()
    local tip = manifest.tipScale * ScaleFor(px) / manifest.userScale
    GameTooltip:SetScale(tip)
end

-- ===== screenshots =====

local shotResult

local function Shot(state, backdrop, more)
    -- one screenshot per second of the clock, taken right after the second changes: the game names
    -- the file after the time, to the second
    local second = time()
    Wait(function() return time() ~= second end)
    -- noted before it is taken, so a shoot that is cut short still knows of every file it made
    local entry = { i = #manifest.shots + 1, state = state, backdrop = backdrop, t = time(),
        stamp = date("%m%d%y_%H%M%S"), ok = false, asked = true }
    for key, value in pairs(more or {}) do entry[key] = value end
    manifest.shots[#manifest.shots + 1] = entry
    shotResult = nil
    Screenshot()
    local started = GetTime()
    Wait(function() return shotResult ~= nil or GetTime() - started > 5 end)
    entry.ok = shotResult == "ok"
    entry.asked = nil
    entry.took = GetTime() - started
    if not entry.ok then
        Log("screenshot " .. entry.i .. " (" .. state .. "): " .. tostring(shotResult or "no answer"))
        manifest.failed = (manifest.failed or 0) + 1
        -- no point in going on when the game is not taking them
        if manifest.failed >= 3 then error("the game is not taking the screenshots", 0) end
    end
    WaitFrames(1)
    return entry.ok
end

-- every window on screen, with where it is; and where the pointer would be for this step
local function Capture(id, options)
    options = options or {}
    Arrange()
    WaitFrames(3)
    Arrange() -- once more: a window opened by the step may have placed itself after the first pass
    WaitFrames(2)

    local frames = {}
    for _, frame in ipairs(TPP.frames) do
        if frame:IsShown() then
            local name = frame:GetName()
            frames[name and name:match("^TimePlayed%+(%a+)Frame$") or "DayList"] = RectOf(frame)
        end
    end
    if GameTooltip:IsShown() then frames.Tooltip = RectOf(GameTooltip) end
    if cursorFrame:IsShown() then frames.Pointer = RectOf(cursorFrame) end
    local state = {
        id = id, seq = seq.name, frames = frames,
        -- what the pointer points at: a part of a window, or where a part was before it went away
        at = options.spot or (options.at and RectOf(options.at)) or nil,
        click = options.click or false,                  -- whether this step is the result of a click
        hold = options.hold or 800,                      -- how long the GIF rests on it, in ms
    }
    manifest.states[#manifest.states + 1] = state

    -- black then white, and the next step white then black, so the screen changes half as often
    local order = (#manifest.states % 2 == 1) and { 0, 1 } or { 1, 0 }
    for _, level in ipairs(order) do
        SetShade(level)
        WaitFrames(2)
        Shot(id, level == 0 and "black" or "white")
    end
    if options.gray then
        SetShade(0.5)
        WaitFrames(2)
        Shot(id, "gray")
    end
end

-- ===== the world photo =====

-- What the game draws over heads, and how the photo wants each of it: the character's own name,
-- and nothing over anybody else: no name, health bar or speech bubble. What goes with the own
-- name (title, guild) is left as the player has it, so the character looks as it does in play.
-- The names of these settings are those of game version 12.1.7; one the game no longer knows is
-- skipped. None of them is among the settings an addon may not change during a fight.
local WORLD_SETTINGS = {
    UnitNameOwn = "1",
    UnitNameNPC = "0", UnitNameNonCombatCreatureName = "0", UnitNameFriendlyPlayerName = "0",
    UnitNameEnemyPlayerName = "0", UnitNameFriendlyPetName = "0", UnitNameEnemyPetName = "0",
    UnitNameFriendlyGuardianName = "0", UnitNameEnemyGuardianName = "0", UnitNameFriendlyTotemName = "0",
    UnitNameEnemyTotemName = "0", UnitNameFriendlyMinionName = "0", UnitNameEnemyMinionName = "0",
    UnitNameHostleNPC = "0", UnitNameInteractiveNPC = "0", UnitNameFriendlySpecialNPCName = "0",
    nameplateShowAll = "0", nameplateShowFriendlyPlayers = "0", nameplateShowEnemies = "0", nameplateShowFriendlyNpcs = "0",
    chatBubbles = "0", chatBubblesParty = "0", chatBubblesRaid = "0",
}

local function GetSetting(name)
    local ok, value = pcall(GetCVar, name)
    if ok then return value end
end

local function SetSetting(name, value)
    return pcall(SetCVar, name, value)
end

-- The game does not let an addon show or hide its UI during a fight. A fight ends the shoot at the
-- moment it starts, when showing is still allowed (see the runner's events); should the UI be
-- hidden in a fight all the same, it comes back when the fight is over. Alt+Z and Esc bring it
-- back at any time.
local function UiBack()
    if UIParent:IsShown() then
        uiHeldUp = nil
    elseif InCombatLockdown() then
        uiHeldUp = true
    else
        UIParent:Show()
        uiHeldUp = nil
    end
end

-- How the photo is framed, so that it is the same every time and in every place:
--   view       the game's own second camera view: behind the character and a little above it.
--              SetView only takes a view up; nothing is saved to it and it is not reset.
--   viewTilt   how far down that view looks, in degrees: it shows much floor, and the character
--              from above.
--   turn       then this many degrees around the character: 180 is from the front.
--   film       for this many seconds after the photo the view is left exactly as it is, while
--              shoot.py films the game from outside (a photo does not move, and the game keeps
--              one screenshot a second at most). Only with a single distance.
-- The rest comes from the look the shoot is started with (TakeLook):
--   distances  one photo at each of these camera distances (the numbers GetCameraZoom gives).
--   use        the distance whose photo the pictures are made with, unless another is picked later.
--   tilt       how far down the camera looks for the photo, in degrees. Only with a single distance.
local CAMERA = { view = 2, viewTilt = 10, turn = 180, film = 13 }

-- The looks: where the camera is for the photo and the film.
--   march     as in the project page's first demo GIF (March 2026): 8.4 away and 2.2 degrees
--             down, both measured from that GIF (README, "The look of the page's pictures").
--             The standard since 14 December 2026: the owner wants the demo GIF "just like the
--             old gif".
--   december  as in the set published on 14 December 2026: 7.3 away, which is where the page's
--             first screenshots were taken from, and 4 degrees down. The owner finds it good
--             too and wants it kept: /tppshoot december takes a shoot with it.
-- A look may list several `distances` while one is being chosen: a photo at each to choose from,
-- and then no tilt and no film. shoot.py cuts the demo GIF's background to suit the look
-- (DEMO_SHOWS there), so a new look needs an entry in both files.
local LOOKS = {
    march = { distance = 8.4, tilt = 2.2 },
    december = { distance = 7.3, tilt = 4 },
}
local STANDARD_LOOK = "march"

local function TakeLook(name)
    local look = LOOKS[name]
    CAMERA.look, CAMERA.distances, CAMERA.use, CAMERA.tilt = name, look.distances or { look.distance }, look.distance, look.tilt
end
TakeLook(STANDARD_LOOK)

-- settings that change how the same camera position looks; written down with the photo
local CAMERA_SETTINGS = {
    "cameraFov", "CameraKeepCharacterCentered", "test_cameraOverShoulder", "test_cameraDynamicPitch",
    "cameraSmoothStyle", "cameraDistanceMaxZoomFactor", "cameraView", "cameraSavedDistance", "cameraSavedPitch",
}

-- The game zooms by an amount, not to a distance, and takes a moment over it. So a distance is a
-- goal, which the runner serves every frame (also after the shoot has ended, because giving the
-- player's own distance back must not wait for anything): ask for what is missing, wait until the
-- camera has moved and come to rest, look again.
--   * Nothing is asked while an earlier request may still be on its way: two requests add up.
--     A request is over when the camera has moved and then rested, or when nothing at all has
--     happened for a second and a half.
--   * How far the camera really went for what was asked is used for the next request.
--   * It gives up after a few requests, or when two of them moved nothing.
local function ZoomTo(yards)
    zoomGoal = { want = yards, tries = 6, deaf = 0, gain = 1 }
end

local function ServeZoom()
    local goal = zoomGoal
    if not goal then return end
    local zoom, now = GetCameraZoom(), GetTime()
    if not goal.last then
        goal.last, goal.since = zoom, now
    elseif math.abs(zoom - goal.last) > 0.0005 then
        goal.last, goal.since, goal.moved = zoom, now, true -- travelling
        return
    end
    if goal.asked then
        if goal.moved then
            if now - goal.since < 0.25 then return end
            local got = (zoom - goal.from) / goal.asked
            if math.abs(goal.asked) >= 0.2 and got > 0.2 and got < 5 then goal.gain = got end
        else
            if now - goal.askedAt < 1.5 then return end
            goal.deaf = goal.deaf + 1
        end
        goal.asked = nil
    elseif now - goal.since < 0.25 then
        return -- not yet at rest from whatever moved it before
    end
    local missing = goal.want - zoom
    if math.abs(missing) <= 0.05 or goal.tries == 0 or goal.deaf >= 2 then
        zoomGoal = nil
        return
    end
    local ask = missing / goal.gain
    goal.tries, goal.asked, goal.askedAt, goal.from, goal.moved = goal.tries - 1, ask, now, zoom, nil
    if ask > 0 then CameraZoomOut(ask) else CameraZoomIn(-ask) end
end

-- The game has no call that sets how far down the camera looks, only ones that start and stop
-- tilting it at a speed (a share of the setting cameraPitchMoveSpeed, which is in degrees a
-- second). So the camera is tilted slowly, for as long as the difference takes.
--
-- A tilt must be announced first with a speed of 0 and started in the next frame. Started
-- straight away, the camera jumps as far as it would have come had it been tilting ever since
-- the game last heard of tilting, which can be minutes: on 14 December 2026 that put it on the
-- ground, looking up. (warcraft.wiki.gg, MoveViewDownStart; "Stop" is the same as a speed of 0.)
local TILT_SPEED = 8 -- degrees a second

local function TiltStop()
    MoveViewDownStop()
    MoveViewUpStop()
end

local function TiltBy(degrees) -- above 0 the camera sinks toward the character's own height
    local full = tonumber(GetSetting("cameraPitchMoveSpeed") or "") or 90
    Later(TiltStop) -- a shoot that is stopped half way must not leave the camera tilting
    local start = degrees > 0 and MoveViewDownStart or MoveViewUpStart
    start(0)
    local announced = GetTime() -- the tilt counts from here
    WaitFrames(1)
    start(TILT_SPEED / full)
    Wait(function() return GetTime() - announced >= math.abs(degrees) / TILT_SPEED end)
    TiltStop()
end

-- Back behind the character, at the distance the player had. How far the camera was turned or
-- tilted before the shoot cannot be asked of the game, so that is not put back: it ends up
-- behind the character and a little above, as the game's own view has it.
local function CameraBack()
    if not cam then return end
    TiltStop()
    if cam.turned then
        -- taking the view up again puts the camera behind the character, at the view's own tilt
        SetView(CAMERA.view)
        cam.turned = nil
    end
    if cam.before then
        ZoomTo(cam.before)
        cam.before = nil
    end
end

local function CameraToView()
    cam = { before = GetCameraZoom() }
    local notes = { look = CAMERA.look, view = CAMERA.view, turn = CAMERA.turn, use = CAMERA.use, distances = CAMERA.distances,
        before = cam.before, settings = {} }
    for _, name in ipairs(CAMERA_SETTINGS) do notes.settings[name] = GetSetting(name) end
    manifest.camera = notes
    Later(CameraBack)
    -- a view is to be taken up at once, not in a glide; the setting is put back when the shoot ends
    local glide = GetSetting("cameraViewBlendStyle")
    if glide and glide ~= "2" and SetSetting("cameraViewBlendStyle", "2") then
        Later(function() SetSetting("cameraViewBlendStyle", glide) end)
    end
    SetView(CAMERA.view)
    -- Should the game glide all the same, it must have arrived before the camera is turned: a
    -- second and a half, and then for as long as the distance is still changing (three more at most).
    WaitSeconds(1.5)
    local last, since, limit = GetCameraZoom(), GetTime(), GetTime() + 3
    Wait(function()
        local zoom, now = GetCameraZoom(), GetTime()
        if math.abs(zoom - last) > 0.0005 then last, since = zoom, now end
        return now - since >= 0.3 or now > limit
    end)
    notes.viewZoom = GetCameraZoom()
    notes.pitchAfterView = GetSetting("cameraSavedPitch")
end

-- where the photo was taken, so that the same spot can be found again
local function Where()
    local where = { zone = GetRealZoneText(), place = GetSubZoneText() }
    local map = C_Map.GetBestMapForUnit("player")
    local spot = map and C_Map.GetPlayerMapPosition(map, "player")
    if spot then
        where.map = map
        where.x, where.y = spot:GetXY()
    end
    local facing = GetPlayerFacing()
    if facing then where.facing = math.deg(facing) end
    return where
end

local function ShootWorld()
    stage:Hide()
    for _, frame in ipairs(TPP.frames) do frame:Hide() end
    local found, where = pcall(Where)
    manifest.where = found and where or nil

    -- nothing over heads but the character's own name, the camera in its place and the whole
    -- game UI hidden; all three are put back at once after the photos, and again by RestoreAll if
    -- anything goes wrong in between
    local before = {}
    local function NamesBack()
        for name, value in pairs(before) do SetSetting(name, value) end
        before = {}
    end
    Later(NamesBack)
    for name, wanted in pairs(WORLD_SETTINGS) do
        local value = GetSetting(name)
        if value ~= nil and value ~= wanted then
            before[name] = value
            SetSetting(name, wanted)
        end
    end
    CameraToView() -- with the game's UI still on screen
    Later(UiBack)
    pcall(UIParent.Hide, UIParent)
    manifest.uiHidden = not UIParent:IsShown()
    WaitSeconds(0.8)

    -- while the distance is still being chosen: one photo of what the view itself gives, from behind
    if #CAMERA.distances > 1 then Shot("world", "behind", { zoom = GetCameraZoom() }) end
    FlipCameraYaw(CAMERA.turn)
    cam.turned = true
    WaitSeconds(0.4)
    for _, yards in ipairs(CAMERA.distances) do
        ZoomTo(yards)
        Wait(function() return zoomGoal == nil end)
        WaitSeconds(0.3)
        if CAMERA.tilt and #CAMERA.distances == 1 then
            -- First one picture of the view as the game gives it: from it and the photo shoot.py
            -- works out how far the camera really tilted. It is a JPEG on purpose, because the
            -- filming outside the game starts at a lossless picture of the world.
            SetSetting("screenshotFormat", "jpeg")
            Shot("world", "untilted", { zoom = GetCameraZoom() })
            SetSetting("screenshotFormat", "tga")
            manifest.camera.tilt, manifest.camera.viewTilt, manifest.camera.tiltSpeed = CAMERA.tilt, CAMERA.viewTilt, TILT_SPEED
            TiltBy(CAMERA.viewTilt - CAMERA.tilt)
            WaitSeconds(0.5)
        end
        Shot("world", "world", { want = yards, zoom = GetCameraZoom() })
    end
    if CAMERA.film and #CAMERA.distances == 1 then
        manifest.camera.film = CAMERA.film
        WaitSeconds(CAMERA.film)
    end

    UiBack()
    CameraBack()
    NamesBack()
    WaitSeconds(0.3)
    stage:Show()
end

-- ===== the sequences =====

local env -- stands in for the mouse and Shift keys inside the calendar's own handlers
local onDayPressed

-- a click on a day of the calendar, through the calendar's own handler
local function PressDay(cell, shift)
    local calendar = Window("Calendar")
    if not onDayPressed then
        onDayPressed = cell:GetScript("OnMouseDown")
        local was = getfenv(onDayPressed)
        setfenv(onDayPressed, env)
        Later(function() setfenv(onDayPressed, was) end)
    end
    env.shift = shift or false
    onDayPressed(cell, "LeftButton")
    env.shift = false
    -- an ordinary press is finished by the calendar's own watcher on the next frame; it asks
    -- whether the mouse button is still down, and must hear "no" whatever the real mouse does
    local watcher = calendar:GetScript("OnUpdate")
    if watcher and getfenv(watcher) ~= env then
        local was = getfenv(watcher)
        setfenv(watcher, env)
        Later(function() setfenv(watcher, was) end)
    end
    WaitFrames(3)
end

local function Open(name)
    local frame = Window(name)
    if frame and frame:IsShown() then return frame end
    if name == "Main" then TPP.MainUI.Toggle()
    elseif name == "Stats" then TPP.StatsUI.Toggle()
    elseif name == "History" then TPP.HistoryUI.Toggle()
    elseif name == "Calendar" then TPP.CalendarUI.Toggle() end
    return Window(name)
end

local function Enter(region)
    local handler = region:GetScript("OnEnter")
    if handler then handler(region) end
end

local function Leave(region)
    local handler = region:GetScript("OnLeave")
    if handler then handler(region) end
end

-- a button under the pointer, then clicked: two steps
local function HoverAndClick(id, button, holdAfter)
    button:LockHighlight()
    Capture(id .. "a", { at = button, hold = 350 })
    button:UnlockHighlight()
    button:Click()
    Capture(id .. "b", { at = button, click = true, hold = holdAfter or 900 })
end

-- First of all: one window over black, white and grey. shoot.py predicts the grey picture from
-- the other two; how close it comes says how exact every later picture is.
local function SeqCheck()
    Begin("check", 1.5, 470, 380, { Main = { 40, 40 } })
    Open("Main")
    Capture("check", { gray = true })
end

-- The demo: the main window, Stats, the calendar (a day, then a week of days, then the month
-- before), History and a scroll through it.
local function SeqDemo()
    Begin("demo", 1.5, 1267, 709, { Main = { 20, 20 }, Stats = { 422, 20 }, Calendar = { 884, 20 }, History = { 20, 329 } })
    local main = Open("Main")
    Capture("d01", { hold = 1000 })
    HoverAndClick("d02", ButtonWithText(main, L["Stats"]), 900)
    local stats = Window("Stats")
    HoverAndClick("d03", ButtonWithText(stats, L["Calendar"]), 1300)

    -- a run of days that ends yesterday, inside the month on screen
    local calendar = Window("Calendar")
    local t = date("*t", story.today + 6 * 3600)
    local last = math.max(1, t.day - 1)
    local first = math.max(1, last - 4)
    local function key(day) return string.format("%04d-%02d-%02d", t.year, t.month, day) end
    local cell = CalendarCell(key(first))
    if cell then
        cell:LockHighlight()
        Capture("d04a", { at = cell, hold = 300 })
        cell:UnlockHighlight()
        PressDay(cell)
        Capture("d04b", { at = cell, click = true, hold = 1100 })
        for day = first + 1, last do
            local nextCell = CalendarCell(key(day))
            if nextCell then
                PressDay(nextCell, true)
                Capture("d05" .. string.char(96 + day - first), { at = nextCell, hold = day == last and 1500 or 130 })
            end
        end
    else
        Log("demo: no day cell " .. key(first))
    end

    local back = Arrow(calendar, "<")
    if back:IsEnabled() then
        Enter(back)
        Capture("d06a", { at = back, hold = 300 })
        back:Click()
        Capture("d06b", { at = back, click = true, hold = 1300 })
        Leave(back)
        local forward = Arrow(calendar, ">")
        Enter(forward)
        forward:Click()
        Capture("d07", { at = forward, click = true, hold = 800 })
        Leave(forward)
    end

    HoverAndClick("d08", ButtonWithText(main, L["History"]), 1200)
    local history = Window("History")
    local wheel = history:GetScript("OnMouseWheel")
    for step = 1, 4 do
        wheel(history, -1)
        wheel(history, -1)
        Capture("d09" .. string.char(96 + step), { at = history, hold = step == 4 and 1800 or 380 })
    end
end

-- The main window at ten seconds, one after the other. In play its three lines of time go up every
-- second; in the pictures they stand still, so that every picture shows the same numbers. The demo
-- GIF takes those lines from these steps, picture by picture, and so the time runs in it. The
-- window stands exactly where it stands in the demo: nothing but the digits differs.
local function SeqClock()
    Begin("clock", 1.5, 470, 380, { Main = { 20, 20 } })
    Open("Main")
    for second = 0, 9 do
        ahead = second
        TPP.MainUI.UpdateTimeDisplay()
        Capture(string.format("k%02d", second), { hold = 1000 })
    end
    ahead = 0
end

-- The "?": a recovered line whose day is a guess, its explanation, the list of days, a pick,
-- and what the word "recovered" says afterwards.
local function SeqRecovered()
    Begin("recovered", 2.0, 1160, 600, { History = { 40, 60 } })
    Open("History")
    Capture("r01", { hold = 1200 })
    local line = LineWith("day")
    Enter(line.day)
    Capture("r02", { at = line.day, hold = 2200 })
    line.day:Click()
    Capture("r03", { at = line.day, click = true, hold = 1300 })
    Leave(line.day)
    local target = ListCell(story.moveTo)
    if not target then error("the list of days has no cell for the day to pick", 0) end
    target:LockHighlight()
    Capture("r04", { at = target, hold = 500 })
    target:UnlockHighlight()
    local spot = RectOf(target) -- the list closes with the click
    target:Click()
    Capture("r05", { spot = spot, click = true, hold = 1700 })
    -- the line has moved; the word "recovered" on it still says what it is and where to change it
    local moved
    for _, candidate in ipairs(HistoryParts()) do
        if candidate.why and candidate.date == nil and not moved then moved = candidate end
    end
    moved = moved or LineWith("why")
    Enter(moved.why)
    Capture("r06", { at = moved.why, hold = 2600 })
    Leave(moved.why)
end

-- Stats beside the calendar, the "?" on a day of it, and the list of days under the calendar
local function SeqCalendar()
    -- wide enough for the explanation that opens to the right of a day
    Begin("calendar", 2.0, 1760, 660, { Stats = { 40, 40 }, Calendar = { 656, 40 } })
    Open("Stats")
    local calendar = Open("Calendar")
    local key = date("%Y-%m-%d", story.dayStart(2)) -- the day the found time stands on
    if not CalendarCell(key) then
        -- early in a month the day is in the month before
        local back = Arrow(calendar, "<")
        if back:IsEnabled() then back:Click() end
    end
    Capture("c01", { hold = 1200 })
    local cell = CalendarCell(key)
    if cell then
        Enter(cell)
        Capture("c02", { at = cell, hold = 1500 })
        Leave(cell)
        PressDay(cell)
        Capture("c03", { at = cell, click = true, hold = 1500 })
    else
        Log("calendar: the day with the ? is not on screen (" .. key .. ")")
    end
end

-- Edit Session History: every saved session with its x, and one armed for deletion
local function SeqEdit()
    Begin("edit", 2.0, 1120, 560, { History = { 40, 40 } })
    TPP.HistoryUI.OpenForEdit()
    Capture("e01", { hold = 1200 })
    local controls = DeleteControls()
    if controls[2] then
        controls[2]:Click()
        Capture("e02", { at = controls[2], click = true, hold = 1500 })
        controls[2]:Click()
    end
    Window("History"):Hide() -- closing it ends the edit view
end

-- History with the CSV export open under it
local function SeqCsv()
    Begin("csv", 1.5, 1010, 790, { History = { 40, 40 }, CSV = { 40, 412 } })
    Open("History")
    TPP.MainUI.ShowCSV()
    if TPP.csvEditBox then TPP.csvEditBox:ClearFocus() end
    Capture("v01", { hold = 1200 })
end

-- the game's pointer by itself, one screenshot pixel per pixel of its picture
local function SeqPointer()
    Begin("pointer", 1.0, 200, 200, {})
    local unit = cursorFrame:GetEffectiveScale() * pxPerRoot
    cursorFrame:SetSize(32 / unit, 32 / unit)
    cursorFrame:ClearAllPoints()
    cursorFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (seq.x + 60) / unit, -(seq.y + 60) / unit)
    cursorFrame:Show()
    Capture("pointer", {})
    cursorFrame:Hide()
end

-- ===== start, end =====

local function ShowDone(text)
    if not doneFrame then
        doneFrame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        doneFrame:SetSize(440, 120)
        doneFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        doneFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        doneFrame:SetBackdrop({
            bgFile = "Interface/Tooltips/UI-Tooltip-Background",
            edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        doneFrame:SetBackdropColor(0, 0, 0, 0.9)
        doneFrame.text = doneFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        doneFrame.text:SetPoint("TOP", doneFrame, "TOP", 0, -18)
        doneFrame.text:SetWidth(400)
        local save = CreateFrame("Button", nil, doneFrame, "UIPanelButtonTemplate")
        save:SetSize(200, 26)
        save:SetPoint("BOTTOM", doneFrame, "BOTTOM", 0, 16)
        save:SetText("Save the shoot (reloads)")
        save:SetScript("OnClick", function() ReloadUI() end) -- a real click, which a reload needs
    end
    doneFrame.text:SetText(text)
    doneFrame:Show()
end

-- Esc ends the shoot at any moment, also while the game's UI is hidden for the photo and the film
-- (the chat line, where /tppshoot stop would be typed, is hidden with it): somebody walking into
-- the picture is reason enough. The frame has no parent, so it hears the keyboard then too. It
-- listens only while a shoot runs, keeps Esc to itself, and lets every other key through.
local keys = CreateFrame("Frame")
keys:SetFrameStrata("TOOLTIP")
keys:EnableKeyboard(false)
keys:SetScript("OnKeyDown", function(self, key)
    local stop = key == "ESCAPE" and co ~= nil
    if not InCombatLockdown() then self:SetPropagateKeyboardInput(not stop) end
    if stop then stopAsked = true end
end)

local function Finish(status, problem)
    co, waitFor = nil, nil
    keys:EnableKeyboard(false)
    RestoreAll()
    WriteManifest(status, problem)
    local taken = manifest and #manifest.shots or 0
    if status == "complete" then
        Say("done, " .. taken .. " screenshots. Click the button (or type /reload) to save it.")
        ShowDone("TimePlayed+ shoot finished: " .. taken .. " screenshots.\nClick to save it. Your real history was not touched.")
    else
        Say("stopped (" .. tostring(problem) .. "). Everything is back as it was. " .. taken
            .. " screenshots were taken. /tppshoot starts it again from the beginning.")
    end
end

local function Run(quick)
    Measure()
    BuildStage()
    undo = {}
    t0 = GetTime()
    local version, build, _, interface = GetBuildInfo()
    manifest = {
        format = 1, started = time(), startedText = date("%Y-%m-%d %H:%M:%S"),
        addonVersion = C_AddOns.GetAddOnMetadata(addonName, "Version") or "?",
        game = version .. " (" .. build .. ") " .. tostring(interface), locale = GetLocale(),
        screen = { w = physW, h = physH, pxPerRoot = pxPerRoot, uiScale = UIParent:GetEffectiveScale() },
        userScale = (TPP.db.profile and TPP.db.profile.scale) or 1,
        tipScale = GameTooltip:GetScale(),
        frozenSession = FROZEN_SESSION, quick = quick or false,
        sequences = {}, states = {}, shots = {}, log = {}, earlier = {},
        -- settings that bend the colours of everything on screen a little, screenshots included
        display = { Contrast = GetSetting("Contrast"), Brightness = GetSetting("Brightness"), Gamma = GetSetting("Gamma") },
    }

    -- Screenshots of earlier shoots that were never collected (one that was stopped half way, or
    -- taken again before it was saved) are carried along by their file stamps, so that shoot.py
    -- clears them out of the Screenshots folder as well.
    local old, seen = _G[MANIFEST], {}
    if type(old) == "string" then
        for stamp in old:gmatch("%d%d%d%d%d%d_%d%d%d%d%d%d") do
            if not seen[stamp] then
                seen[stamp] = true
                manifest.earlier[#manifest.earlier + 1] = stamp
            end
        end
    end

    -- The game's screenshots become TGA for the shoot: nothing is lost in them. Should the game
    -- not take the format it writes JPEG, so that is set to its best as well.
    local wasFormat, wasQuality = GetSetting("screenshotFormat"), GetSetting("screenshotQuality")
    SetSetting("screenshotFormat", "tga")
    SetSetting("screenshotQuality", "10")
    manifest.shotFormat = GetSetting("screenshotFormat")
    Later(function()
        if wasFormat then SetSetting("screenshotFormat", wasFormat) end
        if wasQuality then SetSetting("screenshotQuality", wasQuality) end
    end)

    -- the windows go back where they were, at their own size and layer, and closed
    local userScale, tipScale = manifest.userScale, manifest.tipScale
    local kept = {}
    for _, frame in ipairs(TPP.frames) do
        kept[frame] = { strata = frame:GetFrameStrata(), level = frame:GetFrameLevel(), point = { frame:GetPoint(1) } }
    end
    local filter, checked = TPP.characterFilter, TPPCharCheckbox and TPPCharCheckbox:GetChecked()
    Later(function()
        GameTooltip:Hide()
        GameTooltip:SetScale(tipScale)
        for _, frame in ipairs(TPP.frames) do
            frame:Hide()
            local was = kept[frame]
            if was then
                frame:SetFrameStrata(was.strata)
                frame:SetFrameLevel(was.level)
                if was.point[1] then
                    frame:ClearAllPoints()
                    frame:SetPoint(unpack(was.point, 1, 5))
                end
            elseif frame:GetName() then
                frame:SetFrameStrata("MEDIUM") -- a window first made during the shoot (the CSV box)
            end
        end
        Utils.ApplyScale(userScale)
        TPP.characterFilter = filter
        if TPPCharCheckbox then TPPCharCheckbox:SetChecked(checked and true or false) end
    end)
    Later(PutBackData)
    Later(function()
        stage:Hide()
        catcher:Hide()
        cursorFrame:Hide()
    end)

    env = setmetatable({
        shift = false,
        IsShiftKeyDown = function() return env.shift end,
        IsMouseButtonDown = function() return false end,
    }, { __index = _G })
    onDayPressed = nil

    catcher:Show()
    ShootWorld()
    OnlyTheWindows()
    SeqCheck()
    if not quick then
        SeqPointer()
        SeqDemo()
        SeqClock()
        SeqRecovered()
        SeqCalendar()
        SeqEdit()
        SeqCsv()
    end
end

-- the addon's own login checks (its request for /played, the recovery of lost time) are over
local function Ready()
    return GetTime() - loadedAt >= 25 and not Data.serverTimeRequested
end

local function Start(quick, look)
    if co then return Say("a shoot is already running. /tppshoot stop ends it.") end
    if InCombatLockdown() then return Say("not in combat, please. Try again when the fight is over.") end
    -- marked Away, the game writes <Away> in front of the character's name, and so into the photo
    local read, away = pcall(function() return UnitIsAFK("player") == true end)
    if read and away then
        return Say("the game has you marked as Away, and would write <Away> before your name in the pictures. Move your character a step, then type /tppshoot again.")
    end
    if C_AddOns.GetAddOnMetadata(addonName, "X-TPP-Shoot") ~= "1" then
        return Say("the game has not read the changed addon list yet. Close the game completely, start it again, then type /tppshoot.")
    end
    if not Ready() then
        return Say("the addon is still finishing its login checks. Wait for the line that says it is ready.")
    end
    if not TPP.CalendarUI then return Say("this copy of the addon has no calendar.") end
    stopAsked = false
    manifest = nil -- the notes of a shoot before this one are written down already
    if doneFrame then doneFrame:Hide() end
    TakeLook(look or STANDARD_LOOK)
    Say("starting in 3 seconds" .. (look and (", with the look \"" .. look .. "\"") or "")
        .. ". Let go of the mouse and keyboard until it says it is done (about "
        .. (quick and "25 seconds" or "2 minutes") .. "). The camera goes behind your character first, then to its front and stays there"
        .. " for a while; after that the screen switches between black and white. Esc stops it at any time.")
    local startAt = GetTime() + 3
    keys:EnableKeyboard(true)
    co = coroutine.create(function() Run(quick) end)
    waitFor = function() return GetTime() >= startAt end
end

runner:SetScript("OnUpdate", function()
    -- should the game refuse anything here, the goal is dropped: this runs every frame, and an
    -- error in it must not repeat every frame
    if zoomGoal and not pcall(ServeZoom) then zoomGoal = nil end
    if not co then return end
    if stopAsked then
        -- stopped during the countdown: nothing has been changed yet, and nothing needs to be
        if not manifest then return Finish("stopped", "stopped before it began") end
        waitFor = nil
    elseif waitFor and not waitFor() then
        return
    end
    waitFor = nil
    local ok, err = coroutine.resume(co)
    if not ok then
        Finish(stopAsked and "stopped" or "error", tostring(err))
    elseif co and coroutine.status(co) == "dead" then
        Finish("complete")
    end
end)

runner:RegisterEvent("SCREENSHOT_SUCCEEDED")
runner:RegisterEvent("SCREENSHOT_FAILED")
runner:RegisterEvent("PLAYER_LOGOUT")
runner:RegisterEvent("PLAYER_REGEN_DISABLED")
runner:RegisterEvent("PLAYER_REGEN_ENABLED")
runner:SetScript("OnEvent", function(_, event)
    if event == "SCREENSHOT_SUCCEEDED" then
        shotResult = "ok"
    elseif event == "SCREENSHOT_FAILED" then
        shotResult = "failed"
    elseif event == "PLAYER_LOGOUT" then
        -- leaving in the middle: put everything back first, so the real session is saved as usual
        if co then Finish("stopped", "the game was left during the shoot") end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- A fight: the player gets the screen back at once. At this moment the game still lets an
        -- addon show its UI; from the next moment until the fight is over it does not.
        if co then Finish("stopped", "a fight started") end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if uiHeldUp then UiBack() end
    end
end)

SLASH_TPPSHOOT1 = "/tppshoot"
SlashCmdList["TPPSHOOT"] = function(input)
    local word = (input or ""):lower():match("^%s*(%S*)")
    if word == "stop" then
        if co then stopAsked = true else Say("no shoot is running.") end
    elseif word == "test" then
        Start(true)
    elseif word == "" then
        Start(false)
    elseif LOOKS[word] then
        Start(false, word)
    else
        -- a mistyped look must not cost two minutes of a shoot with another one
        local names = {}
        for name in pairs(LOOKS) do names[#names + 1] = name end
        table.sort(names)
        Say("\"" .. word .. "\" is not a look. /tppshoot by itself takes the standard one (" .. STANDARD_LOOK
            .. "); the looks are: " .. table.concat(names, ", ") .. ". /tppshoot test is a short trial, /tppshoot stop ends a shoot.")
    end
end

-- says so in chat once /tppshoot will be accepted, not before
local function Announce()
    if not Ready() then return C_Timer.After(1, Announce) end
    local saved = _G[MANIFEST]
    if type(saved) == "string" and saved:find('"status":"complete"', 1, true) then
        Say("the last shoot is saved. To take the pictures again, type /tppshoot.")
    else
        Say("ready. Stand with the view you like behind your character and type /tppshoot. The camera is set for you.")
    end
end
C_Timer.After(12, Announce)
