local _, TPP = ...

TPP.CalendarUI = {}

local CalendarUI = TPP.CalendarUI
local Utils = TPP.Utils
local Data = TPP.Data
local L = TPP.L

-- One month at a time. Each day's number is coloured by how long was played that day, and under
-- the grid stands one total: the month on screen, or the day or days picked in it.
--   click a day             that day
--   drag across days        those days together
--   Shift+click a day       from the day clicked before to this one, also across months
--   click the picked day    back to the whole month
--   arrows or mouse wheel   another month
-- A day holding recovered time whose day is a guess has a "?" beside its number. Picking that day
-- opens the list of days the time could belong to; the same list opens from the "?" in History.

local COLS, ROWS = 7, 6
local CELL_WIDTH, CELL_HEIGHT = 30, 22
local WIDTH, HEIGHT = 242, 238
local GRID_LEFT = (WIDTH - COLS * CELL_WIDTH) / 2
local GRID_TOP = -54

-- English names, which are also their entries in the list of texts
local MONTHS = { "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December" }
local WEEKDAYS = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" } -- 1 = Sunday, as date("*t").wday counts

local calendarFrame, monthText, prevButton, nextButton, periodText, totalText
local cells = {}

local viewYear, viewMonth          -- the month on screen
local firstMonth, lastMonth        -- how far back and forward the arrows go, as "YYYY-MM"
local pickedFrom, pickedTo         -- the days picked, as day keys "YYYY-MM-DD"; nil = the month on screen
local anchor                       -- the day a range is stretched from
local dragTo, dragged, wasPickedAlone
local doubtDays = {}               -- day key to the recovered line whose day is a guess

-- the list of days a recovered line could belong to (see ShowDayList)
local LIST_DAYS, LIST_CELL_WIDTH, LIST_CELL_HEIGHT = 7, 40, 30
local dayList, dayPrev, dayNext
local dayCells = {}
local listSession, listOwner, listAnchor, listFirst

local function DayKey(year, month, day)
    return string.format("%04d-%02d-%02d", year, month, day)
end

-- noon of a day key, for writing the date out and for counting days
local function KeyTime(key)
    local year, month, day = key:match("(%d+)-(%d+)-(%d+)")
    return time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = 12 })
end

local function DaysInMonth(year, month)
    -- day 0 of the next month is the last day of this one
    return date("*t", time({ year = year, month = month + 1, day = 0, hour = 12 })).day
end

-- the weekday a week starts on here, as the game's own calendar has it: 1 = Sunday
local function FirstWeekday()
    local first = CALENDAR_FIRST_WEEKDAY
    return (type(first) == "number" and first >= 1 and first <= 7) and first or 1
end

-- "December 2026"; a language can put the year first
local function MonthLabel(year, month)
    local label = L["{month} {year}"]:gsub("{month}", L[MONTHS[month]])
    label = label:gsub("{year}", tostring(year))
    return label
end

local function SetShown(region, shown)
    if shown then region:Show() else region:Hide() end
end

local function SetPicked(a, b)
    if a <= b then
        pickedFrom, pickedTo = a, b
    else
        pickedFrom, pickedTo = b, a
    end
end

local function SetArrow(button, enabled)
    button:SetEnabled(enabled)
    if enabled then
        button.label:SetTextColor(1, 0.82, 0)
    else
        button.label:SetTextColor(0.3, 0.3, 0.3)
    end
end

-- a "<" or ">" to step with: gold, white under the mouse, dark when there is nowhere to go
local function CreateArrow(parent, text, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(20, 20)
    button.label = Utils.CreateFontString(button, 14, "CENTER")
    button.label:SetText(text)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        if self:IsEnabled() then self.label:SetTextColor(1, 1, 1) end
    end)
    button:SetScript("OnLeave", function(self)
        if self:IsEnabled() then self.label:SetTextColor(1, 0.82, 0) end
    end)
    return button
end

