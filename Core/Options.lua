local _, TPP = ...

TPP.Options = {}

local Options = TPP.Options
local L = TPP.L

function Options.GetOptionsTable()
    return {
        name = "TimePlayed+",
        type = "group",
        args = {
            scale = {
                type = "range",
                name = L["UI Scale"],
                desc = L["Scale all TimePlayed+ frames"],
                min = 0.5,
                max = 1.5,
                step = 0.05,
                order = 1,
                get = function() return TPP.db.profile.scale end,
                set = function(_, value)
                    TPP.db.profile.scale = value
                    TPP.Utils.ApplyScale(value)
                end,
            },
            colorTimer = {
                type = "toggle",
                name = L["Color Mode"],
                desc = L["When enabled, timer color shifts from green to yellow to red the longer you play. When disabled, timer stays green."],
                order = 2,
                get = function() return TPP.db.profile.colorTimer end,
                set = function(_, value) TPP.db.profile.colorTimer = value end,
            },
            minimap = {
                type = "toggle",
                name = L["Show Minimap Button"],
                desc = L["Toggle the minimap button visibility"],
                order = 3,
                get = function() return not TPP.db.profile.minimap.hide end,
                set = function(_, value)
                    TPP.db.profile.minimap.hide = not value
                    if value then
                        LibStub("LibDBIcon-1.0"):Show("TimePlayed+")
                    else
                        LibStub("LibDBIcon-1.0"):Hide("TimePlayed+")
                    end
                end,
            },
            summary = {
                type = "select",
                name = L["Chat Summary"],
                desc = L["Daily: one line in chat on your first login of the day (a new day starts at 6 AM) with the time you played yesterday. Weekly: one line after each weekly reset with last week's total."],
                order = 4,
                values = { daily = L["Daily"], weekly = L["Weekly"], off = L["Off"] },
                sorting = { "daily", "weekly", "off" },
                get = function() return TPP.db.profile.summary end,
                set = function(_, value) TPP.db.profile.summary = value end,
            },
            dataSpacer = {
                type = "header",
                name = L["Data"],
                order = 10,
            },
            editHistory = {
                type = "execute",
                name = L["Edit Session History"],
                width = 1.5, -- wider than a standard button, so the text fits in every language
                desc = L["Open the session history with a delete control on each entry. Every saved session is listed by itself here, reloads included. Closing the window turns editing off."],
                order = 11,
                func = function() TPP.HistoryUI.OpenForEdit() end,
            },
            deleteHistory = {
                type = "execute",
                name = L["Delete All Session History"],
                width = 1.5,
                desc = L["Permanently delete all recorded sessions for every character"],
                order = 12,
                confirm = true,
                confirmText = L["Are you sure? This will delete all session history for ALL characters and cannot be undone."],
                func = function()
                    TPP.db.global.sessions = {}
                    TPP.db.global.serverCheckpoints = {}
                    TPP.Data.InvalidateCache()
                    if TPP.HistoryUI.Refresh then TPP.HistoryUI.Refresh() end
                    if TPP.StatsUI.Refresh then TPP.StatsUI.Refresh() end
                    print("|cffffd100TimePlayed+|r: " .. L["Session history cleared."])
                end,
            },
        },
    }
end

function Options.Setup()
    local AceConfig = LibStub("AceConfig-3.0")
    local AceConfigDialog = LibStub("AceConfigDialog-3.0")

    AceConfig:RegisterOptionsTable("TimePlayed+", Options.GetOptionsTable())
    Options.categoryID = AceConfigDialog:AddToBlizOptions("TimePlayed+", "TimePlayed+")
end

function Options.Open()
    Settings.OpenToCategory(Options.categoryID.name)
end
