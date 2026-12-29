-- Farm Diary: reputation. What the items of repeatable turn-ins are worth, so that they count
-- where they were looted and not where they are handed in.
--
-- The turn-ins (quest, items, reputation) are read at runtime from Questie's database, if it is
-- installed. How many items a turn-in takes comes from the game itself. Nothing of that is stored
-- or shipped here. Only what Questie lacks is added by hand (EXTRA, TOKEN), and only if Questie
-- is there and knows the quest.
--
-- Fields of visits and entries:
--   rep    { faction = n }  reported by the game (kills, quests)
--   irep   { faction = n }  worth of the looted turn-in items
--   paid   { faction = n }  gained by handing such items in: already counted as irep elsewhere
--   give   { item = { faction = reputation of one piece } }, fixed at looting like the prices
--   wait   { item = count } looted, worth not known yet
--   rp     true once all items looted so far have been looked at
local _, ns = ...
local S, T = ns.Store, ns.Tracker
local R = { state = "none" } -- "none" (no Questie), "loading", "ready"
ns.Rep = R

local floor = math.floor
local Plain = ns.Plain

local CONTRACT = 6      -- version of the QuestieDB interface this was written for
local EXALTED = 42000   -- standing at which Exalted begins
local FULL = EXALTED + 999
local DIPLOMAT, PER_RANK = 1225485, 0.02 -- legacy talent: 2% more reputation per rank

-- Turn-ins whose item is missing in Questie's quest data: quest = { item, pieces per turn-in }
local EXTRA = {
	[708] = { 4613, 1 },     -- The Black Box
	[1423] = { 6172, 1 },    -- The Lost Supplies
	[5582] = { 13920, 1 },   -- Healthy Dragon Scale
	[7735] = { 18969, 1 },   -- Pristine Yeti Hide
	[7738] = { 18972, 1 },   -- Perfect Yeti Hide
	[86747] = { 235256, 5 }, -- Legashi Horns
	[93925] = { 263439, 8 }, -- Beads for Brerufa
}
-- Argent Dawn Valor Token: comes with every turn-in of Scourgestones and gives reputation when used
local TOKEN = { item = 12844, spell = 17047, faction = 529, amount = 25 }

local quests = {} -- id -> { id, all, items, rep, need, races, cap }
local byItem = {} -- item -> { quest, ... }
local known = 0   -- number of items

---------------------------------------------------------------------------
-- Factions. Entries use the names of the client, as the chat does.
---------------------------------------------------------------------------

local ids = {} -- name -> id

local function Data(id)
	return C_Reputation and ns.Call(C_Reputation.GetFactionDataByID, id)
end

-- "#529" stands for a faction the game could not name at the time
local function Key(id)
	local data = Data(id)
	local name = data and Plain(data.name)
	if not name or name == "" then return "#" .. id end
	ids[name] = id
	return name
end

function R.Name(key)
	local id = key:match("^#(%d+)$")
	return id and Key(tonumber(id)) or key
end

local function Standing(id)
	local data = Data(id)
	return data and Plain(data.currentStanding)
end

local function FindID(name)
	if ids[name] then return ids[name] end
	for index = 1, C_Reputation and ns.Call(C_Reputation.GetNumFactions) or 0 do
		local data = ns.Call(C_Reputation.GetFactionDataByIndex, index)
		if data and Plain(data.name) and data.factionID then ids[data.name] = data.factionID end
	end
	return ids[name]
end

-- Where this character stands: { label, have, size, left (until Exalted) }, nil if unknown
function R.Progress(name)
	local id = FindID(name)
	local data = id and Data(id)
	local standing = data and Plain(data.currentStanding)
	if not standing then return nil end
	local from, to = Plain(data.currentReactionThreshold) or 0, Plain(data.nextReactionThreshold) or 0
	if standing >= EXALTED then from, to = EXALTED, FULL end
	local reaction = Plain(data.reaction)
	return {
		label = reaction and _G["FACTION_STANDING_LABEL" .. reaction] or "", have = standing - from, size = to - from,
		left = math.max(EXALTED - standing, 0),
	}
end

---------------------------------------------------------------------------
-- The legacy talent "Diplomat" of this character
---------------------------------------------------------------------------

local bonus, bonusTime