function CalendarUI.Refresh()
    if not calendarFrame or not TPP.db or not viewYear then return end

    local totals, firstDay = Data.GetDayTotals(TPP.db, TPP.characterFilter)
    doubtDays = Data.GetDoubtDays(TPP.db, TPP.characterFilter)
    local todayKey = Data.GetTodayKey()
    local days = DaysInMonth(viewYear, viewMonth)
    local label = MonthLabel(viewYear, viewMonth)
    monthText:SetText(label)

    -- the arrows stop at the first month with any play and at the current month
    lastMonth = todayKey:sub(1, 7)
    firstMonth = firstDay and firstDay:sub(1, 7) or lastMonth
    if firstMonth > lastMonth then firstMonth = lastMonth end
    local viewKey = string.format("%04d-%02d", viewYear, viewMonth)
    SetArrow(prevButton, viewKey > firstMonth)
    SetArrow(nextButton, viewKey < lastMonth)

    -- the 1st sits under its weekday; the cells before it and after the last day stay empty
    local firstOfMonth = time({ year = viewYear, month = viewMonth, day = 1, hour = 12 })
    local firstColumn = (date("*t", firstOfMonth).wday - FirstWeekday()) % 7
    for index, cell in ipairs(cells) do
        local day = index - firstColumn
        if day < 1 or day > days then
            cell.key = nil
            cell:Hide()
        else
            local key = DayKey(viewYear, viewMonth, day)
            local played = totals[key] or 0
            cell.key = key
            cell.selectable = key <= todayKey
            cell.number:SetText(day)
            if key > todayKey then
                cell.number:SetTextColor(0.28, 0.28, 0.28) -- still to come
            elseif played > 0 then
                cell.number:SetTextColor(Utils.GetColorForDailyTime(played))
            else
                cell.number:SetTextColor(0.45, 0.45, 0.45) -- nothing played
            end
            SetShown(cell.today, key == todayKey)
            SetShown(cell.picked, pickedFrom ~= nil and key >= pickedFrom and key <= pickedTo)
            -- recovered time on this day whose day is a guess; it only counts as seen in an open window
            local doubt = doubtDays[key]
            SetShown(cell.doubt, doubt ~= nil)
            if doubt and calendarFrame:IsShown() then Data.MarkDaySeen(doubt) end
            cell:EnableMouse(cell.selectable)
            cell:Show()
        end
    end

    -- the total under the grid: the days picked, or else the month on screen
    local from, to = pickedFrom, pickedTo
    if not from then
        from, to = DayKey(viewYear, viewMonth, 1), DayKey(viewYear, viewMonth, days)
        periodText:SetText(label)
    elseif from == to then
        periodText:SetText(Utils.FormatDate(KeyTime(from)))
    else
        periodText:SetText(L["%s - %s"]:format(Utils.FormatDate(KeyTime(from)), Utils.FormatDate(KeyTime(to))))
    end

    local total = 0
    for key, seconds in pairs(totals) do
        if key >= from and key <= to then
            total = total + seconds
        end
    end
    if total > 0 then
        -- coloured by what it comes to per day, over the days of the period that have happened
        local last = to < todayKey and to or todayKey
        local dayCount = math.max(1, math.floor((KeyTime(last) - KeyTime(from)) / 86400 + 0.5) + 1)
        totalText:SetText(Utils.GetColorHexForDailyTime(total / dayCount) .. Utils.SecondsToHMS(total) .. "|r")
    else
        totalText:SetText("|cff737373" .. Utils.SecondsToHMS(0) .. "|r")
    end
end

local function ShowMonth(year, month)
    viewYear, viewMonth = year, month
    -- the days picked are let go; the anchor stays, so Shift+click reaches across months
    pickedFrom, pickedTo = nil, nil
    CalendarUI.HideDayList(calendarFrame)
    CalendarUI.Refresh()
end

local function StepMonth(step)
    local year, month = viewYear, viewMonth + step
    if month < 1 then
        year, month = year - 1, 12
    elseif month > 12 then
        year, month = year + 1, 1
    end
    local key = string.format("%04d-%02d", year, month)
    if key < firstMonth or key > lastMonth then return end
    ShowMonth(year, month)
end

-- The list of days a recovered line could belong to: a small row of days under whatever opened
-- it, with the day the line stands on marked. A click on a day puts the line there (or leaves it,
-- if it is the marked one) and the "?" is gone. More than seven days are paged with "<" and ">".
-- A click anywhere else closes the list and changes nothing.

