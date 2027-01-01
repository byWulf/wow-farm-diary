-- Farm Diary: tab "History" - all entries, details of the chosen one, compare, merge, split
local _, ns = ...
local L, W, UI = ns.L, ns.W, ns.UI
local S, T = ns.Store, ns.Tracker

local sort, down = "date", true
local selected          -- id of the entry shown on the right
local marked = {}       -- ids chosen with Ctrl
local deleted           -- last deleted entry, for undo
local list, repList, detail, sumText, controls = nil, nil, {}, nil, {}

local Entry = UI.Find

-- Not in the diary yet: running, or left a short while ago
local function IsLive(e) return e.b ~= nil end
local function LiveText(e) return T.cur and e.id == T.cur.id and L.RUNNING or L.LEFT end

local function Marked()
	local ids = {}
	for id in pairs(marked) do if S.Find(id) then ids[#ids + 1] = id else marked[id] = nil end end
	return ids
end

function UI.ShowPlace(key)
	UI.filter.key, UI.filter.kind, UI.filter.text, UI.filter.period = key, nil, "", 0
	UI.Open("TAB_HISTORY")
end

local function PlaceOptions()
	local seen, options = {}, {}
	for _, e in ipairs(ns.db.entries) do
		local key = S.GroupKey(e)
		if not seen[key] then
			seen[key] = true
			options[#options + 1] = { key, S.PlaceName(key) }
		end
	end
	table.sort(options, function(a, b) return a[2] < b[2] end)
	table.insert(options, 1, { false, L.ALL_PLACES })
	return options
end

---------------------------------------------------------------------------
-- Compare
---------------------------------------------------------------------------

local compare
local function Compare(a, b)
	if not compare then
		compare = W.Panel(UIParent, 560, 430, true)
		compare:SetFrameStrata("DIALOG")
		compare:SetPoint("CENTER")
		compare:EnableMouse(true)
		compare:SetMovable(true)
		compare:RegisterForDrag("LeftButton")
		compare:SetScript("OnDragStart", compare.StartMoving)
		compare:SetScript("OnDragStop", compare.StopMovingOrSizing)
		local title = W.Text(compare, "GameFontNormal")
		title:SetPoint("TOPLEFT", 14, -12)
		title:SetText(L.COMPARE)
		W.Close(compare)
		compare.list = W.List(compare, 532, 380, {
			{ 180, "LEFT", function(row) return row[1] end },
			{ 125, "RIGHT", function(row) return row[2] end },
			{ 125, "RIGHT", function(row) return row[3] end },
			{ 78, "RIGHT", function(row) return row[4] end },
		})
		compare.list:SetPoint("TOPLEFT", 14, -36)
	end
	if a.start > b.start then a, b = b, a end
	local rows = {
		{ "|cffffd100" .. L.PLACE .. "|r", S.Name(a), S.Name(b) },
		{ L.DATE, UI.Date(a.start), UI.Date(b.start) },
		{ L.CHARACTER, ns.CharText(a.char), ns.CharText(b.char) },
	}
	local function Row(text, x, y, show) rows[#rows + 1] = { text, show(x), show(y), ns.Delta(y, x) } end
	Row(L.GOLD_HOUR, S.Rate(a), S.Rate(b), ns.MoneyShort)
	Row(L.EARNED, S.Net(a), S.Net(b), ns.MoneyShort)
	Row(L.TIME_ACTIVE, a.active, b.active, ns.Duration)
	Row(L.TIME_TOTAL, a.total, b.total, ns.Duration)
	Row(L.COIN, a.coin, b.coin, ns.MoneyShort)
	Row(L.LOOT, a.loot, b.loot, ns.MoneyShort)
	Row(L.COSTS, a.repair + a.use, b.repair + b.use, ns.MoneyShort)
	if a.honor or b.honor then
		Row(L.HONOR, a.honor or 0, b.honor or 0, ns.Group)
		Row(L.RANK_POINTS, a.rank or 0, b.rank or 0, ns.Group)
	end
	Row(L.KILLS, a.kills, b.kills, tostring)
	Row(L.XP, a.xp, b.xp, ns.Group)
	local repA, repB = S.Rep(a), S.Rep(b)
	for _, faction in ipairs(S.Factions({ a, b })) do Row("|cff9db8ff" .. faction .. "|r", repA[faction] or 0, repB[faction] or 0, ns.Gain) end
	local catsA, catsB = S.Cats(a), S.Cats(b)
	for _, cat in ipairs(ns.Prices.CATS) do
		if (catsA[cat] or 0) + (catsB[cat] or 0) > 0 then
			Row("|cffaaaaaa" .. L["CAT_" .. cat:upper()] .. "|r", catsA[cat] or 0, catsB[cat] or 0, ns.MoneyShort)
		end
	end
	compare.list:Set(rows)
	compare:Show()
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

local function Delete(ids)
	W.Confirm(#ids == 1 and L.DELETE_ASK or L.DELETE_ASK_MANY:format(#ids), function()
		deleted = {}
		for _, id in ipairs(ids) do deleted[#deleted + 1] = S.Delete(id) end
		wipe(marked)
		selected = nil
		UI.Refresh()
	end)
end

local function Merge()
	local entry, why = S.Merge(Marked())
	if not entry then return ns.Print(L["MERGE_" .. why:upper()]) end
	wipe(marked)
	selected = entry.id
	UI.Refresh()
end

local function AskNote(e)
	W.Ask(L.NOTE, e.note, function(text)
		text = text ~= "" and text or nil
		(T.cur and e.id == T.cur.id and T.cur or e).note = text
		S.Changed()
	end)
end

local function Split(e, slice)
	if IsLive(e) or slice < 1 then return end
	W.Confirm(L.SPLIT_ASK:format(ns.Duration(slice * S.STEP)), function()
		local first = S.Split(e.id, slice)
		if first then selected = first.id else ns.Print(L.SPLIT_FAILED) end
		UI.Refresh()
	end)
end

local function ShareMenu(root, e)
	for _, channel in ipairs(ns.Alerts.CHANNELS) do
		root:CreateButton(_G[channel[2]] or channel[2], function() ns.Alerts.Share(e, channel[1]) end)
	end
end

local function RowMenu(e, owner)
	W.Menu(owner, function(root)
		root:CreateTitle(S.Name(e))
		root:CreateButton(L.SET_LABEL, function() ns.AskLabel(e) end)
		root:CreateButton(L.NOTE, function() AskNote(e) end)
		ShareMenu(root:CreateButton(L.SHARE_MENU), e)
		root:CreateButton(L.ONLY_PLACE, function() UI.ShowPlace(S.GroupKey(e)) end)
		root:CreateButton(L.IGNORE_PLACE, function() ns.IgnorePlace(e.key) end)
		if IsLive(e) then
			root:CreateButton(L.FINISH, function()
				if T.cur and e.id == T.cur.id then T.Finish() else T.FinishParked(e.id) end
			end)
		else
			root:CreateDivider()
			root:CreateButton(DELETE, function() Delete({ e.id }) end)
		end
	end)
end

local function ItemMenu(item, owner)
	local e = Entry(selected)
	W.Menu(owner, function(root)
		root:CreateTitle(ns.ItemText(item.id))
		root:CreateButton(L.OWN_PRICE, function() ns.AskPrice(item.id) end)
		if ns.db.ignoredItems[item.id] then
			root:CreateButton(L.COUNT_ITEM, function() ns.IgnoreItem(item.id, false) end)
		else
			root:CreateButton(L.IGNORE_ITEM, function() ns.IgnoreItem(item.id, true) end)
		end
		if e and not IsLive(e) then root:CreateButton(L.REMOVE_ITEM, function() S.RemoveItem(e.id, item.id) end) end
	end)
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local SORTS = {
	date = function(e) return e.start end, place = function(e) return S.Name(e) end, char = function(e) return e.char end,
	rep = function(e) return select(2, S.TopRep(S.Rep(e))) or 0 end, time = S.Time, net = S.Net, rate = function(e) return S.Time(e) < 60 and -1e12 or S.Rate(e) end,
}

local function Sort(entries)
	if sort == "date" and down then return end -- comes that way
	local keys, get = {}, SORTS[sort]
	for _, e in ipairs(entries) do keys[e] = get(e) end
	table.sort(entries, function(a, b)
		local x, y = keys[a], keys[b]
		if x == y then return a.id > b.id end
		if down then return x > y end
		return x < y
	end)
end

local function BuildDetail(page)
	local panel = W.Panel(page, 306, 500)
	panel:SetPoint("TOPRIGHT", 0, -30)
	detail.panel = panel
	detail.empty = W.Text(panel, "GameFontDisable", "CENTER")
	detail.empty:SetPoint("CENTER")
	detail.empty:SetWidth(240)
	detail.empty:SetWordWrap(true)
	detail.empty:SetText(L.CHOOSE)
	local body = CreateFrame("Frame", nil, panel)
	body:SetAllPoints()
	detail.body = body
	detail.name = W.Text(body, "GameFontNormal")
	detail.name:SetPoint("TOPLEFT", 10, -9)
	detail.name:SetPoint("RIGHT", -10, 0)
	detail.when = W.Text(body, "GameFontDisableSmall")
	detail.when:SetPoint("TOPLEFT", 10, -26)
	detail.when:SetPoint("RIGHT", -10, 0)
	detail.note = W.Text(body)
	detail.note:SetPoint("TOPLEFT", 10, -40)
	detail.note:SetPoint("RIGHT", -10, 0)
	detail.rows = {}
	for index = 1, 12 do
		local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
		local row = { name = W.Text(body, "GameFontDisableSmall"), value = W.Text(body, nil, "RIGHT") }
		row.name:SetPoint("TOPLEFT", 10 + column * 146, -58 - line * 15)
		row.name:SetWidth(74)
		row.value:SetPoint("TOPLEFT", 78 + column * 146, -58 - line * 15)
		row.value:SetWidth(column == 0 and 64 or 72)
		detail.rows[index] = row
	end
	detail.extra = W.Text(body, "GameFontDisableSmall")
	detail.extra:SetPoint("TOPLEFT", 10, -150)
	detail.extra:SetWidth(286)
	detail.extra:SetHeight(38)
	detail.extra:SetJustifyV("TOP")
	detail.extra:SetWordWrap(true)
	detail.chart = W.Chart(body, 286, 86, function(row) local e = Entry(selected) if e then Split(e, row[5]) end end)
	detail.chart:SetPoint("TOPLEFT", 10, -190)
	detail.items = W.List(body, 286, 166, {
		{ 200, "LEFT", function(item)
			if item.used then return "|cff999999" .. L.CONSUMABLES .. ":|r " .. item.count .. "x " .. ns.ItemText(item.id) end
			return item.count .. "x " .. ns.ItemText(item.id) .. (ns.db.ignoredItems[item.id] and " |cff777777(" .. L.IGNORED .. ")|r" or "")
		end },
		{ 68, "RIGHT", function(item)
			-- (turn-in items are mostly worth no money at all)
			if item.value == 0 and item.rep then return ns.RepText(item.rep) end
			return ns.MoneyShort(item.value)
		end },
	}, {
		icon = function(item) return ns.ItemIcon(item.id) end, empty = L.NO_ITEMS,
		onClick = function(item, mouse, row)
			if mouse == "RightButton" then return not item.used and ItemMenu(item, row) end
			local _, link = C_Item.GetItemInfo(item.id)
			if link and IsModifiedClick() and HandleModifiedItemClick then HandleModifiedItemClick(link) end
		end,
		onEnter = function(item, row)
			GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(item.id)
			if not item.used then GameTooltip:AddLine(L.ITEM_HELP, 0.5, 0.75, 0.6) end
			GameTooltip:Show()
		end,
	})
	detail.items:SetPoint("TOPLEFT", 10, -282)
	detail.today = W.Text(body, "GameFontDisableSmall")
	detail.today:SetPoint("TOPLEFT", 10, -453)
	detail.today:SetPoint("RIGHT", -10, 0)
	local x = 10
	for _, action in ipairs({
		{ L.LABEL, function(e) ns.AskLabel(e) end },
		{ L.NOTE, function(e) AskNote(e) end },
		{ L.SHARE_MENU, function(e, button) W.Menu(button, function(root) ShareMenu(root, e) end) end },
		{ DELETE, function(e) if not IsLive(e) then Delete({ e.id }) end end },
	}) do
		local button = W.Button(body, action[1], 68, 22, function(self) local e = Entry(selected) if e then action[2](e, self) end end)
		button:SetPoint("BOTTOMLEFT", x, 8)
		x = x + 72.5
	end
end

local function FillDetail(e)
	detail.empty:SetShown(e == nil)
	detail.body:SetShown(e ~= nil)
	if not e then return end
	detail.name:SetText(S.Name(e))
	detail.when:SetText(UI.Date(e.start) .. " - " .. (IsLive(e) and LiveText(e) or date("%H:%M", e.stop)) .. ", " .. ns.CharText(e.char)
		.. (e.level and " (" .. e.level .. ")" or ""))
	detail.note:SetText(e.note and "|cffd8c98a" .. e.note:gsub("|", "||") .. "|r" or "")
	local average, _, count = S.Average(S.GroupKey(e))
	local function Money(value) return value ~= 0 and ns.MoneyShort(value) or "-" end
	local values = {
		{ L.EARNED, ns.MoneyShort(S.Net(e)) }, { L.GOLD_HOUR, UI.Rate(e) },
		{ L.TIME_ACTIVE, ns.Duration(IsLive(e) and T.LiveActive(e) or e.active) }, { L.TIME_TOTAL, ns.Duration(e.total) },
		{ L.COIN, Money(e.coin) }, { L.LOOT, Money(e.loot) },
		{ L.QUESTS, Money(e.quest) }, { L.VENDOR_ONLY, Money(e.coin + e.vendor) },
		{ L.REPAIR, Money(e.repair) }, { L.CONSUMABLES, Money(e.use) },
		{ L.VERSUS, count >= 2 and S.Time(e) >= 60 and ns.Delta(S.Rate(e), average) or "-" },
		{ L.GROUP, (e.grp or 1) > 1 and tostring(e.grp) or L.SOLO },
	}
	if e.kind == "battle" then
		local function Hour(value) return ns.Group(value) .. (S.Time(e) >= 60 and value > 0 and " |cff999999" .. L.PER_HOUR:format(ns.Round(value * 3600 / S.Time(e))) .. "|r" or "") end
		values[2], values[8], values[11] = { L.RESULT, UI.Result(e) }, { L.RANK_POINTS, Hour(e.rank) }, { L.HONOR, Hour(e.honor) }
	end
	for index, row in ipairs(detail.rows) do
		row.name:SetText(values[index][1])
		row.value:SetText(values[index][2])
	end

	local extra = {}
	if e.kills > 0 then extra[#extra + 1] = L.KILLS .. ": " .. ns.Group(e.kills) end
	if e.deaths > 0 then extra[#extra + 1] = L.DEATHS .. ": " .. e.deaths end
	if e.bosses and #e.bosses > 0 then extra[#extra + 1] = L.BOSSES .. ": " .. #e.bosses end
	if e.xp > 0 then extra[#extra + 1] = L.XP .. ": " .. ns.Group(e.xp) end
	local reps = S.RepList(S.Rep(e))
	for index = 1, math.min(#reps, #reps > 3 and 2 or 3) do extra[#extra + 1] = reps[index][1] .. " " .. ns.RepText(reps[index][2]) end
	if #reps > 3 then extra[#extra + 1] = L.REP_MORE:format(#reps - 2) end
	if e.kind == "run" and not IsLive(e) then
		local runs, span = S.Series(e)
		if #runs > 1 then
			local sum = S.Sum(runs)
			extra[#extra + 1] = "|cffd8c98a" .. L.SERIES:format(#runs, ns.MoneyShort(sum.net * 3600 / span)) .. "|r"
		end
	end
	detail.extra:SetText(table.concat(extra, ", "))

	local bars, slices, last = {}, S.Slices(e), -1
	for index in pairs(slices) do if index > last then last = index end end
	-- (a very long visit would not fit: show at most the first ten hours)
	for index = 0, math.min(last, 119) do
		local slice = slices[index]
		local value = slice and slice.c or 0
		for _, item in pairs(slice and slice.i or {}) do value = value + item[2] end
		bars[index + 1] = { value, ns.Duration(index * S.STEP), function(tip)
			tip:SetText(ns.Duration(index * S.STEP) .. " - " .. ns.Duration((index + 1) * S.STEP), 1, 1, 1)
			tip:AddLine(ns.Money(value), 1, 1, 1)
			for _, boss in ipairs(e.bosses or {}) do
				if math.floor(boss[2] / S.STEP) == index then tip:AddLine(boss[1], 1, 0.6, 0.3) end
			end
			if index > 0 and not IsLive(e) then tip:AddLine(L.SPLIT_HELP, 0.5, 0.75, 0.6) end
		end, nil, index }
	end
	detail.chart:Set(bars)
	local items = S.Items(e)
	for _, item in ipairs(items) do
		local worth = ns.db.settings.repItems and e.give and select(2, S.TopRep(e.give[item.id] or {})) or nil
		-- (a single piece can be worth less than one point)
		if e.give and e.give[item.id] and ns.db.settings.repItems and not worth then
			for _, each in pairs(e.give[item.id]) do worth = math.max(worth or 0, each) end
		end
		item.rep = worth and worth * item.count
	end
	-- below the loot: what was used up
	for _, item in ipairs((S.Used(e))) do
		items[#items + 1] = { id = item.id, count = item.count, value = ns.db.settings.deductCosts and -item.value or item.value, used = true }
	end
	detail.items:Set(items, true)
	local today = S.ValueToday(e)
	detail.today:SetText(today and e.loot > 0 and L.TODAY_VALUE:format(ns.MoneyShort(today)) .. " " .. ns.Delta(today, e.loot)
		or (not today and L.ITEMS_GONE or ""))
end

UI.AddTab("TAB_HISTORY", function(page)
	controls.period = UI.PeriodDropdown(page, 118)
	controls.period:SetPoint("TOPLEFT", 0, 0)
	controls.char = UI.CharDropdown(page, 140)
	controls.char:SetPoint("LEFT", controls.period, "RIGHT", 5, 0)
	controls.kind = W.Dropdown(page, 118, UI.KindOptions, function() return UI.filter.kind or false end, function(value) UI.filter.kind = value or nil UI.Refresh() end)
	controls.kind:SetPoint("LEFT", controls.char, "RIGHT", 5, 0)
	controls.place = W.Dropdown(page, 168, PlaceOptions, function() return UI.filter.key or false end,
		function(value) UI.filter.key = value or nil UI.Refresh() end)
	controls.place:SetPoint("LEFT", controls.kind, "RIGHT", 5, 0)
	controls.text = W.Edit(page, 160, function(text) UI.filter.text = text UI.Refresh() end, L.SEARCH)
	controls.text:SetPoint("LEFT", controls.place, "RIGHT", 5, 0)
	local reset = W.Button(page, L.RESET, 90, 22, function()
		UI.filter.period, UI.filter.char, UI.filter.kind, UI.filter.key, UI.filter.text = 0, nil, nil, nil, ""
		UI.Refresh()
	end)
	reset:SetPoint("TOPRIGHT", 0, 0)

	local function Columns(date, place, char, time, net, rate)
		return {
			{ date, "LEFT", function(e) return IsLive(e) and "|cff5fd38d" .. LiveText(e) .. "|r" or UI.Date(e.start) end, L.DATE, "date" },
			{ place, "LEFT", function(e) return S.Name(e) .. (e.note and " |cffd8c98a*|r" or "") end, L.PLACE, "place" },
			{ char, "LEFT", function(e) return ns.CharText(e.char) end, L.CHARACTER, "char" },
			{ time, "RIGHT", function(e) return ns.Duration(S.Time(e)) end, L.TIME, "time" },
			{ net, "RIGHT", function(e) return ns.MoneyShort(S.Net(e)) end, L.EARNED, "net" },
			{ rate, "RIGHT", UI.Rate, L.GOLD_HOUR, "rate" },
		}
	end
	local options = {
		head = true, empty = L.HISTORY_EMPTY,
		sort = function() return sort end,
		onSort = function(key)
			if sort == key then down = not down else sort, down = key, key ~= "place" and key ~= "char" end
			UI.Refresh()
		end,
		state = function(e) return marked[e.id] and "marked" or (e.id == selected and "selected") end,
		onClick = function(e, mouse, row)
			if mouse == "RightButton" then
				selected = e.id
				RowMenu(e, row)
			elseif IsControlKeyDown() and not IsLive(e) then
				-- the entry chosen before belongs to the selection too
				local before = not next(marked) and selected and S.Find(selected)
				if before then marked[before.id] = true end
				marked[e.id] = not marked[e.id] or nil
			else
				wipe(marked)
				selected = e.id
			end
			UI.Refresh()
		end,
		onEnter = function(e, row) UI.RepTooltip(row, S.Name(e), S.Rep(e), S.Time(e)) end,
	}
	list = W.List(page, 558, 446, Columns(104, 156, 88, 58, 66, 66), options)
	list:SetPoint("TOPLEFT", 0, -30)
	-- the same with a column for reputation, shown if there is any
	local columns = Columns(98, 138, 78, 54, 60, 60)
	columns[7] = { 52, "RIGHT", function(e)
		local faction, amount = S.TopRep(S.Rep(e))
		return faction and ns.RepText(amount) or ""
	end, L.REP, "rep" }
	repList = W.List(page, 558, 446, columns, options)
	repList:SetPoint("TOPLEFT", 0, -30)

	sumText = W.Text(page)
	sumText:SetPoint("BOTTOMLEFT", 2, 31)
	sumText:SetWidth(554)
	local x = 0
	local function Button(name, text, onClick, tip)
		local button = W.Button(page, text, 107, 22, onClick)
		button:SetPoint("BOTTOMLEFT", x, 2)
		if tip then W.Tooltip(button, text, tip) end
		controls[name] = button
		x = x + 112.7
	end
	Button("compare", L.COMPARE, function()
		local ids = Marked()
		if #ids == 2 then Compare(S.Find(ids[1]), S.Find(ids[2])) end
	end, L.COMPARE_TIP)
	Button("merge", L.MERGE, Merge, L.MERGE_TIP)
	Button("delete", DELETE, function() Delete(Marked()) end, L.MARK_TIP)
	Button("undo", L.UNDO, function()
		for _, e in ipairs(deleted or {}) do S.Restore(e) end
		deleted = nil
		UI.Refresh()
	end)
	Button("export", L.EXPORT, function() W.CopyText(L.EXPORT, S.CSV(UI.Entries())) end, L.EXPORT_TIP)
	BuildDetail(page)
end, function()
	for _, name in ipairs({ "period", "char", "kind", "place" }) do controls[name]:Refresh() end
	if controls.text:GetText() ~= UI.filter.text then controls.text:SetText(UI.filter.text) end
	local entries = UI.Entries()
	local sum = S.Sum(entries)
	local withRep = false
	for _, e in ipairs(entries) do if S.TopRep(S.Rep(e)) then withRep = true break end end
	if sort == "rep" and not withRep then sort, down = "date", true end
	Sort(entries)
	list:SetShown(not withRep)
	repList:SetShown(withRep)
	;(withRep and repList or list):Set(entries, true)
	local battles = S.Battles(entries)
	if battles.count > 0 and battles.count == #entries then
		sumText:SetText(L.ENTRIES .. ": " .. #entries .. ", " .. ns.Duration(battles.time) .. ", " .. UI.BattleText(battles))
	else
		sumText:SetText(L.SUM:format(sum.count, ns.Duration(sum.time), ns.MoneyShort(sum.net), ns.MoneyShort(sum.rate)))
	end
	local ids = #Marked()
	controls.compare:SetEnabled(ids == 2)
	controls.merge:SetEnabled(ids >= 2)
	controls.delete:SetEnabled(ids >= 1)
	controls.undo:SetEnabled(deleted ~= nil)
	FillDetail(Entry(selected))
end)
