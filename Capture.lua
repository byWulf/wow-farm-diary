-- Farm Diary: what happens at a place. Loot, money, quests, experience, reputation, kills, costs.
--
-- Loot is read from your own "You receive loot" lines: they appear for everything that really
-- ends up in your bags, whether taken from a corpse, won by a roll or gathered. Should the game
-- hide such a line from addons, the loot window and the roll result step in.
local _, ns = ...
local S, T, P = ns.Store, ns.Tracker, ns.Prices
local C = {}
ns.Capture = C

local floor = math.floor
local Plain = ns.Plain

local function Active() return T.cur ~= nil and not T.paused end

-- The same for something earned at this very place
local function Earning()
	if T.cur and T.cur.free then T.Update(true) end
	return Active()
end

local function Slice(v) return S.Slice(v.b, floor(math.max(time() - v.start, 0) / S.STEP)) end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

local pending = {} -- items whose data the game has not loaded yet

local function Book(row, value, vendor)
	local v = row.visit
	S.AddItem(row.slice, row.id, row.count, value * row.count, vendor * row.count)
	v.loot, v.vendor = v.loot + value * row.count, v.vendor + vendor * row.count
	ns.Rep.Looted(v, row.id, row.count)
	ns.Alerts.Looted(row.id, row.link, row.count, value * row.count)
	if ns.Bar then ns.Bar.Update() end
end

