local _, TPP = ...

TPP.Data = {}

local Data = TPP.Data
local L = TPP.L

-- Session state (not persisted directly, computed at runtime)
Data.sessionStart = nil
Data.afkAccumulated = 0
Data.afkStart = nil
Data.isActive = false
Data.character = nil
Data.serverTimeRequested = false
Data.lastBeat = nil
Data.gapAccumulated = 0

-- a gap this long between heartbeats means the addon wasn't running (PC sleep, clock jump)
local HEARTBEAT_GAP = 300

-- count any such gap as away time; skipped while AFK since the AFK interval already covers it
local function AccountGap(now)
    local last = Data.lastBeat
    Data.lastBeat = now
    if not last or Data.afkStart then return end
    local gap = now - last
    if gap > HEARTBEAT_GAP then
        Data.afkAccumulated = Data.afkAccumulated + gap
        Data.gapAccumulated = Data.gapAccumulated + gap
    end
end

-- Online time that will never be a saved session (one too short to keep, or one the player deleted)
-- is counted as settled in the server check, otherwise the next login would add it as a recovered session.
-- Only needed if the server check hasn't moved past that time yet.
local function SettleOnlineTime(db, character, startTime, seconds)
    local checkpoint = db.global.serverCheckpoints and db.global.serverCheckpoints[character]
    if checkpoint and checkpoint.serverTotal and checkpoint.timestamp
        and startTime >= checkpoint.timestamp and seconds > 0 then
        checkpoint.serverTotal = checkpoint.serverTotal + seconds
    end
end

-- Cache to avoid full session scan every second
local cache = {
    dayKey = nil,
    todayPast = 0,
    weeklyPast = 0,
    dailyTotals = nil,
    firstDay = nil,
    rows = nil,
    dirty = true,
    sessionCount = 0,
    characterFilter = nil,
}

-- a day runs from 6 AM to 6 AM, so a late night counts toward the evening it started in
local DAY_START_HOUR = 6

-- the start (6 AM) of the day a moment belongs to
local function GetDayStart(timestamp)
    local t = date("*t", timestamp)
    local start = time({ year = t.year, month = t.month, day = t.day, hour = DAY_START_HOUR })
    if timestamp < start then
        -- before 6 AM it is still the previous day; step back 12 hours to land safely inside it
        t = date("*t", start - 12 * 3600)
        start = time({ year = t.year, month = t.month, day = t.day, hour = DAY_START_HOUR })
    end
    return start
end

local function GetDayKey(timestamp)
    return date("%Y-%m-%d", GetDayStart(timestamp))
end

-- Compute how much active time a session contributes to a given day
local function SessionDayOverlap(session, dayStart)
    local dayEnd = dayStart + 86400
    local wallEnd = session.startTime + session.duration + (session.afkDuration or 0)
    local overlapStart = math.max(session.startTime, dayStart)
    local overlapEnd = math.min(wallEnd, dayEnd)
    if overlapEnd <= overlapStart then return 0 end
    local wallDuration = wallEnd - session.startTime
    if wallDuration <= 0 then return 0 end
    return session.duration * (overlapEnd - overlapStart) / wallDuration
end

-- Weekly reset: asked from the game so it is right for every region
local function GetLastWeeklyReset()
    local now = time()
    local untilReset = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
        and C_DateAndTime.GetSecondsUntilWeeklyReset()
    if type(untilReset) == "number" and untilReset > 0 and untilReset <= 7 * 86400 then
        -- resets land on the hour; rounding keeps the answer steady from one call to the next
        return math.floor((now + untilReset) / 3600 + 0.5) * 3600 - 7 * 86400
    end

    -- fallback if the game can't say: the US schedule, Tuesday 15:00 UTC (10 AM EDT / 7 AM PDT)
    local t = date("!*t", now)
    -- wday: 1=Sun, 2=Mon, 3=Tue, 4=Wed, 5=Thu, 6=Fri, 7=Sat
    local daysSinceTuesday = (t.wday - 3) % 7
    -- go back to last Tuesday midnight UTC, then add 15 hours
    local tuesdayMidnight = now - daysSinceTuesday * 86400 - t.hour * 3600 - t.min * 60 - t.sec
    local resetTime = tuesdayMidnight + 15 * 3600
    -- if we haven't hit reset time yet today (and today is Tuesday), go back a week
    if resetTime > now then
        resetTime = resetTime - 7 * 86400
    end
    return resetTime
