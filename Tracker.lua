-- Farm Diary: which place you are at, and the running entry ("visit") that belongs to it.
--
-- A visit begins with the arrival at a place. Leaving it parks the visit; coming back within the
-- grace period continues it. Only when that period is over (or an instance was reset) is it
-- written into the diary, and only if anything was looted.
local _, ns = ...
local L = ns.L
local S, T = ns.Store, {}
ns.Tracker = T

local floor, max = math.floor, math.max
local FIRST = 30         -- seconds counted for the very first fight or loot in a zone
local OFFLINE_GAP = 1800 -- logged out longer than this: the visit is over

T.cur = nil     -- visit at the current place
T.parked = {}   -- visits left a short while ago
T.why = nil     -- why nothing is tracked: "flight", "city", "pvp", "ignored"
T.paused = false

-- Capitals: nothing is farmed there. (Other places can be excluded in the game.)
local CITIES = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }

---------------------------------------------------------------------------
-- Place
---------------------------------------------------------------------------

-- Returns a place table; false and a reason where nothing is tracked; nil while unknown
-- (loading screen, hidden values).
function T.Resolve()
	local name, instanceType, difficulty, difficultyName, _, _, _, instanceID = GetInstanceInfo()
	name, instanceType, instanceID = ns.Plain(name), ns.Plain(instanceType), ns.Plain(instanceID)
	difficulty, difficultyName = ns.Plain(difficulty), ns.Plain(difficultyName)
	if not instanceType then return nil end
	if instanceType == "pvp" or instanceType == "arena" then return false, "pvp" end
	local place
	if instanceType == "party" or instanceType == "raid" or instanceType == "scenario" then
		if not instanceID or not name then return nil end
		place = { kind = "run", key = "i" .. instanceID, name = name, inst = instanceID, limited = instanceType == "party" }
		-- (1 is the normal difficulty of dungeons, 0 means there are none)
		if instanceType == "party" and difficulty and difficulty > 1 then
			place.key = place.key .. ":" .. difficulty
			if difficultyName and difficultyName ~= "" then place.name = name .. " (" .. difficultyName .. ")" end
		end
	else
		-- On a flight path: neither the flight nor the zones below belong to an entry
		if ns.Plain(UnitOnTaxi("player")) then return false, "flight" end
		local map = ns.Plain(C_Map.GetBestMapForUnit("player"))
		local info = map and C_Map.GetMapInfo(map)
		-- caves and floors belong to the zone around them
		while info and info.mapType and info.mapType > 3 and info.parentMapID and info.parentMapID > 0 do
			map, info = info.parentMapID, C_Map.GetMapInfo(info.parentMapID)
		end
		if not info then return nil end
		if CITIES[map] then return false, "city" end
		place = { kind = "zone", key = "z" .. map, name = info.name }
	end
	if ns.db.ignoredPlaces[place.key] then return false, "ignored" end
	ns.db.places[place.key] = { name = place.name, kind = place.kind }
	return place
end

---------------------------------------------------------------------------
-- Time. Active time only grows up to the last sign of life, so an idle stretch longer than the
-- limit never counts, not even its beginning. In zones it runs from the first fight or loot to
-- the last one: the way there and back is no farming. Runs count from door to door.
---------------------------------------------------------------------------

local function IdleLimit() return ns.db.settings.idle * 60 end

local function Counts(v) return v.kind == "run" or v.began or ns.db.settings.travel end

local function AddActive(v, now, seconds)
	if seconds <= 0 then return end
	local slice = S.Slice(v.b, floor(max(now - v.start, 0) / S.STEP))
	slice.a, v.active = slice.a + seconds, v.active + seconds
end

-- A sign of life. `farm`: a fight, loot or experience, not just moving.
function T.Touch(farm)
	local v = T.cur
	if not v or T.paused then return end
	local now = time()
	local gap = now - v.last
	if Counts(v) and gap <= IdleLimit() then AddActive(v, now, gap) end
	v.last = now
	if farm then
		-- (the first herb or fight took a moment too)
		if not v.began and v.active == 0 then AddActive(v, now, math.min(now - v.start, FIRST)) end
		v.began = true
		v.farmed = v.active
	end
end

function T.IsIdle()
	local v = T.cur
	return v and not T.paused and time() - v.last > IdleLimit() or false
end

function T.LiveActive(v)
	if v ~= T.cur or T.paused or not Counts(v) then return v.active end
	local gap = time() - v.last
	return v.active + (gap <= IdleLimit() and max(gap, 0) or 0)
end

-- Time at the place, with or without doing something
local function AddTotal(v, now)
	v.total = v.total + max(now - v.seen, 0)
	v.seen, v.stop = now, now
end

---------------------------------------------------------------------------
-- Life of a visit
---------------------------------------------------------------------------

local function New(place)
	local now = time()
	return {
		id = S.NextID(), kind = place.kind, key = place.key, inst = place.inst,
		char = ns.charKey, level = UnitLevel("player"), start = now, stop = now, seen = now, last = now,
		total = 0, active = 0, coin = 0, loot = 0, vendor = 0, quest = 0, repair = 0, use = 0,
		xp = 0, kills = 0, deaths = 0, rep = {}, bosses = {}, grp = 1, b = {},
	}
