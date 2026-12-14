"""Runs the whole picture shoot (tools/shoot/Shoot.lua) outside the game.

The real addon files and the real Shoot.lua run in Lua 5.1 against a stand-in game UI that keeps a
frame tree, resolves anchors into rectangles and has a clock. Every Screenshot() call is drawn as a
simple picture (panels, text boxes) into a pretend Screenshots folder, the notes are written to a
pretend saved file, and then tools/shoot/shoot.py collects and builds from them, as it will from
the real ones.

Needs lupa (Lua 5.1 inside Python), Pillow and numpy, and ffmpeg on the PATH for the pretend film.
Usage: python tools/shoot/sim_shoot.py [--quick] [--no-build] [--tga] [--refusals] [--keep]
           [--look NAME]
           [--logout-at N] [--stop-at N] [--esc-at N] [--twice N] [--fight-at N [--fight-locked]]
           [--zoom-gain X] [--zoom-lag S] [--slow-views S] [--stubborn-ring]
           [--no-film] [--short-film]
--quick is the short trial (/tppshoot test); --refusals tries the cases in which a shoot must not
start, or must give up; --no-build stops before the pictures are built.
--look NAME starts the shoot with that look (/tppshoot NAME: "december"); without it the shoot
takes the standard one ("march").
N is a number of screenshots: the thing happens when that many have been taken (a fight, a
logout, /tppshoot stop, the Esc key). --twice stops the shoot there and starts it again;
--fight-locked has the game lock its UI before it tells the addon.
The pretend camera: --zoom-gain has the game zoom by X times what is asked (0: not at all),
--zoom-lag has it start S seconds late, --slow-views S has it glide into a camera view for S
seconds although it was told to jump.
--stubborn-ring: another addon's ring around the mouse pointer does not go see-through with the
game's UI, so the build has to report it.
The pretend film: --no-film leaves it out (nobody ran the recorder); --short-film has it show the
photo's view for five seconds only, so that the build has to play it in a loop.
--tga writes the pretend screenshots as TGA, as the game does, so that collect turns them into PNG.
--keep also tries keeping a photo of the world as the standing background.
The pretend screenshots and the pictures built from them go to the system temp folder
(tpp_sim_shoot). The environment variable TPP_CORE points it at another copy of the addon's Core
folder. tools/shoot/README.md says what this can show and what it cannot.
"""
import json
import os
import re
import shutil
import sys
import tempfile
import time as pytime

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE)).replace("\\", "/") + "/"
CORE = os.environ.get("TPP_CORE", REPO + "Core/")
SHOOT = REPO + "tools/shoot/Shoot.lua"
OUT = os.path.join(tempfile.gettempdir(), "tpp_sim_shoot")
sys.stdout.reconfigure(encoding="utf-8")

args = sys.argv[1:]
def option(name, default=None):
    if name in args:
        i = args.index(name)
        return args[i + 1] if i + 1 < len(args) and not args[i + 1].startswith("--") else True
    return default