end

local function RebuildCache(db, characterFilter)
    local now = time()
    local todayStart = GetDayStart(now)
    local todayKey = date("%Y-%m-%d", todayStart)

    local todayPast = 0
    local weeklyPast = 0
    local resetTime = GetLastWeeklyReset()
    local days = {}
    local firstDay = nil

    for _, session in ipairs(db.global.sessions) do
        if not characterFilter or session.character == characterFilter then
            local wallEnd = session.startTime + session.duration + (session.afkDuration or 0)

            -- today's total (split at the day boundary)
            local overlap = SessionDayOverlap(session, todayStart)
            if overlap > 0 then
                todayPast = todayPast + overlap
            end

            -- weekly total (since Tuesday reset)
            if wallEnd > resetTime then
                if session.startTime >= resetTime then
                    weeklyPast = weeklyPast + session.duration
                else
                    local wallDuration = wallEnd - session.startTime
                    if wallDuration > 0 then
                        local weekOverlap = wallEnd - resetTime
                        weeklyPast = weeklyPast + session.duration * weekOverlap / wallDuration
                    end
                end
            end

            -- daily totals for averages (split across day boundaries)
            local startDay = GetDayStart(session.startTime)
            local endDay = GetDayStart(wallEnd)

            if startDay == endDay then
                -- session within one day (common case)
                local dk = date("%Y-%m-%d", startDay)
                days[dk] = (days[dk] or 0) + session.duration
                if not firstDay or dk < firstDay then firstDay = dk end
            else
                -- session crosses a day boundary — split proportionally
                local dayStart = startDay
                while dayStart <= endDay do
                    local portion = SessionDayOverlap(session, dayStart)
                    if portion > 0 then
                        local dk = date("%Y-%m-%d", dayStart)
                        days[dk] = (days[dk] or 0) + portion
                        if not firstDay or dk < firstDay then firstDay = dk end
                    end
                    dayStart = dayStart + 86400
                end
            end
        end
    end

    cache.dayKey = todayKey
    cache.todayPast = todayPast
    cache.weeklyPast = weeklyPast
    cache.dailyTotals = days
    cache.firstDay = firstDay
    cache.rows = nil -- built when the History or Stats window asks for them
    cache.dirty = false
    cache.sessionCount = #db.global.sessions
    cache.characterFilter = characterFilter
end

-- the days each recovered line could belong to (see GetDayChoices), kept until the sessions change
local dayChoices = {}

function Data.InvalidateCache()
    cache.dirty = true
    dayChoices = {}
end

-- Seasons whose start is known: each began at the weekly reset of the week starting at this moment (UTC).
-- Used once, for a season already under way when the addon first sees it.
local KNOWN_SEASON_WEEK = {
    [37] = 1787011200, -- Midnight Season 2: week of August 18, 2026
}

-- The game says which season it is, not when it began. Remember the number; when a higher one
-- appears, the season stats start over with the session in which it was first seen.
-- Retail only (interface 100000 and up): every other game version keeps all-time stats.
function Data.CheckSeason(db)
    if (select(4, GetBuildInfo()) or 0) < 100000 then return end
    local ok, id = pcall(function() return C_SeasonInfo.GetCurrentDisplaySeasonID() end)
    if not ok or type(id) ~= "number" or id <= 0 then return end
    local season = db.global.season
    if not season or id > season.id then
        local start = Data.sessionStart or time()
        local week = not season and KNOWN_SEASON_WEEK[id]
        if week then
            local reset = GetLastWeeklyReset()
            if reset > week then
                start = reset - math.floor((reset - week) / 604800) * 604800
            end
        end
        db.global.season = { id = id, start = start }
    end
end

-- start of the day the current season began, or nil where no season is tracked (anything but retail);
-- the daily average and the longest session count from here
function Data.GetSeasonStart(db)
    local season = db.global.season
    return season and GetDayStart(season.start) or nil
end

-- the game's own name for the current season, such as "Midnight Season 2"; nil if it gives none
function Data.GetSeasonName()
    local ok, name = pcall(function() return PVPUtil.GetCurrentSeasonText() end)
    return ok and type(name) == "string" and name ~= "" and name or nil
end

function Data.StartSession()
    Data.sessionStart = time()
    Data.lastBeat = Data.sessionStart
    Data.gapAccumulated = 0
    Data.afkAccumulated = 0
    Data.afkStart = nil
    Data.isActive = true
    Data.character = TPP.Utils.GetCharacterKey()
