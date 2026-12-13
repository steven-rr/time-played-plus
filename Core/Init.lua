local addonName, TPP = ...

local addon = LibStub("AceAddon-3.0"):NewAddon(addonName, "AceConsole-3.0")
local L = TPP.L

TPP.characterFilter = nil

local dbDefaults = {
    global = {
        sessions = {},
        pendingSession = nil,
        serverCheckpoints = {},
    },
    profile = {
        minimap = {
            hide = false,
        },
        scale = 1.0,
        colorTimer = true,
        summary = "daily",
        positions = {},
    },
}

function addon:OnInitialize()
    TPP.db = LibStub("AceDB-3.0"):New("TimePlayed_PlusDB", dbDefaults, true)

    -- the wording for the game's language, before any window is built. testLocale is only for looking
    -- at another language: /run TimePlayed_PlusDB.global.testLocale = "esES", then reload (nil to undo).
    -- The check keeps the addon working in English if the language file could not be loaded
    -- (some game versions only find a newly added file after a full restart)
    if TPP.ApplyLocale then
        TPP.ApplyLocale(TPP.db.global.testLocale or GetLocale())
    end

    -- create UI
    TPP.MainUI.Create()
    TPP.StatsUI.Create()
    TPP.HistoryUI.Create()
    -- the calendar is in a file added later; without it the rest works as before
    if TPP.CalendarUI then
        TPP.CalendarUI.Create()
    end
    TPP.Minimap.Setup(TPP.db)

    -- register options panel
    TPP.Options.Setup()

    -- apply saved scale
    TPP.Utils.ApplyScale(TPP.db.profile.scale)
end

-- suppress "Total time played" chat message during our request
local chatFramesUnregistered = {}

local function SuppressChatTimePlayed()
    for i = 1, 10 do
        local cf = _G["ChatFrame" .. i]
        if cf and cf:IsEventRegistered("TIME_PLAYED_MSG") then
            cf:UnregisterEvent("TIME_PLAYED_MSG")
            chatFramesUnregistered[cf] = true
        end
    end
end

local function RestoreChatTimePlayed()
    for cf in pairs(chatFramesUnregistered) do
        cf:RegisterEvent("TIME_PLAYED_MSG")
    end
    chatFramesUnregistered = {}
end

function addon:OnEnable()
    -- recover any pending session (player data is now available)
    TPP.Data.RecoverPendingSession(TPP.db)

    -- start tracking (UnitName/GetRealmName are reliable here)
    TPP.Data.StartSession()

    -- once a minute: notice time the game wasn't running (PC sleep, clock jump), and a new season
    -- (the game may not know the season yet in the first moments after login)
    TPP.Data.CheckSeason(TPP.db)
    C_Timer.NewTicker(60, function()
        TPP.Data.Heartbeat()
        TPP.Data.CheckSeason(TPP.db)
    end)

    -- request server time for crash recovery cross-check (delayed to avoid login spam)
    TPP.Data.serverTimeRequested = true
    C_Timer.After(5, function()
        SuppressChatTimePlayed()
        RequestTimePlayed()
        -- safety: restore chat frames after 10 seconds in case TIME_PLAYED_MSG never fires
        C_Timer.After(10, function()
            RestoreChatTimePlayed()
            -- a reply that arrives later than this no longer describes the moment of login; ignore it
            TPP.Data.serverTimeRequested = false
        end)
    end)

    -- one quiet line a few seconds after login: a welcome on a new install, otherwise the day's or week's summary
    C_Timer.After(8, function()
        local g = TPP.db.global
        local line
        if not g.welcomed then
            g.welcomed = true
            if #g.sessions == 0 then
                line = L["Now tracking the time you actually play. Type /tpp to see it."]
            end
        end
        if not line then
            line = TPP.Data.GetLoginSummary(TPP.db, TPP.db.profile.summary)
            if line and not g.summaryHintShown then
                g.summaryHintShown = true
                line = line .. " " .. L["(Change or turn off this line in /tpp options.)"]
            end
        end
        if line then
            print("|cffffd100TimePlayed+|r: " .. line)
        end
    end)

    -- register slash commands
    local function handleSlash(input)
        local cmd = (input or ""):match("^%s*(%S+)") or ""
        cmd = cmd:lower()
        if cmd == "options" or cmd == "config" or cmd == "settings" then
            TPP.Options.Open()
        else
            TPP.MainUI.Toggle()
        end
    end
    self:RegisterChatCommand("tpp", handleSlash)
    self:RegisterChatCommand("timeplayed", handleSlash)
end

-- AFK tracking
local function SafeUnitIsAFK()
    local success, result = pcall(function()
        if UnitIsAFK("player") then return true end
        return false
    end)
    return success, (success and result)
end

local afkFrame = CreateFrame("Frame")
afkFrame:RegisterEvent("PLAYER_FLAGS_CHANGED")
afkFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
afkFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then
        afkFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        local success, isAFK = SafeUnitIsAFK()
        if success and isAFK and TPP.Data.sessionStart then
            TPP.Data.afkStart = TPP.Data.sessionStart
        end
        return
    end
    if unit ~= "player" then return end
    local success, isAFK = SafeUnitIsAFK()
    if not success then return end
    if isAFK then
        TPP.Data.OnAFKStart()
    else
        TPP.Data.OnAFKEnd()
    end
end)

-- server time cross-check for crash recovery
local timePlayedFrame = CreateFrame("Frame")
timePlayedFrame:RegisterEvent("TIME_PLAYED_MSG")
timePlayedFrame:SetScript("OnEvent", function(_, _, totalTime)
    if TPP.Data.serverTimeRequested then
        TPP.Data.serverTimeRequested = false
        RestoreChatTimePlayed()
        if totalTime and totalTime > 0 then
            TPP.Data.OnServerTimePlayed(totalTime, TPP.db)
        end
    end
end)

-- save on logout
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("PLAYER_LEAVING_WORLD")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        TPP.Data.SaveSession(TPP.db)
        TPP.db.global.pendingSession = nil
    elseif event == "PLAYER_LEAVING_WORLD" then
        TPP.Data.SavePendingSession(TPP.db)
    end
end)