LUA = r'''
-- ===== clock =====
__t = 0
__base = os.time({ year = 2026, month = 12, day = 13, hour = 14, min = 30, sec = 12 })
function GetTime() return __t end
function time(t) if t then return os.time(t) end return __base + math.floor(__t) end
function date(fmt, ts) return os.date(fmt, ts or time()) end
__printed, __printedAt = {}, {}
function print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    __printed[#__printed + 1] = table.concat(parts, " ")
    __printedAt[#__printed] = __t
end

-- ===== frames =====
local SCREEN_W, SCREEN_H = 1920, 1017
local ROOT_H = 768
local ROOT_W = ROOT_H * SCREEN_W / SCREEN_H
local UI_SCALE = 0.7786
local POINTS = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local KINDS = { Frame = { Frame = true }, Button = { Frame = true, Button = true },
    CheckButton = { Frame = true, Button = true, CheckButton = true }, Slider = { Frame = true, Slider = true },
    EditBox = { Frame = true, EditBox = true }, ScrollFrame = { Frame = true, ScrollFrame = true },
    FontString = { FontString = true }, Texture = { Texture = true }, GameTooltip = { Frame = true, GameTooltip = true } }

__all = {}
local M = {}
local mt = { __index = function(self, key)
    local method = M[key]
    if method then return method end
    return nil
end }
local seq = 0
local function new(kind, name, parent)
    seq = seq + 1
    local o = setmetatable({ _kind = kind, _name = name, _parent = parent, _children = {}, _regions = {}, _points = {},
        _scale = 1, _shown = true, _scripts = {}, _events = {}, _strata = parent and parent._strata or "MEDIUM",
        _level = parent and (parent._level + 1) or 0, _enabled = true, _alpha = 1, _id = seq }, mt)
    __all[#__all + 1] = o
    if name then _G[name] = o end
    return o
end
local function isFrame(o) return KINDS[o._kind].Frame end

function M.GetName(self) return self._name end
function M.GetParent(self) return self._parent end
function M.GetObjectType(self) return self._kind end
function M.IsObjectType(self, kind) return KINDS[self._kind][kind] or false end
function M.GetChildren(self) return unpack(self._children) end
function M.GetRegions(self) return unpack(self._regions) end
function M.SetScript(self, name, fn) self._scripts[name] = fn end
function M.GetScript(self, name) return self._scripts[name] end
function M.HookScript(self, name, fn)
    local old = self._scripts[name]
    self._scripts[name] = function(...) if old then old(...) end fn(...) end
end
function M.RegisterEvent(self, event) self._events[event] = true end
function M.UnregisterEvent(self, event) self._events[event] = nil end
function M.IsEventRegistered(self, event) return self._events[event] or false end
function M.Show(self)
    local was = self._shown
    self._shown = true
    if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function M.Hide(self)
    local was = self._shown
    self._shown = false
    if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function M.SetShown(self, on) if on then self:Show() else self:Hide() end end
function M.IsShown(self) return self._shown end
function M.IsVisible(self)
    local o = self
    while o do
        if not o._shown then return false end
        o = o._parent
    end
    return true
end
function M.SetPoint(self, point, a, b, c, d)
    local relTo, relPoint, x, y
    if type(a) == "number" or a == nil and b == nil then
        relTo, relPoint, x, y = nil, point, a or 0, b or 0
        self._points[#self._points + 1] = { point, relTo, relPoint, x, y, implicit = true }
    else
        relTo, relPoint, x, y = a, b or point, c or 0, d or 0
        self._points[#self._points + 1] = { point, relTo, relPoint, x, y }
    end
    self._all = nil
end
function M.ClearAllPoints(self) self._points = {}; self._all = nil end
function M.SetAllPoints(self, target) self._points = {}; self._all = target or self._parent or true end
function M.GetNumPoints(self) return #self._points end
function M.GetPoint(self, index)
    local p = self._points[index or 1]
    if not p then return nil end
    return p[1], p[2] or (p.implicit and self._parent or nil), p[3], p[4], p[5]
end
function M.SetSize(self, w, h) self._w, self._h = w, h end
function M.SetWidth(self, w) self._w = w end
function M.SetHeight(self, h) self._h = h end
function M.SetScale(self, s) self._scale = s end
function M.GetScale(self) return self._scale end
function M.GetEffectiveScale(self)
    local s, o = 1, self
    if not isFrame(o) then o = o._parent end
    while o do s = s * o._scale; o = o._parent end
    return s
end
function M.SetFrameStrata(self, strata)
    self._strata = strata
    for _, child in ipairs(self._children) do if not child._ownStrata then M.SetFrameStrata(child, strata) end end
end
function M.GetFrameStrata(self) return self._strata end
function M.SetFrameLevel(self, level)
    local delta = level - self._level
    self._level = level
    for _, child in ipairs(self._children) do M.SetFrameLevel(child, child._level + delta) end
end
function M.GetFrameLevel(self) return self._level end
function M.Raise(self) end
function M.EnableMouse(self, on) self._mouse = on end
function M.EnableMouseWheel(self) end
function M.RegisterForDrag(self) end
function M.SetMovable(self) end
function M.SetClampedToScreen(self) end
function M.StartMoving(self) end
function M.StopMovingOrSizing(self) end
function M.SetToplevel(self) end
function M.SetEnabled(self, on) self._enabled = on and true or false end
function M.IsEnabled(self) return self._enabled end
function M.Enable(self) self._enabled = true end
function M.Disable(self) self._enabled = false end
function M.LockHighlight(self) self._locked = true end
function M.UnlockHighlight(self) self._locked = false end
function M.IsMouseOver(self) return false end
function M.Click(self)
    if not self._enabled then return end
    local f = self._scripts.OnClick
    if f then f(self, "LeftButton", false) end
end
function M.EnableKeyboard(self, on) self._keyboard = on and true or false end
function M.SetPropagateKeyboardInput(self, on) self._passOn = on and true or false end
function M.SetAlpha(self, a) self._alpha = a end
function M.GetAlpha(self) return self._alpha end
function M.SetIgnoreParentAlpha(self, on) self._apart = on and true or false end
function M.IsIgnoringParentAlpha(self) return self._apart or false end
function M.GetEffectiveAlpha(self)          -- its own, times that of everything it is in, up to one that stands apart
    local alpha, o = 1, self
    while o do
        alpha = alpha * o._alpha
        if o._apart then break end
        o = o._parent
    end
    return alpha
end
function M.SetBackdrop(self) self._backdrop = { 0, 0, 0, 1 } end
function M.SetBackdropColor(self, r, g, b, a) self._backdrop = { r, g, b, a or 1 } end
function M.SetBackdropBorderColor(self) end
function M.CreateFontString(self, name, layer)
    local o = new("FontString", name, self)
    o._layer = layer or "ARTWORK"
    o._size = 12
    self._regions[#self._regions + 1] = o
    return o
end
function M.CreateTexture(self, name, layer)
    local o = new("Texture", name, self)
    o._layer = layer or "ARTWORK"
    self._regions[#self._regions + 1] = o
    return o
end
-- text
function M.SetText(self, text)
    if self._kind == "GameTooltip" then
        self._lines = { { tostring(text) } }
        return
    end
    self._text = text ~= nil and tostring(text) or nil
    if self._kind == "Button" or self._kind == "CheckButton" then self._label = self._text end
end
function M.SetFormattedText(self, fmt, ...) self._text = string.format(fmt, ...) end
function M.GetText(self)
    if self._kind == "EditBox" then return self._text or "" end
    return self._text
end
function M.SetTextColor(self, r, g, b, a) self._color = { r, g, b, a or 1 } end
function M.SetVertexColor(self, r, g, b, a) self._color = { r, g, b, a or 1 } end
function M.SetFont(self, file, size) self._size = size or 12; return true end
function M.SetFontObject(self) end
function M.GetStringWidth(self) return #(self._text or "") * (self._size or 12) * 0.52 end
function M.SetJustifyH(self) end
function M.SetJustifyV(self) end
function M.SetWordWrap(self) end
function M.SetColorTexture(self, r, g, b, a) self._fill = { r, g, b, a or 1 }; self._image = nil end
function M.SetTexture(self, path) self._image = path; self._fill = nil end
function M.SetTexCoord(self) end
function M.SetBlendMode(self) end
-- slider
function M.SetMinMaxValues(self, low, high) self._min, self._max = low, high end
function M.GetMinMaxValues(self) return self._min or 0, self._max or 0 end
function M.SetValueStep(self) end
function M.SetOrientation(self) end
function M.SetThumbTexture(self) end
function M.SetObeyStepOnDrag(self) end
function M.SetValue(self, value)
    value = math.max(self._min or 0, math.min(self._max or 0, value))
    local was = self._value
    self._value = value
    if was ~= value and self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, value) end
end
function M.GetValue(self) return self._value or 0 end
-- edit box, scroll frame, check button
function M.SetMultiLine(self) end
function M.SetAutoFocus(self) end
function M.HighlightText(self) self._highlighted = true end
function M.ClearFocus(self) end
function M.SetScrollChild(self, child) self._scrollChild = child end
function M.SetChecked(self, on) self._checked = on and true or false end
function M.GetChecked(self) return self._checked or false end
function M.SetButtonState(self) end
-- tooltip
function M.SetOwner(self, owner, anchor) self._owner, self._anchor, self._lines = owner, anchor, {} end
function M.AddLine(self, text) self._lines[#self._lines + 1] = { tostring(text) } end
function M.FadeOut(self) self:Hide() end
function M.NumLines(self) return self._lines and #self._lines or 0 end

-- ===== where everything is: root units, origin bottom left =====
local resolving = {}
local function naturalSize(o)
    if o._kind == "FontString" then
        return o._w or M.GetStringWidth(o), o._h or (o._size or 12)
    elseif o._kind == "GameTooltip" then
        local longest, count = 0, 0
        for _, line in ipairs(o._lines or {}) do count = count + 1; longest = math.max(longest, #line[1]) end
        local width = math.min(260, longest * 6.2 + 20)
        local rows = 0
        for _, line in ipairs(o._lines or {}) do rows = rows + math.max(1, math.ceil(#line[1] * 6.2 / 240)) end
        return width, 16 + rows * 14
    end
    return o._w or 0, o._h or 0
end
local function rootRect(o)
    if o == UIParent or o == nil then return 0, 0, ROOT_W, ROOT_H end
    if resolving[o] then return 0, 0, 0, 0 end
    resolving[o] = true
    local eff = M.GetEffectiveScale(o)
    local left, bottom, width, height
    if o._all then
        left, bottom, width, height = rootRect(o._all ~= true and o._all or o._parent)
    elseif o._kind == "GameTooltip" and o._owner then
        local ol, ob, ow, oh = rootRect(o._owner)
        local w, h = naturalSize(o)
        left, bottom, width, height = ol + ow, ob + oh, w * eff, h * eff
    else
        local w, h = naturalSize(o)
        width, height = w * eff, h * eff
        local function anchorOf(p)
            local target = p[2] or o._parent
            local al, ab, aw, ah = rootRect(target)
            local f = POINTS[p[3]]
            return al + aw * f[1] + (p[4] or 0) * eff, ab + ah * f[2] + (p[5] or 0) * eff
        end
        local pts = o._points
        if #pts >= 2 then
            local x1, y1 = anchorOf(pts[1])
            local x2, y2 = anchorOf(pts[2])
            local f1, f2 = POINTS[pts[1][1]], POINTS[pts[2][1]]
            if f1[1] ~= f2[1] then width = math.abs((x2 - x1) / (f2[1] - f1[1])) end
            if f1[2] ~= f2[2] then height = math.abs((y2 - y1) / (f2[2] - f1[2])) end
            left, bottom = x1 - width * f1[1], y1 - height * f1[2]
        elseif #pts == 1 then
            local x, y = anchorOf(pts[1])
            local f = POINTS[pts[1][1]]
            left, bottom = x - width * f[1], y - height * f[2]
        else
            local pl, pb, pw, ph = rootRect(o._parent)
            left, bottom = pl + (pw - width) / 2, pb + (ph - height) / 2
        end
    end
    resolving[o] = nil
    return left, bottom, width, height
end
function M.GetScaledRect(self) return rootRect(self) end
function M.GetRect(self)
    local l, b, w, h = rootRect(self)
    local eff = M.GetEffectiveScale(self)
    return l / eff, b / eff, w / eff, h / eff
end
function M.GetLeft(self) local l = M.GetRect(self); return l end
function M.GetBottom(self) local _, b = M.GetRect(self); return b end
function M.GetTop(self) local _, b, _, h = M.GetRect(self); return b + h end
function M.GetRight(self) local l, _, w = M.GetRect(self); return l + w end
function M.GetWidth(self) local _, _, w = M.GetRect(self); return w end
function M.GetHeight(self) local _, _, _, h = M.GetRect(self); return h end
function M.GetSize(self) local _, _, w, h = M.GetRect(self); return w, h end
function M.GetCenter(self) local l, b, w, h = M.GetRect(self); return l + w / 2, b + h / 2 end

function CreateFrame(kind, name, parent, template)
    local o = new(kind, name, parent)
    if parent then parent._children[#parent._children + 1] = o end
    if template == "UIPanelButtonTemplate" then o._panelButton = true end
    if template == "UIPanelCloseButton" then o._w, o._h = 24, 24; o._closeButton = true end
    return o
end
UIParent = new("Frame", "UIParent", nil)
UIParent._scale = UI_SCALE
UIParent._w, UIParent._h = ROOT_W / UI_SCALE, ROOT_H / UI_SCALE
UIParent._root = true
do  -- UIParent's own rectangle is the screen
    local real = rootRect
    rootRect = function(o) if o == UIParent then return 0, 0, ROOT_W, ROOT_H end return real(o) end
    M.GetScaledRect = function(self) return rootRect(self) end
end
GameTooltip = new("GameTooltip", "GameTooltip", UIParent)
UIParent._children[#UIParent._children + 1] = GameTooltip
GameTooltip._strata, GameTooltip._ownStrata, GameTooltip._shown = "TOOLTIP", true, false
UIErrorsFrame = CreateFrame("Frame", "UIErrorsFrame", UIParent)
ActionStatus = CreateFrame("Frame", "ActionStatus", UIParent)
-- Another addon's ring around the mouse pointer, as players have them: a part of the game's UI on
-- the topmost layer of all, resting where the windows are photographed (897, 90 on the screen).
do
    local unit = ROOT_H / SCREEN_H / UI_SCALE
    local ring = CreateFrame("Frame", "OtherAddonCursorRing", UIParent)
    ring._strata, ring._ownStrata, ring._level = "TOOLTIP", true, 9999
    ring:SetSize(40 * unit, 40 * unit)
    ring:SetPoint("CENTER", UIParent, "TOPLEFT", 897 * unit, -90 * unit)
    local white = ring:CreateTexture(nil, "OVERLAY")
    white:SetAllPoints()
    white:SetColorTexture(1, 1, 1, 1)
    if STUBBORN_RING then ring:SetIgnoreParentAlpha(true) end      -- one that does not go see-through with the UI
    __ring = white._id
end
function __apart()             -- how many things still stand apart from the UI's see-through-ness
    local count = 0
    for _, o in ipairs(__all) do
        if o._apart and o._name ~= "OtherAddonCursorRing" then count = count + 1 end
    end
    return count
end
function GetPhysicalScreenSize() return SCREEN_W, SCREEN_H end

-- ===== the rest of the game =====
local timers = {}
C_Timer = {
    After = function(seconds, fn) timers[#timers + 1] = { due = __t + seconds, fn = fn } end,
    NewTicker = function(seconds, fn) local t = { due = __t + seconds, fn = fn, every = seconds }; timers[#timers + 1] = t; return t end,
}
local cvars = { screenshotFormat = "jpeg", screenshotQuality = "3", UnitNameOwn = "0", UnitNameNPC = "0",
    UnitNamePlayerPVPTitle = "1", UnitNamePlayerGuild = "1",
    UnitNameFriendlyPlayerName = "1", UnitNameEnemyPlayerName = "1", nameplateShowAll = "0",
    nameplateShowFriendlyPlayers = "1", nameplateShowEnemies = "1", nameplateShowFriendlyNpcs = "1", UnitNameGuildTitle = "1",
    chatBubbles = "1", chatBubblesParty = "1", chatBubblesRaid = "0",
    cameraFov = "90", CameraKeepCharacterCentered = "0", test_cameraOverShoulder = "0", test_cameraDynamicPitch = "0",
    cameraSmoothStyle = "0", cameraDistanceMaxZoomFactor = "2.6", cameraView = "3", cameraSavedDistance = "3.643621",
    cameraSavedPitch = "9.863691", cameraViewBlendStyle = "1", Contrast = "60.000000", Brightness = "50.000000", Gamma = "1.000000",
    cameraPitchMoveSpeed = "90.000000" }
__cvarLog = {}
function GetCVar(name) return cvars[name] end
function SetCVar(name, value)
    if cvars[name] == nil then error("unknown console variable " .. tostring(name)) end
    cvars[name] = tostring(value)
    __cvarLog[#__cvarLog + 1] = name .. "=" .. tostring(value)
end
function __cvar(name) return cvars[name] end

-- ===== the camera: a distance that travels, a turn around the character, a tilt =====
-- Left as players leave it: close in, off to one side, looking down a little more than the views do.
__cam = { zoom = 3.64, yaw = 40, pitch = 22, calls = {} }
local VIEWS = { { 0, 0 }, { 5.55, 10 }, { 5.55, 20 }, { 13.8875, 30 }, { 13.8875, 10 } }
function GetCameraZoom() return __cam.zoom end
local function zoomBy(amount)
    __cam.calls[#__cam.calls + 1] = amount
    __cam.goal = math.max(0, math.min(39, (__cam.goal or __cam.zoom) + amount * ZOOM_GAIN))
    __cam.lagUntil = __t + ZOOM_LAG
end
function CameraZoomIn(amount) zoomBy(-(amount or 1)) end
function CameraZoomOut(amount) zoomBy(amount or 1) end
function SetView(index)
    local view = assert(VIEWS[index], "no such camera view")
    cvars.cameraView = tostring(index)
    __cam.goal = nil
    if cvars.cameraViewBlendStyle == "2" and not SLOW_VIEWS then
        __cam.zoom, __cam.pitch, __cam.yaw = view[1], view[2], 0
    else
        __cam.glide = { from = __t, takes = SLOW_VIEWS or 1.0, zoom = __cam.zoom, pitch = __cam.pitch, yaw = __cam.yaw, view = view }
    end
end
function FlipCameraYaw(degrees) __cam.yaw = (__cam.yaw + degrees) % 360 end
-- Tilting: at a share of cameraPitchMoveSpeed (degrees a second), until it is stopped. As in the
-- game, a tilt that starts jumps as far as it would have come since the game last heard of
-- tilting (a call with a speed of 0 counts as hearing of it), and the camera cannot go below the
-- ground: from 45 degrees up-looking on it lies there.
__cam.heardOfTilting = 0
local function tilt(rate)
    if rate ~= 0 then __cam.pitch = math.max(-45, math.min(88, __cam.pitch + rate * (__t - __cam.heardOfTilting))) end
    __cam.heardOfTilting = __t
    __cam.tilting = rate ~= 0 and rate or nil
end
function MoveViewDownStart(speed) tilt(-(speed or 1) * tonumber(cvars.cameraPitchMoveSpeed)) end
function MoveViewUpStart(speed) tilt((speed or 1) * tonumber(cvars.cameraPitchMoveSpeed)) end
function MoveViewDownStop() if not __cam.tilting or __cam.tilting < 0 then tilt(0) end end
function MoveViewUpStop() if not __cam.tilting or __cam.tilting > 0 then tilt(0) end end
function UnitIsAFK() return MARKED_AWAY or false end
function __moveCamera(dt)
    local cam = __cam
    if cam.tilting then
        cam.pitch = math.max(-45, math.min(88, cam.pitch + cam.tilting * dt))
        cam.heardOfTilting = __t
    end
    if cam.glide then                 -- gliding into a view; a turn made meanwhile is lost
        local glide = cam.glide
        local k = math.min(1, (__t - glide.from) / glide.takes)
        cam.zoom = glide.zoom + (glide.view[1] - glide.zoom) * k
        cam.pitch = glide.pitch + (glide.view[2] - glide.pitch) * k
        cam.yaw = glide.yaw * (1 - k)
        if k >= 1 then cam.glide = nil end
    elseif cam.goal and __t >= (cam.lagUntil or 0) then
        local step, missing = 20 * dt, cam.goal - cam.zoom       -- cameraZoomSpeed: 20 a second
        if math.abs(missing) <= step then cam.zoom, cam.goal = cam.goal, nil
        else cam.zoom = cam.zoom + (missing > 0 and step or -step) end
    end
end
function GetRealZoneText() return "Silvermoon City" end
function GetSubZoneText() return "The Bazaar" end
C_Map = { GetBestMapForUnit = function() return 2393 end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.5477, 0.5486 end } end }
function GetPlayerFacing() return 3.3 end
-- A fight: the game tells addons with PLAYER_REGEN_DISABLED, and from the moment after that until
-- the fight is over an addon can neither hide nor show the game's UI.
__lockdown, __blocked = false, 0
function InCombatLockdown() return __lockdown end
do
    local show, hide = M.Show, M.Hide
    M.Show = function(self) if self == UIParent and __lockdown then __blocked = __blocked + 1 return end return show(self) end
    M.Hide = function(self) if self == UIParent and __lockdown then __blocked = __blocked + 1 return end return hide(self) end
end
function GetLocale() return "enUS" end
STANDARD_TEXT_FONT = "STD"
function GetBuildInfo() return "12.1.7", "71423", "Dec 1 2026", 120107 end
function UnitName() return "Woldorogue" end
function GetRealmName() return "Stormrage" end
C_AddOns = { GetAddOnMetadata = function(_, field) if field == "X-TPP-Shoot" then return TOC_READ and "1" or nil end if field == "Version" then return "1.0.26" end end }
C_SeasonInfo = { GetCurrentDisplaySeasonID = function() return 37 end }
PVPUtil = { GetCurrentSeasonText = function() return "Midnight Season 2" end }
local RESET0 = 1795532400
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 604800 - ((time() - RESET0) % 604800) end }
-- the real mouse and keyboard, doing the wrong thing on purpose: the shoot must not depend on them
function IsMouseButtonDown() return MOUSE_HELD end
function IsShiftKeyDown() return false end
SlashCmdList = {}
__reloads = 0
function ReloadUI() __reloads = __reloads + 1 end

-- ===== screenshots: what is on screen, written down for the Python side to draw =====
__shots = {}
__pendingShot = nil
local function visible(o)
    return M.IsVisible(o)
end
function Screenshot()
    local items = {}
    local function px(o)
        local l, b, w, h = rootRect(o)
        local k = SCREEN_H / ROOT_H
        return { l * k, SCREEN_H - (b + h) * k, w * k, h * k }
    end
    local function within(o)         -- the window (or explanation box) a text is in: it is not drawn outside that
        local top = isFrame(o) and o or o._parent
        while top._parent and top._parent ~= UIParent do top = top._parent end
        return px(top)
    end
    for _, o in ipairs(__all) do
        if visible(o) and o ~= UIParent then
            local owner = isFrame(o) and o or o._parent
            local rank = (STRATA[owner._strata] or 3) * 100000 + owner._level * 100 + (isFrame(o) and 0 or 1)
            local alpha = M.GetEffectiveAlpha(o)
            if alpha > 0 then
                if isFrame(o) and o._backdrop then
                    items[#items + 1] = { rank = rank, id = o._id, kind = "panel", rect = px(o), color = o._backdrop }
                elseif o._kind == "GameTooltip" then
                    local text = {}
                    for _, line in ipairs(o._lines or {}) do text[#text + 1] = line[1] end
                    items[#items + 1] = { rank = rank, id = o._id, kind = "panel", rect = px(o), color = { 0.05, 0.05, 0.1, 0.92 } }
                    items[#items + 1] = { rank = rank + 1, id = o._id, kind = "text", rect = px(o), within = within(o), text = table.concat(text, " / "), color = { 1, 1, 1, 1 }, size = 9 * M.GetEffectiveScale(o) * SCREEN_H / ROOT_H }
                elseif o._panelButton then
                    items[#items + 1] = { rank = rank, id = o._id, kind = "panel", rect = px(o), color = o._locked and { 0.8, 0.2, 0.2, 1 } or { 0.5, 0.05, 0.05, 1 } }
                    items[#items + 1] = { rank = rank + 1, id = o._id, kind = "text", rect = px(o), within = within(o), text = o._label or "", color = { 1, 0.82, 0, 1 }, size = 9 * M.GetEffectiveScale(o) * SCREEN_H / ROOT_H }
                elseif o._kind == "Texture" and o._fill then
                    if o._layer ~= "HIGHLIGHT" or owner._locked then
                        items[#items + 1] = { rank = rank, id = o._id, kind = "fill", rect = px(o), color = o._fill }
                    end
                elseif o._kind == "Texture" and o._image then
                    items[#items + 1] = { rank = rank, id = o._id, kind = "pointer", rect = px(o) }
                elseif o._kind == "FontString" and o._text and o._text ~= "" then
                    items[#items + 1] = { rank = rank, id = o._id, kind = "text", rect = px(o), within = within(o), text = o._text, color = o._color or { 1, 0.82, 0, 1 }, size = (o._size or 12) * M.GetEffectiveScale(o) * SCREEN_H / ROOT_H }
                elseif o._kind == "EditBox" and o._text then
                    items[#items + 1] = { rank = rank, id = o._id, kind = "text", rect = px(o), within = within(o), text = o._text:sub(1, 60), color = { 1, 1, 1, 1 }, size = 9 * M.GetEffectiveScale(o) * SCREEN_H / ROOT_H }
                end
            end
        end
    end
    table.sort(items, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.id < b.id end)
    __shots[#__shots + 1] = { stamp = date("%m%d%y_%H%M%S"), items = items, world = not UIParent._shown,
        cam = { zoom = __cam.zoom, yaw = __cam.yaw, pitch = __cam.pitch },
        main = _G["TimePlayed+MainFrame"] and M.IsVisible(_G["TimePlayed+MainFrame"]) and __texts("TimePlayed+MainFrame") or nil,
        format = cvars.screenshotFormat,
        names = { own = cvars.UnitNameOwn, title = cvars.UnitNamePlayerPVPTitle, guild = cvars.UnitNamePlayerGuild,
            guildTitle = cvars.UnitNameGuildTitle, players = cvars.UnitNameFriendlyPlayerName, enemies = cvars.UnitNameEnemyPlayerName,
            npcs = cvars.UnitNameNPC, bars = cvars.nameplateShowFriendlyPlayers, bubbles = cvars.chatBubbles } }
    __pendingShot = __t
end

local function fire(event, ...)
    for _, o in ipairs(__all) do
        if o._events[event] and o._scripts.OnEvent then o._scripts.OnEvent(o, event, ...) end
    end
end
__fire = fire
function __press(key)           -- a key is pressed: did anything listen, and did the game get the key as well?
    local heard, passed = 0, true
    for _, o in ipairs(__all) do
        if o._keyboard and o._scripts.OnKeyDown and (o._parent == nil or M.IsVisible(o)) then
            heard = heard + 1
            o._passOn = false                 -- a frame that listens keeps the key unless it says otherwise
            o._scripts.OnKeyDown(o, key)
            passed = passed and o._passOn
        end
    end
    return heard, passed
end
function __listening()
    local count = 0
    for _, o in ipairs(__all) do if o._keyboard then count = count + 1 end end
    return count
end
__probe = {}
function __step(dt)
    __t = __t + dt
    __moveCamera(dt)
    if #__probe < 20000 then
        __probe[#__probe + 1] = { t = __t, shown = UIParent._shown, zoom = __cam.zoom, yaw = __cam.yaw, pitch = __cam.pitch, shots = #__shots }
    end
    if __pendingShot and __t > __pendingShot then
        __pendingShot = nil
        fire(SHOT_FAILS and "SCREENSHOT_FAILED" or "SCREENSHOT_SUCCEEDED")
    end
    for i = #timers, 1, -1 do
        local timer = timers[i]
        if timer.due <= __t and not timer.cancelled then
            if timer.every then timer.due = timer.due + timer.every else table.remove(timers, i) end
            timer.fn()
        end
    end
    for _, o in ipairs(__all) do
        local f = o._scripts.OnUpdate
        if f and (o._parent == nil and o ~= UIParent or M.IsVisible(o)) then f(o, dt) end
    end
end

-- ===== the addon, as the game loads it =====
TPP = {}
for _, name in ipairs(ORDER) do
    assert(loadstring(SRC[name], "@Core/" .. name .. ".lua"))("TimePlayed_Plus", TPP)
end
-- what Init.lua does, without the libraries it needs
REAL_SESSIONS = {
    { startTime = time() - 3 * 86400, duration = 3600, afkDuration = 0, character = "Woldorogue - Stormrage" },
    { startTime = time() - 2 * 86400, duration = 1800, afkDuration = 120, character = "Woldorogue - Stormrage" },
}
TPP.db = { global = { sessions = REAL_SESSIONS, serverCheckpoints = { ["Woldorogue - Stormrage"] = { serverTotal = 5, timestamp = 1 } },
    season = { id = 37, start = 1787065200 } },
    profile = { positions = {}, scale = 1.0, colorTimer = true, minimap = {}, summary = "daily" } }
REAL_DB = TPP.db
TPP.characterFilter = nil
TPP.ApplyLocale("enUS")
TPP.MainUI.Create(); TPP.StatsUI.Create(); TPP.HistoryUI.Create(); TPP.CalendarUI.Create()
TPP.Utils.ApplyScale(1.0)
TPP.Data.StartSession()
TPP.Data.serverTimeRequested = true
C_Timer.After(31, function() TPP.Data.serverTimeRequested = false end)
REAL_DURATION = TPP.Data.GetSessionDuration
REAL_SAVE = TPP.Data.SaveSession
assert(loadstring(SRC.Shoot, "@Core/Shoot.lua"))("TimePlayed_Plus", TPP)

function __texts(frameName)      -- every text a window shows, top to bottom, for a look at the made-up numbers
    local frame = _G[frameName]
    local list = {}
    local function walk(o)
        for _, r in ipairs(o._regions) do
            if r._kind == "FontString" and M.IsVisible(r) and r._text and r._text ~= "" then
                local l, b = rootRect(r)
                list[#list + 1] = { y = b, x = l, text = r._text }
            end
        end
        for _, c in ipairs(o._children) do if M.IsVisible(c) then walk(c) end end
    end
    walk(frame)
    table.sort(list, function(a, b) if math.abs(a.y - b.y) > 0.5 then return a.y > b.y end return a.x < b.x end)
    local rows, lastY = {}, nil
    for _, item in ipairs(list) do
        if lastY and math.abs(lastY - item.y) <= 0.5 then
            rows[#rows] = rows[#rows] .. "  |  " .. item.text
        else
            rows[#rows + 1] = item.text
        end
        lastY = item.y
    end
    return table.concat(rows, "\n")
end
function __strata(frameName) return _G[frameName]._strata, _G[frameName]._level, _G[frameName]._shown, _G[frameName]._scale end
function __leftOnScreen()      -- anything of the shoot's own still showing: the stage, the mouse catcher, the pointer
    local count = 0
    for _, o in ipairs(__all) do
        if isFrame(o) and M.IsVisible(o) and not o._name and o._parent == UIParent
            and (o._strata == "FULLSCREEN" or o._strata == "TOOLTIP" or o._strata == "FULLSCREEN_DIALOG") and not o._backdrop then
            count = count + 1
        end
    end
    return count
end
'''


