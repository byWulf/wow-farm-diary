-- Farm Diary: which place you are at, and the running entry ("visit") that belongs to it.
--
-- A visit begins with the arrival at a place. Leaving it parks the visit; coming back within the
-- grace period continues it. Only when that period is over (or an instance was reset) is it
-- written into the diary, and only if anything was looted. That period stands still during a
-- battleground or arena: the game takes you there and back again.
local _, ns = ...
local L = ns.L
local S, T = ns.Store, {}
ns.Tracker = T

local floor, max = math.floor, math.max
local FIRST = 30         -- seconds counted for the very first loot
local OFFLINE_GAP = 1800 -- logged out longer than this: the visit is over

T.cur = nil     -- visit at the current place
T.parked = {}   -- visits left a short while ago
T.why = nil     -- why nothing is tracked: "flight", "city", "pvp" (arena), "ignored"
T.paused = false
T.match = false -- in a battleground or arena

local BLANK = 10 -- seconds after a loading screen in which the map may only know the continent
local loaded, inMatch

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
	inMatch = instanceType == "pvp" or instanceType == "arena"
	if instanceType == "arena" then return false, "pvp" end
	local place
	if instanceType == "pvp" then
		if not instanceID or not name then return nil end
		place = { kind = "battle", key = "i" .. instanceID, name = name, inst = instanceID }
	elseif instanceType == "party" or instanceType == "raid" or instanceType == "scenario" then
		if not instanceID or not name then return nil end
		place = { kind = "run", key = "i" .. instanceID, name = name, inst = instanceID, limited = instanceType == "party", raid = instanceType == "raid" or nil }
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
		if info.mapType and info.mapType < 3 and loaded and GetTime() - loaded < BLANK then return nil end
		if CITIES[map] then return false, "city" end
		place = { kind = "zone", key = "z" .. map, name = info.name }
	end
	if ns.db.ignoredPlaces[place.key] then return false, "ignored" end
	ns.db.places[place.key] = { name = place.name, kind = place.kind }
	return place
end

---------------------------------------------------------------------------
-- Time. It runs from the first loot to the last one, without any pause in between: waiting for a
-- respawn is part of farming. Only the time before and after is cut off (unless the settings want
-- it), as are pauses by hand and time spent elsewhere. In a battleground it runs from the arrival
-- to the end of the match.
---------------------------------------------------------------------------

local function Counts(v)
	if v.over then return false end
	return v.began or ns.db.settings.travel
end

local function AddActive(v, now, seconds)
	if seconds <= 0 then return end
	local slice = S.Slice(v.b, floor(max(now - v.start, 0) / S.STEP))
	slice.a, v.active = slice.a + seconds, v.active + seconds
end

-- Counts the time since the last call
function T.Touch()
	local v = T.cur
	if not v or T.paused then return end
	local now = time()
	if Counts(v) then AddActive(v, now, now - v.last) end
	v.last = now
end

-- Something was earned: loot, money or reputation
function T.Earned()
	local v = T.cur
	if not v then return end
	T.Touch()
	-- (the first herb or fight took a moment too)
	if not v.began and v.active == 0 then AddActive(v, time(), math.min(time() - v.start, FIRST)) end
	v.began, v.farmed = true, v.active
end

-- Nothing earned here yet, the clock starts with the first loot
function T.IsWaiting()
	local v = T.cur
	return v and not T.paused and not Counts(v) or false
end

function T.LiveActive(v)
	if v ~= T.cur or T.paused or not Counts(v) then return v.active end
	return v.active + max(time() - v.last, 0)
end

-- Cuts off the time after the last loot, from the end of the log backwards. `cut` keeps it by
-- slice: if you come back and loot again, it was time in between.
local function Uncrop(v)
	for index, seconds in pairs(v.cut or {}) do
		local slice = S.Slice(v.b, index)
		slice.a, v.active = slice.a + seconds, v.active + seconds
	end
	v.cut = nil
end

