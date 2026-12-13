local _, TPP = ...

TPP.HistoryUI = {}

local HistoryUI = TPP.HistoryUI
local Utils = TPP.Utils
local Data = TPP.Data
local L = TPP.L

local historyFrame
local rows = {}
local ROWS_VISIBLE = 8
local scrollOffset = 0
local cachedSessions = {}

-- edit mode (opened from the options panel): each row gets a delete control until the window closes
local titleText, confirmBtn, defaultStrata
local editMode = false
local armedSession = nil
local armToken = 0
local CONFIRM_SECONDS = 5

-- the "?" of a recovered line: gold while its day is a guess the player has not settled,
-- grey in edit mode when it is settled but can still be changed
local MARK_ASKS, MARK_QUIET, WHITE = { 1, 0.82, 0 }, { 0.6, 0.6, 0.6 }, { 1, 1, 1 }

-- The date and "?" of such a line. While the day is a guess the date is gold like its "?", which
-- sets it apart from the white dates around it as the thing to click; under the mouse both are white.
local function PaintDay(row, hover)
    local mark = hover and WHITE or row.markColor
    row.mark:SetTextColor(mark[1], mark[2], mark[3])
    if row.session == armedSession then return end -- a line armed for deletion keeps its red date
    local day = (hover or row.markColor ~= MARK_ASKS) and WHITE or MARK_ASKS
    row.date:SetTextColor(day[1], day[2], day[3])
end

-- arming a row is step one of deleting it; it disarms by itself after a few seconds
local function SetArmed(session)
    armedSession = session
    armToken = armToken + 1
    if session then
        local token = armToken
        C_Timer.After(CONFIRM_SECONDS, function()
            if armToken == token then
                armedSession = nil
                HistoryUI.UpdateRows()
            end
        end)
    end
    HistoryUI.UpdateRows()
end

local function DeleteArmed()
    local session = armedSession
    if not session then return end
    armedSession = nil
    armToken = armToken + 1
    if Data.DeleteSession(TPP.db, session) then
        print("|cffffd100TimePlayed+|r: " .. L["Deleted session from %s (%s)."]:format(
            Utils.FormatDateTime(session.startTime), Utils.SecondsToHMS(session.duration)))
    end
    HistoryUI.Refresh(true)
    if TPP.StatsUI.Refresh then TPP.StatsUI.Refresh() end
    if TPP.MainUI.UpdateTimeDisplay then TPP.MainUI.UpdateTimeDisplay() end
end

local function SetEditMode(on)
    editMode = on
    titleText:SetText(on and L["Edit Session History"] or L["Session History"])
    -- the options panel sits on the HIGH strata; lift the window above it while editing
    historyFrame:SetFrameStrata(on and "DIALOG" or defaultStrata)
    SetArmed(nil)
    -- the two modes list different things (see Refresh)
    HistoryUI.Refresh()
end

