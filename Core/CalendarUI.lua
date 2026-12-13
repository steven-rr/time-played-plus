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

function CalendarUI.Refresh()
    if not calendarFrame or not TPP.db or not viewYear then return end

    local totals, firstDay = Data.GetDayTotals(TPP.db, TPP.characterFilter)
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
end

local function OnDayPressed(cell, button)
    if button ~= "LeftButton" or not cell.key or not cell.selectable then return end

    if IsShiftKeyDown() and anchor then
        SetPicked(anchor, cell.key)
        CalendarUI.Refresh()
        return
    end

    wasPickedAlone = pickedFrom == cell.key and pickedTo == cell.key
    anchor, dragTo, dragged = cell.key, cell.key, false
    pickedFrom, pickedTo = cell.key, cell.key
    calendarFrame:SetScript("OnUpdate", OnDrag)
    CalendarUI.Refresh()
end

local function CreateArrow(text, x, step)
    local button = CreateFrame("Button", nil, calendarFrame)
    button:SetSize(20, 20)
    button:SetPoint("TOP", calendarFrame, "TOP", x, -8)
    button.label = Utils.CreateFontString(button, 14, "CENTER")
    button.label:SetText(text)
    button:SetScript("OnClick", function() StepMonth(step) end)
    button:SetScript("OnEnter", function(self)
        if self:IsEnabled() then self.label:SetTextColor(1, 1, 1) end
    end)
    button:SetScript("OnLeave", function(self)
        if self:IsEnabled() then self.label:SetTextColor(1, 0.82, 0) end
    end)
    return button
end

function CalendarUI.Create()
    calendarFrame = Utils.CreateStyledFrame("TimePlayed+CalendarFrame", WIDTH, HEIGHT)
    calendarFrame:SetClampedToScreen(true)

    -- the month is the title, with an arrow on each side of it
    monthText = Utils.CreateFontString(calendarFrame, 11, "TOP", calendarFrame, "TOP", 0, -12)
    monthText:SetTextColor(1, 0.82, 0)
    prevButton = CreateArrow("<", -70, -1)
    nextButton = CreateArrow(">", 70, 1)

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
        cell:SetScript("OnMouseDown", OnDayPressed)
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

    CalendarUI.Refresh()
    calendarFrame:Show()
end
