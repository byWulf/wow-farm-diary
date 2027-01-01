-- Farm Diary: the diary itself. Saved entries, their compact log, and everything calculated
-- from them.
--
-- An entry is one visit to a zone (kind "zone"), one run of an instance (kind "run") or one match
-- in a battleground (kind "battle"):
--   key, char, level, start, stop      where, who, when (stop = last moment there)
--   total, active                      seconds spent there / seconds that count
--   coin, loot, vendor, quest          copper: looted money, value of the items, the same items
--                                      at vendor prices, quest rewards
--   repair, use                        copper: costs
--   used                               what was used up: item -> { count, value }
--   xp, kills, deaths, bosses, grp, label, note
--   honor, rank, result                battlegrounds: honor, rank points, "won" / "lost" / "draw"
--                                      (nil: left before the end)
--   rep, irep, paid, give, wait, rp    reputation, see Reputation.lua
--   log                                packed: what was looted in every 5 minutes
local _, ns = ...
local S = {}
ns.Store = S

local floor, max, min = math.floor, math.max, math.min
local STEP = 300        -- seconds per slice of the log
local SERIES_GAP = 1800 -- runs of the same instance this close together form a series
S.STEP = STEP

local SUMS = { "total", "active", "coin", "loot", "vendor", "quest", "repair", "use", "xp", "kills", "deaths" }

---------------------------------------------------------------------------
-- Compact log: "slice@active$coin|item:count:value:vendor|...;slice@..."
---------------------------------------------------------------------------