function HistoryUI.Create()
    historyFrame = Utils.CreateStyledFrame("TimePlayed+HistoryFrame", 520, 240)
    defaultStrata = historyFrame:GetFrameStrata()

    titleText = Utils.CreateFontString(historyFrame, 11, "TOP", historyFrame, "TOP", 0, -12)
    titleText:SetText(L["Session History"])
    titleText:SetTextColor(1, 0.82, 0)

    -- header
    local headerY = -32
    local headers = {
        { text = L["Date"], x = 16 },
        { text = L["Start"], x = 100 },
        { text = L["Duration"], x = 180 },
        { text = L["Character"], x = 300 },
    }
    for _, h in ipairs(headers) do
        local fs = Utils.CreateFontString(historyFrame, 10, "TOPLEFT", historyFrame, "TOPLEFT", h.x, headerY)
        fs:SetText(h.text)
        fs:SetTextColor(0.8, 0.8, 0.8)
    end

    -- session rows
    for i = 1, ROWS_VISIBLE do
        local rowY = headerY - 16 - ((i - 1) * 20)
        local row = {}
        row.date = Utils.CreateFontString(historyFrame, 9, "TOPLEFT", historyFrame, "TOPLEFT", 16, rowY)
        row.time = Utils.CreateFontString(historyFrame, 9, "TOPLEFT", historyFrame, "TOPLEFT", 100, rowY)
        row.duration = Utils.CreateFontString(historyFrame, 9, "TOPLEFT", historyFrame, "TOPLEFT", 180, rowY)
        row.character = Utils.CreateFontString(historyFrame, 9, "TOPLEFT", historyFrame, "TOPLEFT", 300, rowY)

        -- delete control: clicking x arms the row (click again to cancel), the red "Delete?" beside it confirms
        row.del = CreateFrame("Button", nil, historyFrame)
        row.del:SetSize(16, 16)
        row.del:SetPoint("TOPLEFT", historyFrame, "TOPLEFT", 470, rowY + 3)
        local delLabel = Utils.CreateFontString(row.del, 10, "CENTER")
        delLabel:SetText("x")
        delLabel:SetTextColor(0.6, 0.6, 0.6)
        row.del:SetScript("OnEnter", function() delLabel:SetTextColor(1, 0.3, 0.3) end)
        row.del:SetScript("OnLeave", function() delLabel:SetTextColor(0.6, 0.6, 0.6) end)
        row.del:SetScript("OnClick", function()
            SetArmed(armedSession ~= row.session and row.session or nil)
        end)
        row.del:Hide()

        -- on a recovered line, the word "recovered" says under the mouse what it means
        row.why = CreateFrame("Frame", nil, historyFrame)
        row.why:SetPoint("TOPLEFT", row.time, "TOPLEFT", -2, 3)
        row.why:SetPoint("BOTTOMRIGHT", row.time, "BOTTOMRIGHT", 2, -3)
        row.why:EnableMouse(true)
        row.why:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["This play time could not be saved at the time, for example after a crash or a shutdown."], 1, 1, 1, 1, true)
            -- and what can be done about it, which stays true after a "?" has gone
            -- (not in the edit view: that is the place the tip points to)
            if not editMode then
                local movable = TPP.CalendarUI and row.saved and #Data.GetDayChoices(TPP.db, row.saved) > 1
                GameTooltip:AddLine(movable and L["To change its day or remove it, open /tpp options."]
                    or L["To remove it, open /tpp options."], 0.6, 0.6, 0.6, true)
            end
            GameTooltip:Show()
        end)
        row.why:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.why:Hide()

        rows[i] = row
    end

    -- one shared confirm control, moved next to whichever row is armed
    confirmBtn = CreateFrame("Button", nil, historyFrame)
    confirmBtn:SetSize(52, 16)
    local confirmBg = confirmBtn:CreateTexture(nil, "BACKGROUND")
    confirmBg:SetAllPoints()
    confirmBg:SetColorTexture(0.6, 0.1, 0.1, 1)
    local confirmLabel = Utils.CreateFontString(confirmBtn, 9, "CENTER")
    confirmLabel:SetText(L["Delete?"])
    confirmLabel:SetTextColor(1, 1, 1)
    -- a language with a longer word gets a wider control; English keeps its 52
    confirmBtn:SetWidth(math.max(52, (confirmLabel:GetStringWidth() or 0) + 10))
    confirmBtn:SetScript("OnClick", DeleteArmed)
    confirmBtn:Hide()

    -- closing the window always ends edit mode, and closes a list of days opened from a line
    historyFrame:SetScript("OnHide", function()
        if editMode then SetEditMode(false) end
        if TPP.CalendarUI then TPP.CalendarUI.HideDayList(historyFrame) end
    end)

    -- scroll slider (plain Slider, no deprecated template)
    local slider = CreateFrame("Slider", "TPPHistorySlider", historyFrame)
    slider:SetWidth(16)
    slider:SetPoint("TOPRIGHT", historyFrame, "TOPRIGHT", -8, -48)
    slider:SetPoint("BOTTOMRIGHT", historyFrame, "BOTTOMRIGHT", -8, 16)
    slider:SetOrientation("VERTICAL")
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    slider:SetValue(0)
    slider:SetObeyStepOnDrag(true)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(16, 24)
    thumb:SetColorTexture(0.6, 0.6, 0.6, 0.8)
    slider:SetThumbTexture(thumb)

    local bg = slider:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)

    slider:SetScript("OnValueChanged", function(self, value)
        scrollOffset = math.floor(value)
        HistoryUI.UpdateRows()
    end)

    historyFrame.slider = slider

    -- mouse wheel scrolling
    historyFrame:EnableMouseWheel(true)
    historyFrame:SetScript("OnMouseWheel", function(self, delta)
        local newVal = scrollOffset - delta
        newVal = math.max(0, math.min(newVal, math.max(0, #cachedSessions - ROWS_VISIBLE)))
        scrollOffset = newVal
        slider:SetValue(newVal)
    end)

    -- export CSV button
    local csvBtn = CreateFrame("Button", nil, historyFrame, "UIPanelButtonTemplate")
    csvBtn:SetSize(110, 24)
    csvBtn:SetPoint("BOTTOMRIGHT", historyFrame, "BOTTOMRIGHT", -16, 8)
    csvBtn:SetText(L["Export CSV"])
    csvBtn:SetScript("OnClick", function() TPP.MainUI.ShowCSV() end)

    local closeBtn = CreateFrame("Button", nil, historyFrame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", historyFrame, "TOPRIGHT", -2, -2)

    -- A recovered line whose day is a guess gets a "?" after its date; the date and the mark open
    -- the list of days it could have been. That list is in the calendar's file, which was added
    -- later: without it the lines simply have no mark.
    if TPP.CalendarUI then
        for i = 1, ROWS_VISIBLE do
            local row = rows[i]
            row.mark = Utils.CreateFontString(historyFrame, 9, "LEFT", row.date, "RIGHT", 3, 0)
            row.mark:SetText("?")
            row.mark:Hide()

            row.day = CreateFrame("Button", nil, historyFrame)
            row.day:SetPoint("TOPLEFT", row.date, "TOPLEFT", -2, 3)
            row.day:SetPoint("BOTTOMRIGHT", row.mark, "BOTTOMRIGHT", 3, -3)
            row.day:SetScript("OnClick", function(self)
                TPP.CalendarUI.ToggleDayList(row.saved, historyFrame, "TOPLEFT", self, "BOTTOMLEFT", -6, 0)
            end)
            row.day:SetScript("OnEnter", function(self)
                PaintDay(row, true)
                TPP.CalendarUI.ShowDayHint(self)
            end)
            row.day:SetScript("OnLeave", function()
                PaintDay(row, false)
                TPP.CalendarUI.HideDayHint()
            end)
            row.day:Hide()
        end
    end

    return historyFrame
end

-- keepScroll: stay at the current scroll position (used after deleting a row) instead of jumping to the top
function HistoryUI.Refresh(keepScroll)
    if not historyFrame or not TPP.db then return end

    -- normally a reload or a quick relog continues the same line; edit mode lists every saved
    -- session by itself, so a single one can be removed
    cachedSessions = editMode and Data.GetSessions(TPP.db, TPP.characterFilter)
        or Data.GetRows(TPP.db, TPP.characterFilter)

    local maxScroll = math.max(0, #cachedSessions - ROWS_VISIBLE)
    scrollOffset = keepScroll and math.min(scrollOffset, maxScroll) or 0
    historyFrame.slider:SetMinMaxValues(0, maxScroll)
    historyFrame.slider:SetValue(scrollOffset)

    HistoryUI.UpdateRows()
end

function HistoryUI.UpdateRows()
    confirmBtn:Hide()
    -- the lines are about to change under a list of days opened from one of them
    if TPP.CalendarUI then TPP.CalendarUI.HideDayList(historyFrame) end

    for i = 1, ROWS_VISIBLE do
        local idx = scrollOffset + i
        local row = rows[i]
        local session = cachedSessions[idx]
        row.session = session

        -- A recovered line. In the normal list it is a row that points at its saved session; in
        -- edit mode it is the saved session itself. The word "recovered" explains itself under the
        -- mouse, and a line whose day can be picked has a "?" after its date (see Create)
        local saved = session and session.recovered and (session.saved or session) or nil
        row.saved = saved
        if saved then row.why:Show() else row.why:Hide() end
        row.marked = false
        if row.day then
            local asks = saved and Data.IsDayInDoubt(TPP.db, saved)
            if asks or (saved and editMode and #Data.GetDayChoices(TPP.db, saved) > 1) then
                row.marked = true
                row.markColor = asks and MARK_ASKS or MARK_QUIET
                row.mark:Show()
                row.day:Show()
                -- it only counts as seen when it is drawn in an open window
                if asks and historyFrame:IsShown() then Data.MarkDaySeen(saved) end
            else
                row.mark:Hide()
                row.day:Hide()
            end
        end

        if session then
            row.date:SetText(Utils.FormatDate(session.startTime))
            -- time found by the /played check has no known start: say what the line is, not a guessed time
            row.time:SetText(session.recovered and L["recovered"] or Utils.FormatTime(session.startTime))
            row.duration:SetText(Utils.SecondsToHMS(session.duration))
            row.character:SetText(session.character)

            local r, g, b = Utils.GetColorForDailyTime(session.duration)
            row.duration:SetTextColor(r, g, b)
            row.date:SetTextColor(1, 1, 1)
            if row.marked then PaintDay(row, false) end
            if session.recovered then
                row.time:SetTextColor(0.6, 0.6, 0.6)
            else
                row.time:SetTextColor(1, 1, 1)
            end
            row.character:SetTextColor(1, 1, 1)

            row.date:Show()
            row.time:Show()
            row.duration:Show()
            row.character:Show()

            if editMode then
                row.del:Show()
                if session == armedSession then
                    -- armed row: red text, with the confirm control beside its x
                    row.date:SetTextColor(1, 0.3, 0.3)
                    row.time:SetTextColor(1, 0.3, 0.3)
                    row.duration:SetTextColor(1, 0.3, 0.3)
                    row.character:SetTextColor(1, 0.3, 0.3)
                    confirmBtn:ClearAllPoints()
                    confirmBtn:SetPoint("RIGHT", row.del, "LEFT", -4, 0)
                    confirmBtn:Show()
                end
            else
                row.del:Hide()
            end
        else
            row.date:Hide()
            row.time:Hide()
            row.duration:Hide()
            row.character:Hide()
            row.del:Hide()
        end
    end
end

function HistoryUI.Toggle()
    if historyFrame:IsShown() then
        historyFrame:Hide()
    else
        -- shown first, so that a "?" in the list counts as seen (see UpdateRows)
        historyFrame:Show()
        HistoryUI.Refresh()
    end
end

-- opened from the options panel: the same window, in edit mode until it is closed
function HistoryUI.OpenForEdit()
    if not historyFrame then return end
    if not historyFrame:IsShown() then
        HistoryUI.Refresh()
        historyFrame:Show()
    end
    SetEditMode(true)
    historyFrame:Raise()
end