end

-- called every minute while logged in
function Data.Heartbeat()
    if not Data.sessionStart then return end
    AccountGap(time())
end

function Data.GetSessionDuration()
    if not Data.sessionStart then return 0 end
    local now = time()
    local afkTotal = Data.afkAccumulated
    if Data.afkStart then
        afkTotal = afkTotal + (now - Data.afkStart)
    end
    return math.max(0, now - Data.sessionStart - afkTotal)
end

function Data.OnAFKStart()
    if not Data.afkStart then
        local now = time()
        AccountGap(now)
        Data.afkStart = now
    end
end

function Data.OnAFKEnd()
    AccountGap(time())
    if Data.afkStart then
        local afkDuration = time() - Data.afkStart
        if afkDuration > 0 then
            Data.afkAccumulated = Data.afkAccumulated + afkDuration
        end
        Data.afkStart = nil
    end
end

function Data.SaveSession(db)
    if not Data.sessionStart then return end

    local now = time()
    AccountGap(now)
    local afkTotal = Data.afkAccumulated
    if Data.afkStart then
        afkTotal = afkTotal + (now - Data.afkStart)
    end
    local duration = now - Data.sessionStart - afkTotal
    if duration < 5 then
        -- don't save trivially short sessions, but the time online (mostly AFK) still happened
        SettleOnlineTime(db, Data.character, Data.sessionStart, duration + afkTotal - Data.gapAccumulated)
        return
    end

    local session = {
        startTime = Data.sessionStart,
        duration = duration,
        afkDuration = afkTotal,
        gapDuration = Data.gapAccumulated > 0 and Data.gapAccumulated or nil,
        character = Data.character,
    }

    table.insert(db.global.sessions, session)
    Data.isActive = false
    Data.InvalidateCache()
end

function Data.SavePendingSession(db)
    if not Data.sessionStart then return end

    local now = time()
    AccountGap(now)
    local afkTotal = Data.afkAccumulated
    if Data.afkStart then
        afkTotal = afkTotal + (now - Data.afkStart)
    end

    db.global.pendingSession = {
        startTime = Data.sessionStart,
        endTime = now,
        afkAccumulated = afkTotal,
        gapAccumulated = Data.gapAccumulated > 0 and Data.gapAccumulated or nil,
        character = Data.character,
    }
end

function Data.RecoverPendingSession(db)
    local pending = db.global.pendingSession
    if not pending then return end

    local endTime = pending.endTime or time()
    local duration = endTime - pending.startTime - (pending.afkAccumulated or 0)
    if duration > 5 then
        local session = {
            startTime = pending.startTime,
            duration = duration,
            afkDuration = pending.afkAccumulated or 0,
            gapDuration = pending.gapAccumulated,
            character = pending.character or TPP.Utils.GetCharacterKey(),
        }
        table.insert(db.global.sessions, session)
        Data.InvalidateCache()
    else
        -- too short to keep, but the time online (mostly AFK) still happened
        SettleOnlineTime(db, pending.character or TPP.Utils.GetCharacterKey(), pending.startTime,
            duration + (pending.afkAccumulated or 0) - (pending.gapAccumulated or 0))
    end

    db.global.pendingSession = nil
end

function Data.GetTodayTotal(db, characterFilter)
    local now = time()
    local todayKey = GetDayKey(now)

    -- rebuild cache if needed
    if cache.dirty or cache.dayKey ~= todayKey
        or cache.sessionCount ~= #db.global.sessions
        or cache.characterFilter ~= characterFilter then
        RebuildCache(db, characterFilter)
    end

    local total = cache.todayPast

    -- add live session
    if Data.isActive and Data.sessionStart then
        local todayStart = GetDayStart(now)
        if Data.sessionStart >= todayStart then
            -- session started today, no split needed
            total = total + Data.GetSessionDuration()
        else
            -- session started before today, use proportional split
            local afkTotal = Data.afkAccumulated
            if Data.afkStart then
                afkTotal = afkTotal + (now - Data.afkStart)
            end
            total = total + SessionDayOverlap({
                startTime = Data.sessionStart,
                duration = Data.GetSessionDuration(),
                afkDuration = afkTotal,
            }, todayStart)
        end
    end

    return total
end