def raw_now_is_none(lua):
    """No notes have been written yet: the shoot is still running."""
    return lua.eval('TimePlayed_PlusShootDB') is None


def run_shoot(quick=False, logout_at=None, stop_at=None, toc_read=True, mouse_held=True, shot_fails=False, start_early=False, max_frames=60000,
              again=False, fight_at=None, fight_locked=False, zoom_gain=1.0, zoom_lag=0.0, slow_views=None, stubborn_ring=False, esc_at=None,
              away=False, look=None):
    typed = "test" if quick else (look or "")           # what he types after /tppshoot
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    src = lua.table()
    order = ["Utils", "Locales", "Data", "MainUI", "StatsUI", "HistoryUI", "CalendarUI"]
    for name in order:
        with open(CORE + name + ".lua", encoding="utf-8") as f:
            src[name] = f.read()
    with open(SHOOT, encoding="utf-8") as f:
        src["Shoot"] = f.read()
    g.SRC = src
    g.ORDER = lua.table(*order)
    g.TOC_READ = toc_read
    g.MOUSE_HELD = mouse_held
    g.SHOT_FAILS = shot_fails
    g.ZOOM_GAIN, g.ZOOM_LAG, g.SLOW_VIEWS = zoom_gain, zoom_lag, slow_views
    g.STUBBORN_RING = stubborn_ring
    g.MARKED_AWAY = away
    lua.execute(LUA)
    step = g["__step"]
    def printed():
        return [str(g["__printed"][i]) for i in range(1, len(g["__printed"]) + 1)]
    if not start_early:
        for _ in range(int(90 / 0.05)):               # he types the command the moment the "ready" line shows
            step(0.05)
            if any("ready." in line for line in printed()):
                break
    g.SlashCmdList["TPPSHOOT"](typed)
    texts = {}
    frames = 0
    first_raw, fight_ends = None, None
    while frames < max_frames:
        step(0.02)
        frames += 1
        shots = len(g["__shots"])
        if fight_at and shots >= fight_at:
            # A fight starts. The game tells addons first and locks its UI a moment later;
            # fight_locked tries the other order, in case that is not so.
            if fight_locked:
                lua.execute('__lockdown = true; __fire("PLAYER_REGEN_DISABLED")')
            else:
                lua.execute('__fire("PLAYER_REGEN_DISABLED"); __lockdown = true')
            texts["fight"] = {"ui_shown": bool(lua.eval("UIParent._shown")), "left": int(lua.eval("__leftOnScreen()")),
                              "real_db": bool(lua.eval("TPP.db == REAL_DB")), "ui_alpha": float(lua.eval("UIParent._alpha")),
                              "apart": int(lua.eval("__apart()"))}
            fight_at, fight_ends = None, frames + 250          # five seconds of fighting
        if fight_ends and frames >= fight_ends:
            lua.execute('__lockdown = false; __fire("PLAYER_REGEN_ENABLED")')
            fight_ends = None
        if logout_at and shots >= logout_at:
            # the game is left: the addon's own logout handler saves the session, then the shoot hears of it
            lua.execute('TPP.Data.SaveSession(TPP.db); __fire("PLAYER_LOGOUT")')
            logout_at = None
        if stop_at and shots >= stop_at:
            g.SlashCmdList["TPPSHOOT"]("stop")
            stop_at = None
        if esc_at and shots >= esc_at:
            # in the middle of it another key first, which must change nothing, then Esc
            texts["keys"] = {"other": tuple(lua.eval('{__press("W")}').values()), "still_running": raw_now_is_none(lua),
                             "esc": tuple(lua.eval('{__press("ESCAPE")}').values())}
            esc_at = None
        raw_now = lua.eval('TimePlayed_PlusShootDB')
        if raw_now is not None and not fight_ends:
            if again and first_raw is None:
                # the stopped shoot is not collected; two seconds later he starts it again
                first_raw = str(raw_now)
                texts["first"] = first_raw
                for _ in range(100):
                    step(0.02)
                g.SlashCmdList["TPPSHOOT"](typed)
            elif first_raw is None or str(raw_now) != first_raw:
                break
        # the made-up numbers, as the windows show them near the end of the demo
        manifest_peek = shots
        if "demo" not in texts and lua.eval('_G["TimePlayed+HistoryFrame"]._shown and _G["TimePlayed+CalendarFrame"]._shown and _G["TimePlayed+MainFrame"]._shown'):
            texts["demo"] = {n: str(g["__texts"]("TimePlayed+" + n + "Frame")) for n in ("Main", "Stats", "Calendar", "History")}
    for _ in range(200):                              # four more seconds, in which the camera travels back
        step(0.02)
    return lua, g, frames, texts


