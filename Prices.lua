-- Farm Diary: what an item is worth
local _, ns = ...
local P = {}
ns.Prices = P

local TTL = 60 -- seconds a market price is kept
local cache = {}

P.SOURCES = { "auto", "tsm", "auctionator", "vendor" }

function P.HasTSM() return TSM_API ~= nil and TSM_API.GetCustomPriceValue ~= nil end
function P.HasAuctionator()
	return Auctionator ~= nil and Auctionator.API ~= nil and Auctionator.API.v1 ~= nil
		and Auctionator.API.v1.GetAuctionPriceByItemID ~= nil
end

local function FromTSM(id, link)
	if not P.HasTSM() then return nil end
	local source = ns.db.settings.tsmSource
	local item = link and ns.Call(TSM_API.ToItemString, link)
	local value = item and ns.Call(TSM_API.GetCustomPriceValue, source, item)
	-- (gear "of the Bear" often has no price of its own: use the plain item)
	return value or ns.Call(TSM_API.GetCustomPriceValue, source, "i:" .. id)
end

local function FromAuctionator(id)
	if not P.HasAuctionator() then return nil end
	return ns.Call(Auctionator.API.v1.GetAuctionPriceByItemID, ns.ADDON_TITLE, id)
end

-- Auction price without the auction house cut taken off, nil if unknown
function P.Market(id, link)
	local key, now = link or id, GetTime()
	local hit = cache[key]
	if hit and now < hit[2] then return hit[1] end
	local source, value = ns.db.settings.source, nil
	if source == "tsm" or source == "auto" then value = FromTSM(id, link) end
	if not value and (source == "auctionator" or source == "auto") then value = FromAuctionator(id) end
	if type(value) ~= "number" or value <= 0 then value = nil end
	cache[key] = { value, now + TTL }
	return value
end

function P.Wipe() wipe(cache) end

-- Returns the value of one piece and its vendor price in copper, or nil while the game has not
-- loaded the item yet.
function P.Get(id, link)
	local db = ns.db
	local name, _, quality, _, _, _, _, _, _, _, sell, class, _, bind = C_Item.GetItemInfo(link or id)
	if not name then return nil end
	sell = ns.Plain(sell) or 0
	if db.ignoredItems[id] then return 0, 0 end
	if db.prices[id] then return db.prices[id], sell end
	local settings = db.settings
	local mode = settings.quality[quality] or "market"
	if quality == 2 and (class == 2 or class == 4) then mode = settings.greenGear end
	-- bound on pickup, quest items: no auction house for them
	if mode == "vendor" or bind == 1 or bind == 4 or class == 12 then return sell, sell end
	local market = P.Market(id, link)
	if not market then return sell, sell end
	if settings.ahCut then market = market * 0.95 end
	return math.max(ns.Round(market), sell), sell
end

-- What it costs to replace a used item. Merchants sell for about four times what they pay.
function P.Cost(id)
	local _, _, _, _, _, _, _, _, _, _, sell, _, _, bind = C_Item.GetItemInfo(id)
	if ns.db.prices[id] then return ns.db.prices[id] end
	local market = bind ~= 1 and P.Market(id)
	return market or (ns.Plain(sell) or 0) * 4
end

---------------------------------------------------------------------------
-- Kind of an item, for the breakdown
---------------------------------------------------------------------------

P.CATS = { "herb", "ore", "leather", "cloth", "fish", "gear", "recipe", "goods", "other" }

local TRADE = { [5] = "cloth", [6] = "leather", [7] = "ore", [9] = "herb" }

-- `gathered`: how it was obtained ("herb", "ore", "leather", "fish") if known
function P.Category(id, gathered)
	if gathered then return gathered end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
	if class == 7 then return TRADE[sub] or "goods" end
	if class == 2 or class == 4 then return "gear" end
	if class == 9 then return "recipe" end
	if class == 3 or class == 5 then return "goods" end
	return "other"
end