-- The live session is not saved yet, so the cache does not have it. Its play time per day, keyed
-- like the cached daily totals: all of it today, or split in proportion when it began before today.
local function LiveDayTotals(now)
    local liveDays = {}
    if not (Data.isActive and Data.sessionStart) then return liveDays end

    local todayStart = GetDayStart(now)
    local sessionDur = Data.GetSessionDuration()
    if Data.sessionStart >= todayStart then
        -- session started today, no split needed
        liveDays[date("%Y-%m-%d", todayStart)] = sessionDur
        return liveDays
    end

    -- session started before today, split proportionally
    local afkTotal = Data.afkAccumulated
    if Data.afkStart then
        afkTotal = afkTotal + (now - Data.afkStart)
    end
    local liveSession = {
        startTime = Data.sessionStart,
        duration = sessionDur,
        afkDuration = afkTotal,
    }
    local dayStart = GetDayStart(Data.sessionStart)
    while dayStart <= todayStart do
        local portion = SessionDayOverlap(liveSession, dayStart)
        if portion > 0 then
            liveDays[date("%Y-%m-%d", dayStart)] = portion
        end
        dayStart = dayStart + 86400
    end
    return liveDays
end

-- today's key, for a day that runs from 6 AM to 6 AM like everywhere else: "YYYY-MM-DD"
function Data.GetTodayKey()
    return GetDayKey(time())
end

-- Play time for every day that has any, for the calendar: day key to seconds, the live session
-- included. The second value is the first of those days, nil when nothing was ever played.
function Data.GetDayTotals(db, characterFilter)
    local now = time()
    local todayKey = GetDayKey(now)

    -- rebuild cache if needed
    if cache.dirty or cache.dayKey ~= todayKey
        or cache.sessionCount ~= #db.global.sessions
        or cache.characterFilter ~= characterFilter then
        RebuildCache(db, characterFilter)
    end

    local totals, firstDay = {}, nil
    for dk, seconds in pairs(cache.dailyTotals) do
        totals[dk] = seconds
    end
    for dk, seconds in pairs(LiveDayTotals(now)) do
        totals[dk] = (totals[dk] or 0) + seconds
    end
    for dk in pairs(totals) do
        if not firstDay or dk < firstDay then firstDay = dk end
    end
    return totals, firstDay
end

function Data.GetDailyAverages(db, characterFilter)
    local now = time()
    local todayKey = GetDayKey(now)

    -- rebuild cache if needed
    if cache.dirty or cache.dayKey ~= todayKey
        or cache.sessionCount ~= #db.global.sessions
        or cache.characterFilter ~= characterFilter then
        RebuildCache(db, characterFilter)
    end

    local days = cache.dailyTotals
    local firstDay = cache.firstDay

    -- add live session to daily totals
    local liveDays = LiveDayTotals(now)
    for dk in pairs(liveDays) do
        if not firstDay or dk < firstDay then
            firstDay = dk
        end
    end

    -- where the game has seasons, the overall average covers the current season only,
    -- counted from the first day played in it
    local seasonStart = Data.GetSeasonStart(db)
    local seasonDay = seasonStart and date("%Y-%m-%d", seasonStart)
    local seasonFirst = nil

    -- compute total playtime
    local totalTime = 0
    for dk, dayTotal in pairs(days) do
        if not seasonDay or dk >= seasonDay then
            totalTime = totalTime + dayTotal + (liveDays[dk] or 0)
            if not seasonFirst or dk < seasonFirst then seasonFirst = dk end
        end
    end
    for dk, liveTotal in pairs(liveDays) do
        if not days[dk] and (not seasonDay or dk >= seasonDay) then
            totalTime = totalTime + liveTotal
            if not seasonFirst or dk < seasonFirst then seasonFirst = dk end
        end
    end
    if seasonDay then
        firstDay = seasonFirst
    end

    -- compute overall average across every day since the first session, today included
    local calendarDays = 1
    local firstStart = GetDayStart(now)
    if firstDay and firstDay ~= todayKey then
        local fy, fm, fd = firstDay:match("(%d+)-(%d+)-(%d+)")
        firstStart = time({ year = tonumber(fy), month = tonumber(fm), day = tonumber(fd), hour = DAY_START_HOUR })
        calendarDays = math.floor((GetDayStart(now) - firstStart) / 86400 + 0.5) + 1
    end
    local overallAvg = calendarDays > 0 and (totalTime / calendarDays) or 0

    -- compute 7-day average (today and the six days before it)
    local recentTotal = 0
    for i = 0, 6 do
        local dk = GetDayKey(now - i * 86400)
        recentTotal = recentTotal + (days[dk] or 0) + (liveDays[dk] or 0)
    end
    local recentAvg = recentTotal / 7

    -- the third value is the start of the first day the overall average counts
    return overallAvg, recentAvg, firstStart
