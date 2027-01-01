-- A mocked game for tests and previews (never shipped). Returns a table to steer it.
local G = { now = os.time({ year = 2026, month = 12, day = 26, hour = 14 }), money = 5000000, frames = {}, timers = {}, prints = {}, locale = "enUS" }

---------------------------------------------------------------------------
-- Frames: they remember what a preview needs (points, sizes, texts, colors)
---------------------------------------------------------------------------
local M = {}
local meta = { __index = function(_, key) return M[key] end }
local function Region(kind, parent, name)
	local r = setmetatable({ kind = kind, parent = parent, kids = {}, points = {}, scripts = {}, shown = true, events = {}, alpha = 1, scale = 1, enabled = true, w = 0, h = 0 }, meta)
	if parent then parent.kids[#parent.kids + 1] = r end
	if name then _G[name] = r end
	return r
end
local function Nop() end
for _, name in ipairs({ "SetClampedToScreen", "SetMovable", "RegisterForDrag", "RegisterForClicks", "SetToplevel", "EnableMouse", "EnableMouseWheel",
	"SetAutoFocus", "SetTextInsets", "SetMultiLine", "SetOrientation", "SetValueStep", "SetObeyStepOnDrag", "StartMoving", "StopMovingOrSizing",
	"HighlightText", "SetJustifyV", "SetSpacing", "SetRotation", "SetVertexColor", "SetTexCoord", "SetScrollChild", "AddDoubleLine", "AddLine", "SetOwner", "SetItemByID" }) do M[name] = Nop end
function M:SetSize(w, h) self.w, self.h = w, h end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:GetWidth() return self.w end
function M:GetLeft() return 100 end
function M:GetTop() return 100 end
function M:SetPoint(point, a, b, c, d)
	assert(type(point) == "string", "SetPoint without a point")
	local p
	if type(a) == "table" then
		if type(b) == "string" then p = { point, a, b, c or 0, d or 0 } else p = { point, a, point, b or 0, c or 0 } end
	else p = { point, self.parent, point, a or 0, b or 0 } end
	for i, old in ipairs(self.points) do if old[1] == point then self.points[i] = p return end end
	self.points[#self.points + 1] = p
end
function M:SetAllPoints(other)
	self.points = {}
	self:SetPoint("TOPLEFT", other or self.parent, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", other or self.parent, "BOTTOMRIGHT", 0, 0)
end
function M:ClearAllPoints() self.points = {} end
function M:Show() self.shown = true end
function M:Hide() self.shown = false end
function M:SetShown(v) assert(type(v) == "boolean", "SetShown needs a boolean") self.shown = v end
function M:IsShown() return self.shown end
function M:SetAlpha(a) self.alpha = a end
function M:SetScale(s) self.scale = s end
function M:SetFrameStrata(s) self.strata = s end
function M:SetScript(e, f) self.scripts[e] = f end
function M:GetScript(e) return self.scripts[e] end
function M:HookScript(e, f)
	local old = self.scripts[e]
	self.scripts[e] = old and function(...) old(...) f(...) end or f
end
function M:Fire(e, ...) if self.scripts[e] then self.scripts[e](self, ...) end end
function M:RegisterEvent(e) self.events[e] = true G.frames[self] = true end
function M:RegisterUnitEvent(e) self:RegisterEvent(e) end
function M:SetBackdrop(b) self.backdrop = b end
function M:SetBackdropColor(...) self.bg = { ... } end
function M:SetBackdropBorderColor(...) self.edge = { ... } end
function M:SetColorTexture(...) self.color = { ... } end
function M:SetTexture(t) assert(t ~= nil or self.kind == "Texture") self.texture = t end
function M:SetThumbTexture(t) self.thumb = t t.shown = false end
function M:CreateTexture(_, layer) local r = Region("Texture", self) r.layer = layer return r end
function M:CreateFontString(_, _, font) local r = Region("FontString", self) r.font = font return r end
function M:SetFontObject(f) self.font = f end
function M:SetText(t) self.text = t ~= nil and tostring(t) or "" if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end end
function M:GetText() return self.text or "" end
function M:SetTextColor(...) self.textColor = { ... } end
function M:SetJustifyH(a) self.align = a end
function M:SetWordWrap(v) self.wrap = v end
function M:GetStringWidth()
	local plain = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "OO"):gsub("[\128-\191]", "")
	return #plain * 5.6
end
function M:SetEnabled(v) self.enabled = v and true or false self:Fire(v and "OnEnable" or "OnDisable") end
function M:IsEnabled() return self.enabled end
function M:HasFocus() return false end
function M:SetFocus() end
function M:ClearFocus() end
function M:SetMinMaxValues(a, b) self.min, self.max = a, b end
function M:SetValue(v)
	v = math.max(self.min or 0, math.min(self.max or 0, v))
	if v ~= self.value then self.value = v self:Fire("OnValueChanged", v) end
end

UIParent = Region("Frame", nil, "UIParent")
UIParent:SetSize(1600, 900)
GameTooltip = Region("Frame", UIParent)
GameTooltip.shown = false
function CreateFrame(kind, name, parent) return Region(kind, parent, name) end
UISpecialFrames = {}

---------------------------------------------------------------------------
-- Functions and constants
---------------------------------------------------------------------------
tinsert, strtrim = table.insert, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strsplit(sep, s) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = part end return unpack(out) end
function time(t) return t and os.time(t) or G.now end
function date(f, t) return os.date(f, t or G.now) end
function GetTime() return G.now + (G.fraction or 0) end
print = function(...) G.prints[#G.prints + 1] = table.concat({ ... }, " ") end
local SECRET = setmetatable({}, { __index = function() error("indexed a secret") end, __concat = function() error("used a secret") end })
G.SECRET = SECRET
function issecretvalue(v) return rawequal(v, SECRET) end
function GetLocale() return G.locale end
function hooksecurefunc() end
SlashCmdList, SOUNDKIT = {}, {}
function PlaySound() end
C_Timer = {
	NewTicker = function(_, f) G.ticker = f end,
	After = function(delay, f) G.timers[#G.timers + 1] = { G.now + delay, f } end,
}
OKAY, CANCEL, YES, NO, DELETE, ADD, PARTY, RAID, GUILD, SAY = "Okay", "Cancel", "Yes", "No", "Delete", "Add", "Party", "Raid", "Guild", "Say"
ITEM_QUALITY_COLORS = { [0] = { hex = "|cff9d9d9d" }, { hex = "|cffffffff" }, { hex = "|cff1eff00" }, { hex = "|cff0070dd" }, { hex = "|cffa335ee" } }
for q, name in pairs({ [0] = "Poor", "Common", "Uncommon", "Rare", "Epic" }) do _G["ITEM_QUALITY" .. q .. "_DESC"] = name end
RAID_CLASS_COLORS = { PRIEST = { colorStr = "ffffffff" }, PALADIN = { colorStr = "fff48cba" }, MAGE = { colorStr = "ff3fc7eb" } }
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
YOU_LOOT_MONEY, LOOT_MONEY_SPLIT = "You loot %s", "Your share of the loot is %s."
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
FACTION_STANDING_INCREASED, FACTION_STANDING_DECREASED = "Reputation with %s increased by %d.", "Reputation with %s decreased by %d."
INSTANCE_RESET_SUCCESS = "%s has been reset."

-- where the player is
G.zone = { map = 1449, name = "Un'Goro Crater" }
function GetInstanceInfo()
	local i = G.instance
	if not i then return G.zone and G.zone.name or "", "none", 0, "", 0, 0, false, 1 end
	return i.name, i.type or "party", i.difficulty or 1, "", 5, 0, false, i.id
end
C_Map = {
	GetBestMapForUnit = function() return G.zone and G.zone.map end,
	GetMapInfo = function(map) return { name = G.zone.name, mapType = G.zone.type or 3, parentMapID = G.zone.parent or 0, mapID = map } end,
}
function UnitLevel() return 60 end
function UnitClass() return "Priest", "PRIEST" end
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
G.char = "Tester Example"
function RegionalUniqueNamesEnabled() return true end
function UnitNameUnmodified() return G.char:match("^(%S+) (%S+)$") end
function UnitIsAFK() return G.afk or false end
function UnitAffectingCombat() return G.combat or false end
function UnitIsDeadOrGhost() return G.dead or false end
function UnitOnTaxi() return G.taxi or false end
function GetUnitSpeed() return G.speed or 0 end
function UnitGUID() return G.guid end
function IsInGroup() return (G.group or 1) > 1 end
function GetNumGroupMembers() return G.group or 1 end
function GetMoney() return G.money end
G.xp, G.xpMax = 0, 1000
function UnitXP() return G.xp end
function UnitXPMax() return G.xpMax end
-- gear: slot = { guid, durability, full, price of one point }, the same for items in the bags (G.bags[slot].gear)
G.gear = {}
function GetInventoryItemDurability(slot) local g = G.gear[slot] if g then return g[2], g[3] end end
ItemLocation = {
	CreateFromEquipmentSlot = function(_, slot) return G.gear[slot] end,
	CreateFromBagAndSlot = function(_, _, slot) return G.bags[slot].gear end,
}
local function Bill(g) return { repairCost = not G.noPrice and g[3] > g[2] and (g[3] - g[2]) * g[4] or nil } end
C_TooltipInfo = { GetInventoryItem = function(_, slot) return Bill(G.gear[slot]) end, GetBagItem = function(_, slot) return Bill(G.bags[slot].gear) end }
function IsShiftKeyDown() return G.shift or false end
function IsControlKeyDown() return G.ctrl or false end
function IsModifiedClick() return false end
function GetCursorInfo() end
function IsFishingLoot() return G.fishing or false end
G.loot = {}
function GetNumLootItems() return #G.loot end
function GetLootSlotLink(slot) return G.loot[slot] and G.Link(G.loot[slot][1]) end
function GetLootSlotInfo(slot) return 1, "x", G.loot[slot][2] end
ChatFrameUtil = { OpenChat = function(text) G.chat = text end }

-- items: id = { name, quality, vendor price, class, subclass, bind, auction price }
G.items = {
	[13466] = { "Sorrowmoss", 1, 200, 7, 9, 0, 30000 }, [13464] = { "Golden Sansam", 1, 150, 7, 9, 0, 9000 }, [12363] = { "Arcane Crystal", 2, 5000, 7, 7, 0, 260000 },
	[14047] = { "Runecloth", 1, 400, 7, 5, 0, 1500 }, [8170] = { "Rugged Leather", 1, 500, 7, 6, 0, 2500 }, [18945] = { "Dark Iron Residue", 0, 900, 15, 0, 0, 0 },
	[11736] = { "Libram of Resilience", 2, 0, 15, 0, 1, 0 }, [11815] = { "Hand of Justice", 3, 10000, 4, 0, 1, 0 }, [13446] = { "Major Healing Potion", 1, 250, 0, 1, 0, 12000 },
	[15000] = { "Green Belt of the Bear", 2, 6000, 4, 1, 2, 50000 }, [12811] = { "Righteous Orb", 3, 5000, 7, 12, 0, 400000 },
}
G.unloaded = {}
function G.Link(id) local i = G.items[id] return "|cffffffff|Hitem:" .. id .. "::::|h[" .. i[1] .. "]|h|r" end
local function ID(item) return tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) end
C_Item = {
	GetItemInfo = function(item)
		local id = ID(item) local i = G.items[id]
		if not i or G.unloaded[id] then return nil end
		return i[1], G.Link(id), i[2], 1, 1, "", "", 20, "", 134400, i[3], i[4], i[5], i[6]
	end,
	GetItemInfoInstant = function(id) local i = G.items[id] or {} return id, "", "", "", 134400, i[4], i[5] end,
	GetItemNameByID = function(id) return G.items[id] and G.items[id][1] end,
	GetItemQualityByID = function(id) return G.items[id] and G.items[id][2] end,
	GetItemIconByID = function(id) return "icon" .. id end,
	GetItemSpell = function() return "Use", 1 end,
	GetItemGUID = function(gear) return gear[1] end,
	GetItemIDForItemInfo = function(name) for id, i in pairs(G.items) do if i[1] == name then return id end end end,
	RequestLoadItemDataByID = Nop,
}
C_Spell = { GetSpellName = function(id) return ({ [2366] = "Herb Gathering", [2575] = "Mining", [8613] = "Skinning", [7620] = "Fishing", [13262] = "Disenchant", [11993] = "Herb Gathering" })[id] end }
TSM_API = {
	ToItemString = function(link) return "i:" .. ID(link) end,
	GetCustomPriceValue = function(_, item) local i = G.items[tonumber(item:match("%d+"))] return i and i[7] > 0 and i[7] or nil end,
	IsCustomPriceValid = function(text) return text ~= "nonsense" end,
}
G.bags = {}
C_Container = {
	GetContainerItemDurability = function(_, slot) local g = G.bags[slot] and G.bags[slot].gear if g then return g[2], g[3] end end,
	GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
	GetContainerItemInfo = function(_, slot) local i = G.bags[slot] return i and { itemID = i[1], stackCount = i[2], hasLoot = false } end,
}
-- turn-in items and what a Questie would know about them (G.questie = false: not installed)
for id, name in pairs({ [12840] = "Minion's Scourgestone", [12843] = "Corruptor's Scourgestone", [273050] = "Blackmaw Pouch", [235256] = "Severed Legashi Horn",
	[13357] = "Osseous Agitator", [254432] = "Carved Centaur Totem", [12844] = "Argent Dawn Valor Token", [13920] = "Healthy Dragon Scale" }) do G.items[id] = { name, 1, 0, 12, 0, 1, 0 } end
G.items[12938], G.items[18332] = { "Blood of Heroes", 1, 0, 12, 0, 0, 90000 }, { "Libram of Rapidity", 3, 0, 9, 0, 0, 0 }
G.items[273050][7], G.items[273050][3] = 20000, 100
G.quests = { -- id = { reputation, { item = count, in order }, more fields }
	[5402] = { { { 529, 25 } }, { { 12840, 20 } } }, [5404] = { { { 529, 25 } }, { { 12843, 1 } } },
	[5218] = { { { 529, 25 } }, { { 13357, 6 }, { 14047, 4 } } }, -- with a crafting material
	[6642] = { { { 59, 50 } }, { { 12363, 10 } } }, -- nothing but crafting materials
	[96246] = { { { 576, 200 } }, { { 273050, 10 } } },
	[86747] = { { { 576, 100 } }, {} }, -- the item is missing, added by hand
	[92811] = { { { 93, 750 }, { 92, -3750 } }, { { 254432, 5 } } }, [92812] = { { { 92, 750 }, { 93, -3750 } }, { { 254432, 5 } } },
	[9001] = { { { 529, 500 } }, { { 12843, 1 } }, specialFlags = 0 }, -- only once
	[9002] = { { { 529, 500 } }, { { 12843, 1 } }, requiredRaces = 2 }, -- other races
	[9003] = { { { 529, 500 } }, { { 12843, 1 } }, requiredMaxRep = { 529, 3000 } }, -- only at the beginning
	[9004] = { { { 81, 100 } }, { { 13920, 1 } }, requiredRaces = 2 }, -- nothing for this character
	[7483] = { { { 809, 200 } }, { { 18332, 1 }, { 12938, 2 } } }, -- hangs on a book
	[9142] = { { { 529, 20 } }, { { 12844, 1 } } }, -- the token itself
	[1] = { {}, { { 12840, 1 } } },
}
G.questie = true
function GetLibQuestieDB()
	if not G.questie then return nil, "none" end
	local list = {}
	for id in pairs(G.quests) do list[#list + 1] = id end
	table.sort(list)
	return {
		Quest = { GetAllIds = function() return list end, Get = function(id, field)
			local quest = G.quests[id]
			if field == "specialFlags" then return quest.specialFlags or 1 end
			if field == "reputationReward" then return quest[1] end
			if field == "objectives" then local items = {} for i, row in ipairs(quest[2]) do items[i] = { row[1] } end return #items > 0 and { nil, nil, items } or nil end
			return quest[field]
		end },
		Item = { Get = function(id, field) if id == 12844 and field == "questRewards" then return { 5402, 5404 } end end },
	}
end
G.loaded = {}
C_QuestLog = {
	RequestLoadQuestByID = function(id) G.loaded[id] = true end,
	GetQuestObjectives = function(id)
		if not G.loaded[id] or G.silent then return {} end
		local rows = {}
		for i, row in ipairs(G.quests[id][2]) do rows[i] = { text = G.items[row[1]][1] .. ": 0/" .. row[2], type = "item", numRequired = row[2], numFulfilled = 0 } end
		return rows
	end,
}
-- battlegrounds
G.honor, G.points, G.match = 1000, { 3, 500 }, nil -- match: nil = running, else the winner
C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 1792 and { quantity = G.honor } or nil end }
C_MajorFactions = {
	GetMajorFactionProgressionInfo = function(id) return id == 2800 and G.points and { renownLevel = G.points[1], renownReputationEarned = G.points[2] } or nil end,
	GetTotalReputationForRenownLevel = function(_, level) return level * 1000 end,
}
C_PvP = {
	IsMatchComplete = function() return G.match ~= nil end,
	GetScoreInfoByPlayerGuid = function() return { honorableKills = 17 } end,
}
function GetBattlefieldArenaFaction() return 1 end
G.factions = { [2800] = { "PvP Rank Points", 0 }, [529] = { "Argent Dawn", 5000 }, [576] = { "Timbermaw Hold", 100 }, [59] = { "Thorium Brotherhood", 0 }, [92] = { "Gelkis Clan Centaur", 500 }, [93] = { "Magram Clan Centaur", 100 } }
local STEPS = { { 0, 3000 }, { 3000, 9000 }, { 9000, 21000 }, { 21000, 42000 }, { 42000, 43000 } }
C_Reputation = {
	GetFactionDataByID = function(id)
		local f = G.factions[id]
		if not f then return nil end
		for i = #STEPS, 1, -1 do
			if f[2] >= STEPS[i][1] then return { factionID = id, name = f[1], reaction = i + 3, currentStanding = f[2], currentReactionThreshold = STEPS[i][1], nextReactionThreshold = STEPS[i][2] } end
		end
	end,
	GetNumFactions = function() return 0 end,
}
for i, name in pairs({ [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }) do _G["FACTION_STANDING_LABEL" .. i] = name end
function UnitRace() return "Human", "Human", 1 end
G.diplomat = 0
Constants = { LegacyConsts = { LEGACY_TREE_PROFESSIONS_ID = 1187, LEGACY_TREE_ADVENTURE_ID = 1188, LEGACY_TREE_PROGRESSION_ID = 1189 } }
C_Traits = {
	GetConfigIDByTreeID = function(tree) return tree end,
	GetTreeNodes = function(tree) return tree == 1188 and { 1, 2 } or {} end,
	GetNodeInfo = function(_, node) return { entryIDs = { node * 10 }, currentRank = node == 2 and G.diplomat or 3 } end,
	GetEntryInfo = function(_, entry) return { definitionID = entry * 10 } end,
	GetDefinitionInfo = function(definition) return { spellID = definition == 200 and 1225485 or 5 } end,
}
-- menus: build them at once, so that errors show
local function Root()
	local r = {}
	function r:CreateTitle() return Root() end
	function r:CreateButton(text, f) assert(text, "menu button without text") G.menu[text] = f return Root() end
	function r:CreateRadio(text, is, f) assert(text) is() G.menu[text] = f return Root() end
	function r:CreateCheckbox(text, is, f) assert(text) is() G.menu[text] = f return Root() end
	function r:CreateDivider() end
	function r:SetScrollMode() end
	return r
end
MenuUtil = { CreateContextMenu = function(owner, f) G.menu = {} f(owner, Root()) end }

---------------------------------------------------------------------------
-- Steering
---------------------------------------------------------------------------
function G.Event(event, ...)
	for frame in pairs(G.frames) do if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end end
end
function G.Wait(seconds)
	for _ = 1, seconds do
		G.now = G.now + 1
		for i = #G.timers, 1, -1 do if G.timers[i][1] <= G.now then table.remove(G.timers, i)[2]() end end
		if G.ticker then G.ticker() end
	end
end
function G.Load()
	local ns = {}
	G.frames, G.ticker, G.timers = {}, nil, {}
	for line in io.lines("FarmDiary.toc") do
		local file = line:match("^(%S+%.lua)%s*$")
		if file and not file:find("^Libs") then assert(loadfile((file:gsub("\\", "/"))))("FarmDiary", ns) end
	end
	LibStub = function(name)
		if name:find("DataBroker") then return { NewDataObject = function(_, _, object) G.broker = object return object end } end
		return { Register = function(_, _, _, db) G.icon = not db.hide end, Show = function() G.icon = true end, Hide = function() G.icon = false end }
	end
	G.Event("ADDON_LOADED", "FarmDiary")
	G.Event("PLAYER_LOGIN")
	G.Event("PLAYER_ENTERING_WORLD")
	return ns
end
function G.Loot(id, count, spell)
	if spell then G.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "x", spell) end
	G.loot = { { id, count or 1 } }
	G.Event("LOOT_READY") G.Event("LOOT_OPENED")
	G.Event("LOOT_SLOT_CLEARED", 1)
	G.Event("CHAT_MSG_LOOT", (count or 1) > 1 and ("You receive loot: %sx%d."):format(G.Link(id), count) or ("You receive loot: %s."):format(G.Link(id)))
end
function G.Go(map, name) G.instance = nil G.zone = { map = map, name = name } G.Event("ZONE_CHANGED_NEW_AREA") end
function G.Battle(id, name) G.match = nil G.instance = { id = id, name = name, type = "pvp" } G.Event("PLAYER_ENTERING_WORLD") end
function G.MatchEnd(winner) G.match = winner G.Event("PVP_MATCH_COMPLETE", winner, 600) end
function G.Enter(id, name) G.instance = { id = id, name = name } G.Event("PLAYER_ENTERING_WORLD") end
return G