local function Crop(v)
	Uncrop(v)
	if ns.db.settings.travel or v.kind == "battle" then return end
	local tail = v.active - (v.farmed or 0)
	if tail <= 0 then return end
	v.active, v.cut = v.farmed or 0, {}
	local order = {}
	for index in pairs(v.b) do order[#order + 1] = index end
	table.sort(order, function(a, b) return a > b end)
	for _, index in ipairs(order) do
		local cut = math.min(v.b[index].a, tail)
		v.b[index].a, v.cut[index], tail = v.b[index].a - cut, cut, tail - cut
		if tail <= 0 then break end
	end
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
	local now, battle = time(), place.kind == "battle"
	return {
		id = S.NextID(), kind = place.kind, key = place.key, inst = place.inst, raid = place.raid,
		char = ns.charKey, level = UnitLevel("player"), start = now, stop = now, seen = now, last = now,
		total = 0, active = 0, coin = 0, loot = 0, vendor = 0, quest = 0, repair = 0, use = 0,
		xp = 0, kills = 0, deaths = 0, rep = {}, bosses = {}, grp = 1, b = {},
		began = battle or nil, honor = battle and 0 or nil, rank = battle and 0 or nil,
	}
end

local function HasLoot(v)
	-- (a match played to the end is worth an entry even if it brought nothing)
	if v.kind == "battle" and (v.honor > 0 or v.rank > 0 or v.over and v.active >= 60) then return true end
	return v.coin > 0 or v.loot > 0 or v.vendor > 0 or ns.Rep.Farmed(v)
end

-- Joins a run with its continuation, if it has one
local function Whole(v)
	local first = v.prev
	if not first then return v end
	ns.Capture.Settle(v)
	ns.Rep.Settle(first)
	ns.Rep.Settle(v)
	v.prev = nil
	Uncrop(first)
	-- The way back to the body or a trip to the merchant is part of the run
	first.total = first.total + first.away
	if Counts(first) then AddActive(first, v.start, first.away) end
	first.away = 0
	if v.farmed then first.began, first.farmed = true, first.active + v.farmed end
	S.Absorb(first, v)
	first.uid, first.seen, first.last = v.uid or first.uid, v.seen, v.last
	return first
end

-- Writes a visit into the diary. Returns the entry, or nil if it was not worth one.
local function Close(v)
	v = Whole(v)
	ns.Capture.Settle(v)
	ns.Rep.Settle(v)
	Crop(v)
	local settings = ns.db.settings
	if not HasLoot(v) or v.active < settings.minTime then return nil end
	if S.Income(v) < settings.minValue * 10000 and v.kind ~= "battle" and not ns.Rep.Farmed(v) then return nil end
	local function Filled(t) return t and next(t) and t or nil end
	local e = {
		id = v.id, kind = v.kind, key = v.key, char = v.char, level = v.level, start = v.start, stop = v.stop,
		total = max(v.total, v.active), active = v.active, coin = v.coin, loot = v.loot, vendor = v.vendor,
		quest = v.quest, repair = v.repair, use = v.use, used = Filled(v.used), xp = v.xp, kills = v.kills, deaths = v.deaths,
		rep = Filled(v.rep), irep = Filled(v.irep), paid = Filled(v.paid), give = Filled(v.give), wait = v.wait, rp = v.rp, bosses = #v.bosses > 0 and v.bosses or nil,
		honor = v.honor, rank = v.rank, result = v.result,
		grp = v.grp, label = v.label, note = v.note, log = S.Pack(v.b),
	}
	-- (the comparison needs the average without this entry)
	local average, best, count = S.Average(S.GroupKey(e))
	S.Add(e)
	if e.wait or not e.rp then ns.Rep.Rescan() end
	ns.Alerts.Saved(e, average, best, count, v.told == v.coin + v.loot)
	return e
end

local function Park(v, since)
	v = Whole(v)
	Crop(v)
	v.left = since or time()
	v.away = time() - v.left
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

local function IsDead() return ns.Plain(UnitIsDeadOrGhost("player")) and true or false end

-- Died here and now elsewhere: the visit stays open for as long as you are dead, however long the
-- way back takes. Alive again elsewhere (spirit healer), it still has the grace period of a zone:
-- `free` is when that began, the clock stands from then on. Returns true to keep the visit.
local function Holds(v, place, now)
	if v.kind == "battle" or T.match then return false end
	local dead = IsDead()
	if not v.died and not dead then return false end
	v.died, v.out = true, true
	if dead then
		v.free, v.freeKey = nil, nil
		return true
	end
	if not v.free then
		if not T.paused then
			T.Touch()
			AddTotal(v, now)
		end
		v.free, v.freeKey = now, place and place.key
	end
	-- (inside another instance there is no doubt)
	return not (place and place.kind ~= "zone") and now - v.free < ns.db.settings.zoneGrace * 60
end

-- Compares the place you are at with the running visit. `earned`: something is about to be
-- counted here, so a visit that is only held open for your return is over.
function T.Update(earned)
	local place, why = T.Resolve()
	if place == nil then return end
	T.match = inMatch
	local old = T.cur
	local now = time()
	-- (from a finished match straight into the next one on the same battleground)
	local another = old and old.over and ns.Call(C_PvP.IsMatchComplete) == false
	if old and place and old.key == place.key and not another then
		if old.out then
			-- Back from the graveyard. After a wipe the copy may have got a new number.
			old.out, old.free, old.freeKey, old.uid = nil, nil, nil, nil
		end
		old.died = IsDead() or nil
		return
	end
	local since
	if old then
		if Holds(old, place, now) and not (earned and old.free) then return end
		since = old.free
		ns.Capture.SettleWear()
		ns.Capture.Match()
		if not T.paused and not since then
			T.Touch() -- (leaving is a sign of life)
			AddTotal(old, now)
		end
		-- (the new visit began with the revival, if you stayed there)
		local arrived = since and place and place.key == old.freeKey and since or now
		T.cur = nil
		old.died, old.out, old.free, old.freeKey = nil, nil, nil, nil
		-- (paused by hand, then a flight within the zone or a match: still paused afterwards)
		old.held = T.paused and (why == "flight" or T.match) or nil
		-- (there is no way back into a battleground)
		if old.kind == "battle" then Close(old) else Park(old, since) end
		since = arrived
	end
	T.why = why
	T.paused = false
	if place then
		local back = TakeParked(place.key)
		-- (a raid is bound to its lockout, whatever number its copy has)
		local unsure = back and back.kind == "run" and back.uid and not back.raid
		if back and not unsure then Uncrop(back) end
		if back and back.kind == "run" then
			if unsure then
				-- Same instance or a fresh one? Only a creature can tell (T.SeenCopy). Until then the
				-- continuation is kept apart.
				local first = back
				back = New(place)
				back.prev, back.began, back.label = first, first.began, first.label
			else
				back.total = back.total + back.away
				if Counts(back) then AddActive(back, now, back.away) end
				back.uid = nil
			end
		end
		if back and back.held then T.paused = true end
		if not T.match then
			for _, v in ipairs(T.parked) do v.held = nil end
		end
		T.cur = back or New(place)
		T.cur.held = nil
		if back then since = now end
		T.cur.start = back and back.start or since or now
		T.cur.seen, T.cur.last = since or now, since or now
		if not back then
			if place.kind == "run" and place.limited then S.AddLock(T.cur.id) end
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

-- The match is over: the clock stops. result: "won", "lost", "draw"
function T.MatchOver(result)
	local v = T.cur
	if not v or v.kind ~= "battle" or v.over then return end
	T.Touch()
	v.over, v.result = true, result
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
	viewCache.active = viewCache.active + T.LiveActive(v) - v.active + (Counts(v.prev) and v.prev.away or 0)
	for _, seconds in pairs(v.prev.cut or {}) do viewCache.active = viewCache.active + seconds end
	viewCache.start = v.prev.start
	for _, field in ipairs({ "rep", "irep", "paid" }) do
		local sum = {}
		for _, part in ipairs({ v.prev, v }) do
			for faction, amount in pairs(part[field] or {}) do sum[faction] = (sum[faction] or 0) + amount end
		end
		viewCache[field] = sum
	end
	viewCache.krep = (v.krep or 0) + (v.prev.krep or 0)
	viewCache.wait = v.wait or v.prev.wait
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
	ns.Capture.SettleWear()
	local now = time()
	if T.paused then
		T.paused = false
		v.seen, v.last = now, now
	else
		if not v.free then
			T.Touch()
			AddTotal(v, now)
		end
		T.paused = true
	end
	Save()
	if ns.Bar then ns.Bar.Update() end
end

-- Ends the entry now and begins a new one at the same place
function T.Finish()
	local v = T.cur
	if not v then return end
	ns.Capture.SettleWear()
	ns.Capture.Match()
	if not T.paused and not v.free then T.Touch(); AddTotal(v, time()) end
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

-- An instance was reset: runs of it that you left are complete, dead or not. Without a name all
-- of them are.
function T.InstanceReset(name)
	local function Fits(v)
		if v.kind ~= "run" then return false end
		local place = ns.db.places[v.key]
		return not name or (place and place.name:sub(1, #name) == name)
	end
	CloseParked(Fits)
	local v = T.cur
	if v and v.out and Fits(v) then
		ns.Capture.SettleWear()
		if not T.paused and not v.free then T.Touch(); AddTotal(v, time()) end
		T.cur, T.paused = nil, false
		Close(v)
		T.Update()
	end
	Save()
end

-- A loading screen is over
function T.Loaded() loaded = GetTime() end

function T.Load()
	T.Loaded()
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
	ns.Capture.SettleWear()
	if T.cur and not T.paused and not T.cur.free then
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
	if v and not T.paused and not v.free then
		AddTotal(v, now)
		T.Touch()
		local group = IsInGroup() and GetNumGroupMembers() or 1
		if group > v.grp then v.grp = group end
	end
	for _, parked in ipairs(T.parked) do
		-- (`left` is what counts after a relog, so it moves along with the match)
		if T.match then parked.left = parked.left + passed else parked.away = parked.away + passed end
	end
	CloseParked(function(parked) return parked.away > Grace(parked) end)
end