end

function Data.GetLongestSession(db, characterFilter)
    local seasonStart = Data.GetSeasonStart(db)
    local longest = 0
    for _, row in ipairs(Data.GetRows(db, characterFilter)) do
        if not seasonStart or row.startTime >= seasonStart then
            if row.duration > longest then
                longest = row.duration
            end
        end
    end
    return longest
end

function Data.GetSessions(db, characterFilter)
    local sessions = {}
    for _, session in ipairs(db.global.sessions) do
        if not characterFilter or session.character == characterFilter then
            table.insert(sessions, session)
        end
    end
    -- newest first
    table.sort(sessions, function(a, b) return a.startTime > b.startTime end)
    return sessions
end

-- a break shorter than this does not end a session: a reload or a quick relog carries on with it
local SESSION_BREAK = 300

-- The lines of the History window, newest first. Saved sessions of one character that follow each
-- other within SESSION_BREAK are shown as a single line; the saved sessions themselves are not changed.
-- The break is measured from the end of the earlier one's play time, so time away counts as part
-- of it: a night of PC sleep never joins two evenings. Time recovered after a crash is an estimate
-- and keeps a line of its own.
local function BuildRows(db, characterFilter)
    local sessions = Data.GetSessions(db, characterFilter)
    local oldestFirst, open = {}, {}
    for i = #sessions, 1, -1 do
        local session = sessions[i]
        local who = session.character or ""
        local playEnd = session.startTime + session.duration
        local row = open[who]
        if row and not row.recovered and not session.recovered
            and session.startTime - row.playEnd <= SESSION_BREAK then
            row.duration = row.duration + session.duration
            row.playEnd = math.max(row.playEnd, playEnd)
        else
            row = {
                startTime = session.startTime,
                duration = session.duration,
                character = session.character,
                recovered = session.recovered,
                -- a recovered line is one saved session; the History window needs it to set its day
                saved = session.recovered and session or nil,
                playEnd = playEnd,
            }
            open[who] = row
            table.insert(oldestFirst, row)
        end
    end

    local rows = {}
    for i = #oldestFirst, 1, -1 do
        table.insert(rows, oldestFirst[i])
    end
    return rows
end

-- the History lines (see BuildRows), kept until the saved sessions change
function Data.GetRows(db, characterFilter)
    local todayKey = GetDayKey(time())

    -- rebuild cache if needed
    if cache.dirty or cache.dayKey ~= todayKey
        or cache.sessionCount ~= #db.global.sessions
        or cache.characterFilter ~= characterFilter then
        RebuildCache(db, characterFilter)
    end

    if not cache.rows then
        cache.rows = BuildRows(db, characterFilter)
    end
    return cache.rows
end

-- remove one session (the same table GetSessions returned); returns true if it was found
function Data.DeleteSession(db, session)
    for i, s in ipairs(db.global.sessions) do
        if s == session then
            table.remove(db.global.sessions, i)
            SettleOnlineTime(db, session.character, session.startTime,
                session.duration + (session.afkDuration or 0) - (session.gapDuration or 0))
            Data.InvalidateCache()
            return true
        end
    end
    return false
end

-- The day of a recovered line.
-- Time found by the /played check (see OnServerTimePlayed) was played somewhere between the last
-- moment the addon has on record for that character and the login that found it. When that stretch
-- covers more than one day, the day the line stands on is a guess, which the player can correct:
-- History and the calendar put a "?" on it. A line carries its stretch with it (from, found);
-- for one saved before that, it is worked out from the sessions of the same character around it.
local DOUBT_DAYS_SEEN = 2       -- the "?" goes once it has been on screen on this many days
local DOUBT_MAX_AGE = 7 * 86400 -- and it is never shown for time found longer ago than this

