local _, TPP = ...

-- Every piece of text the addon shows goes through this list, as L["English text"].
-- A language file gives its own wording for an entry (L["Stats"] = "Statistiques");
-- an entry it does not have shows the English text, so nothing is ever blank.
-- Entries with %s or %d get a value put in at that place. The date and duration patterns
-- ("%m/%d/%y", "%dh %dm %ds") are entries too, so a language can write them its own way.
-- It lives in this file, the first one loaded, so the addon never depends on a newly added file.
TPP.L = setmetatable({}, { __index = function(_, text) return text end })

-- The font the addon's own text is drawn in. The usual one has no Russian, Korean or Chinese
-- characters, so those languages get a font that has them. Chinese and Korean are also drawn a
-- little larger, as the game itself does, because their characters need more room to be readable.
-- Every other language keeps exactly the font and sizes it always had.
local OTHER_ALPHABET = {
    ruRU = { file = "Fonts\\FRIZQT___CYR.TTF", larger = 0 },
    koKR = { file = "Fonts\\2002.TTF", larger = 2 },
    zhCN = { file = "Fonts\\ARKai_T.ttf", larger = 2 },
    zhTW = { file = "Fonts\\blei00d.TTF", larger = 2 },
}
function TPP.SetFontFor(locale)
    local other = OTHER_ALPHABET[locale]
    if other then
        -- a game in that language names the right font as its standard one; on a game in another
        -- language (looking at this one through testLocale) the file is named directly
        TPP.font = locale == GetLocale() and STANDARD_TEXT_FONT or other.file
        TPP.fontLarger = other.larger
    else
        TPP.font = "Fonts/FRIZQT__.TTF"
        TPP.fontLarger = 0
    end
end
TPP.SetFontFor(GetLocale())

TPP.Utils = {}
TPP.frames = {}

local L = TPP.L

function TPP.Utils.SecondsToHMS(seconds)
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60

    if hours > 0 then
        return string.format(L["%dh %dm %ds"], hours, minutes, secs)
    elseif minutes > 0 then
        return string.format(L["%dm %ds"], minutes, secs)
    else
        return string.format(L["%ds"], secs)
    end
end

-- shorter form for chat lines: no seconds once past a minute
function TPP.Utils.FormatDuration(seconds)
    seconds = math.floor(seconds + 0.5)
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)

    if hours > 0 then
        return string.format(L["%dh %dm"], hours, minutes)
    elseif minutes > 0 then
        return string.format(L["%dm"], minutes)
    else
        return string.format(L["%ds"], seconds)
    end
end

-- Color scale: green→yellow 0-4h, yellow→red 4-8h, red 8h+
function TPP.Utils.GetColorForDailyTime(seconds)
    if TPP.db and TPP.db.profile and not TPP.db.profile.colorTimer then
        return 0.2, 1.0, 0.2 -- always green
    end
    if seconds < 14400 then
        local t = seconds / 14400
        return 0.2 + t * 0.8, 1.0 - t * 0.2, 0.2 -- green to yellow over 4h
    elseif seconds < 28800 then
        local t = (seconds - 14400) / 14400
        return 1.0, 0.8 - t * 0.8, 0.2 - t * 0.2 -- yellow to red over 4-8h
    else
        return 1.0, 0, 0 -- red 8h+
    end
end

function TPP.Utils.GetColorHexForDailyTime(seconds)
    local r, g, b = TPP.Utils.GetColorForDailyTime(seconds)
    return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end

function TPP.Utils.FormatDate(timestamp)
    return date(L["%m/%d/%y"], timestamp)
end

-- month and day only, for places with little room
function TPP.Utils.FormatShortDate(timestamp)
    return date(L["%m/%d"], timestamp)
end

function TPP.Utils.FormatTime(timestamp)
    return date("%H:%M:%S", timestamp)
end

function TPP.Utils.FormatDateTime(timestamp)
    return TPP.Utils.FormatDate(timestamp) .. " " .. TPP.Utils.FormatTime(timestamp)
end

function TPP.Utils.GetCharacterKey()
    local name, surname = UnitName("player")
    local realm = GetRealmName()
    if not name or not realm then return "Unknown" end
    if realm == "" then
        -- a game without realms: the surname tells characters apart
        return (surname and surname ~= "") and (name .. " " .. surname) or name
    end
    return name .. " - " .. realm
end

function TPP.Utils.GetDayKey(timestamp)
    return date("%Y-%m-%d", timestamp)
end

function TPP.Utils.MakeFrameMovable(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if TPP.db and TPP.db.profile and self:GetName() then
            local point, _, relPoint, x, y = self:GetPoint()
            TPP.db.profile.positions[self:GetName()] = { point, relPoint, x, y }
        end
    end)
end

function TPP.Utils.CreateStyledFrame(name, width, height, parent)
    local frame = CreateFrame("Frame", name, parent or UIParent, "BackdropTemplate")
    frame:SetSize(width, height)
    -- restore saved position or default to center
    if TPP.db and TPP.db.profile and TPP.db.profile.positions[name] then
        local pos = TPP.db.profile.positions[name]
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER")
    end
    frame:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0, 0, 0, 0.8)
    frame:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    TPP.Utils.MakeFrameMovable(frame)
    frame:Hide()
    table.insert(TPP.frames, frame)
    if TPP.db and TPP.db.profile then
        frame:SetScale(TPP.db.profile.scale or 1.0)
    end
    return frame
end

function TPP.Utils.ApplyScale(scale)
    for _, frame in ipairs(TPP.frames) do
        frame:SetScale(scale)
    end
end

function TPP.Utils.CreateFontString(parent, size, anchorPoint, relFrame, relPoint, xOff, yOff)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(TPP.font, (size or 12) + TPP.fontLarger)
    if anchorPoint then
        fs:SetPoint(anchorPoint, relFrame or parent, relPoint or anchorPoint, xOff or 0, yOff or 0)
    end
    return fs
end