end

local function HasLoot(v) return v.coin > 0 or v.loot > 0 or v.vendor > 0 end

-- Zones: cut off the time after the last fight or loot, from the end of the log backwards
local function CutTail(v)
	if v.kind ~= "zone" or ns.db.settings.travel then return end
	local tail = v.active - (v.farmed or 0)
	if tail <= 0 then return end
	v.active = v.farmed or 0
	local order = {}
	for index in pairs(v.b) do order[#order + 1] = index end
	table.sort(order, function(a, b) return a > b end)
	for _, index in ipairs(order) do
		local cut = math.min(v.b[index].a, tail)
		v.b[index].a, tail = v.b[index].a - cut, tail - cut
		if tail <= 0 then break end
	end
end

-- Joins a run with its continuation, if it has one
local function Whole(v)
	local first = v.prev
	if not first then return v end
	ns.Capture.Settle(v)
	v.prev = nil
	-- The way back to the body or a trip to the merchant is part of the run
	first.total = first.total + first.away
	AddActive(first, v.start, first.away)
	first.away = 0
	S.Absorb(first, v)
	first.uid, first.seen, first.last = v.uid or first.uid, v.seen, v.last
	return first
end

-- Writes a visit into the diary. Returns the entry, or nil if it was not worth one.
local function Close(v)
	v = Whole(v)
	ns.Capture.Settle(v)
	CutTail(v)
	local settings = ns.db.settings
	if not HasLoot(v) or v.active < settings.minTime or S.Income(v) < settings.minValue * 10000 then return nil end
	local e = {
		id = v.id, kind = v.kind, key = v.key, char = v.char, level = v.level, start = v.start, stop = v.stop,
		total = max(v.total, v.active), active = v.active, coin = v.coin, loot = v.loot, vendor = v.vendor,
		quest = v.quest, repair = v.repair, use = v.use, xp = v.xp, kills = v.kills, deaths = v.deaths,
		rep = next(v.rep) and v.rep or nil, bosses = #v.bosses > 0 and v.bosses or nil,
		grp = v.grp, label = v.label, note = v.note, log = S.Pack(v.b),
	}
	-- (the comparison needs the average without this entry)
	local average, best, count = S.Average(S.GroupKey(e))
	S.Add(e)
	ns.Alerts.Saved(e, average, best, count, v.told == v.coin + v.loot)
	return e
end

local function Park(v)
	v = Whole(v)
	v.away, v.left = 0, time()
	T.parked[#T.parked + 1] = v
	-- The result of a run is wanted at the exit, not when its grace period is over
	if v.kind == "run" and HasLoot(v) then
		ns.Capture.Settle(v)
		ns.Alerts.Left(v)
		v.told = v.coin + v.loot
	end
	S.Changed()
end

local function Grace(v)
	local settings = ns.db.settings
	return (v.kind == "run" and settings.runGrace or settings.zoneGrace) * 60
end

local function TakeParked(key)
	for index, v in ipairs(T.parked) do
		if v.key == key and v.away <= Grace(v) then return table.remove(T.parked, index) end
	end
end

local function CloseParked(fits)
	for index = #T.parked, 1, -1 do
		local v = T.parked[index]
		if fits(v) then
			table.remove(T.parked, index)
			Close(v)
		end
	end
end

local function Save()
	local live = ns.db.live[ns.charKey]
	live.cur, live.parked, live.paused = T.cur, T.parked, T.paused or nil
end

-- Compares the place you are at with the running visit
function T.Update()
	local place, why = T.Resolve()
	if place == nil then return end
	T.why = why
	local old = T.cur
	if old and place and old.key == place.key then return end
	local now = time()
	if old then
		if not T.paused then
			T.Touch() -- (leaving is a sign of life)
			AddTotal(old, now)
		end
		T.cur = nil
		-- (paused by hand, then a flight within the zone: still paused after the landing)
		old.held = T.paused and why == "flight" or nil
		Park(old)
	end
	T.paused = false
	if place then
		local back = TakeParked(place.key)
		if back and back.kind == "run" then
			if back.uid then
				-- Same instance or a fresh one? Only a creature can tell (T.SeenCopy). Until then the
				-- continuation is kept apart.
				local first = back
				back = New(place)
				back.prev, back.began, back.label = first, true, first.label
			else
				back.total = back.total + back.away
				AddActive(back, now, back.away)
			end
		end
		if back and back.held then T.paused = true end
		for _, v in ipairs(T.parked) do v.held = nil end
		T.cur = back or New(place)
		T.cur.held = nil
		T.cur.seen, T.cur.last = now, now
		if not back then
			if place.kind == "run" then
				T.cur.began = true
				if place.limited then S.AddLock(T.cur.id) end
			end
			ns.Alerts.Arrived(T.cur)
		end
	end
	Save()
	if ns.Bar then ns.Bar.Update() end
end

-- The number of the instance copy, taken from a creature inside
function T.SeenCopy(guid)
	local v = T.cur
	if not v or v.kind ~= "run" or not guid then return end
	if v.uid and not v.prev then return end
	local kind, _, _, instance, copy = strsplit("-", guid)
	if (kind ~= "Creature" and kind ~= "Vehicle") or tonumber(instance) ~= v.inst then return end
	v.uid = copy
	local first = v.prev
	if not first then return end
	if first.uid == copy then
		T.cur = Whole(v)
	else
		-- A new copy: the old run was over when it was left. The way back belongs to neither.
		v.prev = nil
		S.AddLock(v.id)
		Close(first)
	end
	Save()
end

-- The combined numbers of a run and its continuation, for display
local viewCache = {}
function T.View()
	local v = T.cur
	if not v or not v.prev then return v end
	wipe(viewCache)
	for key, value in pairs(v) do viewCache[key] = value end
	for _, field in ipairs({ "total", "active", "coin", "loot", "vendor", "quest", "repair", "use", "xp", "kills", "deaths" }) do
		viewCache[field] = v[field] + v.prev[field]
	end
	viewCache.total = viewCache.total + v.prev.away
	viewCache.active = viewCache.active + v.prev.away + T.LiveActive(v) - v.active
	viewCache.start = v.prev.start
	return viewCache
end

-- Visits that are not in the diary yet but will be: the running one first, then the parked ones
function T.Open()
	local open, live = {}, T.View()
	if live and HasLoot(live) then open[1] = live end
	for index = #T.parked, 1, -1 do
		if HasLoot(T.parked[index]) then open[#open + 1] = T.parked[index] end
	end
	return open
end

---------------------------------------------------------------------------
-- By hand
---------------------------------------------------------------------------

function T.TogglePause()
	local v = T.cur
	if not v then return end
	local now = time()
	if T.paused then
		T.paused = false
		v.seen, v.last = now, now
	else
		T.Touch()
		AddTotal(v, now)
		T.paused = true
	end
	Save()
	if ns.Bar then ns.Bar.Update() end
end

-- Ends the entry now and begins a new one at the same place
function T.Finish()
	local v = T.cur
	if not v then return end
	if not T.paused then T.Touch(); AddTotal(v, time()) end
	T.cur, T.paused = nil, false
	local saved = Close(v)
	if not saved then ns.Print(L.NOT_SAVED) end
	T.Update()
	return saved
end

-- Writes a parked visit into the diary without waiting for the end of its grace period
function T.FinishParked(id)
	CloseParked(function(v) return v.id == id end)
	Save()
end

function T.Discard()
	if not T.cur then return end
	T.cur, T.paused = nil, false
	T.Update()
end

function T.SetLabel(label)
	if not T.cur then return end
	T.cur.label = label
	if T.cur.prev then T.cur.prev.label = label end
	if ns.Bar then ns.Bar.Update() end
end

---------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------

-- An instance was reset: parked runs of it are complete. Without a name all of them are.
function T.InstanceReset(name)
	CloseParked(function(v)
		if v.kind ~= "run" then return false end
		local place = ns.db.places[v.key]
		return not name or (place and place.name:sub(1, #name) == name)
	end)
	Save()
end

function T.Load()
	local live = ns.db.live[ns.charKey] or {}
	ns.db.live[ns.charKey] = live
	local now = time()
	T.parked, T.cur, T.paused = live.parked or {}, live.cur, live.paused or false
	local v = T.cur
	if v then
		if now - v.seen > OFFLINE_GAP then
			T.cur, T.paused = nil, false
			Close(v)
		else
			v.seen, v.last = now, now
		end
	end
	CloseParked(function(parked) return now - parked.left > max(OFFLINE_GAP, Grace(parked)) end)
	-- What other characters left open is over as well after that time
	for key, other in pairs(ns.db.live) do
		if key ~= ns.charKey then
			local seen = other.cur and other.cur.seen or 0
			for _, parked in ipairs(other.parked or {}) do seen = max(seen, parked.left) end
			if now - seen > 2 * OFFLINE_GAP then
				ns.db.live[key] = nil
				if other.cur then Close(other.cur) end
				for _, parked in ipairs(other.parked or {}) do Close(parked) end
			end
		end
	end
	Save()
end

function T.Logout()
	if T.cur and not T.paused then
		T.Touch()
		AddTotal(T.cur, time())
	end
	Save()
end

local lastTick
function T.Tick()
	local now = time()
	local passed = lastTick and max(now - lastTick, 0) or 0
	lastTick = now
	local v = T.cur
	if v and not T.paused then
		AddTotal(v, now)
		local afk = UnitIsAFK("player")
		if ns.Plain(afk) ~= true then
			if ns.Plain(UnitAffectingCombat("player")) then
				T.Touch(true)
			elseif (ns.Plain(GetUnitSpeed("player")) or 0) > 0 then
				T.Touch()
			end
		end
		local group = IsInGroup() and GetNumGroupMembers() or 1
		if group > v.grp then v.grp = group end
	end
	for _, parked in ipairs(T.parked) do parked.away = parked.away + passed end
	CloseParked(function(parked) return parked.away > Grace(parked) end)
end