local function GetDayWindow(db, session)
    local from, found = session.from, session.found
    if from and found then return from, found end

    -- the login that found it is the first session of that character after the line,
    -- and the record before it ends with the last one that began earlier
    from, found = nil, nil
    for _, other in ipairs(db.global.sessions) do
        if other ~= session and other.character == session.character then
            if other.startTime >= session.startTime then
                if not found or other.startTime < found then found = other.startTime end
            else
                local otherEnd = other.startTime + other.duration + (other.afkDuration or 0)
                if not from or otherEnd > from then from = otherEnd end
            end
        end
    end
    found = found or (session.startTime + session.duration)
    -- where the line stands now is always possible
    from = math.min(from or session.startTime, session.startTime)
    return from, found
end

-- the days a recovered line could belong to, oldest first, each as the moment that day starts;
-- the second value says which of them it stands on now
function Data.GetDayChoices(db, session)
    local days = dayChoices[session]
    if not days then
        local from, found = GetDayWindow(db, session)
        days = { from = from, found = found, latest = math.max(from, found - session.duration) }
        local day, lastDay = GetDayStart(from), GetDayStart(days.latest)
        while day <= lastDay do
            days[#days + 1] = day
            day = GetDayStart(day + 36 * 3600) -- the next day start, whatever daylight saving does
        end
        dayChoices[session] = days
    end

    local own = GetDayStart(session.startTime)
    for index, day in ipairs(days) do
        if day == own then return days, index end
    end
    return days, #days
end

-- whether the "?" stands on this line: its day is a guess that the player has not settled,
-- has not already had on screen on two days, and the time was found within the last week
function Data.IsDayInDoubt(db, session)
    if not session.recovered or session.daySet then return false end
    local days = Data.GetDayChoices(db, session)
    local now = time()
    if #days < 2 or now - days.found > DOUBT_MAX_AGE then return false end
    return (session.seen or 0) < DOUBT_DAYS_SEEN or session.seenOn == GetDayKey(now)
end

-- called when the "?" is drawn where the player can see it; it counts days, not times
function Data.MarkDaySeen(session)
    local today = GetDayKey(time())
    if session.seenOn ~= today then
        session.seen = (session.seen or 0) + 1
        session.seenOn = today
    end
end

-- the days on which the calendar shows a "?": day key to the recovered line that is in doubt
function Data.GetDoubtDays(db, characterFilter)
    local doubtDays = {}
    for _, session in ipairs(db.global.sessions) do
        if session.recovered and not session.daySet
            and (not characterFilter or session.character == characterFilter)
            and Data.IsDayInDoubt(db, session) then
            doubtDays[GetDayKey(session.startTime)] = session
        end
    end
    return doubtDays
end

-- Put a recovered line on one of its possible days, given as that day's start; the day it already
-- stands on leaves it where it is. Either way the question is settled. Returns true if it was done.
function Data.SetRecoveredDay(db, session, dayStart)
    if not session.recovered then return false end
    local days, own = Data.GetDayChoices(db, session)
    local wanted
    for index, day in ipairs(days) do
        if day == dayStart then wanted = index end
    end
    if not wanted then return false end

    -- the stretch stays with the line: once the line has moved it can no longer be worked out
    session.from, session.found = days.from, days.found
    if wanted ~= own then
        local dayEnd = GetDayStart(dayStart + 36 * 3600)
        local earliest = math.max(days.from, dayStart)
        local latest = math.min(days.latest, dayEnd - 1)
        -- all of it inside that day if it fits, and begun before midnight if it can be,
        -- so that the calendar and the date in History name the same day
        local limit = math.min(latest, dayEnd - session.duration)
        if limit >= earliest then latest = limit end
        limit = math.min(latest, dayStart + (24 - DAY_START_HOUR) * 3600 - 1)
        if limit >= earliest then latest = limit end
        -- within that, at the time of day it had when it was found
        local sameTime = dayStart + (days.latest - GetDayStart(days.latest))
        session.startTime = math.max(earliest, math.min(sameTime, latest))
    end
    session.daySet = true
    session.seen, session.seenOn = nil, nil
    Data.InvalidateCache()
    return true
end

function Data.GetCSV(db, characterFilter)
    local lines = { table.concat({ L["Date"], L["Start Time"], L["Character"], L["Duration (seconds)"] }, ",") }
    local sessions = Data.GetRows(db, characterFilter)
    -- reverse so CSV is chronological
    for i = #sessions, 1, -1 do
        local s = sessions[i]
        table.insert(lines, string.format("%s,%s,%s,%d",
            TPP.Utils.FormatDate(s.startTime),
            TPP.Utils.FormatTime(s.startTime),
            s.character,
            s.duration
        ))
    end
    return table.concat(lines, "\n")
end

function Data.GetWeeklyTotal(db, characterFilter)
    local now = time()
    local todayKey = GetDayKey(now)

    -- rebuild cache if needed
    if cache.dirty or cache.dayKey ~= todayKey
        or cache.sessionCount ~= #db.global.sessions
        or cache.characterFilter ~= characterFilter then
        RebuildCache(db, characterFilter)
    end

    local total = cache.weeklyPast

    -- add live session
    if Data.isActive and Data.sessionStart then
        local resetTime = GetLastWeeklyReset()
        local sessionDur = Data.GetSessionDuration()
        if Data.sessionStart >= resetTime then
            total = total + sessionDur
        else
            local afkTotal = Data.afkAccumulated
            if Data.afkStart then
                afkTotal = afkTotal + (now - Data.afkStart)
            end
            local wallDuration = now - Data.sessionStart
            if wallDuration > 0 then
                local overlap = now - resetTime
                total = total + sessionDur * overlap / wallDuration
            end
        end
    end

    return total
end

-- active time recorded between two moments, across all characters
-- (a session that straddles a boundary is split in proportion to its wall-clock time, like the daily totals)
function Data.GetTotalBetween(db, fromTime, toTime, characterFilter)
    local total = 0
    for _, session in ipairs(db.global.sessions) do
        if not characterFilter or session.character == characterFilter then
            local wallEnd = session.startTime + session.duration + (session.afkDuration or 0)
            local overlap = math.min(wallEnd, toTime) - math.max(session.startTime, fromTime)
            local wallDuration = wallEnd - session.startTime
            if overlap > 0 and wallDuration > 0 then
                total = total + session.duration * overlap / wallDuration
            end
        end
    end
    return total
end

-- play time in the last full week of the game, from one weekly reset to the next.
-- nil until something was recorded before that week began: a part-week total would mislead
-- (the same rule as the weekly chat line). Also returns the two reset moments the week runs between
function Data.GetLastWeekTotal(db, characterFilter)
    local reset = GetLastWeeklyReset()
    local weekStart = reset - 7 * 86400
    local firstSession = math.huge
    for _, session in ipairs(db.global.sessions) do
        if session.startTime < firstSession then firstSession = session.startTime end
    end
    if firstSession >= weekStart then return nil end
    return Data.GetTotalBetween(db, weekStart, reset, characterFilter), weekStart, reset
end

-- the most recent day with play before the given day start: returns that day's start and its total
function Data.GetLastPlayedDay(db, beforeDayStart)
    local latest
    for _, session in ipairs(db.global.sessions) do
        if session.startTime < beforeDayStart and (not latest or session.startTime > latest.startTime) then
            latest = session
        end
    end
    if not latest then return nil end

    local wallEnd = latest.startTime + latest.duration + (latest.afkDuration or 0)
    local dayStart = GetDayStart(math.min(wallEnd, beforeDayStart - 1))
    local dayEnd = GetDayStart(dayStart + 36 * 3600) -- the next day start, whatever daylight saving does
    return dayStart, Data.GetTotalBetween(db, dayStart, dayEnd)
end

-- one chat line for the first login of the play day ("daily") or after the weekly reset ("weekly").
-- returns nil when there is nothing to say; db.global remembers what has already been reported
function Data.GetLoginSummary(db, mode)
    if mode ~= "daily" and mode ~= "weekly" then return nil end

    local now = time()
    local g = db.global
    local format = TPP.Utils.FormatDuration

    local todayStart = GetDayStart(now)
    local playDay = date("%Y-%m-%d", todayStart)
    local reset = GetLastWeeklyReset()
    -- resets are a week apart; the margin only guards against the reset time shifting by a few hours
    local weeklyDue = reset - (g.lastWeeklySummary or 0) > 2 * 86400

    if mode == "daily" then
        if g.lastDailySummary == playDay then return nil end
        g.lastDailySummary = playDay
    elseif not weeklyDue then
        return nil
    end

    -- once after each reset the weekly line takes the place of the daily one
    if weeklyDue then
        g.lastWeeklySummary = reset
        -- only describe weeks that were tracked from start to finish; a part-week average would mislead
        local firstSession = math.huge
        for _, session in ipairs(g.sessions) do
            if session.startTime < firstSession then firstSession = session.startTime end
        end
        local lastWeek = Data.GetTotalBetween(db, reset - 7 * 86400, reset)
        if lastWeek >= 60 and firstSession < reset - 7 * 86400 then
            local line = L["Last week you played %s, about %s a day."]:format(format(lastWeek), format(lastWeek / 7))
            local weekBefore = Data.GetTotalBetween(db, reset - 14 * 86400, reset - 7 * 86400)
            if weekBefore >= 60 and firstSession < reset - 14 * 86400 then
                local change = math.floor((lastWeek - weekBefore) / weekBefore * 100 + 0.5)
                if change <= -100 then change = -99 end -- some time was played, so never "100% less"
                if change > 0 then
                    line = line .. " " .. L["%d%% more than the week before."]:format(change)
                elseif change < 0 then
                    line = line .. " " .. L["%d%% less than the week before."]:format(-change)
                else
                    line = line .. " " .. L["About the same as the week before."]
                end
            end
            return line
        end
    end

    if mode == "daily" then
        local lastDay, total = Data.GetLastPlayedDay(db, todayStart)
        if lastDay and total >= 1 then
            local daysAgo = math.floor((todayStart - lastDay) / 86400 + 0.5)
            if daysAgo <= 1 then
                return L["Yesterday you played %s."]:format(format(total))
            elseif daysAgo < 7 then
                -- date("%A") gives the weekday in English, which is also its entry in the list
                return L["You last played on %s, for %s."]:format(L[date("%A", lastDay)], format(total))
            else
                return L["You last played on %s, for %s."]:format(TPP.Utils.FormatDate(lastDay), format(total))
            end
        end
    end

    return nil
end

-- Crash recovery via server time cross-check
local CRASH_THRESHOLD = 600 -- 10 minutes
local CRASH_MAX_RECOVERY = 28800 -- 8 hours max recovery

function Data.OnServerTimePlayed(serverTotal, db)
    local character = Data.character
    if not character or not db then return end

    -- initialize per-character checkpoint table
    if not db.global.serverCheckpoints then
        db.global.serverCheckpoints = {}
    end

    local checkpoint = db.global.serverCheckpoints[character]

    if checkpoint and checkpoint.serverTotal then
        local serverDiff = serverTotal - checkpoint.serverTotal

        if serverDiff > 0 then
            -- sum our recorded sessions + afk since last checkpoint
            local accounted = 0
            for _, session in ipairs(db.global.sessions) do
                if session.character == character and session.startTime >= checkpoint.timestamp then
                    -- heartbeat-excluded time is not online time, so it must show up as a shortfall if it was real play
                    accounted = accounted + session.duration + (session.afkDuration or 0) - (session.gapDuration or 0)
                end
            end

            local gap = serverDiff - accounted
            if gap >= CRASH_THRESHOLD and gap < CRASH_MAX_RECOVERY then
                -- unaccounted time — likely a crashed session. Its real start is lost with the crash:
                -- it began no earlier than the latest session end for this character (or the checkpoint
                -- time), and it most likely ended shortly before this login, so that is where it is placed
                local latestEnd = checkpoint.timestamp
                for _, session in ipairs(db.global.sessions) do
                    if session.character == character then
                        local sessionEnd = session.startTime + session.duration + (session.afkDuration or 0)
                        if sessionEnd > latestEnd then
                            latestEnd = sessionEnd
                        end
                    end
                end
                local found = Data.sessionStart or time()
                local recoveredSession = {
                    startTime = math.max(latestEnd, found - gap),
                    duration = gap,
                    afkDuration = 0,
                    character = character,
                    recovered = true,
                    -- the stretch the lost play lies in. When it covers more than one day, the day
                    -- the line stands on is a guess the player can correct (see GetDayChoices)
                    from = latestEnd,
                    found = found,
                }
                table.insert(db.global.sessions, recoveredSession)
                Data.InvalidateCache()
                -- the word "recovered" here is the label the History window puts on the line
                print("|cffffd100TimePlayed+|r: " .. L["Found %s of play time that wasn't recorded and added it to History as \"recovered\". If you weren't playing, remove it in /tpp options."]:format(TPP.Utils.FormatDuration(gap)))
            end
        end
    end

    -- update checkpoint (use session start time so sessions are properly matched)
    db.global.serverCheckpoints[character] = {
        serverTotal = serverTotal,
        timestamp = Data.sessionStart or time(),
    }
end