local function LayoutDayList()
    local days, own = Data.GetDayChoices(TPP.db, listSession)
    local shown = math.min(#days, LIST_DAYS)
    local paged = #days > LIST_DAYS
    local left = paged and 24 or 8
    for index, cell in ipairs(dayCells) do
        local day = days[listFirst + index - 1]
        if index <= shown and day then
            cell.day = day
            -- a day starts at 6 AM, so this moment has the day's own date and weekday
            cell.weekday:SetText(L[WEEKDAYS[date("*t", day).wday]])
            cell.date:SetText(Utils.FormatShortDate(day))
            SetShown(cell.picked, listFirst + index - 1 == own)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", dayList, "TOPLEFT", left + (index - 1) * LIST_CELL_WIDTH, -8)
            cell:Show()
        else
            cell:Hide()
        end
    end
    dayList:SetSize(2 * left + shown * LIST_CELL_WIDTH, LIST_CELL_HEIGHT + 16)
    SetShown(dayPrev, paged)
    SetShown(dayNext, paged)
    if paged then
        SetArrow(dayPrev, listFirst > 1)
        SetArrow(dayNext, listFirst + LIST_DAYS <= #days)
    end
end

local function StepDayList(step)
    local days = Data.GetDayChoices(TPP.db, listSession)
    listFirst = math.max(1, math.min(listFirst + step * LIST_DAYS, #days - LIST_DAYS + 1))
    LayoutDayList()
end

local function OnDayChosen(cell)
    local session, owner = listSession, listOwner
    CalendarUI.HideDayList()
    if not Data.SetRecoveredDay(TPP.db, session, cell.day) then return end

    -- opened from the calendar, the pick follows the time to its day when that day is on screen
    if owner == calendarFrame and viewYear then
        local key = date("%Y-%m-%d", cell.day)
        if key:sub(1, 7) == string.format("%04d-%02d", viewYear, viewMonth) then
            pickedFrom, pickedTo, anchor = key, key, key
        else
            pickedFrom, pickedTo = nil, nil
        end
    end
    CalendarUI.Refresh()
    TPP.HistoryUI.Refresh(true)
    if TPP.StatsUI.Refresh then TPP.StatsUI.Refresh() end
    if TPP.MainUI.UpdateTimeDisplay then TPP.MainUI.UpdateTimeDisplay() end
end

local function CreateDayList()
    -- no name: it is placed under its opener every time, so its position is never saved
    dayList = Utils.CreateStyledFrame(nil, 2 * 8 + 2 * LIST_CELL_WIDTH, LIST_CELL_HEIGHT + 16)
    dayList:SetFrameStrata("FULLSCREEN_DIALOG") -- above the History window, also while it is in edit mode
    dayList:SetClampedToScreen(true)

    -- A click anywhere else closes it, with nothing changed. A click on what it hangs under is
    -- not one of those: the date in History closes it itself, and the calendar goes by its days.
    -- The list only hears of clicks while it is open.
    dayList:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    dayList:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    dayList:SetScript("OnEvent", function(self)
        if not (self:IsMouseOver() or listAnchor:IsMouseOver()) then
            self:Hide()
        end
    end)

    for index = 1, LIST_DAYS do
        local cell = CreateFrame("Button", nil, dayList)
        cell:SetSize(LIST_CELL_WIDTH, LIST_CELL_HEIGHT)

        -- the same light tiles as the calendar: the day the line stands on, and the one under the mouse
        cell.picked = cell:CreateTexture(nil, "BACKGROUND")
        cell.picked:SetAllPoints()
        cell.picked:SetColorTexture(1, 1, 1, 0.16)
        local hover = cell:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.08)

        cell.weekday = Utils.CreateFontString(cell, 9, "TOP", cell, "TOP", 0, -3)
        cell.weekday:SetTextColor(0.6, 0.6, 0.6)
        cell.date = Utils.CreateFontString(cell, 10, "BOTTOM", cell, "BOTTOM", 0, 4)
        cell.date:SetTextColor(1, 1, 1)
        cell:SetScript("OnClick", OnDayChosen)
        dayCells[index] = cell
    end

    dayPrev = CreateArrow(dayList, "<", function() StepDayList(-1) end)
    dayPrev:SetPoint("LEFT", dayList, "LEFT", 4, 0)
    dayNext = CreateArrow(dayList, ">", function() StepDayList(1) end)
    dayNext:SetPoint("RIGHT", dayList, "RIGHT", -4, 0)
end

-- owner is the window that opens it (the list closes with it); the rest says where to put it
function CalendarUI.ShowDayList(session, owner, point, relativeTo, relativePoint, x, y)
    local days, own = Data.GetDayChoices(TPP.db, session)
    if #days < 2 then
        CalendarUI.HideDayList()
        return
    end
    if not dayList then CreateDayList() end

    listSession, listOwner, listAnchor = session, owner, relativeTo
    -- the seven newest days, or further back if the line stands on an older one
    listFirst = math.max(1, #days - LIST_DAYS + 1)
    while own < listFirst do
        listFirst = math.max(1, listFirst - LIST_DAYS)
    end
    LayoutDayList()
    dayList:ClearAllPoints()
    dayList:SetPoint(point, relativeTo, relativePoint, x, y)
    dayList:Show()
end

-- a second click on the same "?" closes the list again
function CalendarUI.ToggleDayList(session, owner, ...)
    if dayList and dayList:IsShown() and listSession == session and listOwner == owner then
        CalendarUI.HideDayList()
    else
        CalendarUI.ShowDayList(session, owner, ...)
    end
end

-- with an owner, only if that window opened it
function CalendarUI.HideDayList(owner)
    if dayList and (not owner or owner == listOwner) then
        dayList:Hide()
    end
end

-- the explanation of the "?" under the mouse, in History and here
function CalendarUI.ShowDayHint(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["The day of this recovered play time is a guess. Click to pick the right day."], 1, 1, 1, 1, true)
    GameTooltip:Show()
end

function CalendarUI.HideDayHint()
    GameTooltip:Hide()
end

-- In the calendar the list goes with one picked day that has a "?": picking the day opens it,
-- and any other pick closes it.
local function SyncDayList()
    local session = pickedFrom and pickedFrom == pickedTo and doubtDays[pickedFrom]
    if session then
        CalendarUI.ShowDayList(session, calendarFrame, "TOP", calendarFrame, "BOTTOM", 0, -2)
    else
        CalendarUI.HideDayList(calendarFrame)
    end
end

local function DayUnderMouse()
    for _, cell in ipairs(cells) do
        if cell.key and cell.selectable and cell:IsMouseOver() then
            return cell.key
        end
    end
end

-- Runs only between pressing a day and letting the mouse button go: the days from the one
-- pressed to the one under the mouse are picked.
local function OnDrag()
    if IsMouseButtonDown("LeftButton") then
        local key = DayUnderMouse()
        if key and key ~= dragTo then
            dragTo, dragged = key, true
            SetPicked(anchor, key)
            CalendarUI.Refresh()
        end
        return
    end

    calendarFrame:SetScript("OnUpdate", nil)
    dragTo = nil
    -- a plain click on the one day that was picked puts the whole month back
    if not dragged and wasPickedAlone then
        pickedFrom, pickedTo = nil, nil
    end
    CalendarUI.Refresh()
    SyncDayList()
end

local function OnDayPressed(cell, button)
    if button ~= "LeftButton" or not cell.key or not cell.selectable then return end

    if IsShiftKeyDown() and anchor then
        SetPicked(anchor, cell.key)
        CalendarUI.Refresh()
        SyncDayList()
        return
    end

    -- A click on the one picked day lets it go again (see OnDrag). Not when that day has a "?" and
    -- its list of days was closed by a click elsewhere: then the click brings the list back.
    local doubt = doubtDays[cell.key]
    local listUp = dayList and dayList:IsShown() and listOwner == calendarFrame and listSession == doubt
    wasPickedAlone = pickedFrom == cell.key and pickedTo == cell.key and (not doubt or listUp)
    anchor, dragTo, dragged = cell.key, cell.key, false
    pickedFrom, pickedTo = cell.key, cell.key
    calendarFrame:SetScript("OnUpdate", OnDrag)
    CalendarUI.Refresh()
end

function CalendarUI.Create()
    calendarFrame = Utils.CreateStyledFrame("TimePlayed+CalendarFrame", WIDTH, HEIGHT)
    calendarFrame:SetClampedToScreen(true)

    -- the month is the title, with an arrow on each side of it
    monthText = Utils.CreateFontString(calendarFrame, 11, "TOP", calendarFrame, "TOP", 0, -12)
    monthText:SetTextColor(1, 0.82, 0)
    prevButton = CreateArrow(calendarFrame, "<", function() StepMonth(-1) end)
    prevButton:SetPoint("TOP", calendarFrame, "TOP", -70, -8)
    nextButton = CreateArrow(calendarFrame, ">", function() StepMonth(1) end)
    nextButton:SetPoint("TOP", calendarFrame, "TOP", 70, -8)

    -- weekday names above their columns, in the order a week runs here
    for column = 1, COLS do
        local weekday = (FirstWeekday() + column - 2) % 7 + 1
        local header = Utils.CreateFontString(calendarFrame, 9, "TOP", calendarFrame, "TOPLEFT",
            GRID_LEFT + (column - 0.5) * CELL_WIDTH, -38)
        header:SetText(L[WEEKDAYS[weekday]])
        header:SetTextColor(0.6, 0.6, 0.6)
    end

    for index = 1, COLS * ROWS do
        local column, row = (index - 1) % COLS, math.floor((index - 1) / COLS)
        local cell = CreateFrame("Button", nil, calendarFrame)
        cell:SetSize(CELL_WIDTH, CELL_HEIGHT)
        cell:SetPoint("TOPLEFT", calendarFrame, "TOPLEFT",
            GRID_LEFT + column * CELL_WIDTH, GRID_TOP - row * CELL_HEIGHT)

        -- a light tile behind the days that are picked, a fainter one under the mouse
        cell.picked = cell:CreateTexture(nil, "BACKGROUND")
        cell.picked:SetAllPoints()
        cell.picked:SetColorTexture(1, 1, 1, 0.16)
        local hover = cell:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.08)

        -- today is underlined
        cell.today = cell:CreateTexture(nil, "ARTWORK")
        cell.today:SetSize(14, 2)
        cell.today:SetPoint("BOTTOM", cell, "BOTTOM", 0, 2)
        cell.today:SetColorTexture(1, 0.82, 0, 1)

        cell.number = Utils.CreateFontString(cell, 10, "CENTER")
        -- recovered time on this day whose day is a guess. The same size as the number and right
        -- against it, so the two sit on one line and stay inside the cell in every language
        cell.doubt = Utils.CreateFontString(cell, 10, "LEFT", cell.number, "RIGHT", 0, 0)
        cell.doubt:SetText("?")
        cell.doubt:SetTextColor(1, 0.82, 0)
        cell.doubt:Hide()
        cell:SetScript("OnMouseDown", OnDayPressed)
        cell:SetScript("OnEnter", function(self)
            if self.key and doubtDays[self.key] then CalendarUI.ShowDayHint(self) end
        end)
        cell:SetScript("OnLeave", CalendarUI.HideDayHint)
        cells[index] = cell
    end

    -- which period the total is for, and the total
    periodText = Utils.CreateFontString(calendarFrame, 9, "TOP", calendarFrame, "TOP", 0, -196)
    periodText:SetTextColor(0.6, 0.6, 0.6)
    totalText = Utils.CreateFontString(calendarFrame, 14, "TOP", calendarFrame, "TOP", 0, -210)

    calendarFrame:EnableMouseWheel(true)
    calendarFrame:SetScript("OnMouseWheel", function(_, delta)
        StepMonth(delta > 0 and -1 or 1)
    end)
    -- a list of days opened from here closes with the window
    calendarFrame:SetScript("OnHide", function()
        CalendarUI.HideDayList(calendarFrame)
    end)

    local closeBtn = CreateFrame("Button", nil, calendarFrame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", calendarFrame, "TOPRIGHT", -2, -2)

    -- today's number keeps growing while the window is open
    C_Timer.NewTicker(1, function()
        if calendarFrame:IsShown() then
            CalendarUI.Refresh()
        end
    end)

    return calendarFrame
end

function CalendarUI.Toggle()
    if calendarFrame:IsShown() then
        calendarFrame:Hide()
        return
    end

    -- opens on the current month, with nothing picked
    local year, month = Data.GetTodayKey():match("(%d+)-(%d+)")
    viewYear, viewMonth = tonumber(year), tonumber(month)
    pickedFrom, pickedTo, anchor, dragTo = nil, nil, nil, nil
    calendarFrame:SetScript("OnUpdate", nil)

    -- until it has been dragged somewhere of its own, it opens beside the Stats window
    local stats = _G["TimePlayed+StatsFrame"]
    if stats and not TPP.db.profile.positions["TimePlayed+CalendarFrame"] then
        calendarFrame:ClearAllPoints()
        calendarFrame:SetPoint("TOPLEFT", stats, "TOPRIGHT", 8, 0)
    end

    -- shown first, so that a "?" in the month counts as seen (see Refresh)
    calendarFrame:Show()
    CalendarUI.Refresh()
end