-- `gathered`: herb, ore, leather or fish if the item came out of a node, a beast or the water
function C.AddItem(link, count, gathered)
	local id = tonumber(link:match("item:(%d+)"))
	if not id or not Earning() then return end
	T.Earned()
	ns.db.itemCat[id] = P.Category(id, gathered)
	local row = { visit = T.cur, slice = Slice(T.cur), id = id, link = link, count = count, tries = 0 }
	local value, vendor = P.Get(id, link)
	if value then return Book(row, value, vendor) end
	if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	pending[#pending + 1] = row
end

local function Retry(all, visit)
	for index = #pending, 1, -1 do
		local row = pending[index]
		if not visit or row.visit == visit then
			local value, vendor = P.Get(row.id, row.link)
			row.tries = row.tries + 1
			if value or all or row.tries > 20 then
				table.remove(pending, index)
				Book(row, value or 0, vendor or 0)
			end
		end
	end
end

-- Before a visit is closed nothing may be left open
function C.Settle(visit) if #pending > 0 then Retry(true, visit) end end

function C.Tick()
	if #pending > 0 then Retry(false) end
	C.Match()
end

-- After a change of price settings: value the loot of the running visit again
function C.Revalue()
	local v = T.cur
	while v do
		local loot, vendor = 0, 0
		for _, slice in pairs(v.b) do
			for id, item in pairs(slice.i) do
				local each, sell = P.Get(id)
				if each then item[2], item[3] = each * item[1], sell * item[1] end
				loot, vendor = loot + item[2], vendor + item[3]
			end
		end
		v.loot, v.vendor = loot, vendor
		v = v.prev
	end
	if ns.Bar then ns.Bar.Update() end
end

---------------------------------------------------------------------------
-- Where loot comes from: the last gathering spell
---------------------------------------------------------------------------

local GATHER = { [2366] = "herb", [2575] = "ore", [8613] = "leather", [7620] = "fish", [13262] = "disenchant", [31252] = "disenchant", [51005] = "disenchant" }
local gatherNames, gather, gatherTime

local function OnSpell(unit, _, spellID)
	if unit ~= "player" then return end
	spellID = Plain(spellID)
	if not spellID then return end
	ns.Rep.Cast(spellID)
	if not gatherNames then
		gatherNames = {}
		for id, kind in pairs(GATHER) do
			local name = C_Spell and ns.Call(C_Spell.GetSpellName, id)
			if name then gatherNames[name] = kind end
		end
	end
	-- (every rank has its own number, but they all share the name)
	local kind = GATHER[spellID] or gatherNames[ns.Call(C_Spell.GetSpellName, spellID) or ""]
	if kind then gather, gatherTime = kind, GetTime() end
end

local windowGather -- of the loot window that is open or was just closed
local windowTime = 0

local function Source()
	if windowGather and GetTime() - windowTime < 3 then return windowGather end
end

---------------------------------------------------------------------------
-- Loot window and chat
---------------------------------------------------------------------------

local slots = {}          -- slot -> { link, count }
local cleared = {}        -- taken out of the window lately: { link, count, time }
local hiddenLoot, hiddenMoney = -10, -10 -- when a line was last hidden from addons
local ownLoot, ownMoney

local function OnLootOpened()
	wipe(slots)
	-- (called twice for the same window, by LOOT_READY and LOOT_OPENED)
	if gather or GetTime() - windowTime > 1 then windowGather = nil end
	windowTime = GetTime()
	if IsFishingLoot and Plain(IsFishingLoot()) then
		windowGather = "fish"
	elseif gather and GetTime() - gatherTime < 6 then
		windowGather = gather
	end
	gather = nil
	for slot = 1, GetNumLootItems() do
		local link = Plain(GetLootSlotLink(slot))
		local _, _, count = GetLootSlotInfo(slot)
		if link then slots[slot] = { link, Plain(count) or 1 } end
	end
	if GetLootSourceInfo then
		local guid = ns.Call(GetLootSourceInfo, 1)
		if type(guid) == "string" then T.SeenCopy(guid) end
	end
end

-- A line was hidden: whatever left the loot window at that moment is ours
local function UseWindow()
	for index = #cleared, 1, -1 do
		local row = table.remove(cleared, index)
		if GetTime() - row[3] < 1.5 and Source() ~= "disenchant" then C.AddItem(row[1], row[2], Source()) end
	end
end

local function OnSlotCleared(slot)
	windowTime = GetTime()
	local row = slots[slot]
	slots[slot] = nil
	if not row then return end
	cleared[#cleared + 1] = { row[1], row[2], GetTime() }
	if #cleared > 30 then table.remove(cleared, 1) end
	if GetTime() - hiddenLoot < 1.5 then UseWindow() end
end

local function ParseLoot(text)
	if not ownLoot then
		ownLoot = {}
		for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_BONUS_ROLL_SELF" }) do
			if _G[name] then ownLoot[#ownLoot + 1] = ns.Matcher(_G[name]) end
		end
	end
	for _, match in ipairs(ownLoot) do
		local link, count = match(text)
		if link and link:find("item:", 1, true) then return link, tonumber(count) or 1 end
	end
end

local function OnChatLoot(text)
	if ns.IsSecret(text) then
		hiddenLoot = GetTime()
		return UseWindow()
	end
	if not text or not text:find("item:", 1, true) then return end
	local link, count = ParseLoot(text)
	if not link then return end
	-- What comes out of a disenchanted item was counted when the item was looted
	if Source() == "disenchant" then return end
	local id = link:match("item:(%d+)")
	for index = #cleared, 1, -1 do
		if cleared[index][1]:match("item:(%d+)") == id then table.remove(cleared, index) break end
	end
	C.AddItem(link, count, Source())
end

local function OnRollWon(link, count)
	link = Plain(link)
	if link and GetTime() - hiddenLoot < 1.5 then C.AddItem(link, Plain(count) or 1) end
end

---------------------------------------------------------------------------
-- Money
---------------------------------------------------------------------------

local coinPatterns
-- "12 Silver, 5 Copper" -> copper, in every client language
function C.ParseCoins(text)
	if not coinPatterns then
		coinPatterns = {}
		for name, factor in pairs({ GOLD_AMOUNT = 10000, SILVER_AMOUNT = 100, COPPER_AMOUNT = 1 }) do
			local fmt = _G[name]
			if fmt then
				local pattern = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%d", "(%%d[%%d%%.,]*)")
				coinPatterns[pattern] = factor
			end
		end
	end
	local total = 0
	for pattern, factor in pairs(coinPatterns) do
		local number = text:match(pattern)
		if number then total = total + (tonumber((number:gsub("%D", ""))) or 0) * factor end
	end
	return total
end

local function AddCoin(copper)
	if copper <= 0 or not Earning() then return end
	T.Earned()
	local v = T.cur
	local slice = Slice(v)
	slice.c, v.coin = slice.c + copper, v.coin + copper
	if ns.Bar then ns.Bar.Update() end
end

local money, gain, gainTime = nil, 0, -10

-- Windows in which money and bags change without any farming
local windows, windowsClosed = {}, -10
local function Busy() return next(windows) ~= nil or GetTime() - windowsClosed < 1 end

local function OnChatMoney(text)
	if ns.IsSecret(text) then
		hiddenMoney = GetTime()
		if GetTime() - gainTime < 1 and gain > 0 then
			AddCoin(gain)
			gain = 0
		end
		return
	end
	if not ownMoney then
		ownMoney = {}
		for _, name in ipairs({ "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT", "YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT_GUILD" }) do
			if _G[name] then ownMoney[#ownMoney + 1] = ns.Matcher(_G[name]) end
		end
	end
	for _, match in ipairs(ownMoney) do
		local amount = match(text)
		if amount then
			gain = 0
			return AddCoin(C.ParseCoins(amount))
		end
	end
end

---------------------------------------------------------------------------
-- Costs
---------------------------------------------------------------------------

-- Wear: what the repair of your gear will cost is charged where the durability is lost, not where
-- it is paid. The game tells the price of every item in its tooltip data, without a merchant too.
-- Items are told apart by their GUID, so changing gear or taking a damaged piece out of the bank
-- costs nothing. Bags are looked at as well, the spirit healer damages what is in there.
local worn = {} -- item GUID -> durability at the last look
local wearQueued

local function Durability(func, ...)
	local ok, now, full = pcall(func, ...)
	if not ok then return nil end
	now, full = Plain(now), Plain(full)
	if now and full and full > 0 then return now, full end
end

-- Looks at everything and charges the running visit for what was lost since the last look
function C.Wear()
	wearQueued = false
	local seen, cost = {}, 0
	local function Look(now, full, location, tooltip, ...)
		local guid = ns.Call(C_Item.GetItemGUID, location)
		if not guid then return end
		local before = worn[guid]
		if before and now < before then
			local data = ns.Call(tooltip, ...)
			local bill = data and Plain(data.repairCost) or 0
			-- (price not known yet: the loss stays open until the next look)
			if bill <= 0 then now = before
			else cost = cost + bill * (before - now) / (full - now) end
		end
		seen[guid] = now
	end
	for slot = 1, 19 do
		local now, full = Durability(GetInventoryItemDurability, slot)
		if now then Look(now, full, ItemLocation:CreateFromEquipmentSlot(slot), C_TooltipInfo.GetInventoryItem, "player", slot) end
	end
	for bag = 0, 5 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local now, full = Durability(C_Container.GetContainerItemDurability, bag, slot)
			if now then Look(now, full, ItemLocation:CreateFromBagAndSlot(bag, slot), C_TooltipInfo.GetBagItem, bag, slot) end
		end
	end
	worn = seen
	if cost > 0 and Active() then T.cur.repair = T.cur.repair + ns.Round(cost) end
end

-- Before the visit changes: charge what has not been looked at yet
function C.SettleWear() if wearQueued then C.Wear() end end

local function OnWear()
	if wearQueued then return end
	wearQueued = true
	C_Timer.After(0.3, C.SettleWear)
end

local function OnMoney()
	local now = GetMoney()
	local change = money and now - money or 0
	money = now
	if change > 0 and not Busy() then
		gain, gainTime = change, GetTime()
		if GetTime() - hiddenMoney < 1 then
			AddCoin(change)
			gain = 0
		end
	end
end

-- Used food, potions, ammunition ...: what disappears from the bags outside of any trade
local usable, bags, destroyed = {}, nil, -10

local function IsUsable(id, info)
	if usable[id] == nil then
		local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
		if class == 0 then
			-- "other" consumables are often crates and tokens
			usable[id] = sub ~= 8 and not info.hasLoot and ns.Call(C_Item.GetItemSpell, id) ~= nil
			if not usable[id] and not ns.ItemName(id) then
				usable[id] = nil -- not loaded yet, ask again next time
				return false
			end
		else
			usable[id] = class == 6 or class == 5
		end
	end
	return usable[id]
end

local function CountUsable()
	local counts = {}
	for bag = 0, 5 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and Plain(info.itemID)
			if id and IsUsable(id, info) then counts[id] = (counts[id] or 0) + (Plain(info.stackCount) or 1) end
		end
	end
	return counts
end

local bagsQueued
local function CheckBags()
	bagsQueued = false
	C.Wear() -- (new items, and those that came back from the bank)
	local before = bags
	bags = CountUsable()
	if not before or not Active() or Busy() or GetTime() - destroyed < 2 then return end
	for id, count in pairs(before) do
		local used = count - (bags[id] or 0)
		if used > 0 then
			local cost = ns.Round(P.Cost(id) * used)
			T.cur.use = T.cur.use + cost
			S.AddUsed(T.cur, id, used, cost)
		end
	end
end

local function OnBags()
	if bagsQueued then return end
	bagsQueued = true
	C_Timer.After(0.5, CheckBags)
end

---------------------------------------------------------------------------
-- Experience, reputation, kills
---------------------------------------------------------------------------

local xp, xpMax, level

local function OnXP()
	local now, nowMax, nowLevel = Plain(UnitXP("player")), Plain(UnitXPMax("player")), UnitLevel("player")
	if not now or not nowMax then return end
	if xp then
		local won = nowLevel > level and (xpMax - xp) + now or now - xp
		if won > 0 and Earning() then T.cur.xp = T.cur.xp + won end
	end
	xp, xpMax, level = now, nowMax, nowLevel
end

-- Battlegrounds: honor and rank points are what you have now minus what you had on arrival
local HONOR, RANK_FACTION = 1792, 2800

local function Honor()
	local info = C_CurrencyInfo and ns.Call(C_CurrencyInfo.GetCurrencyInfo, HONOR)
	return info and Plain(info.quantity)
end

local function RankPoints()
	local info = C_MajorFactions and ns.Call(C_MajorFactions.GetMajorFactionProgressionInfo, RANK_FACTION)
	local rank, points = info and Plain(info.renownLevel), info and Plain(info.renownReputationEarned)
	local below = rank and points and ns.Call(C_MajorFactions.GetTotalReputationForRenownLevel, RANK_FACTION, rank)
	return below and below + points
end

local function MatchOver(winner)
	winner = Plain(winner)
	local own = Plain(GetBattlefieldArenaFaction())
	if not winner or not own then return T.MatchOver(nil) end
	T.MatchOver(winner == own and "won" or ((winner == 0 or winner == 1) and "lost" or "draw"))
	-- the scoreboard knows all kills you had a share in
	local score = ns.Call(C_PvP.GetScoreInfoByPlayerGuid, UnitGUID("player"))
	local kills = score and Plain(score.honorableKills)
	if kills and T.cur and not T.paused then T.cur.kills = kills end
end

function C.Match()
	local v = T.cur
	if not v or v.kind ~= "battle" then return end
	local honor, rank = Honor(), RankPoints()
	if honor then
		v.honorFrom = v.honorFrom or honor
		v.honor = math.max(honor - v.honorFrom, 0)
	end
	if rank then
		v.rankFrom = v.rankFrom or rank
		v.rank = math.max(rank - v.rankFrom, 0)
	end
end

local rankName -- the game treats rank points as a faction, but they are no reputation
local function IsRank(faction)
	if not rankName then
		local data = C_Reputation and ns.Call(C_Reputation.GetFactionDataByID, RANK_FACTION)
			or C_MajorFactions and ns.Call(C_MajorFactions.GetMajorFactionData, RANK_FACTION)
		rankName = data and Plain(data.name)
	end
	return faction == rankName
end

local repUp, repDown
local function OnReputation(text)
	text = Plain(text)
	if not text or not Earning() then return end
	if not repUp then repUp, repDown = ns.Matcher(FACTION_STANDING_INCREASED), ns.Matcher(FACTION_STANDING_DECREASED) end
	local faction, amount = repUp(text)
	local sign = 1
	if not faction then
		faction, amount = repDown(text)
		sign = -1
	end
	amount = tonumber(amount)
	if faction and amount and not IsRank(faction) then ns.Rep.Gained(faction, amount * sign) end
end

local function OnKill(_, target)
	if not Earning() then return end
	T.cur.kills = T.cur.kills + 1
	target = Plain(target)
	if target then T.SeenCopy(target) end
end

local function OnBoss(id, name, _, _, success)
	success = Plain(success)
	if not Active() or (success ~= 1 and success ~= true) then return end
	name = Plain(name) or ("#" .. (Plain(id) or "?"))
	T.cur.bosses[#T.cur.bosses + 1] = { name, time() - T.cur.start }
end

local resetMatch
local function OnSystem(text)
	text = Plain(text)
	if not text or #T.parked == 0 and not (T.cur and T.cur.out) then return end
	resetMatch = resetMatch or ns.Matcher(INSTANCE_RESET_SUCCESS)
	local name = resetMatch(text)
	if name then T.InstanceReset(name) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Guid(unit)
	local guid = Plain(UnitGUID(unit))
	if guid then T.SeenCopy(guid) end
end

local function Window(name, open)
	return function()
		if open then windows[name] = true
		else windows[name], windowsClosed = nil, GetTime() end
	end
end

local handlers = {
	LOOT_READY = OnLootOpened,
	LOOT_OPENED = OnLootOpened,
	LOOT_SLOT_CLEARED = OnSlotCleared,
	CHAT_MSG_LOOT = OnChatLoot,
	LOOT_ITEM_ROLL_WON = OnRollWon,
	CHAT_MSG_MONEY = OnChatMoney,
	PLAYER_MONEY = OnMoney,
	QUEST_TURNED_IN = function(quest, _, reward)
		ns.Rep.TurnedIn(Plain(quest))
		reward = Plain(reward)
		if reward and reward > 0 and Earning() then T.cur.quest = T.cur.quest + reward end
	end,
	UNIT_SPELLCAST_SUCCEEDED = OnSpell,
	BAG_UPDATE_DELAYED = OnBags,
	UPDATE_INVENTORY_DURABILITY = OnWear,
	PLAYER_XP_UPDATE = OnXP,
	CHAT_MSG_COMBAT_FACTION_CHANGE = OnReputation,
	PARTY_KILL = OnKill,
	ENCOUNTER_END = OnBoss,
	PVP_MATCH_COMPLETE = MatchOver,
	CHAT_MSG_SYSTEM = OnSystem,
	PLAYER_DEAD = function()
		if T.cur then T.cur.died = true end
		if Active() then T.cur.deaths = T.cur.deaths + 1 end
	end,
	PLAYER_TARGET_CHANGED = function() Guid("target") end,
	NAME_PLATE_UNIT_ADDED = function(unit) if T.cur and T.cur.kind == "run" and (T.cur.prev or not T.cur.uid) then Guid(unit) end end,
	MERCHANT_SHOW = Window("merchant", true), MERCHANT_CLOSED = Window("merchant"),
	MAIL_SHOW = Window("mail", true), MAIL_CLOSED = Window("mail"),
	AUCTION_HOUSE_SHOW = Window("auction", true), AUCTION_HOUSE_CLOSED = Window("auction"),
	TRADE_SHOW = Window("trade", true), TRADE_CLOSED = Window("trade"),
	BANKFRAME_OPENED = Window("bank", true), BANKFRAME_CLOSED = Window("bank"),
	GUILDBANKFRAME_OPENED = Window("guildbank", true), GUILDBANKFRAME_CLOSED = Window("guildbank"),
}
C.handlers = handlers

function C.Start()
	money = GetMoney()
	OnXP()
	local frame = CreateFrame("Frame")
	for event in pairs(handlers) do
		-- (an event this client does not know must not stop the others)
		if event:find("^UNIT_") then pcall(frame.RegisterUnitEvent, frame, event, "player")
		else pcall(frame.RegisterEvent, frame, event) end
	end
	frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
	if DeleteCursorItem then hooksecurefunc("DeleteCursorItem", function() destroyed = GetTime() end) end
	OnBags()
end
