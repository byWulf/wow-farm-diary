-- Farm Diary: small helpers used everywhere
local ADDON, ns = ...
local L = ns.L

local floor, abs = math.floor, math.abs

function ns.Print(text) print("|cff5fd38dFarm Diary|r " .. tostring(text)) end

-- WoW Forever hands some values to addons as "secrets" (mostly in instances). They must never
-- be compared or indexed, so everything that comes from the game passes through here.
function ns.Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end
local Plain = ns.Plain

function ns.IsSecret(value) return issecretvalue ~= nil and issecretvalue(value) or false end

function ns.Call(func, ...)
	if not func then return nil end
	local ok, value = pcall(func, ...)
	if ok then return Plain(value) end
end

function ns.Round(x) return floor(x + 0.5) end

-- Fills missing keys of `target` with those of `defaults` (recursive)
function ns.Fill(target, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then target[key] = {} end
			ns.Fill(target[key], value)
		elseif target[key] == nil then
			target[key] = value
		end
	end
	return target
end

---------------------------------------------------------------------------
-- Turning the game's own chat formats ("You receive loot: %sx%d.") into patterns, so that
-- parsing works in every client language. Returns a function(text) -> captures in the order
-- of the format's arguments.
---------------------------------------------------------------------------

function ns.Matcher(fmt)
	if type(fmt) ~= "string" or fmt == "" then return function() end end
	local order, count = {}, 0
	local pattern = fmt:gsub("%%(%d*)%$?([sd])", function(position, kind)
		count = count + 1
		order[count] = tonumber(position) or count
		return kind == "d" and "\1" or "\2"
	end)
	pattern = pattern:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	-- (a lone %s is greedy; before a number it must stop as early as possible)
	pattern = "^" .. pattern:gsub("\1", "(%%d+)"):gsub("\2", "(.-)") .. "$"
	return function(text)
		local found = { text:match(pattern) }
		if #found == 0 then return nil end
		local sorted = {}
		for index, value in ipairs(found) do sorted[order[index] or index] = value end
		return unpack(sorted, 1, count)
	end
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

local function Coin(kind) return "|TInterface\\MoneyFrame\\UI-" .. kind .. "Icon:0:0:1:0|t" end
local GOLD, SILVER, COPPER = Coin("Gold"), Coin("Silver"), Coin("Copper")

local function Group(n)
	local text = tostring(n)
	while true do
		local new, count = text:gsub("^(%d+)(%d%d%d)", "%1" .. L.THOUSANDS .. "%2")
		text = new
		if count == 0 then return text end
	end
end
ns.Group = Group

-- 12g 45s 6c. From 100g on only gold.
function ns.Money(copper)
	copper = ns.Round(copper or 0)
	local sign = copper < 0 and "-" or ""
	copper = abs(copper)
	local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = "|cffffd700" .. Group(g) .. "|r" .. GOLD end
	if s > 0 and g < 100 then parts[#parts + 1] = "|cffc7c7cf" .. s .. "|r" .. SILVER end
	if (c > 0 and g == 0) or #parts == 0 then parts[#parts + 1] = "|cffeda55f" .. c .. "|r" .. COPPER end
	return (sign ~= "" and "|cffff6b6b-|r" or "") .. table.concat(parts, " ")
end

-- One number only, for tables and the small bar: 12.4 gold, 45 silver, 6 copper
function ns.MoneyShort(copper)
	copper = ns.Round(copper or 0)
	local sign = copper < 0 and "|cffff6b6b-|r" or ""
	copper = abs(copper)
	if copper >= 1000000 then return sign .. "|cffffd700" .. Group(ns.Round(copper / 10000)) .. "|r" .. GOLD end
	if copper >= 10000 then
		local text = ("%.1f"):format(copper / 10000):gsub("%.", L.DECIMAL)
		return sign .. "|cffffd700" .. text .. "|r" .. GOLD
	end
	if copper >= 100 then return sign .. "|cffc7c7cf" .. floor(copper / 100) .. "|r" .. SILVER end
	return sign .. "|cffeda55f" .. copper .. "|r" .. COPPER
end

-- Without colors and icons, for chat and export
function ns.MoneyPlain(copper)
	copper = ns.Round(copper or 0)
	local sign = copper < 0 and "-" or ""
	copper = abs(copper)
	local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
	if g > 0 then return ("%s%d%s %d%s"):format(sign, g, L.GOLD_SHORT, s, L.SILVER_SHORT) end
	if s > 0 then return ("%s%d%s %d%s"):format(sign, s, L.SILVER_SHORT, c, L.COPPER_SHORT) end
	return sign .. c .. L.COPPER_SHORT
end

-- Exact, in the form ParseMoney reads
function ns.MoneyInput(copper)
	return ("%dg %ds %dc"):format(floor(copper / 10000), floor(copper / 100) % 100, copper % 100)
end

-- "12g 50s", "12,5" (gold) or "80s" -> copper
function ns.ParseMoney(text)
	text = (text or ""):lower():gsub("%s+", "")
	if text == "" then return nil end
	local plain = text:gsub(",", ".")
	if tonumber(plain) then return ns.Round(tonumber(plain) * 10000) end
	local total, rest = 0, text
	for number, unit in text:gmatch("(%d+)(%a)") do
		local factor = unit == "g" and 10000 or (unit == "s" and 100) or ((unit == "c" or unit == "k") and 1)
		if not factor then return nil end
		total = total + tonumber(number) * factor
		rest = rest:gsub(number .. unit, "", 1)
	end
	if rest ~= "" then return nil end
	return total
end

-- "+470", "+1.25" stays "+1"
function ns.Gain(amount)
	amount = ns.Round(amount)
	return (amount < 0 and "-" or "+") .. Group(abs(amount))
end
function ns.RepText(amount) return "|cff9db8ff" .. ns.Gain(amount) .. "|r" end

function ns.Duration(seconds)
	seconds = floor(seconds or 0)
	if seconds < 60 then return seconds .. L.SEC end
	local minutes = floor(seconds / 60)
	if minutes < 60 then return minutes .. L.MIN end
	if minutes < 6000 then return ("%d%s %02d%s"):format(floor(minutes / 60), L.HOUR, minutes % 60, L.MIN) end
	return Group(floor(minutes / 60)) .. L.HOUR
end

function ns.Clock(seconds)
	seconds = floor(seconds or 0)
	if seconds >= 3600 then
		return ("%d:%02d:%02d"):format(floor(seconds / 3600), floor(seconds / 60) % 60, seconds % 60)
	end
	return ("%d:%02d"):format(floor(seconds / 60), seconds % 60)
end

function ns.DayStart(t)
	local d = date("*t", t)
	return time({ year = d.year, month = d.month, day = d.day, hour = 0 })
end

-- "today", "yesterday", "3 days ago"
function ns.Ago(t)
	-- (noon, so that daylight saving cannot shift the day)
	local days = ns.Round((ns.DayStart(time()) - ns.DayStart(t)) / 86400)
	if days <= 0 then return L.TODAY end
	if days == 1 then return L.YESTERDAY end
	return L.DAYS_AGO:format(days)
end

function ns.Percent(part, whole)
	if not whole or whole == 0 then return 0 end
	return part / whole * 100
end

-- "+12%" in green, "-8%" in red, against an average
function ns.Delta(value, average)
	if not average or average <= 0 then return "" end
	local percent = ns.Round((value / average - 1) * 100)
	if percent > 999 then percent = 999 end
	if percent == 0 then return "|cffaaaaaa±0%|r" end
	return (percent > 0 and "|cff5fd38d+%d%%|r" or "|cffff6b6b%d%%|r"):format(percent)
end

function ns.ItemName(id)
	local name = C_Item and ns.Call(C_Item.GetItemNameByID, id)
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return nil
	end
	return name
end

function ns.ItemText(id)
	local name = ns.ItemName(id) or (L.ITEM .. " " .. id)
	local quality = ns.Call(C_Item.GetItemQualityByID, id)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	return color and color.hex and (color.hex .. name .. "|r") or name
end

function ns.ItemIcon(id)
	return ns.Call(C_Item.GetItemIconByID, id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.CharText(key)
	local char = ns.db.chars[key]
	local color = char and char.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.class]
	if color and color.colorStr then return "|c" .. color.colorStr .. key .. "|r" end
	return key or "?"
end