local function ReadBonus()
	local consts = Constants and Constants.LegacyConsts
	if not C_Traits or not consts then return 1 end
	for _, tree in ipairs({ consts.LEGACY_TREE_PROGRESSION_ID, consts.LEGACY_TREE_ADVENTURE_ID, consts.LEGACY_TREE_PROFESSIONS_ID }) do
		local config = ns.Call(C_Traits.GetConfigIDByTreeID, tree)
		for _, nodeID in ipairs(config and ns.Call(C_Traits.GetTreeNodes, tree) or {}) do
			local node = ns.Call(C_Traits.GetNodeInfo, config, nodeID)
			for _, entryID in ipairs(node and node.entryIDs or {}) do
				local entry = ns.Call(C_Traits.GetEntryInfo, config, entryID)
				local definition = entry and entry.definitionID and ns.Call(C_Traits.GetDefinitionInfo, entry.definitionID)
				if definition and Plain(definition.spellID) == DIPLOMAT then return 1 + (Plain(node.currentRank) or 0) * PER_RANK end
			end
		end
	end
	return 1
end

function R.Bonus()
	if not bonus or GetTime() - bonusTime > 60 then bonus, bonusTime = ReadBonus(), GetTime() end
	return bonus
end

---------------------------------------------------------------------------
-- Reading Questie
---------------------------------------------------------------------------

-- Crafting materials, food, gear ... are worth gold. Only quest items and oddments (class 12, 15)
-- are meant for turning in.
local function Class(id)
	return (select(6, C_Item.GetItemInfoInstant(id)))
end
-- A turn-in that also takes a weapon, a piece of armor or a recipe (class 2, 4, 9) hangs on that
-- one find. Its other items are no reputation on their own (Blood of Heroes for the librams).
local RARE = { [2] = true, [4] = true, [9] = true }

