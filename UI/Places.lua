-- Farm Diary: tab "Places" - zones and instances side by side
local _, ns = ...
local L, W, UI = ns.L, ns.W, ns.UI
local S = ns.Store

local sort, down, chosen, onlyRuns = "rate", true, nil, false
local faction = false -- of the reputation shown, false: whichever gained most
local period, char, kind, factions, list, repList, side = nil, nil, nil, nil, nil, nil, {}

UI.AddTab("TAB_PLACES", function(page)
	period = UI.PeriodDropdown(page, 130)
	period:SetPoint("TOPLEFT", 0, 0)
	char = UI.CharDropdown(page, 170)
	char:SetPoint("LEFT", period, "RIGHT", 6, 0)
	kind = W.Dropdown(page, 130, UI.KindOptions,
		function() return onlyRuns end, function(value) onlyRuns = value UI.Refresh() end)
	kind:SetPoint("LEFT", char, "RIGHT", 6, 0)
	factions = W.Dropdown(page, 190, function() return UI.FactionOptions(L.ALL_FACTIONS) end, function() return faction end, function(value)
		faction = value
		sort, down = value and "repRate" or "rate", true
		UI.Refresh()
	end)
	factions:SetPoint("LEFT", kind, "RIGHT", 6, 0)

	-- (gold per hour says nothing about a battleground)
	local function Gold(row, rate) return row.kind == "battle" and "|cff777777-|r" or ns.MoneyShort(rate) end
	local function Columns(name, rate, best, count, time, net)
		return {
			{ name, "LEFT", function(row) return row.name end, L.PLACE, "name" },
			{ rate, "RIGHT", function(row) return Gold(row, row.rate) end, L.GOLD_HOUR, "rate" },
			{ best, "RIGHT", function(row) return Gold(row, row.best) end, L.BEST, "best" },
			{ count, "RIGHT", function(row) return row.count end, L.VISITS, "count" },
			{ time, "RIGHT", function(row) return ns.Duration(row.time) end, L.TIME, "time" },
			{ net, "RIGHT", function(row) return ns.MoneyShort(row.net) end, L.EARNED, "net" },
		}
	end
	local options = {
		head = true, empty = L.HISTORY_EMPTY,
		sort = function() return sort end,
		onSort = function(key)
			if sort == key then down = not down else sort, down = key, key ~= "name" end
			UI.Refresh()
		end,
		state = function(row) return row.key == chosen and "selected" end,
		onClick = function(row, mouse, frame)
			chosen = row.key
			UI.Refresh()
			if mouse == "RightButton" then
				W.Menu(frame, function(root)
					root:CreateTitle(row.name)
					root:CreateButton(L.SHOW_ENTRIES, function() UI.ShowPlace(row.key) end)
					root:CreateButton(L.IGNORE_PLACE, function() ns.IgnorePlace((row.key:match("^(.-)#") or row.key)) end)
				end)
			end
		end,
		onEnter = function(row, frame) UI.RepTooltip(frame, row.name, row.reps, row.time) end,
	}
	list = W.List(page, 558, 500, Columns(170, 78, 72, 52, 72, 92), options)
	list:SetPoint("TOPLEFT", 0, -30)
	-- the same with a column for reputation, shown if there is any
	local columns = Columns(144, 70, 66, 56, 62, 72)
	table.insert(columns, 3, { 68, "RIGHT", function(row)
		return row.faction and "|cff9db8ff" .. ns.Group(ns.Round(row.repRate)) .. "|r" or ""
	end, L.REP_HOUR, "repRate" })
	repList = W.List(page, 558, 500, columns, options)
	repList:SetPoint("TOPLEFT", 0, -30)

	local panel = W.Panel(page, 306, 500)
	panel:SetPoint("TOPRIGHT", 0, -30)
	side.empty = W.Text(panel, "GameFontDisable", "CENTER")
	side.empty:SetPoint("CENTER")
	side.empty:SetWidth(240)
	side.empty:SetWordWrap(true)
	side.empty:SetText(L.CHOOSE_PLACE)
	side.body = CreateFrame("Frame", nil, panel)
	side.body:SetAllPoints()
	side.name = W.Text(side.body, "GameFontNormal")
	side.name:SetPoint("TOPLEFT", 10, -10)
	side.name:SetPoint("RIGHT", -10, 0)
	side.text = W.Text(side.body)
	side.text:SetPoint("TOPLEFT", 10, -30)
	side.text:SetPoint("RIGHT", -10, 0)
	local function Title(text, y)
		local title = W.Text(side.body, "GameFontDisableSmall")
		title:SetPoint("TOPLEFT", 10, y)
		title:SetText(text)
		return title
	end
	side.trendTitle = Title(L.TREND, -52)
	side.trend = W.Chart(side.body, 286, 120)
	side.trend:SetPoint("TOPLEFT", 10, -66)
	side.daytimeTitle = Title(L.BY_DAYTIME, -194)
	side.daytime = W.Chart(side.body, 286, 110)
	side.daytime:SetPoint("TOPLEFT", 10, -208)
	Title(L.TOP_ITEMS, -326)
	side.items = W.List(side.body, 286, 124, {
		{ 200, "LEFT", function(item) return item.count .. "x " .. ns.ItemText(item.id) end },
		{ 68, "RIGHT", function(item) return ns.MoneyShort(item.value) end },
	}, {
		icon = function(item) return ns.ItemIcon(item.id) end, empty = L.NO_ITEMS,
		onEnter = function(item, row)
			GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(item.id)
			GameTooltip:Show()
		end,
	})
	side.items:SetPoint("TOPLEFT", 10, -340)
	W.Button(side.body, L.SHOW_ENTRIES, 286, 22, function() if chosen then UI.ShowPlace(chosen) end end):SetPoint("BOTTOMLEFT", 10, 8)
end, function()
	period:Refresh()
	char:Refresh()
	kind:Refresh()
	factions:Refresh()
	local entries = UI.Entries(true)
	if onlyRuns then
		local fitting = {}
		for _, e in ipairs(entries) do if e.kind == onlyRuns then fitting[#fitting + 1] = e end end
		entries = fitting
	end
	local rows, withRep = S.Places(entries, faction or nil), false
	if faction then
		local fitting = {}
		for _, row in ipairs(rows) do if row.faction then fitting[#fitting + 1] = row end end
		rows = fitting
	end
	for _, row in ipairs(rows) do if row.faction then withRep = true end end
	if sort == "repRate" and not withRep then sort, down = "rate", true end
	table.sort(rows, function(a, b)
		local x, y = a[sort], b[sort]
		if x == y then return a.key < b.key end
		if down then return x > y end
		return x < y
	end)
	list:SetShown(not withRep)
	repList:SetShown(withRep)
	;(withRep and repList or list):Set(rows, true)

	local place
	for _, row in ipairs(rows) do if row.key == chosen then place = row end end
	side.empty:SetShown(place == nil)
	side.body:SetShown(place ~= nil)
	if not place then return end
	side.name:SetText(place.name)
	local battles = place.kind == "battle" and S.Battles(place.entries)
	side.text:SetText(battles and UI.BattleText(battles) or L.PLACE_TEXT:format(place.count, ns.MoneyShort(place.rate), ns.Ago(place.last)))
	local honor = battles and not faction
	-- with a faction chosen the charts are about its reputation, those of a battleground about honor
	local function Value(e)
		if faction then return S.Rep(e)[faction] or 0 end
		return honor and e.honor or S.Net(e)
	end
	local function Show(rate) return (faction or honor) and ns.Group(ns.Round(rate)) or ns.MoneyShort(rate) end
	side.trendTitle:SetText(faction and L.TREND_REP or (honor and L.TREND_HONOR or L.TREND))
	side.daytimeTitle:SetText(faction and L.BY_DAYTIME_REP or (honor and L.BY_DAYTIME_HONOR or L.BY_DAYTIME))

	-- the latest 25 visits, oldest on the left
	local bars = {}
	for index = math.min(#place.entries, 25), 1, -1 do
		local e = place.entries[index]
		if S.Time(e) >= 60 then
			local rate = Value(e) * 3600 / S.Time(e)
			bars[#bars + 1] = { rate, date(L.DATE_DAY, e.start), function(tip)
				tip:SetText(UI.Date(e.start), 1, 1, 1)
				tip:AddLine(Show(rate) .. "/" .. L.HOUR, 1, 1, 1)
				tip:AddLine((battles and UI.Result(e) or ns.Money(S.Net(e))) .. ", " .. ns.Duration(S.Time(e)), 0.7, 0.7, 0.7)
			end }
		end
	end
	side.trend:Set(bars, faction and place.repRate or (honor and battles.honor * 3600 / math.max(battles.time, 60) or place.rate))
	local blocks = {}
	for index, block in ipairs(S.Daytime(place.entries, Value)) do
		local from = (index - 1) * 3
		blocks[index] = { block.rate, ("%02d"):format(from), function(tip)
			tip:SetText(("%02d:00 - %02d:59"):format(from, from + 2), 1, 1, 1)
			tip:AddLine(block.count > 0 and L.PLACE_TEXT_SHORT:format(block.count, Show(block.rate)) or L.NO_DATA, 1, 1, 1)
		end }
	end
	side.daytime:Set(blocks)

	local byID, items = {}, {}
	for _, e in ipairs(place.entries) do
		for _, item in ipairs(S.Items(e)) do
			local row = byID[item.id]
			if not row then
				row = { id = item.id, count = 0, value = 0 }
				byID[item.id], items[#items + 1] = row, row
			end
			row.count, row.value = row.count + item.count, row.value + item.value
		end
	end
	table.sort(items, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.id < b.id end)
	side.items:Set(items)
end)
