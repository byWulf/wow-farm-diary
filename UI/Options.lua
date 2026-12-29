-- Farm Diary: tab "Settings"
local _, ns = ...
local L, W, UI = ns.L, ns.W, ns.UI
local S, P = ns.Store, ns.Prices

local controls, ownList, placeList, status, questie, tsm = {}, nil, nil, nil, nil, nil

-- How entries are valued changed: calculate everything again
local function Recount()
	P.Wipe()
	ns.Capture.Revalue()
	S.Changed()
	ns.Bar.Update()
end

UI.AddTab("TAB_SETTINGS", function(page)
	local settings = ns.db.settings
	local columnWidth = 280
	local x, y = 0, 0
	local function Column(index) x, y = (index - 1) * 296, 0 end
	local function Head(text)
		if y < 0 then y = y - 8 end
		local title = W.Text(page, "GameFontNormal")
		title:SetPoint("TOPLEFT", x, y)
		title:SetText(text)
		y = y - 20
	end
	local function Add(control) controls[#controls + 1] = control return control end
	local function Line(text, control, tip)
		local label = W.Text(page)
		label:SetPoint("TOPLEFT", x, y - 5)
		label:SetWidth(columnWidth - control:GetWidth() - 6)
		label:SetText(text)
		control:SetPoint("TOPLEFT", x + columnWidth - control:GetWidth(), y)
		if tip then
			local area = CreateFrame("Frame", nil, page)
			area:SetAllPoints(label)
			area:EnableMouse(true)
			W.Tooltip(area, text, tip)
		end
		y = y - 25
		return Add(control)
	end
	local function Check(text, key, after, tip)
		local check = Add(W.Check(page, text, function() return settings[key] end, function(value)
			settings[key] = value
			if after then after() end
		end, tip))
		check:SetPoint("TOPLEFT", x, y)
		y = y - 21
	end
	local function Choice(text, options, get, set, tip) Line(text, W.Dropdown(page, 122, options, get, set), tip) end
	local function Steps(text, key, steps, format, tip, after)
		Line(text, W.Stepper(page, 122, steps, format, function() return settings[key] end, function(value)
			settings[key] = value
			if after then after() end
		end), tip)
	end
	local function Minutes(value) return L.MINUTES:format(value) end

	Column(1)
	Head(L.SET_VALUE)
	Choice(L.SET_SOURCE, function()
		local options = {}
		for index, source in ipairs(P.SOURCES) do options[index] = { source, L["SOURCE_" .. source:upper()] } end
		return options
	end, function() return settings.source end, function(value) settings.source = value Recount() end, L.SET_SOURCE_TIP)
	tsm = W.Edit(page, 122)
	tsm:SetScript("OnEditFocusLost", function(self)
		local text = strtrim(self:GetText())
		if text == settings.tsmSource then return end
		if text == "" then text = "dbmarket" end
		if P.HasTSM() and not ns.Call(TSM_API.IsCustomPriceValid, text) then
			ns.Print(L.BAD_TSM:format(text))
		else
			settings.tsmSource = text
			Recount()
		end
		self:SetText(settings.tsmSource)
	end)
	function tsm:Refresh() if not self:HasFocus() then self:SetText(settings.tsmSource) end end
	Line(L.SET_TSM, tsm, L.SET_TSM_TIP)
	local function Modes() return { { "market", L.MODE_MARKET }, { "vendor", L.MODE_VENDOR } } end
	for quality = 0, 4 do
		local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
		local name = _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality)
		Choice(color and color.hex and color.hex .. name .. "|r" or name, Modes, function() return settings.quality[quality] end,
			function(value) settings.quality[quality] = value Recount() end)
	end
	Choice(L.SET_GREEN, Modes, function() return settings.greenGear end, function(value) settings.greenGear = value Recount() end, L.SET_GREEN_TIP)
	Check(L.SET_CUT, "ahCut", Recount, L.SET_CUT_TIP)
	Check(L.SET_QUESTS, "countQuests", Recount, L.SET_QUESTS_TIP)
	Check(L.SET_COSTS, "deductCosts", Recount, L.SET_COSTS_TIP)
	status = W.Text(page, "GameFontDisableSmall")
	status:SetPoint("TOPLEFT", x, y - 4)
	status:SetWidth(columnWidth)
	status:SetWordWrap(true)
	y = y - 40
	local hint = W.Text(page, "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", x, y - 4)
	hint:SetWidth(columnWidth)
	hint:SetWordWrap(true)
	hint:SetText(L.SET_VALUE_HINT)

	Column(2)
	Head(L.SET_TRACK)
	Choice(L.SET_TIME, function() return { { "active", L.TIME_ACTIVE }, { "total", L.TIME_TOTAL } } end,
		function() return settings.timeBase end, function(value) settings.timeBase = value Recount() end, L.SET_TIME_TIP)
	Steps(L.SET_ZONE_GRACE, "zoneGrace", { 0, 1, 2, 3, 5, 10, 15, 30 }, Minutes, L.SET_ZONE_GRACE_TIP)
	Steps(L.SET_RUN_GRACE, "runGrace", { 5, 10, 15, 20, 30, 45, 60 }, Minutes, L.SET_RUN_GRACE_TIP)
	Steps(L.SET_MIN_TIME, "minTime", { 0, 60, 120, 180, 300, 600 }, function(value) return value == 0 and L.OFF or Minutes(value / 60) end, L.SET_MIN_TIP)
	local function Gold(value) return value == 0 and L.OFF or ns.MoneyShort(value * 10000) end
	Steps(L.SET_MIN_VALUE, "minValue", { 0, 0.1, 0.5, 1, 2, 5, 10 }, Gold, L.SET_MIN_TIP)
	Steps(L.SET_KEEP, "keepItems", { 500, 1000, 2000, 5000, 0 }, function(value) return value == 0 and L.ALL or ns.Group(value) end, L.SET_KEEP_TIP, S.StripOld)
	Check(L.SET_TRAVEL, "travel", nil, L.SET_TRAVEL_TIP)

	Head(L.REP)
	Check(L.SET_REP, "repItems", Recount, L.SET_REP_TIP)
	questie = W.Text(page, "GameFontDisableSmall")
	questie:SetPoint("TOPLEFT", x, y - 2)
	questie:SetWidth(columnWidth)
	questie:SetWordWrap(true)
	y = y - 30

	Head(L.SET_SHOW)
	Check(L.SET_BAR, "bar", function() ns.Bar.Update() end)
	local minimap = Add(W.Check(page, L.SET_MINIMAP, function() return not ns.db.minimap.hide end, function(value) ns.Bar.ShowMinimap(value) end))
	minimap:SetPoint("TOPLEFT", x, y)
	y = y - 21
	Steps(L.SET_SCALE, "barScale", { 70, 80, 90, 100, 110, 125, 150 }, function(value) return value .. "%" end, nil, function()
		if FarmDiaryBar then ns.Bar.Place() end
	end)
	Check(L.SET_CHAT, "chat")
	Check(L.SET_RECORDS, "records")
	Check(L.SET_LIMIT, "limitWarning", nil, L.SET_LIMIT_TIP)
	Check(L.SET_SOUND, "sound")
	Steps(L.SET_DROP, "dropAlert", { 0, 0.5, 1, 2, 5, 10, 25, 50, 100 }, Gold, L.SET_DROP_TIP)

	Column(3)
	Head(L.OWN_PRICES)
	local add = W.Edit(page, 190, nil, L.OWN_PRICES_ADD)
	add:SetPoint("TOPLEFT", x, y)
	-- (shift-clicking or dropping an item fills it in)
	add:SetScript("OnReceiveDrag", function(self)
		local kind, id = GetCursorInfo()
		if kind == "item" then
			ClearCursor()
			self:SetText(tostring(id))
		end
	end)
	add:HookScript("OnMouseDown", function(self) self:GetScript("OnReceiveDrag")(self) end)
	local function Submit()
		local id = tonumber(add:GetText():match("item:(%d+)") or add:GetText():match("^%s*(%d+)%s*$"))
		if not id then id = ns.Call(C_Item.GetItemIDForItemInfo, add:GetText()) end
		if not id then return ns.Print(L.OWN_PRICES_WHAT) end
		add:SetText("")
		add:ClearFocus()
		ns.AskPrice(id)
	end
	add:SetScript("OnEnterPressed", Submit)
	W.Button(page, ADD, 84, 22, Submit):SetPoint("LEFT", add, "RIGHT", 6, 0)
	y = y - 28
	ownList = W.List(page, columnWidth, 210, {
		{ 180, "LEFT", function(row) return ns.ItemText(row.id) end },
		{ 80, "RIGHT", function(row) return row.price and ns.MoneyShort(row.price) or "|cff777777" .. L.IGNORED .. "|r" end },
	}, {
		icon = function(row) return ns.ItemIcon(row.id) end, empty = L.OWN_PRICES_EMPTY,
		onClick = function(row, mouse)
			if mouse == "RightButton" then
				ns.db.prices[row.id] = nil
				ns.IgnoreItem(row.id, false)
			else
				ns.AskPrice(row.id)
			end
		end,
		onEnter = function(row, frame)
			GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(row.id)
			GameTooltip:AddLine(L.OWN_PRICES_HELP, 0.5, 0.75, 0.6)
			GameTooltip:Show()
		end,
	})
	ownList:SetPoint("TOPLEFT", x, y)
	y = y - 212
	Head(L.IGNORED_PLACES)
	placeList = W.List(page, columnWidth, 150, { { 260, "LEFT", function(row) return row.name end } }, {
		empty = L.IGNORED_PLACES_EMPTY,
		onClick = function(row)
			ns.db.ignoredPlaces[row.key] = nil
			ns.Tracker.Update()
			UI.Refresh()
		end,
		onEnter = function(row, frame)
			GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
			GameTooltip:SetText(row.name, 1, 1, 1)
			GameTooltip:AddLine(L.IGNORED_PLACES_HELP, 0.5, 0.75, 0.6)
			GameTooltip:Show()
		end,
	})
	placeList:SetPoint("TOPLEFT", x, y)
	y = y - 160
	W.Button(page, L.DELETE_ALL, columnWidth, 22, function()
		W.Ask(L.DELETE_ALL_ASK, "", function(text)
			if text:lower() ~= L.DELETE_ALL_WORD:lower() then return end
			wipe(ns.db.entries)
			S.Changed()
		end, L.DELETE_ALL_HINT:format(L.DELETE_ALL_WORD))
	end):SetPoint("TOPLEFT", x, y)
end, function()
	for _, control in ipairs(controls) do control:Refresh() end
	local found = {}
	if P.HasTSM() then found[#found + 1] = "TradeSkillMaster" end
	if P.HasAuctionator() then found[#found + 1] = "Auctionator" end
	status:SetText(#found > 0 and L.SOURCES_FOUND:format(table.concat(found, ", ")) or L.SOURCES_NONE)
	local state = ns.Rep.state
	questie:SetText(state == "ready" and L.REP_READY:format(ns.Rep.Known()) or (state == "loading" and L.REP_LOADING or L.REP_NONE))
	local rows = {}
	for id, price in pairs(ns.db.prices) do rows[#rows + 1] = { id = id, price = price } end
	for id in pairs(ns.db.ignoredItems) do rows[#rows + 1] = { id = id } end
	table.sort(rows, function(a, b) return a.id < b.id end)
	ownList:Set(rows, true)
	rows = {}
	for key in pairs(ns.db.ignoredPlaces) do rows[#rows + 1] = { key = key, name = S.PlaceName(key) } end
	table.sort(rows, function(a, b) return a.name < b.name end)
	placeList:Set(rows, true)
end)