local function Read(Quest, id)
	-- (bit 1: repeatable)
	if (Quest.Get(id, "specialFlags") or 0) % 2 ~= 1 then return end
	local rep = {}
	for _, pair in ipairs(Quest.Get(id, "reputationReward") or {}) do
		if pair[2] and pair[2] > 0 then rep[#rep + 1] = { pair[1], pair[2] } end
	end
	if #rep == 0 then return end
	local objectives, all, items = Quest.Get(id, "objectives") or {}, {}, {}
	if objectives[1] and next(objectives[1]) then return end -- something has to be killed as well
	for _, row in ipairs(objectives[3] or {}) do
		all[#all + 1] = row[1]
		local class = Class(row[1])
		if RARE[class] then return end
		-- (tokens count together with the Scourgestones they come from)
		if row[1] ~= TOKEN.item and (class == 12 or class == 15) then items[#items + 1] = row[1] end
	end
	local quest = { id = id, all = all, items = items, rep = rep, tries = 0 }
	local extra = EXTRA[id]
	if #all == 0 and extra then quest.items, quest.need = { extra[1] }, { [extra[1]] = extra[2] } end
	if #quest.items == 0 then return end
	-- the faction it is about: the one that gains the most, others get a share
	table.sort(rep, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	local races, cap = Quest.Get(id, "requiredRaces"), Quest.Get(id, "requiredMaxRep")
	quest.races = races and races > 0 and races or nil
	if cap and cap[2] and cap[2] < EXALTED then quest.cap = cap end
	quests[id] = quest
	for _, item in ipairs(quest.items) do
		if not byItem[item] then byItem[item], known = {}, known + 1 end
		table.insert(byItem[item], quest)
	end
end

local function Finish(lib)
	if known == 0 then R.state = "none" return end
	for _, id in ipairs(ns.Call(lib.Item.Get, TOKEN.item, "questRewards") or {}) do
		if quests[id] then quests[id].token = true end
	end
	R.state = "ready"
	R.Rescan()
	if ns.UI.IsOpen() then ns.UI.Refresh() end
end

-- A few milliseconds per frame, so that nobody notices
local function Scan(lib)
	local Quest = lib.Quest
	local list, index = Quest.GetAllIds(), 0
	local function Step()
		local began = debugprofilestop and debugprofilestop() or 0
		for _ = 1, 200 do
			index = index + 1
			if not list[index] then return Finish(lib) end
			pcall(Read, Quest, list[index])
			if debugprofilestop and debugprofilestop() - began > 3 then break end
		end
		C_Timer.After(0, Step)
	end
	Step()
end

function R.Start()
	local lib = GetLibQuestieDB and ns.Call(GetLibQuestieDB, CONTRACT, "FarmDiary")
	if not lib or not lib.Quest or not lib.Item then return end
	R.state = "loading"
	-- (Questie itself is busy right after the login)
	C_Timer.After(5, function()
		if not pcall(Scan, lib) then R.state = "none" end
	end)
end

function R.Known() return known end

---------------------------------------------------------------------------
-- What one piece is worth to this character
---------------------------------------------------------------------------

-- Pieces per turn-in: { item = count }, nil while the game has not loaded the quest, false if it
-- never does
local function Need(quest)
	if quest.need ~= nil then return quest.need end
	if quest.asked and GetTime() - quest.asked < 1 then return nil end
	local rows = {}
	for _, row in ipairs(C_QuestLog and ns.Call(C_QuestLog.GetQuestObjectives, quest.id) or {}) do
		local count = Plain(row.numRequired)
		if Plain(row.type) == "item" and count and count > 0 then rows[#rows + 1] = { Plain(row.text) or "", count } end
	end
	quest.asked, quest.tries = GetTime(), quest.tries + 1
	if #rows == #quest.all then
		local need, complete = {}, true
		if #rows == 1 then
			need[quest.all[1]] = rows[1][2]
		else
			for _, id in ipairs(quest.all) do
				local name = ns.ItemName(id)
				for _, row in ipairs(rows) do
					if name and row[1]:find(name, 1, true) then need[id] = row[2] break end
				end
				if not need[id] then complete = false end
			end
			-- (names that never load or do not match: both lists have the order of the quest)
			if not complete and quest.tries > 10 then
				for index, id in ipairs(quest.all) do need[id] = rows[index][2] end
				complete = true
			end
		end
		if complete then
			quest.need = need
			return need
		end
	elseif quest.tries > 20 then
		quest.need = false
		return false
	end
	if C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, quest.id) end
	return nil
end

local function ForMe(quest)
	if quest.races then
		local _, _, race = UnitRace("player")
		if race and floor(quest.races / 2 ^ (race - 1)) % 2 ~= 1 then return false end
	end
	-- (some turn-ins end at a certain standing)
	return not quest.cap or (Standing(quest.cap[1]) or 0) < quest.cap[2]
end

-- Returns { faction = reputation }, false if the item is worth none, nil if not known yet
local function Worth(item)
	local best, bestStanding, bestAmount, silent
	for _, quest in ipairs(byItem[item] or {}) do
		local standing = Standing(quest.rep[1][1]) or 0
		if ForMe(quest) and standing < FULL then
			local need = Need(quest)
			if need == nil then return nil end
			silent = silent or not need
			-- Several factions want it: the one that likes you most gets it
			local amount = need and quest.rep[1][2] / need[item] or 0
			if need and (not best or standing > bestStanding or (standing == bestStanding and amount > bestAmount)) then
				best, bestStanding, bestAmount = quest, standing, amount
			end
		end
	end
	-- (the game never told the quantity: keep the item waiting, the next session tries again)
	if not best then
		if silent then return nil end
		return false
	end
	local worth = {}
	for index, pair in ipairs(best.rep) do
		local data = Data(pair[1])
		local heading = data and data.isHeader and not data.isHeaderWithRep
		if (data or index == 1) and not heading and (Standing(pair[1]) or 0) < FULL then
			local amount = pair[2] + (best.token and pair[1] == TOKEN.faction and TOKEN.amount or 0)
			-- (a turn-in of several items: every kind counts the same)
			worth[Key(pair[1])] = amount * R.Bonus() / #best.items / best.need[item]
		end
	end
	return next(worth) and worth or false
end

---------------------------------------------------------------------------
-- Visits and entries
---------------------------------------------------------------------------

local function Wait(e, item, count)
	if not byItem[item] then return end
	e.wait = e.wait or {}
	e.wait[item] = (e.wait[item] or 0) + count
end

-- Turns waiting items into reputation. Returns true if anything changed.
function R.Settle(e)
	if R.state ~= "ready" then return false end
	if not e.rp then
		-- looted before Questie was read, or before there was a Questie
		e.rp = true
		if e.b then
			for _, slice in pairs(e.b) do
				for item, row in pairs(slice.i) do Wait(e, item, row[1]) end
			end
		else
			for item, count in (e.log or ""):gmatch("|(%d+):(%d+):") do Wait(e, tonumber(item), tonumber(count)) end
		end
	end
	if not e.wait then return false end
	local changed = false
	for item, count in pairs(e.wait) do
		local worth = Worth(item)
		if worth ~= nil then
			e.wait[item] = nil
			if worth then
				e.irep, e.give, changed = e.irep or {}, e.give or {}, true
				e.give[item] = worth
				for faction, each in pairs(worth) do e.irep[faction] = (e.irep[faction] or 0) + each * count end
			end
		end
	end
	if not next(e.wait) then e.wait = nil end
	return changed
end

-- An item was put into the log of a visit. (Before `rp` the whole log is read later.)
function R.Looted(v, item, count)
	if not v.rp then return end
	if R.state == "ready" then
		Wait(v, item, count)
		R.Settle(v)
	else
		-- after a reload Questie is not read yet: sort it out later
		v.wait = v.wait or {}
		v.wait[item] = (v.wait[item] or 0) + count
	end
end

-- Reputation that makes a visit worth an entry: from kills or items, not from quests
function R.Farmed(v)
	if (v.krep or 0) >= 1 then return true end
	if not ns.db.settings.repItems then return false end
	if v.wait and R.state == "ready" then return true end
	for _, amount in pairs(v.irep or {}) do if amount >= 1 then return true end end
	return false
end

local queue = {}
-- Saved entries of this character that still have to be looked at. (Standing and talent of the
-- others are unknown, theirs follow when they log in.)
function R.Rescan()
	wipe(queue)
	if R.state ~= "ready" then return end
	for _, e in ipairs(ns.db.entries) do
		if e.char == ns.charKey and e.log and (not e.rp or e.wait) then queue[#queue + 1] = e end
	end
end

function R.Tick()
	R.Confirm()
	if R.state ~= "ready" then return end
	if T.cur then
		R.Settle(T.cur)
		if T.cur.prev then R.Settle(T.cur.prev) end
	end
	for _, v in ipairs(T.parked) do R.Settle(v) end
	if #queue == 0 then return end
	local changed, rest = false, {}
	for index, e in ipairs(queue) do
		if index <= 60 then
			if R.Settle(e) then changed = true end
			if e.wait then rest[#rest + 1] = e end
		end
	end
	-- (the ones still waiting go to the end)
	local left = {}
	for index = 61, #queue do left[#left + 1] = queue[index] end
	for _, e in ipairs(rest) do left[#left + 1] = e end
	queue = left
	if changed then S.Changed() end
end

---------------------------------------------------------------------------
-- Handing in. The message about the reputation and the one about the quest arrive in either
-- order, so both are kept for a moment.
---------------------------------------------------------------------------

local MOMENT = 1.5
local recent = {} -- gains not explained by a quest so far: { visit, faction, amount, time }
local claim       -- the quest whose gains are still to come: { time, field, names (nil = all) }

local function Add(v, field, faction, amount)
	v[field] = v[field] or {}
	local sum = (v[field][faction] or 0) + amount
	v[field][faction] = sum ~= 0 and sum or nil
end

function R.Gained(faction, amount)
	local v, now = T.cur, GetTime()
	if amount > 0 and claim and now - claim.time < MOMENT and (not claim.names or claim.names[faction]) then
		if claim.names then claim.names[faction] = nil end
		return Add(v, claim.field, faction, amount)
	end
	Add(v, "rep", faction, amount)
	if amount <= 0 then return end
	v.krep = (v.krep or 0) + amount
	recent[#recent + 1] = { v, faction, amount, now }
	if #recent > 20 then table.remove(recent, 1) end
end

-- What no quest has claimed after that moment came from a kill: farming, like loot
function R.Confirm()
	while recent[1] and GetTime() - recent[1][4] >= MOMENT do
		if table.remove(recent, 1)[1] == T.cur then T.Earned() end
	end
end

local function Claim(field, names)
	local found = false
	for index = #recent, 1, -1 do
		local v, faction, amount, when = unpack(recent[index])
		if GetTime() - when < MOMENT and (not names or names[faction]) then
			table.remove(recent, index)
			found = true
			v.krep = v.krep - amount
			if names then names[faction] = nil end
			if field ~= "rep" then
				Add(v, "rep", faction, -amount)
				Add(v, field, faction, amount)
			end
		end
	end
	claim = (names and next(names) or not names and not found) and { time = GetTime(), field = field, names = names } or nil
end

function R.TurnedIn(id)
	local quest = R.state == "ready" and quests[id]
	if not quest then return Claim("rep") end
	local names = {}
	for _, pair in ipairs(quest.rep) do names[Key(pair[1])] = true end
	Claim("paid", names)
end

function R.Cast(spell)
	if spell == TOKEN.spell and R.state == "ready" then Claim("paid", { [Key(TOKEN.faction)] = true }) end
end
