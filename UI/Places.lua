-- Farm Diary: tab "Places" - zones and instances side by side
local _, ns = ...
local L, W, UI = ns.L, ns.W, ns.UI
local S = ns.Store

local sort, down, chosen, onlyRuns = "rate", true, nil, false
local period, char, kind, list, side = nil, nil, nil, nil, {}

UI.AddTab("TAB_PLACES", function(page)
	period = UI.PeriodDropdown(page, 130)
	period:SetPoint("TOPLEFT", 0, 0)
	char = UI.CharDropdown(page, 170)
	char:SetPoint("LEFT", period, "RIGHT", 6, 0)
	kind = W.Dropdown(page, 130, function() return { { false, L.ALL_KINDS }, { "zone", L.ZONES }, { "run", L.RUNS } } end,
		function() return onlyRuns end, function(value) onlyRuns = value UI.Refresh() end)
	kind:SetPoint("LEFT", char, "RIGHT", 6, 0)

	list = W.List(page, 558, 500, {
		{ 170, "LEFT", function(row) return row.name end, L.PLACE, "name" },
		{ 78, "RIGHT", function(row) return ns.MoneyShort(row.rate) end, L.GOLD_HOUR, "rate" },
		{ 72, "RIGHT", function(row) return ns.MoneyShort(row.best) end, L.BEST, "best" },
		{ 52, "RIGHT", function(row) return row.count end, L.VISITS, "count" },
		{ 72, "RIGHT", function(row) return ns.Duration(row.time) end, L.TIME, "time" },
		{ 92, "RIGHT", function(row) return ns.MoneyShort(row.net) end, L.EARNED, "net" },
	}, {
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
	})
	list:SetPoint("TOPLEFT", 0, -30)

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
	end
	Title(L.TREND, -52)
	side.trend = W.Chart(side.body, 286, 120)
	side.trend:SetPoint("TOPLEFT", 10, -66)
	Title(L.BY_DAYTIME, -194)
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
	local entries = UI.Entries(true)
	if onlyRuns then
		local fitting = {}
		for _, e in ipairs(entries) do if e.kind == onlyRuns then fitting[#fitting + 1] = e end end
		entries = fitting
	end
	local rows = S.Places(entries)
	table.sort(rows, function(a, b)
		local x, y = a[sort], b[sort]
		if x == y then return a.key < b.key end
		if down then return x > y end
		return x < y
	end)
	list:Set(rows, true)

	local place
	for _, row in ipairs(rows) do if row.key == chosen then place = row end end
	side.empty:SetShown(place == nil)
	side.body:SetShown(place ~= nil)
	if not place then return end
	side.name:SetText(place.name)
	side.text:SetText(L.PLACE_TEXT:format(place.count, ns.MoneyShort(place.rate), ns.Ago(place.last)))

	-- the latest 25 visits, oldest on the left
	local bars = {}
	for index = math.min(#place.entries, 25), 1, -1 do
		local e = place.entries[index]
		if S.Time(e) >= 60 then
			bars[#bars + 1] = { S.Rate(e), date(L.DATE_DAY, e.start), function(tip)
				tip:SetText(UI.Date(e.start), 1, 1, 1)
				tip:AddLine(ns.MoneyShort(S.Rate(e)) .. "/" .. L.HOUR, 1, 1, 1)
				tip:AddLine(ns.Money(S.Net(e)) .. ", " .. ns.Duration(S.Time(e)), 0.7, 0.7, 0.7)
			end }
		end
	end
	side.trend:Set(bars, place.rate)
	local blocks = {}
	for index, block in ipairs(S.Daytime(place.entries)) do
		local from = (index - 1) * 3
		blocks[index] = { block.rate, ("%02d"):format(from), function(tip)
			tip:SetText(("%02d:00 - %02d:59"):format(from, from + 2), 1, 1, 1)
			tip:AddLine(block.count > 0 and L.PLACE_TEXT_SHORT:format(block.count, ns.MoneyShort(block.rate)) or L.NO_DATA, 1, 1, 1)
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