def draw_shots(g, folder, ext="png"):
    """Each Screenshot() call as a picture: panels and text boxes where the windows and their parts were."""
    from PIL import Image, ImageDraw, ImageFont
    import numpy as np
    os.makedirs(folder, exist_ok=True)
    fonts = {}
    def font(size):
        size = max(6, int(round(size)))
        if size not in fonts:
            try:
                fonts[size] = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", size)
            except OSError:
                fonts[size] = ImageFont.load_default()
        return fonts[size]
    # a pretend game world: a sky, hills and a figure in the middle
    w, h = 1920, 1017
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    world = np.zeros((h, w, 3), np.float32)
    world[..., 0] = 90 + 60 * yy / h + 20 * np.sin(xx / 140.0)
    world[..., 1] = 120 + 50 * np.cos(yy / 190.0) + 15 * np.sin(xx / 90.0)
    world[..., 2] = 190 - 90 * yy / h
    hill = yy > (620 + 60 * np.sin(xx / 210.0))
    world[hill] = world[hill] * 0.5 + np.array([30, 70, 25], np.float32)
    world_front = Image.fromarray(np.clip(world, 0, 255).astype(np.uint8), "RGB")
    world_back = Image.fromarray(np.clip(world[:, ::-1, ::-1], 0, 255).astype(np.uint8), "RGB")
    def world_picture(cam, names=None):
        """What the camera sees: from the front one piece of scenery and the character with a face,
        from behind another and its back; the character is smaller the further the camera is.
        Over its head stands what the game's name settings say at that moment."""
        front = abs(float(cam["yaw"]) % 360 - 180) < 45
        img = (world_front if front else world_back).copy()
        # what is far away sinks in the picture as the camera sinks toward level (10 degrees down is where it stands as drawn)
        sink = int(round(1102.0 * h / 1080.0 * (np.tan(np.radians(10.0)) - np.tan(np.radians(float(cam["pitch"]))))))
        if sink:
            img = Image.fromarray(np.roll(np.asarray(img), sink, axis=0))
        d = ImageDraw.Draw(img)
        tall = h * 0.204 * 8.5 / max(float(cam["zoom"]), 1.0)     # a fifth of the screen from 8.5 away
        head = tall * 0.25
        cx, top = w / 2.0, h * 0.5 - head / 2.0
        d.ellipse([cx - head / 2, top, cx + head / 2, top + head], fill=(200, 170, 140))
        d.rectangle([cx - tall * 0.19, top + head, cx + tall * 0.19, top + tall], fill=(110, 30, 40) if front else (60, 20, 70))
        if front:
            for side in (-1, 1):
                d.ellipse([cx + side * head * 0.2 - head * 0.07, top + head * 0.4, cx + side * head * 0.2 + head * 0.07, top + head * 0.54], fill=(20, 20, 20))
        if names and str(names["own"]) == "1":
            label = "Woldorogue" + (" the Dreaming" if str(names["title"]) == "1" else "")
            f = font(22)
            d.text((cx - f.getlength(label) / 2.0, top - 34), label, font=f, fill=(120, 130, 255))
            if str(names["guild"]) == "1":
                d.text((cx - f.getlength("<Commit>") / 2.0, top - 60), "<Commit>", font=f, fill=(120, 130, 255))
        return img
    names = []
    for n in range(1, len(g["__shots"]) + 1):
        shot = g["__shots"][n]
        if shot["world"]:
            img = world_picture(shot["cam"], shot["names"])
        else:
            img = Image.new("RGB", (w, h), (0, 0, 0))
            layer = ImageDraw.Draw(img, "RGBA")
            for i in range(1, len(shot["items"]) + 1):
                item = shot["items"][i]
                x, y, rw, rh = [item["rect"][k] for k in (1, 2, 3, 4)]
                if item["kind"] in ("panel", "fill"):
                    c = item["color"]
                    layer.rectangle([x, y, x + rw, y + rh], fill=(int(c[1] * 255), int(c[2] * 255), int(c[3] * 255), int(c[4] * 255)))
                    if item["kind"] == "panel":
                        layer.rectangle([x, y, x + rw, y + rh], outline=(150, 150, 150, 255))
                elif item["kind"] == "pointer":
                    layer.polygon([(x, y), (x, y + rh * 0.8), (x + rw * 0.3, y + rh * 0.6), (x + rw * 0.7, y + rh * 0.55)], fill=(240, 230, 210, 255), outline=(20, 20, 20, 255))
                elif item["kind"] == "text":
                    c = item["color"]
                    f = font(item["size"] * 0.95)
                    cx, cy, cw, ch = [item["within"][k] for k in (1, 2, 3, 4)]
                    left, top = int(max(x, cx)), int(max(y, cy))
                    right = int(min(w, cx + cw, x + f.getlength(str(item["text"])) + 2))
                    bottom = int(min(h, cy + ch, y + item["size"] * 1.6 + 2))
                    if right > left and bottom > top:
                        tile = Image.new("RGBA", (right - left, bottom - top), (0, 0, 0, 0))
                        ImageDraw.Draw(tile).text((x - left, y - top), str(item["text"]), font=f, fill=(int(c[1] * 255), int(c[2] * 255), int(c[3] * 255), 255))
                        img.paste(tile, (left, top), tile)
        name = "WoWScrnShot_%s.%s" % (shot["stamp"], "jpg" if str(shot["format"]) == "jpeg" else ext)
        if name.endswith(".jpg"):
            img.save(os.path.join(folder, name), quality=95)
        else:
            img.save(os.path.join(folder, name))
        names.append(name)
    return names