function S.Pack(slices)
	local order, out = {}, {}
	for index in pairs(slices) do order[#order + 1] = index end
	table.sort(order)
	for _, index in ipairs(order) do
		local slice = slices[index]
		local parts = { ("%d@%d$%d"):format(index, slice.a, slice.c) }
		for id, item in pairs(slice.i) do
			parts[#parts + 1] = ("%d:%d:%.0f:%.0f"):format(id, item[1], item[2], item[3])
		end
		out[#out + 1] = table.concat(parts, "|")
	end
	return table.concat(out, ";")
end

function S.Unpack(log)
	local slices = {}
	for chunk in (log or ""):gmatch("[^;]+") do
		local index, active, coin = chunk:match("^(%d+)@(%d+)$(%d+)")
		if index then
			local slice = { a = tonumber(active), c = tonumber(coin), i = {} }
			for id, count, value, vendor in chunk:gmatch("|(%d+):(%d+):(%d+):(%d+)") do
				slice.i[tonumber(id)] = { tonumber(count), tonumber(value), tonumber(vendor) }
			end
			slices[tonumber(index)] = slice
		end
	end
	return slices
end

function S.Slice(slices, index)
	local slice = slices[index]
	if not slice then
		slice = { a = 0, c = 0, i = {} }
		slices[index] = slice
	end
	return slice
end

-- Live entries carry their slices as a table (b), saved ones as text (log)
function S.Slices(e) return e.b or S.Unpack(e.log) end

function S.AddItem(slice, id, count, value, vendor)
	local item = slice.i[id]
	if not item then
		item = { 0, 0, 0 }
		slice.i[id] = item
	end
	item[1], item[2], item[3] = item[1] + count, item[2] + value, item[3] + vendor
end

-- Everything looted, most valuable first: { id, count, value, vendor }
function S.Items(e)
	local byID, list = {}, {}
	for _, slice in pairs(S.Slices(e)) do
		for id, item in pairs(slice.i) do
			local row = byID[id]
			if not row then
				row = { id = id, count = 0, value = 0, vendor = 0 }
				byID[id] = row
				list[#list + 1] = row
			end
			row.count, row.value, row.vendor = row.count + item[1], row.value + item[2], row.vendor + item[3]
		end
	end
	table.sort(list, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		return a.id < b.id
	end)
	return list
end

-- Everything used up, most expensive first: { id, count, value }, and the copper no item is known
-- for (entries from before 1.2 only have the sum)
function S.Used(e)
	local list, rest = {}, e.use
	for id, item in pairs(e.used or {}) do
		list[#list + 1] = { id = id, count = item[1], value = item[2] }
		rest = rest - item[2]
	end
	table.sort(list, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		return a.id < b.id
	end)
	return list, max(rest, 0)
end

function S.AddUsed(e, id, count, value)
	e.used = e.used or {}
	local item = e.used[id] or { 0, 0 }
	e.used[id] = item
	item[1], item[2] = item[1] + count, item[2] + value
end

-- Value by kind of item: { herb = copper, ... }. Reading the log takes time, so saved entries
-- remember the result until the end of the session.
local known = setmetatable({}, { __mode = "k" }) -- entry -> { log, cats }
function S.Cats(e)
	if e.cats then return e.cats end
	local hit = known[e]
	if hit and e.log and hit[1] == e.log then return hit[2] end
	local cats = {}
	for _, slice in pairs(S.Slices(e)) do
		for id, item in pairs(slice.i) do
			local cat = ns.db.itemCat[id] or ns.Prices.Category(id)
			cats[cat] = (cats[cat] or 0) + item[2]
		end
	end
	if e.log then known[e] = { e.log, cats } end
	return cats
end

---------------------------------------------------------------------------
-- Value, time and rate (the settings decide what counts)
---------------------------------------------------------------------------

function S.Income(e) return e.coin + e.loot + (ns.db.settings.countQuests and e.quest or 0) end
function S.Costs(e) return ns.db.settings.deductCosts and (e.repair + e.use) or 0 end
function S.Net(e) return S.Income(e) - S.Costs(e) end

function S.Time(e)
	if ns.db.settings.timeBase == "total" then return e.total end
	if e.b then return ns.Tracker.LiveActive(e) end
	return e.active
end

function S.Rate(e)
	local seconds = S.Time(e)
	if seconds < 1 then return 0 end
	return S.Net(e) * 3600 / seconds
end

---------------------------------------------------------------------------
-- Reputation: what the game reported plus the worth of the turn-in items looted. If the settings
-- do not want the items, what they brought when handed in counts instead.
---------------------------------------------------------------------------

local NOTHING = {}

-- { faction = amount }, not to be changed
function S.Rep(e)
	local rep, more = e.rep or NOTHING, (ns.db.settings.repItems and e.irep or not ns.db.settings.repItems and e.paid) or NOTHING
	if not next(rep) and not next(more) then return NOTHING end
	local sum = {}
	for _, part in ipairs({ rep, more }) do
		for key, amount in pairs(part) do
			local faction = ns.Rep.Name(key)
			sum[faction] = (sum[faction] or 0) + amount
		end
	end
	return sum
end

-- Factions of a { faction = amount } table with at least one point, best first: { { faction, amount }, ... }
function S.RepList(rep)
	local list = {}
	for faction, amount in pairs(rep) do
		if math.abs(amount) >= 1 then list[#list + 1] = { faction, amount } end
	end
	table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	return list
end

-- The faction that gained most (or the given one): name, amount, number of others. nil below 1.
function S.TopRep(rep, faction)
	if faction then
		if (rep[faction] or 0) >= 1 then return faction, rep[faction], 0 end
		return nil
	end
	if not next(rep) then return nil end
	local list = S.RepList(rep)
	if not list[1] or list[1][2] < 1 then return nil end
	return list[1][1], list[1][2], #list - 1
end

-- All factions with reputation in these entries, by name
function S.Factions(list)
	local seen, names = {}, {}
	for _, e in ipairs(list) do
		for faction, amount in pairs(S.Rep(e)) do
			if amount >= 1 and not seen[faction] then
				seen[faction] = true
				names[#names + 1] = faction
			end
		end
	end
	table.sort(names)
	return names
end

---------------------------------------------------------------------------
-- Names. A label ("upper", "with Anna") turns entries of a place into a group of their own.
---------------------------------------------------------------------------

function S.GroupKey(e) return e.label and (e.key .. "#" .. e.label) or e.key end

function S.PlaceName(key)
	local base, label = key:match("^(.-)#(.*)$")
	local place = ns.db.places[base or key]
	local name = place and place.name or (base or key)
	return label and (name .. ": " .. label) or name
end

function S.Name(e) return S.PlaceName(S.GroupKey(e)) end

---------------------------------------------------------------------------
-- Changing the diary
---------------------------------------------------------------------------

S.version = 0 -- counts up with every change, so that views know when to rebuild
local averages = {}

function S.Changed()
	S.version = S.version + 1
	wipe(averages)
	if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end

function S.NextID()
	ns.db.nextID = (ns.db.nextID or 0) + 1
	return ns.db.nextID
end

-- Old entries keep their totals but lose the list of single items (setting keepItems)
local function Strip(e)
	if not e.log then return end
	e.cats = S.Cats(e)
	e.log, e.give, e.wait, e.used = nil, nil, nil, nil
end

function S.StripOld()
	local entries, keep = ns.db.entries, ns.db.settings.keepItems
	if keep <= 0 then return end
	for index = #entries - keep, 1, -1 do Strip(entries[index]) end
end

local function Insert(e)
	local entries = ns.db.entries
	local index = #entries + 1
	while index > 1 and entries[index - 1].start > e.start do index = index - 1 end
	table.insert(entries, index, e)
end

function S.Add(e)
	Insert(e)
	local entries, keep = ns.db.entries, ns.db.settings.keepItems
	local old = keep > 0 and entries[#entries - keep]
	if old then Strip(old) end
	S.Changed()
end

function S.Find(id)
	local entries = ns.db.entries
	for index = #entries, 1, -1 do
		if entries[index].id == id then return entries[index], index end
	end
end

function S.Delete(id)
	local e, index = S.Find(id)
	if not e then return end
	table.remove(ns.db.entries, index)
	S.Changed()
	return e
end

function S.Restore(e)
	Insert(e)
	S.Changed()
end

-- Adds everything of `b` to `a` (a started first). Works for live and saved entries as long as
-- both carry slices in the field b.
function S.Absorb(a, b)
	local shift = floor((b.start - a.start) / STEP)
	for index, slice in pairs(b.b) do
		local target = S.Slice(a.b, index + shift)
		target.a, target.c = target.a + slice.a, target.c + slice.c
		for id, item in pairs(slice.i) do S.AddItem(target, id, item[1], item[2], item[3]) end
	end
	for _, field in ipairs(SUMS) do a[field] = (a[field] or 0) + (b[field] or 0) end
	for _, field in ipairs({ "honor", "rank" }) do
		if a[field] or b[field] then a[field] = (a[field] or 0) + (b[field] or 0) end
	end
	if (a.rp or false) ~= (b.rp or false) then
		-- only one of them knows its turn-in items: look at the whole again
		for _, e in ipairs({ a, b }) do e.rp, e.irep, e.give, e.wait = nil, nil, nil, nil end
	end
	for _, field in ipairs({ "rep", "irep", "paid", "wait" }) do
		for key, amount in pairs(b[field] or {}) do
			a[field] = a[field] or {}
			a[field][key] = (a[field][key] or 0) + amount
		end
	end
	for item, worth in pairs(b.give or {}) do
		a.give = a.give or {}
		a.give[item] = worth
	end
	for id, item in pairs(b.used or {}) do S.AddUsed(a, id, item[1], item[2]) end
	if b.krep then a.krep = (a.krep or 0) + b.krep end
	for _, boss in ipairs(b.bosses or {}) do
		a.bosses = a.bosses or {}
		a.bosses[#a.bosses + 1] = { boss[1], boss[2] + b.start - a.start }
	end
	a.grp = max(a.grp or 1, b.grp or 1)
	a.stop = max(a.stop, b.stop)
	return a
end

local function Copy(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for k, v in pairs(value) do copy[k] = Copy(v) end
	return copy
end
S.Copy = Copy

-- Merges saved entries of one place into a single one. Returns it, or nil and why not.
function S.Merge(ids)
	local list = {}
	for _, id in ipairs(ids) do list[#list + 1] = S.Find(id) end
	if #list < 2 then return nil, "count" end
	table.sort(list, function(a, b) return a.start < b.start end)
	for _, e in ipairs(list) do
		if e.key ~= list[1].key then return nil, "place" end
		if not e.log then return nil, "old" end
	end
	local merged = Copy(list[1])
	merged.b, merged.log, merged.id = S.Unpack(merged.log), nil, S.NextID()
	local notes = { merged.note }
	for index = 2, #list do
		local other = Copy(list[index])
		other.b = S.Unpack(other.log)
		S.Absorb(merged, other)
		if other.note then notes[#notes + 1] = other.note end
		merged.label = merged.label or other.label
	end
	merged.note = #notes > 0 and table.concat(notes, " / ") or nil
	merged.log, merged.b = S.Pack(merged.b), nil
	for _, e in ipairs(list) do
		local _, index = S.Find(e.id)
		table.remove(ns.db.entries, index)
	end
	Insert(merged)
	ns.Rep.Rescan()
	S.Changed()
	return merged
end

-- Cuts a saved entry in two at the start of slice `at`. Loot is divided exactly, everything the
-- log does not know (experience, costs, quests ...) by active time.
function S.Split(id, at)
	local e, position = S.Find(id)
	if not e or not e.log then return nil end
	local slices, parts = S.Unpack(e.log), {}
	local function New(first)
		local part = Copy(e)
		part.id, part.b, part.log = S.NextID(), {}, nil
		part.active, part.coin, part.loot, part.vendor = 0, 0, 0, 0
		part.bosses, part.rep, part.paid, part.irep, part.used = nil, nil, nil, nil, nil
		if e.wait then part.wait, part.give, part.rp = nil, nil, nil end
		part.start = first and e.start or (e.start + at * STEP)
		return part
	end
	parts[1], parts[2] = New(true), New(false)
	for index, slice in pairs(slices) do
		local part = index < at and parts[1] or parts[2]
		part.b[index < at and index or index - at] = slice
		part.active, part.coin = part.active + slice.a, part.coin + slice.c
		for itemID, item in pairs(slice.i) do
			part.loot, part.vendor = part.loot + item[2], part.vendor + item[3]
			for faction, each in pairs(part.give and part.give[itemID] or {}) do
				part.irep = part.irep or {}
				part.irep[faction] = (part.irep[faction] or 0) + each * item[1]
			end
		end
	end
	if not next(parts[1].b) or not next(parts[2].b) then return nil end
	local whole = parts[1].active + parts[2].active
	local share = whole > 0 and parts[1].active / whole or 0.5
	for _, field in ipairs({ "total", "quest", "repair", "xp", "kills", "deaths" }) do
		parts[1][field] = ns.Round((e[field] or 0) * share)
		parts[2][field] = (e[field] or 0) - parts[1][field]
	end
	for _, field in ipairs({ "honor", "rank" }) do
		if e[field] then
			parts[1][field] = ns.Round(e[field] * share)
			parts[2][field] = e[field] - parts[1][field]
		end
	end
	-- used items stay whole, so their value is only as close to the share as the pieces allow
	local used, rest = S.Used(e)
	parts[1].use = ns.Round(rest * share)
	for _, item in ipairs(used) do
		local count = ns.Round(item.count * share)
		local value = ns.Round(item.value * count / item.count)
		if count > 0 then S.AddUsed(parts[1], item.id, count, value) end
		if count < item.count then S.AddUsed(parts[2], item.id, item.count - count, item.value - value) end
		parts[1].use = parts[1].use + value
	end
	parts[2].use = e.use - parts[1].use
	for _, field in ipairs({ "rep", "paid" }) do
		for faction, amount in pairs(e[field] or {}) do
			local first = ns.Round(amount * share)
			parts[1][field], parts[2][field] = parts[1][field] or {}, parts[2][field] or {}
			parts[1][field][faction], parts[2][field][faction] = first, amount - first
		end
	end
	for _, boss in ipairs(e.bosses or {}) do
		local part = boss[2] < at * STEP and parts[1] or parts[2]
		part.bosses = part.bosses or {}
		part.bosses[#part.bosses + 1] = { boss[1], boss[2] - (part == parts[2] and at * STEP or 0) }
	end
	parts[1].stop = min(e.stop, parts[2].start)
	for _, part in ipairs(parts) do part.log, part.b = S.Pack(part.b), nil end
	table.remove(ns.db.entries, position)
	Insert(parts[1])
	Insert(parts[2])
	ns.Rep.Rescan()
	S.Changed()
	return parts[1], parts[2]
end

-- Takes one item out of a saved entry
function S.RemoveItem(id, itemID)
	local e = S.Find(id)
	if not e or not e.log then return end
	local slices = S.Unpack(e.log)
	for _, slice in pairs(slices) do
		local item = slice.i[itemID]
		if item then
			e.loot, e.vendor = e.loot - item[2], e.vendor - item[3]
			for faction, each in pairs(e.give and e.give[itemID] or {}) do
				local left = (e.irep[faction] or 0) - each * item[1]
				e.irep[faction] = left >= 0.01 and left or nil
			end
			slice.i[itemID] = nil
		end
	end
	if e.give then e.give[itemID] = nil end
	if e.wait then e.wait[itemID] = nil end
	e.log = S.Pack(slices)
	S.Changed()
end

-- The loot of an entry at today's prices (without saving it). nil if the items are gone.
function S.ValueToday(e)
	if not e.b and not e.log then return nil end
	local sum = 0
	for _, item in ipairs(S.Items(e)) do
		local each = ns.Prices.Get(item.id)
		sum = sum + (each and each * item.count or item.value)
	end
	return sum
end

---------------------------------------------------------------------------
-- Questions to the diary
---------------------------------------------------------------------------

-- filter: from, char, kind, key (group key), text
function S.Fits(e, filter)
	if (filter.from and e.start < filter.from) or (filter.char and e.char ~= filter.char)
		or (filter.kind and e.kind ~= filter.kind) or (filter.key and S.GroupKey(e) ~= filter.key) then return false end
	local text = filter.text
	if not text or text == "" then return true end
	text = text:lower()
	if (S.Name(e) .. " " .. (e.note or "") .. " " .. e.char):lower():find(text, 1, true) then return true end
	for faction in pairs(S.Rep(e)) do if faction:lower():find(text, 1, true) then return true end end
	for id in (e.log or ""):gmatch("|(%d+):") do
		local name = ns.ItemName(tonumber(id))
		if name and name:lower():find(text, 1, true) then return true end
	end
	return false
end

-- All saved entries that fit, newest first
function S.Query(filter)
	local list, entries = {}, ns.db.entries
	for index = #entries, 1, -1 do
		if S.Fits(entries[index], filter) then list[#list + 1] = entries[index] end
	end
	return list
end

-- Sums of a list of entries. The rate is all gold by all time, so long visits count more. Nobody
-- goes to a battleground for gold, so those do not lower the rate.
function S.Sum(list)
	local net, time = 0, 0
	local sum = { count = #list, net = 0, income = 0, costs = 0, time = 0, coin = 0, loot = 0, quest = 0, xp = 0, cats = {} }
	for _, e in ipairs(list) do
		sum.net, sum.income = sum.net + S.Net(e), sum.income + S.Income(e)
		sum.costs, sum.time = sum.costs + S.Costs(e), sum.time + S.Time(e)
		sum.coin, sum.loot, sum.xp = sum.coin + e.coin, sum.loot + e.loot, sum.xp + e.xp
		if ns.db.settings.countQuests then sum.quest = sum.quest + e.quest end
		if e.kind ~= "battle" then net, time = net + S.Net(e), time + S.Time(e) end
	end
	sum.rate = time > 0 and net * 3600 / time or 0
	return sum
end

-- Battlegrounds of a list: count, won, honor, rank, time
function S.Battles(list)
	local sum = { count = 0, won = 0, honor = 0, rank = 0, time = 0 }
	for _, e in ipairs(list) do
		if e.kind == "battle" then
			sum.count, sum.won = sum.count + 1, sum.won + (e.result == "won" and 1 or 0)
			sum.honor, sum.rank, sum.time = sum.honor + e.honor, sum.rank + e.rank, sum.time + S.Time(e)
		end
	end
	return sum
end

function S.SumCats(list)
	local cats = {}
	for _, e in ipairs(list) do
		for cat, value in pairs(S.Cats(e)) do cats[cat] = (cats[cat] or 0) + value end
	end
	return cats
end

-- One row per place: key, name, kind, count, net, time, rate, best (rate), last. Reputation: reps
-- (all), faction (the given one or the one that gained most), rep, repRate (per hour)
function S.Places(list, faction)
	local byKey, rows = {}, {}
	for _, e in ipairs(list) do
		local key = S.GroupKey(e)
		local row = byKey[key]
		if not row then
			row = { key = key, name = S.PlaceName(key), kind = e.kind, count = 0, net = 0, time = 0, best = 0, last = 0, entries = {}, reps = {} }
			byKey[key] = row
			rows[#rows + 1] = row
		end
		row.count, row.net, row.time = row.count + 1, row.net + S.Net(e), row.time + S.Time(e)
		row.last = max(row.last, e.start)
		if S.Time(e) >= S.MIN_RECORD[e.kind] then row.best = max(row.best, S.Rate(e)) end
		row.entries[#row.entries + 1] = e
		for name, amount in pairs(S.Rep(e)) do row.reps[name] = (row.reps[name] or 0) + amount end
	end
	for _, row in ipairs(rows) do
		row.faction, row.rep = S.TopRep(row.reps, faction)
		row.rep = row.rep or 0
		row.repRate = row.time > 0 and row.rep * 3600 / row.time or 0
		row.rate = row.time > 0 and row.net * 3600 / row.time or 0
		if row.best == 0 then row.best = row.rate end
	end
	return rows
end

-- Shortest time that can set a record
S.MIN_RECORD = { zone = 600, run = 180, battle = 180 }

-- Average and best rate of a place: rate, best, count
function S.Average(key)
	local hit = averages[key]
	if not hit then
		local row = S.Places(S.Query({ key = key }))[1]
		hit = row and { row.rate, row.best, row.count } or { 0, 0, 0 }
		averages[key] = hit
	end
	return hit[1], hit[2], hit[3]
end

-- All runs belonging to the same series as `e` (same character, same instance, short breaks),
-- oldest first. Also returns the time from the first entrance to the last exit.
function S.Series(e)
	if e.kind ~= "run" then return { e }, S.Time(e) end
	local runs, place = {}, nil
	for _, other in ipairs(ns.db.entries) do
		if other.char == e.char and other.key == e.key then
			runs[#runs + 1] = other
			if other == e then place = #runs end
		end
	end
	if not place then return { e }, S.Time(e) end
	local first, last = place, place
	while first > 1 and runs[first].start - runs[first - 1].stop <= SERIES_GAP do first = first - 1 end
	while last < #runs and runs[last + 1].start - runs[last].stop <= SERIES_GAP do last = last + 1 end
	local series = {}
	for index = first, last do series[#series + 1] = runs[index] end
	return series, max(runs[last].stop - runs[first].start, 1)
end

-- Gold (or value(e)) per hour by time of day, eight blocks of three hours: { net, time, rate }
function S.Daytime(list, value)
	value = value or S.Net
	local blocks = {}
	for index = 1, 8 do blocks[index] = { net = 0, time = 0, rate = 0, count = 0 } end
	for _, e in ipairs(list) do
		local block = blocks[floor(date("*t", e.start).hour / 3) + 1]
		block.net, block.time, block.count = block.net + value(e), block.time + S.Time(e), block.count + 1
	end
	for _, block in ipairs(blocks) do
		if block.time > 0 then block.rate = block.net * 3600 / block.time end
	end
	return blocks
end

-- Net value per day, oldest first: { day, net, time }
function S.Days(list, count)
	local days, byDay = {}, {}
	for back = count - 1, 0, -1 do
		-- (noon of the day, so that daylight saving cannot skip or repeat one)
		local day = ns.DayStart(ns.DayStart(time()) - back * 86400 + 43200)
		local row = { day = day, net = 0, time = 0 }
		days[#days + 1], byDay[day] = row, row
	end
	for _, e in ipairs(list) do
		local row = byDay[ns.DayStart(e.start)]
		if row then row.net, row.time = row.net + S.Net(e), row.time + (e.kind ~= "battle" and S.Time(e) or 0) end
	end
	return days
end

---------------------------------------------------------------------------
-- "Where is it worth it right now?" Your own places by what they brought lately: newer visits
-- weigh more (half after 30 days). opts: daytime, solo, group, char, kind, faction. With a faction
-- it is about its reputation: rate is reputation per hour, each per visit.
---------------------------------------------------------------------------

function S.Tips(opts)
	local now, rows, byKey = time(), {}, {}
	local hour = date("*t", now).hour
	for _, e in ipairs(ns.db.entries) do
		local fits = (not opts.solo or (e.grp or 1) <= 1) and (not opts.group or (e.grp or 1) > 1)
			and (not opts.char or e.char == opts.char) and (not opts.kind or e.kind == opts.kind)
			and not ns.db.ignoredPlaces[e.key] and (opts.faction or e.kind ~= "battle")
		if fits and opts.daytime then
			local distance = math.abs(date("*t", e.start).hour - hour)
			fits = min(distance, 24 - distance) <= 2
		end
		if fits then
			local key = S.GroupKey(e)
			local row = byKey[key]
			if not row then
				row = { key = key, name = S.PlaceName(key), kind = e.kind, net = 0, weight = 0, time = 0, count = 0, last = 0, sum = 0 }
				byKey[key] = row
				rows[#rows + 1] = row
			end
			local value = opts.faction and (S.Rep(e)[opts.faction] or 0) or S.Net(e)
			row.sum = row.sum + value
			local weight = 0.5 ^ ((now - e.start) / (30 * 86400))
			row.net, row.weight = row.net + value * weight, row.weight + S.Time(e) * weight
			row.time, row.count, row.last = row.time + S.Time(e), row.count + 1, max(row.last, e.start)
		end
	end
	local list = {}
	for _, row in ipairs(rows) do
		if row.time >= 600 and row.weight > 0 and (not opts.faction or row.sum >= 1) then
			row.rate = row.net * 3600 / row.weight
			row.each = row.sum / row.count
			-- how far the number can be trusted
			row.trust = (row.count >= 5 and row.time >= 7200) and 3 or ((row.count >= 2 and row.time >= 2400) and 2 or 1)
			list[#list + 1] = row
		end
	end
	table.sort(list, function(a, b) return a.rate > b.rate end)
	return list
end

---------------------------------------------------------------------------
-- Gold goal: { mode = "balance" | "earn" | "daily", amount, since }
---------------------------------------------------------------------------

function S.Goal()
	local goal = ns.db.goal
	if not goal then return nil end
	local live, have = ns.Tracker.cur, 0
	if goal.mode == "balance" then
		have = GetMoney()
	else
		local from = goal.mode == "daily" and ns.DayStart(time()) or goal.since
		have = S.Sum(S.Query({ from = from })).net
		if live and live.start >= from then have = have + S.Net(live) end
	end
	local rate = live and S.Time(live) >= 300 and S.Rate(live) or 0
	if rate <= 0 then rate = S.Sum(S.Query({ from = time() - 30 * 86400 })).rate end
	local missing = max(goal.amount - have, 0)
	return {
		mode = goal.mode, amount = goal.amount, have = have, missing = missing,
		share = goal.amount > 0 and min(max(have / goal.amount, 0), 1) or 1,
		eta = missing > 0 and rate > 0 and missing * 3600 / rate or nil,
	}
end

---------------------------------------------------------------------------
-- Dungeons entered lately (the game allows five new instances per hour)
---------------------------------------------------------------------------

S.HOUR_LIMIT = 5

function S.AddLock(id)
	local locks = ns.db.locks
	locks[#locks + 1] = { time(), id }
	while locks[1] and time() - locks[1][1] > 86400 do table.remove(locks, 1) end
end

function S.RemoveLock(id)
	for index = #ns.db.locks, 1, -1 do
		if ns.db.locks[index][2] == id then table.remove(ns.db.locks, index) end
	end
end

-- entered in the last hour, seconds until the next one is free again (nil if below the limit)
function S.Locks()
	local now, count, oldest = time(), 0, nil
	for _, lock in ipairs(ns.db.locks) do
		if now - lock[1] < 3600 then
			count = count + 1
			oldest = oldest or lock[1]
		end
	end
	return count, count >= S.HOUR_LIMIT and (oldest + 3600 - now) or nil
end

---------------------------------------------------------------------------
-- Export
---------------------------------------------------------------------------

function S.CSV(list)
	local sep = ns.L.DECIMAL == "," and ";" or ","
	local function Gold(copper) return (("%.4f"):format((copper or 0) / 10000):gsub("%.", ns.L.DECIMAL)) end
	local function Text(text)
		text = tostring(text or "")
		-- (a leading =, + or @ would be run as a formula by spreadsheets)
		if text:find("^[=+@%-]") then text = "'" .. text end
		return '"' .. text:gsub('"', '""') .. '"'
	end
	local lines = { table.concat({ "id", "start", "end", "kind", "place", "label", "character", "level", "group", "active_s", "total_s",
		"coin_g", "loot_g", "loot_vendor_g", "quest_g", "repair_g", "consumables_g", "net_g", "gold_per_hour", "xp", "kills", "deaths", "note",
		"rep_faction", "rep", "rep_per_hour", "rep_all", "result", "honor", "rank_points" }, sep) }
	for _, e in ipairs(list) do
		local reps, rep = {}, S.Rep(e)
		local faction, amount = S.TopRep(rep)
		for index, row in ipairs(S.RepList(rep)) do reps[index] = ("%s %d"):format(row[1], ns.Round(row[2])) end
		lines[#lines + 1] = table.concat({
			e.id, date("%Y-%m-%d %H:%M", e.start), date("%Y-%m-%d %H:%M", e.stop), e.kind, Text(S.PlaceName(e.key)), Text(e.label), Text(e.char),
			e.level or "", e.grp or 1, e.active, e.total, Gold(e.coin), Gold(e.loot), Gold(e.vendor), Gold(e.quest), Gold(e.repair),
			Gold(e.use), Gold(S.Net(e)), Gold(S.Rate(e)), e.xp, e.kills, e.deaths, Text(e.note),
			Text(faction), ns.Round(amount or 0), S.Time(e) > 0 and ns.Round((amount or 0) * 3600 / S.Time(e)) or 0, Text(table.concat(reps, ", ")),
			e.result or "", e.honor or 0, e.rank or 0,
		}, sep)
	end
	return table.concat(lines, "\n")
end
