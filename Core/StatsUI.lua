local _, TPP = ...

TPP.StatsUI = {}

local StatsUI = TPP.StatsUI
local Utils = TPP.Utils
local Data = TPP.Data
local L = TPP.L

local statsFrame, periodText, avgText, recentAvgText, lastWeekText, lastWeekDates, longestText

function StatsUI.Create()
    statsFrame = Utils.CreateStyledFrame("TimePlayed+StatsFrame", 300, 180)

    local title = Utils.CreateFontString(statsFrame, 11, "TOP", statsFrame, "TOP", 0, -12)
    title:SetText(L["Playtime Stats"])
    title:SetTextColor(1, 0.82, 0)

    -- 7-day average: always the last seven days, so it stands above the season line
    local recentLabel = Utils.CreateFontString(statsFrame, 10, "TOPLEFT", statsFrame, "TOPLEFT", 16, -36)
    recentLabel:SetText(L["Last 7 Days Avg:"])
    recentAvgText = Utils.CreateFontString(statsFrame, 10, "LEFT", recentLabel, "RIGHT", 8, 0)

    -- total of the last full week of the game, reset to reset
    local lastWeekLabel = Utils.CreateFontString(statsFrame, 10, "TOPLEFT", recentLabel, "BOTTOMLEFT", 0, -10)
    lastWeekLabel:SetText(L["Last Week:"])
    lastWeekText = Utils.CreateFontString(statsFrame, 10, "LEFT", lastWeekLabel, "RIGHT", 8, 0)
    -- which days that week was, in grey. Same size as the number beside it, so the two sit on
    -- one line at every scale (a smaller size lands a pixel off at some UI scales)
    lastWeekDates = Utils.CreateFontString(statsFrame, 10, "LEFT", lastWeekText, "RIGHT", 6, 0)
    lastWeekDates:SetTextColor(0.6, 0.6, 0.6)

    -- which period the two numbers under it cover, and the first day recorded in it
    periodText = Utils.CreateFontString(statsFrame, 9, "TOPLEFT", statsFrame, "TOPLEFT", 16, -84)
    periodText:SetTextColor(0.6, 0.6, 0.6)

    -- daily average
    local avgLabel = Utils.CreateFontString(statsFrame, 10, "TOPLEFT", statsFrame, "TOPLEFT", 16, -100)
    avgLabel:SetText(L["Daily Average:"])
    avgText = Utils.CreateFontString(statsFrame, 10, "LEFT", avgLabel, "RIGHT", 8, 0)

    -- longest session
    local longestLabel = Utils.CreateFontString(statsFrame, 10, "TOPLEFT", avgLabel, "BOTTOMLEFT", 0, -10)
    longestLabel:SetText(L["Longest Session:"])
    longestText = Utils.CreateFontString(statsFrame, 10, "LEFT", longestLabel, "RIGHT", 8, 0)

    -- the calendar, for any single day or period
    if TPP.CalendarUI then
        local calendarBtn = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
        calendarBtn:SetSize(110, 24)
        calendarBtn:SetPoint("BOTTOMRIGHT", statsFrame, "BOTTOMRIGHT", -16, 8)
        calendarBtn:SetText(L["Calendar"])
        calendarBtn:SetScript("OnClick", function() TPP.CalendarUI.Toggle() end)
    end

    local closeBtn = CreateFrame("Button", nil, statsFrame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", statsFrame, "TOPRIGHT", -2, -2)

    -- refresh ticker
    C_Timer.NewTicker(1, function()
        if statsFrame:IsShown() then
            StatsUI.Refresh()
        end
    end)

    return statsFrame
end

function StatsUI.Refresh()
    if not statsFrame or not TPP.db then return end

    local overallAvg, recentAvg, countedFrom = Data.GetDailyAverages(TPP.db, TPP.characterFilter)
    local longest = Data.GetLongestSession(TPP.db, TPP.characterFilter)

    -- the date is the first day recorded in the season, which is where the daily average starts counting
    periodText:SetText(Data.GetSeasonStart(TPP.db)
        and L["%s, since %s"]:format(Data.GetSeasonName() or L["This season"], Utils.FormatDate(countedFrom))
        or L["All time"])

    avgText:SetText(Utils.GetColorHexForDailyTime(overallAvg) .. Utils.SecondsToHMS(overallAvg) .. "|r")
    recentAvgText:SetText(Utils.GetColorHexForDailyTime(recentAvg) .. Utils.SecondsToHMS(recentAvg) .. "|r")
    -- coloured by what it comes to per day, so it uses the same scale as the rows around it
    local lastWeek, weekStart, weekEnd = Data.GetLastWeekTotal(TPP.db, TPP.characterFilter)
    if lastWeek then
        lastWeekText:SetText(Utils.GetColorHexForDailyTime(lastWeek / 7) .. Utils.SecondsToHMS(lastWeek) .. "|r")
        -- written as its seven days: the day of one reset to the day before the next
        lastWeekDates:SetText(L["(%s - %s)"]:format(
            Utils.FormatShortDate(weekStart), Utils.FormatShortDate(weekEnd - 86400)))
    else
        lastWeekText:SetText("|cff999999-|r")
        lastWeekDates:SetText("")
    end
    longestText:SetText(Utils.GetColorHexForDailyTime(longest) .. Utils.SecondsToHMS(longest) .. "|r")
end

function StatsUI.Toggle()
    if statsFrame:IsShown() then
        statsFrame:Hide()
    else
        StatsUI.Refresh()
        statsFrame:Show()
    end
end