def refusals():
    """The cases in which the shoot must not start, or must give up, and leave everything alone."""
    results = []
    def check(name, ok, detail=""):
        results.append((name, bool(ok), detail))
    for label, kwargs, expect in [
        ("the game has not read the changed addon list", {"toc_read": False}, "has not read"),
        ("right after login", {"start_early": True}, "still finishing"),
        ("the character is marked Away (its name would read <Away> in the pictures)", {"away": True}, "marked as Away"),
        ("a mistyped look (/tppshoot decmber), which must not cost a shoot with another one", {"look": "decmber"}, "is not a look"),
    ]:
        lua, g, frames, _ = run_shoot(max_frames=400, **kwargs)
        printed = [str(g["__printed"][i]) for i in range(1, len(g["__printed"]) + 1)]
        check("%s: it says so and does not start" % label, any(expect in p for p in printed) and lua.eval("TimePlayed_PlusShootDB == nil") and len(g["__shots"]) == 0, printed[-1:])
        check("%s: nothing was changed" % label, lua.eval("TPP.db == REAL_DB and TPP.Data.GetSessionDuration == REAL_DURATION and __cvar('screenshotFormat') == 'jpeg' and UIParent._shown and __leftOnScreen() == 0"))
        check("%s: the camera was not touched" % label, lua.eval("__cam.zoom == 3.64 and __cam.yaw == 40 and __cam.pitch == 22 and #__cam.calls == 0 and __cvar('cameraView') == '3' and __cvar('cameraViewBlendStyle') == '1'"))
    lua, g, frames, _ = run_shoot(shot_fails=True)
    manifest = json.loads(str(g["TimePlayed_PlusShootDB"]))
    check("screenshots failing: it gives up after three and says why", manifest["status"] == "error" and "not taking" in str(manifest.get("problem")) and len(manifest["shots"]) == 3, "%s / %s / %d" % (manifest["status"], manifest.get("problem"), len(manifest["shots"])))
    check("screenshots failing: everything is back as it was", lua.eval("TPP.db == REAL_DB and TPP.Data.GetSessionDuration == REAL_DURATION and TPP.Data.SaveSession == REAL_SAVE and __cvar('screenshotFormat') == 'jpeg' and __cvar('UnitNameOwn') == '0' and __cvar('UnitNamePlayerGuild') == '1' and UIParent._shown and UIParent._alpha == 1 and __apart() == 0 and __leftOnScreen() == 0 and #REAL_SESSIONS == 2"))
    check("screenshots failing: the camera is behind the character again, at the distance it had", lua.eval("math.abs(__cam.zoom - 3.64) <= 0.05 and __cam.yaw == 0 and __cvar('cameraViewBlendStyle') == '1'"), "%s %s" % (lua.eval("__cam.zoom"), lua.eval("__cam.yaw")))
    lua, g, frames, _ = run_shoot(mouse_held=False)
    manifest = json.loads(str(g["TimePlayed_PlusShootDB"]))
    lua2, g2, frames2, _ = run_shoot(mouse_held=True)
    manifest2 = json.loads(str(g2["TimePlayed_PlusShootDB"]))
    same = [s["id"] for s in manifest["states"]] == [s["id"] for s in manifest2["states"]] and \
        all(sorted(a["frames"]) == sorted(b["frames"]) for a, b in zip(manifest["states"], manifest2["states"]))
    check("a held mouse button makes no difference to any step", same and manifest["status"] == manifest2["status"] == "complete")
    for name, ok, detail in results:
        print("%s  %s%s" % ("PASS" if ok else "FAIL", name, "" if ok or detail in ("", None) else "   -> got: %s" % (detail,)))
    failed = sum(1 for _, ok, _ in results if not ok)
    print("\n%d of %d checks passed" % (len(results) - failed, len(results)))
    return failed


def main():
    if option("--refusals"):
        return refusals()
    quick = bool(option("--quick"))
    logout_at = option("--logout-at")
    stop_at = option("--stop-at")
    esc_at = option("--esc-at")
    twice = option("--twice")
    fight_at = option("--fight-at")
    fight_locked = bool(option("--fight-locked"))
    look = option("--look")
    if look is True:
        sys.exit("--look needs a name")
    started = pytime.time()
    lua, g, frames, texts = run_shoot(quick=quick, look=look, logout_at=int(logout_at) if logout_at else None,
                                      stop_at=int(twice or stop_at) if (twice or stop_at) else None, again=bool(twice),
                                      fight_at=int(fight_at) if fight_at else None, fight_locked=fight_locked,
                                      zoom_gain=float(option("--zoom-gain", 1.0)), zoom_lag=float(option("--zoom-lag", 0.0)),
                                      slow_views=float(option("--slow-views")) if option("--slow-views") else None,
                                      stubborn_ring=bool(option("--stubborn-ring")), esc_at=int(esc_at) if esc_at else None)
    raw = str(g["TimePlayed_PlusShootDB"])
    manifest = json.loads(raw)
    results = []
    def check(name, ok, detail=""):
        results.append((name, bool(ok), detail))

    interrupted = bool(logout_at or stop_at or fight_at or esc_at)
    shots = manifest["shots"]
    states = manifest["states"]
    first = json.loads(texts["first"]) if texts.get("first") else None
    camera = manifest.get("camera") or {}
    distances = camera.get("distances") or []
    hidden_shots = len(distances) + 1      # taken with the game's UI hidden: the photos, and one before them (from behind, or before the tilt)
    offset = len(first["shots"]) if first else 0
    seen = [g["__shots"][offset + n]["cam"] for n in range(1, len(shots) + 1)] if len(g["__shots"]) >= offset + len(shots) else []
    printed = [str(g["__printed"][i]) for i in range(1, len(g["__printed"]) + 1)]
    ready_at = [g["__printedAt"][i + 1] for i, line in enumerate(printed) if "ready." in line]
    check("the ready line shows when the addon's login checks are over (31 s in), not before", ready_at and 31 <= ready_at[0] < 33, ready_at)
    check("the command is accepted the moment the ready line shows", not any("still finishing" in line for line in printed) and any("starting in 3 seconds" in line for line in printed))
    check("the shoot ended as expected", manifest["status"] == ("stopped" if interrupted else "complete"), "%s / %s" % (manifest["status"], manifest.get("problem")))
    check("the notes are one JSON text without line breaks", "\n" not in raw and raw.startswith("{"))
    check("every screenshot was taken (one may be cut short when the shoot is interrupted)", sum(1 for s in shots if not s["ok"]) <= (1 if interrupted else 0), [s["state"] for s in shots if not s["ok"]])
    stamps = [s["stamp"] for s in shots]
    check("no two screenshots share a second of the clock (the game names files by the second)", len(set(stamps)) == len(stamps), len(stamps) - len(set(stamps)))
    check("the pretend game took exactly the screenshots the notes list", len(g["__shots"]) == len(shots) + (len(first["shots"]) if first else 0), "%d / %d" % (len(g["__shots"]), len(shots)))
    if first:
        check("the first shoot was stopped, and its notes say so", first["status"] == "stopped" and len(first["shots"]) >= int(twice), "%s / %d" % (first["status"], len(first["shots"])))
        check("the second shoot carries the file stamps of the first, which was never collected", sorted(manifest.get("earlier", [])) == sorted(s["stamp"] for s in first["shots"]), "%d / %d" % (len(manifest.get("earlier", [])), len(first["shots"])))
    else:
        check("a first shoot has no earlier screenshots to carry", manifest.get("earlier") == [], manifest.get("earlier"))
    if fight_at:
        fight = texts.get("fight", {})
        check("a fight ends the shoot, and the notes say why", manifest["status"] == "stopped" and manifest.get("problem") == "a fight started", "%s / %s" % (manifest["status"], manifest.get("problem")))
        check("at the moment the fight starts the black stage is gone and the real history is back", fight.get("left") == 0 and fight.get("real_db") is True, fight)
        if fight_locked:
            check("the game's UI could not be brought back in the fight (this run locks it first) and came back when it was over",
                  lua.eval("UIParent._shown") and (fight.get("ui_shown") is False) == (int(fight_at) <= hidden_shots), fight)
        else:
            check("the game's UI is shown at the moment the fight starts", fight.get("ui_shown") is True, fight)
        check("at the moment the fight starts the game's UI is not see-through, and nothing stands apart from it", fight.get("ui_alpha") == 1 and fight.get("apart") == 0, fight)
        check("it says that it stopped and how to start again", any("a fight started" in line and "/tppshoot" in line for line in printed), printed[-1:])
    if esc_at:
        pressed = texts.get("keys", {})
        check("during the shoot another key than Esc is heard, passed on to the game, and changes nothing",
              pressed.get("other") == (1, True) and pressed.get("still_running") is True, pressed)
        check("Esc is heard and kept from the game, and ends the shoot", pressed.get("esc") == (1, False) and manifest["status"] == "stopped", "%s / %s" % (pressed, manifest["status"]))
        check("it says that it stopped and how to start again", any("stopped" in line and "/tppshoot" in line for line in printed), printed[-1:])
    by_state = {}
    for s in shots:
        by_state.setdefault(s["state"], []).append(s["backdrop"])
    if not interrupted:
        expected = [("world", "behind" if len(distances) > 1 else "untilted")] + [("world", "world")] * len(distances)
        check("the world is photographed first: once before (from behind while the distance is being chosen, else before the camera is tilted), then at each distance",
              len(distances) >= 1 and [(s["state"], s["backdrop"]) for s in shots[:hidden_shots]] == expected, [(s["state"], s["backdrop"]) for s in shots[:hidden_shots + 1]])
        world_shots = [(s, seen[i]) for i, s in enumerate(shots) if s["state"] == "world" and s["backdrop"] == "world"]
        # what the two looks are, said here a second time on purpose: (camera distance, tilt)
        looks = {"march": (8.4, 2.2), "december": (7.3, 4)}
        asked = look if look and not quick else "march"
        check("the shoot takes the look asked for (%s%s): its notes name it, with the camera distance and the tilt that are its own" % (asked, "" if look and not quick else ", the standard"),
              camera.get("look") == asked and (camera.get("use"), camera.get("tilt")) == looks[asked] and distances == [looks[asked][0]],
              "%s / %s / %s / %s" % (camera.get("look"), camera.get("use"), camera.get("tilt"), distances))
        if look and not quick:
            check("the line that says it is starting names the look", any("starting in 3 seconds" in line and '"%s"' % look in line for line in printed), [line for line in printed if "starting" in line])
        behind = [seen[i] for i, s in enumerate(shots) if s["backdrop"] == "behind"]
        if behind:
            check("the photo from behind shows the game's second view: behind the character, 10 degrees up, 5.55 away",
                  behind[0]["yaw"] == 0 and abs(behind[0]["pitch"] - 10) < 1e-6 and abs(behind[0]["zoom"] - 5.55) < 1e-6,
                  "%s %s %s" % (behind[0]["yaw"], behind[0]["pitch"], behind[0]["zoom"]))
        over = [g["__shots"][offset + i + 1]["names"] for i, s in enumerate(shots) if s["state"] == "world"]
        check("in every photo of the world the character's own name stands over its head, with title and guild as the player has them, and nothing over anybody else",
              over and all(all(str(n[k]) == "1" for k in ("own", "title", "guild", "guildTitle")) and all(str(n[k]) == "0" for k in ("players", "enemies", "npcs", "bars", "bubbles")) for n in over),
              [dict((k, str(n[k])) for k in ("own", "title", "guild", "players", "bars", "bubbles")) for n in over[:2]])
        untilted = [(s, seen[i], g["__shots"][offset + i + 1]["format"]) for i, s in enumerate(shots) if s["backdrop"] == "untilted"]
        if untilted:
            check("the picture before the tilt shows the view as the game gives it, from the front and 10 degrees down, and is a JPEG (the filming starts at lossless pictures only)",
                  untilted[0][1]["yaw"] == 180 and abs(untilted[0][1]["pitch"] - 10) < 1e-6 and str(untilted[0][2]) == "jpeg", "%s %s" % (untilted[0][1]["pitch"], untilted[0][2]))
            check("the photo is taken from the character's front with the camera tilted down to the %s degrees asked for, and is lossless" % camera.get("tilt"),
                  world_shots and all(c["yaw"] == 180 and abs(c["pitch"] - camera["tilt"]) < 0.3 for _, c in world_shots)
                  and all(str(g["__shots"][offset + i + 1]["format"]) == "tga" for i, s in enumerate(shots) if s["backdrop"] != "untilted"), [(c["yaw"], round(c["pitch"], 2)) for _, c in world_shots])
        else:
            check("every other photo of the world is from the character's front, at the view's tilt",
                  world_shots and all(c["yaw"] == 180 and abs(c["pitch"] - 10) < 1e-6 for _, c in world_shots), [(c["yaw"], c["pitch"]) for _, c in world_shots])
        if float(option("--zoom-gain", 1.0)) > 0:
            check("each is at the distance asked for, to a twentieth of a yard, and the notes say so",
                  [s.get("want") for s, _ in world_shots] == distances and all(abs(c["zoom"] - s["want"]) <= 0.05 + 1e-9 and abs(s["zoom"] - c["zoom"]) < 1e-3 for s, c in world_shots),
                  [(s.get("want"), round(c["zoom"], 3)) for s, c in world_shots])
        else:
            check("a game that does not zoom: the photos are taken all the same, the notes say at what distance, and two requests a photo is all it tried",
                  len(world_shots) == len(distances) and all(abs(s["zoom"] - 5.55) < 1e-6 for s, _ in world_shots) and lua.eval("#__cam.calls") <= 2 * (len(distances) + 1),
                  "%s / %d requests" % ([s["zoom"] for s, _ in world_shots], lua.eval("#__cam.calls")))
        if len(distances) == 1:
            # after the one photo the view is held for the film: nothing on screen changes for that long
            probe = [g["__probe"][i] for i in range(1, len(g["__probe"]) + 1)]
            taken = offset + 1 + [i for i, s in enumerate(shots) if s["backdrop"] == "world"][0]      # which screenshot the photo is
            photo = next((p for p in probe if p["shots"] >= taken), None)
            held = [p for p in probe if photo and photo["t"] + 0.2 <= p["t"] <= photo["t"] + (camera.get("film") or 0)]
            check("after its photo the shoot holds the view for the film: %s seconds with the game's UI hidden, the camera still and no screenshot" % camera.get("film"),
                  (camera.get("film") or 0) >= 12 and len(held) > 100 and all(p["shown"] is False and abs(p["zoom"] - photo["zoom"]) < 1e-9 and abs(p["pitch"] - photo["pitch"]) < 1e-9
                                                                               and p["yaw"] == photo["yaw"] and p["shots"] == taken for p in held),
                  "%s s, %d moments looked at" % (camera.get("film"), len(held)))
        settings = camera.get("settings") or {}
        where = manifest.get("where") or {}
        check("the notes carry the camera settings, the distance the player had, and where the photo was taken",
              len(settings) == 9 and all(v is not None for v in settings.values()) and abs(camera.get("before", 0) - 3.64) < 1e-6
              and abs(camera.get("viewZoom", 0) - 5.55) < 1e-6 and where.get("zone") == "Silvermoon City" and where.get("place") == "The Bazaar"
              and where.get("map") == 2393 and abs(where.get("x", 0) - 0.5477) < 1e-6 and abs(where.get("facing", 0) - 189.076) < 0.01, "%s / %s" % (camera, where))
        check("every step has a black and a white screenshot", all(sorted(by_state[s["id"]])[:1] == ["black"] and "white" in by_state[s["id"]] for s in states), {k: v for k, v in by_state.items() if k != "world" and ("black" not in v or "white" not in v)})
        check("the check step has a grey one too", "gray" in by_state.get("check", []))
        check("the game's UI was hidden for the world photo", manifest.get("uiHidden") is True)
        check("screenshots were TGA (nothing lost) during the shoot", manifest.get("shotFormat") == "tga", manifest.get("shotFormat"))
    ring = int(lua.eval("__ring"))
    window_shots = [n for n in range(1, len(g["__shots"]) + 1) if not g["__shots"][n]["world"]]
    ringed = [n for n in window_shots if any(g["__shots"][n]["items"][i]["id"] == ring for i in range(1, len(g["__shots"][n]["items"]) + 1))]
    if option("--stubborn-ring"):
        check("this run's ring does not go see-through with the game's UI: it is in every screenshot of the windows", ringed == window_shots, "%d of %d" % (len(ringed), len(window_shots)))
    else:
        check("another addon's ring around the mouse pointer, on the topmost layer of all, is in no screenshot of the windows", not ringed, "%d of %d: %s" % (len(ringed), len(window_shots), ringed[:6]))
    drawn = [n for n in window_shots if len(g["__shots"][n]["items"]) < 2]
    check("the backdrop and the addon's own windows are in every one of them", not drawn, drawn[:6])
    ids = [s["id"] for s in states]
    frames_of = {s["id"]: sorted(s["frames"].keys()) for s in states}
    if not quick and not interrupted:
        # the ten steps of the running time: every line of time in the main window is one second on from the step before
        def times(text):
            found = []
            for line in str(text).split("\n"):
                m = re.search(r"(?:(\d+)h )?(?:(\d+)m )?(\d+)s", line)
                if m:
                    found.append(int(m.group(1) or 0) * 3600 + int(m.group(2) or 0) * 60 + int(m.group(3)))
            return found
        said = {s["state"]: times(g["__shots"][offset + n + 1]["main"]) for n, s in enumerate(shots) if s["state"].startswith("k") and s["backdrop"] == "black"}
        steps = sorted(said)
        check("the main window is photographed at ten seconds one after the other: its three lines of time each go up by one from step to step",
              steps == ["k%02d" % n for n in range(10)] and len(said["k00"]) == 3
              and all(said[steps[n]] == [v + n for v in said["k00"]] for n in range(10)), {k: said[k] for k in steps[:3]})
        still_said = [times(g["__shots"][offset + n + 1]["main"]) for n, s in enumerate(shots) if s["state"] in ("d01", "d08b", "check") and s["backdrop"] == "black"]
        check("in every other step the time stands still at the same numbers", len(still_said) == 3 and all(v == said["k00"] for v in still_said), still_said)
    if not quick and not interrupted:
        want = {
            "d01": ["Main"], "d02b": ["Main", "Stats"], "d03b": ["Calendar", "Main", "Stats"],
            "d08b": ["Calendar", "History", "Main", "Stats"],
            "r01": ["History"], "r02": ["History", "Tooltip"], "r03": ["DayList", "History", "Tooltip"],
            "r04": ["DayList", "History"], "r05": ["History"], "r06": ["History", "Tooltip"],
            "c01": ["Calendar", "Stats"], "c02": ["Calendar", "Stats", "Tooltip"], "c03": ["Calendar", "DayList", "Stats"],
            "e01": ["History"], "e02": ["History"], "v01": ["CSV", "History"], "pointer": ["Pointer"],
        }
        for sid, expected in want.items():
            check("step %s shows %s" % (sid, ", ".join(expected)), frames_of.get(sid) == expected, frames_of.get(sid))
        check("the demo drags across several days", len([i for i in ids if i.startswith("d05")]) >= 3, [i for i in ids if i.startswith("d05")])
        check("the demo goes a month back and forward again", "d06b" in ids and "d07" in ids)
        check("the demo scrolls History four times", len([i for i in ids if i.startswith("d09")]) == 4)
        pointed = [s["id"] for s in states if s["seq"] in ("demo", "recovered") and s["id"] not in ("d01", "r01") and not s.get("at")]
        check("every later step of the two GIFs says where the pointer is", not pointed, pointed)
        off = []
        for s in states:
            for fname, r in s["frames"].items():
                if not (r["x"] >= 0 and r["y"] >= 0 and r["x"] + r["w"] <= manifest["screen"]["w"] and r["y"] + r["h"] <= manifest["screen"]["h"]):
                    off.append("%s/%s %s" % (s["id"], fname, r))
        check("every window, list and explanation is wholly on the screen in every step", not off, off)
        main_rect = [s for s in states if s["id"] == "d01"][0]["frames"]["Main"]
        check("at 1.5 pixels per unit the main window is 390 x 297 pixels", abs(main_rect["w"] - 390) < 0.6 and abs(main_rect["h"] - 297) < 0.6, main_rect)
        hist2 = [s for s in states if s["id"] == "r01"][0]["frames"]["History"]
        check("at 2 pixels per unit History is 1040 x 480 pixels", abs(hist2["w"] - 1040) < 0.6 and abs(hist2["h"] - 480) < 0.6, hist2)

    # everything is back as it was
    L = lua.eval
    check("after: the addon reads the real history again", L("TPP.db == REAL_DB"))
    check("after: the real history holds what it held (plus the session saved by a logout)", L("#REAL_SESSIONS") == (3 if logout_at else 2), L("#REAL_SESSIONS"))
    check("after: the real history was never written to", L("REAL_SESSIONS[1].duration == 3600 and REAL_SESSIONS[2].duration == 1800 and REAL_SESSIONS[1].seen == nil and REAL_DB.global.serverCheckpoints['Woldorogue - Stormrage'].serverTotal == 5"))
    check("after: the session clock and the save function are the addon's own again", L("TPP.Data.GetSessionDuration == REAL_DURATION and TPP.Data.SaveSession == REAL_SAVE"))
    if logout_at:
        saved = L("REAL_SESSIONS[3].duration")
        check("a logout during the shoot saved the real session with its real length, not the shown 47m 12s", saved and saved != 2832 and saved > 30, saved)
    check("after: screenshots are JPEG at the player's quality again", L("__cvar('screenshotFormat') == 'jpeg' and __cvar('screenshotQuality') == '3'"), "%s %s" % (L("__cvar('screenshotFormat')"), L("__cvar('screenshotQuality')")))
    check("after: names, health bars and speech bubbles over heads are as they were (own name off, title and guild on)", L("__cvar('UnitNameOwn') == '0' and __cvar('UnitNamePlayerPVPTitle') == '1' and __cvar('UnitNamePlayerGuild') == '1' and __cvar('UnitNameGuildTitle') == '1' and __cvar('UnitNameFriendlyPlayerName') == '1' and __cvar('nameplateShowFriendlyPlayers') == '1' and __cvar('UnitNameNPC') == '0' and __cvar('chatBubbles') == '1' and __cvar('chatBubblesParty') == '1' and __cvar('chatBubblesRaid') == '0'"))
    if not interrupted or (fight_at and int(fight_at) >= 2) or (stop_at and int(stop_at) >= 2) or (esc_at and int(esc_at) >= 2):
        log = [str(g["__cvarLog"][i]) for i in range(1, len(g["__cvarLog"]) + 1)]
        check("for the world photo the character's own name was switched on, other names and speech bubbles that were on were switched off, and title and guild were left alone",
              "UnitNameOwn=1" in log and all(name + "=0" in log for name in ("UnitNameFriendlyPlayerName", "nameplateShowFriendlyPlayers", "nameplateShowEnemies", "chatBubbles", "chatBubblesParty"))
              and not any(entry.startswith(("UnitNamePlayerPVPTitle=", "UnitNamePlayerGuild=", "UnitNameGuildTitle=", "chatBubblesRaid=", "UnitNameNPC=")) for entry in log), log[:14])
    check("after: the game's UI is shown", L("UIParent._shown"))
    now = (L("__cam.zoom"), L("__cam.yaw"))
    if camera and float(option("--zoom-gain", 1.0)) > 0:
        check("after: the camera is behind the character again, at the distance the player had (3.64)", abs(now[0] - 3.64) <= 0.05 and now[1] == 0, now)
    elif camera:
        check("after: the camera is behind the character again (this pretend game does not zoom)", now[1] == 0, now)
    else:
        check("after: the camera was never touched", now == (3.64, 40) and L("#__cam.calls") == 0, now)
    check("after: camera views glide again as they did, and nothing is still zooming or tilting", L("__cvar('cameraViewBlendStyle') == '1' and __cam.goal == nil and __cam.glide == nil and __cam.tilting == nil"))
    if camera:
        check("after: the camera looks down as the game's view does (10 degrees), or as the player had it if the shoot never reached the camera", abs(L("__cam.pitch") - 10) < 1e-6 or (abs(L("__cam.pitch") - 22) < 1e-6 and L("#__cam.calls") == 0), L("__cam.pitch"))
    check("after: the tooltip has its own size again", abs(L("GameTooltip._scale") - 1) < 1e-9, L("GameTooltip._scale"))
    for name in ("Main", "Stats", "History", "Calendar"):
        strata, level, shown, scale = g["__strata"]("TimePlayed+" + name + "Frame")
        check("after: the %s window is closed, on its own layer and at its own size" % name, strata == "MEDIUM" and not shown and abs(scale - 1) < 1e-9, "%s %s %s %s" % (strata, level, shown, scale))
    check("after: the game's UI can be seen again, and nothing still stands apart from it", L("UIParent._alpha == 1 and __apart() == 0"),"%s %s" % (L("UIParent._alpha"), L("__apart()")))
    check("after: the black stage, the mouse catcher and the pointer are gone", g["__leftOnScreen"]() == 0, g["__leftOnScreen"]())
    check("after: nothing listens to the keyboard any more, and a key goes to the game alone", L("__listening()") == 0 and tuple(L('{__press("ESCAPE")}').values()) == (0, True), L("__listening()"))
    if not interrupted:
        check("it says it is done and offers the save button", any("done," in p for p in printed), printed[-2:])

    for name, ok, detail in results:
        print("%s  %s%s" % ("PASS" if ok else "FAIL", name, "" if ok or detail in ("", None) else "   -> got: %s" % (detail,)))
    failed = sum(1 for _, ok, _ in results if not ok)
    print("\n%d of %d checks passed   (%d screenshots, %d steps, %.0f simulated seconds, %d frames)" % (
        len(results) - failed, len(results), len(shots), len(states), manifest["finished"] - manifest["started"], frames))
    calls = [round(g["__cam"]["calls"][i], 3) for i in range(1, len(g["__cam"]["calls"]) + 1)]
    print("the camera was asked to zoom %d times: %s" % (len(calls), calls))
    for line in manifest.get("log", []):
        print("note from the shoot: " + line)
    if texts.get("demo"):
        print("\n--- what the windows show with the made-up play time ---")
        for name in ("Main", "Stats", "Calendar", "History"):
            print("[%s]\n%s\n" % (name, texts["demo"][name]))

    if option("--no-build") or interrupted:
        return failed
    ext = "tga" if option("--tga") else "png"
    # the pretend screenshots and saved file, then the real collect and build
    shutil.rmtree(OUT, ignore_errors=True)
    shots_dir = os.path.join(OUT, "Screenshots")
    names = draw_shots(g, shots_dir, ext)
    saved = os.path.join(OUT, "TimePlayed_Plus.lua")
    with open(saved, "w", encoding="utf-8") as f:
        f.write('\nTimePlayed_PlusDB = {\n["global"] = {\n},\n}\n')
        f.write('TimePlayed_PlusShootDB = "%s"\n' % raw.replace("\\", "\\\\").replace('"', '\\"'))
    os.environ["TPP_MEDIA"] = os.path.join(OUT, "media")
    sys.path.insert(0, REPO + "tools/shoot")
    import shoot as tool
    tool.MEDIA = os.environ["TPP_MEDIA"]
    game = tool.Game()
    filmed = len(distances) == 1 and not option("--no-film")
    short_film = bool(option("--short-film"))
    if filmed:
        # The film the recorder makes while the view is held: the whole screen as the photo has it,
        # one picture for each of the GIF's. In it the figure sways, somebody walks across at the
        # back, and every pixel flickers by a level, as a filmed picture does. Its first two
        # pictures are not of that view (the recorder began a moment early). --short-film: the
        # view is left after five seconds, so that the film has to be played in a loop.
        from PIL import Image
        import numpy as np
        import subprocess
        first_photo = [n for n, s in zip(names, shots) if s["state"] == "world" and s["backdrop"] == "world"][0]
        photo = np.asarray(Image.open(os.path.join(shots_dir, first_photo)).convert("RGB"))
        graph, (fx, fy, fw, fh) = tool.film_source((photo.shape[1], photo.shape[0]))
        os.makedirs(os.path.join(tool.MEDIA, "_film"), exist_ok=True)
        base = os.path.join(tool.MEDIA, "_film", "film-pretend")
        writer = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (fw, fh), "-r", tool.FILM_RATE,
                                   "-i", "-", "-c:v", "ffv1", base + ".mkv"], stdin=subprocess.PIPE)
        noise = np.random.RandomState(7)
        count = int(round(tool.FILM_SECONDS * tool.FILM_FPS))
        for k in range(count):
            if k < 2 or (short_film and k >= 44):
                frame = np.zeros_like(photo)
            else:
                frame = photo.astype(np.int16) + noise.randint(-1, 2, photo.shape[:2])[:, :, None]
                lift = 3 * np.sin(2 * np.pi * k / 25.0)            # the figure sways, in a loop of three seconds
                whole, part = int(np.floor(lift)), lift - np.floor(lift)
                x0, x1, y0, y1 = fw // 2 - 70, fw // 2 + 70, int(fh * 0.585) - 130, int(fh * 0.585) + 130
                figure = photo[y0:y1, x0:x1].astype(np.float32)
                frame[y0:y1, x0:x1] = np.roll(figure, whole, axis=0) * (1 - part) + np.roll(figure, whole + 1, axis=0) * part + 0.5
                walker = 200 + 14 * k                              # somebody walking across at the back
                frame[int(fh * 0.40):int(fh * 0.40) + 90, walker:walker + 40] = (40, 30, 60)
                frame = np.clip(frame, 0, 255).astype(np.uint8)
            writer.stdin.write(frame.tobytes())
        writer.stdin.close()
        assert writer.wait() == 0
        with open(base + ".json", "w", encoding="utf-8") as f:
            json.dump({"started": manifest["started"] + 6, "took": tool.FILM_SECONDS + 0.3, "seconds": tool.FILM_SECONDS, "fps": tool.FILM_FPS,
                       "box": [fx, fy, fw, fh], "screen": [photo.shape[1], photo.shape[0]], "file": "film-pretend.mkv"}, f)
    # the screenshots are moved, as from the real folder, so what is left behind there shows
    run = tool.collect(game, saved, shots_dir, keep_originals=False)
    left = sorted(os.listdir(shots_dir))
    raw_files = sorted(os.listdir(os.path.join(run, "raw")))
    aside = sorted(os.listdir(os.path.join(run, "earlier"))) if os.path.isdir(os.path.join(run, "earlier")) else []
    build_results = [
        ("collect: nothing of the shoot is left in the Screenshots folder", not left, left[:5]),
        ("collect: every screenshot of the shoot is in the run's folder, as PNG (the picture before the tilt as the JPEG it is)",
         len(raw_files) == len(shots) and all(n.endswith(".png") or "untilted" in n for n in raw_files), "%d / %d" % (len(raw_files), len(shots))),
        ("collect: the screenshots the stopped shoot left behind were put aside", len(aside) == (len(first["shots"]) if first else 0), len(aside)),
    ]
    run_again = tool.collect(game, saved, shots_dir, keep_originals=False)
    again_manifest = json.load(open(os.path.join(run_again, "shoot.json"), encoding="utf-8"))
    build_results.append(("collect: collecting a second time changes nothing", run_again == run and all(s.get("local") for s in again_manifest["shots"]) and sorted(os.listdir(os.path.join(run, "raw"))) == raw_files, ""))
    report = tool.build(run)
    if option("--stubborn-ring"):
        strays = report.get("strays") or []
        build_results.append(("build: it says that something else is in the pictures, and where (the ring, 40 x 40 at 877, 70)",
                              len(strays) == 1 and abs(strays[0]["x"] - 877) <= 2 and abs(strays[0]["y"] - 70) <= 2 and abs(strays[0]["w"] - 40) <= 2
                              and any("not the addon's own" in note for note in report["notes"]), strays))
    else:
        build_results.append(("build: nothing but the addon's own windows is on any screenshot of the steps", report.get("strays") == [], report.get("strays")))
        if not quick:                         # the quick shoot has one step only, and the build says which are missing
            expected_notes = 1 if option("--short-film") and len(distances) == 1 and not option("--no-film") else 0      # the short film's loop is said
            build_results.append(("build: no notes of trouble", len(report["notes"]) == expected_notes, report["notes"]))
    if len(distances) > 1:
        build_results.append(("build: a sheet with the photos of the world to choose from was made", os.path.isfile(report.get("world_choices") or ""), report.get("world_choices")))
    demo = [made for made in report["gifs"] if os.path.basename(made["path"]) == "demo.gif"]
    if demo:
        from PIL import Image
        import numpy as np
        gif = Image.open(demo[0]["path"])
        pictures = []
        for k in range(gif.n_frames):
            gif.seek(k)
            pictures.append((gif.info.get("duration"), np.asarray(gif.convert("RGB")).astype(int)))
        half_h = (manifest["screen"]["h"] - manifest["screen"]["h"] % 2) // 2
        build_results.append(("build: the demo GIF has the format of the project page's: half the screen's size, 80 pictures of 120 ms each",
                              gif.size == (960, half_h) and len(pictures) == 80 and all(ms == 120 for ms, _ in pictures),
                              "%s, %d pictures, lengths %s" % (gif.size, len(pictures), sorted(set(ms for ms, _ in pictures)))))
        changes = [np.abs(pictures[k + 1][1] - pictures[k][1]).max(axis=2) > 24 for k in range(3)]       # the first rest: the pointer has not set out yet
        # Behind the windows the GIF shows a part of the screen, enlarged (the look's cut). Where
        # the figure and the walker of the pretend film are in the GIF follows from that part.
        hh, ww = pictures[0][1].shape[:2]
        with Image.open(os.path.join(run, "raw", report["world"]["file"])) as img:
            photo_seen = img.convert("RGB")
        pw, ph = photo_seen.size
        shows = report.get("demo_shows") or {}
        part = tuple(shows["part"]) if shows.get("part") else None
        box = part or (0, 0, pw, ph)
        def on_gif(x0, y0, x1, y1, pad=10):
            """A piece of the screen as a mask over the GIF's picture, a little wider all round."""
            fx, fy = ww / float(box[2] - box[0]), hh / float(box[3] - box[1])
            mask = np.zeros((hh, ww), bool)
            mask[max(0, int((y0 - pad - box[1]) * fy) - 2):max(0, int((y1 + pad - box[1]) * fy) + 3),
                 max(0, int((x0 - pad - box[0]) * fx) - 2):max(0, int((x1 + pad - box[0]) * fx) + 3)] = True
            return mask
        moving = on_gif(pw // 2 - 70, int(ph * 0.585) - 130, pw // 2 + 70, int(ph * 0.585) + 130) | on_gif(0, int(ph * 0.40), pw, int(ph * 0.40) + 90)
        beside = np.zeros((hh, ww), bool)                  # left and right of the main window, which is all the first picture shows; the pointer rests further in
        beside[:, :int(ww * 0.28)] = beside[:, int(ww * 0.72):] = True
        beside &= ~moving
        as_cut = np.asarray(photo_seen.crop(box).resize((ww, hh), Image.LANCZOS)).astype(int)
        as_whole = np.asarray(photo_seen.resize((ww, hh), Image.LANCZOS)).astype(int)
        off_cut = float(np.abs(pictures[0][1] - as_cut)[beside].mean())
        off_whole = float(np.abs(pictures[0][1] - as_whole)[beside].mean())
        build_results.append(("build: behind its windows the demo GIF shows the part of the screen that goes with the shoot's look (%s), enlarged, and not the whole screen" % camera.get("look"),
                              shows.get("look") == camera.get("look") and part is not None and part == tool.demo_cut(camera.get("look"), (pw, ph))
                              and off_cut < 6 and off_whole > 2 * off_cut + 3,
                              "%s: part %s; the picture is %.1f of 255 away from that part of the photo and %.1f from the whole photo" % (shows.get("look"), part, off_cut, off_whole)))
        part = demo[0].get("clock")
        if not quick:
            a, b = (part[0] // 2, part[1] // 2), (part[2] // 2 + 1, part[3] // 2 + 1)
            face = [p[a[1]:b[1], a[0]:b[0]] for _, p in pictures]
            second = [int(k * 0.12) for k in range(len(pictures))]
            within = [k for k in range(1, len(pictures)) if second[k] == second[k - 1] and np.abs(face[k] - face[k - 1]).max() > 24]
            across = [k for k in range(1, len(pictures)) if second[k] != second[k - 1] and np.abs(face[k] - face[k - 1]).max() <= 24]
            build_results.append(("build: in the demo GIF the time in the main window runs: it changes with every new second (nine times) and stands within each",
                                  part is not None and not within and not across and len(set(second)) == 10, "changed within a second at %s, not at a new second at %s" % (within, across)))
        if filmed:
            build_results.append(("collect: the film made during the shoot went into the run's folder", os.path.isfile(os.path.join(run, "film.mkv")) and not os.listdir(os.path.join(tool.MEDIA, "_film")), os.listdir(run)))
            seen_film = report.get("film") or {}
            if short_film:
                build_results.append(("build: a film that shows the photo's view for five seconds only is played in a loop of the three seconds the figure's sway takes, and the build says so",
                                      seen_film.get("whole") is True and abs(seen_film.get("seconds", 0) - 3.0) < 0.13 and abs(seen_film.get("filmed", 0) - 42 / tool.FILM_FPS) < 0.13
                                      and any("played in a loop" in note for note in report["notes"]), seen_film))
            else:
                build_results.append(("build: of the film of the whole screen it uses 9.6 seconds on end, and not the pictures that are not of the photo's view",
                                      seen_film.get("whole") is True and abs(seen_film.get("seconds", 0) - 9.6) < 0.01 and abs(seen_film.get("filmed", 0) - (count - 2) / tool.FILM_FPS) < 0.01
                                      and seen_film.get("seam") is None, seen_film))
            build_results.append(("build: in the demo GIF the whole scene moves (the figure and the walker at the back), and where nothing moves the picture stands still in spite of the film's flicker",
                                  all((c & moving).sum() > 20 for c in changes) and not any((c & ~moving).any() for c in changes),
                                  "%s changed where things move, %s elsewhere" % ([int((c & moving).sum()) for c in changes], [int((c & ~moving).sum()) for c in changes])))
            build_results.append(("build: the film's pictures laid out for the GIF are cleared away afterwards", not [n for n in os.listdir(run) if n.endswith(".pictures")], os.listdir(run)))
        else:
            build_results.append(("build: with no film the demo GIF stands still while the windows rest", not report.get("film") and not any(c.any() for c in changes),
                                  [int(c.sum()) for c in changes]))
    build_results.append(("build: with no photo kept, the pictures get this shoot's own, the one at the distance set", report["world"]["kept"] is False and abs(report["world"]["zoom"] - camera["use"]) <= 0.05, report["world"]))
    if len(distances) == 1:
        tilt = report.get("tilt") or {}
        build_results.append(("build: from the picture before the tilt and the photo it works out that the camera looks %s degrees down" % camera.get("tilt"),
                              abs(tilt.get("measured", 99) - camera["tilt"]) < 0.4, tilt))
    if option("--keep"):
        kept = tool.keep_world(run, zoom=distances[-1])
        with_kept = tool.build(run)
        fresh = tool.build(run, fresh=True)
        build_results.append(("keep: the photo at the distance picked becomes the standing background, and a build uses it", os.path.isfile(kept) and with_kept["world"]["kept"] is True and abs(with_kept["world"]["zoom"] - distances[-1]) <= 0.05, with_kept["world"]))
        build_results.append(("keep: a build can still be told to use the shoot's own photo", fresh["world"]["kept"] is False and abs(fresh["world"]["zoom"] - camera["use"]) <= 0.05, fresh["world"]))
        if filmed:
            build_results.append(("keep: the film is kept with its photo, and a build with the kept photo plays it",
                                  os.path.isfile(os.path.join(os.path.dirname(kept), "film.mkv")) and bool(with_kept.get("film")), sorted(os.listdir(os.path.dirname(kept)))))
        build_results.append(("keep: the kept photo's look decides what the demo GIF shows behind its windows",
                              (with_kept.get("demo_shows") or {}).get("look") == camera.get("look"), with_kept.get("demo_shows")))
        tool.keep_world(run)
        aside = [n for n in os.listdir(os.path.dirname(kept)) if "-until-" in n]
        build_results.append(("keep: keeping another photo puts the earlier one aside, picture and note%s" % (" and film" if filmed else ""),
                              len(aside) == (4 if filmed else 2), sorted(os.listdir(os.path.dirname(kept)))))
    for name, ok, detail in build_results:
        print("%s  %s%s" % ("PASS" if ok else "FAIL", name, "" if ok or detail in ("", None) else "   -> got: %s" % (detail,)))
        failed += 0 if ok else 1
    print("\nbuild: %d pictures, %d gifs, exactness %s" % (len(report["pictures"]), len(report["gifs"]), report.get("exactness")))
    print("simulated and built in %.0f s" % (pytime.time() - started))
    return failed


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
