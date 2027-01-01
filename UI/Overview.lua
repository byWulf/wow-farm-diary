-- Farm Diary: tab "Overview" - period totals, days, kinds of loot, tips, goal
local _, ns = ...
local L, W, UI = ns.L, ns.W, ns.UI
local S = ns.Store

local tips = { daytime = false, solo = false, group = false, faction = false }
local cards, chart, cats, tipList, repTips, standing, measure, goal, period, char = {}, nil, {}, nil, nil, nil, nil, {}, nil, nil

local function Section(page, text, x, y)
	local title = W.Text(page, "GameFontNormal")
	title:SetPoint("TOPLEFT", x, y)
	title:SetText(text)
	return title
end

local function AskGoal(mode)
	W.Ask(L["GOAL_" .. mode:upper()], ns.db.goal and ns.db.goal.mode == mode and ns.MoneyInput(ns.db.goal.amount) or "", function(text)
		local amount = ns.ParseMoney(text)
		if not amount or amount <= 0 then return ns.Print(L.BAD_MONEY) end
		ns.db.goal = { mode = mode, amount = amount, since = time() }
		UI.Refresh()
	end, L.MONEY_HINT)
end

local TRUST = { "|cff777777*|r", "|cffc9b25a**|r", "|cff5fd38d***|r" }

UI.AddTab("TAB_OVERVIEW", function(page)
	period = UI.PeriodDropdown(page, 130)
	period:SetPoint("TOPLEFT", 0, 0)
	char = UI.CharDropdown(page, 170)
	char:SetPoint("LEFT", period, "RIGHT", 6, 0)

	for index, name in ipairs({ "EARNED", "GOLD_HOUR", "TIME", "ENTRIES" }) do
		local card = W.Panel(page, 212, 62)
		card:SetPoint("TOPLEFT", (index - 1) * 220, -32)
		local title = W.Text(card, "GameFontDisableSmall")
		title:SetPoint("TOPLEFT", 10, -8)
		title:SetText(L[name])
		card.value = W.Text(card, "GameFontHighlightLarge")
		card.value:SetPoint("TOPLEFT", 10, -22)
		card.more = W.Text(card, "GameFontDisableSmall")
		card.more:SetPoint("TOPLEFT", 10, -44)
		card.more:SetPoint("RIGHT", -8, 0)
		cards[index] = card
	end

	Section(page, L.PER_DAY, 0, -106)
	chart = W.Chart(page, 540, 168)
	chart:SetPoint("TOPLEFT", 0, -124)

	Section(page, L.KINDS, 552, -106)
	local box = W.Panel(page, 320, 168)
	box:SetPoint("TOPLEFT", 552, -124)
	for index = 1, 9 do
		local row = { name = W.Text(box), value = W.Text(box, nil, "RIGHT"), bar = box:CreateTexture(nil, "ARTWORK") }
		local y = -6 - (index - 1) * 17.5
		row.name:SetPoint("TOPLEFT", 10, y)
		row.name:SetWidth(96)
		row.bar:SetPoint("TOPLEFT", 110, y - 2)
		row.bar:SetHeight(9)
		row.value:SetPoint("TOPRIGHT", -8, y)
		cats[index] = row
	end

	Section(page, L.TIPS, 0, -304)
	-- by gold or by the reputation with a faction
	measure = W.Dropdown(page, 180, function() return UI.FactionOptions(L.BY_GOLD) end, function() return tips.faction end,
		function(value) tips.faction = value UI.Refresh() end)
	measure:SetPoint("TOPLEFT", 360, -298)
	local x = 0
	local function Option(text, key, other)
		local check = W.Check(page, text, function() return tips[key] end, function(value)
			tips[key] = value
			if other then tips[other] = false end
			UI.Refresh()
		end)
		check:SetPoint("TOPLEFT", x, -320)
		x = x + check:GetWidth() + 16
		return check
	end
	tips.checks = { Option(L.TIPS_DAYTIME, "daytime"), Option(L.TIPS_SOLO, "solo", "group"), Option(L.TIPS_GROUP, "group", "solo") }
	tipList = W.List(page, 540, 188, {
		{ 230, "LEFT", function(row) return row.rank .. ". " .. row.name end, L.PLACE },
		{ 90, "RIGHT", function(row) return ns.MoneyShort(row.rate) end, L.GOLD_HOUR },
		{ 70, "RIGHT", function(row) return row.count .. "x" end, L.VISITS },
		{ 90, "RIGHT", function(row) return ns.Ago(row.last) end, L.LAST },
		{ 40, "RIGHT", function(row) return TRUST[row.trust] end, "" },
	}, {
		head = true, empty = L.TIPS_EMPTY,
		onClick = function(row) UI.ShowPlace(row.key) end,
		onEnter = function(row, frame)
			GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
			GameTooltip:SetText(row.name, 1, 1, 1)
			GameTooltip:AddLine(L.TIPS_TOOLTIP:format(row.count, ns.Duration(row.time)), 0.8, 0.8, 0.8, true)
			GameTooltip:AddLine(L["TRUST_" .. row.trust], 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
		end,
	})
	tipList:SetPoint("TOPLEFT", 0, -342)
	standing = W.Text(page)
	standing:SetPoint("TOPLEFT", 2, -343)
	standing:SetWidth(536)
	repTips = W.List(page, 540, 170, {
		{ 190, "LEFT", function(row) return row.rank .. ". " .. row.name end, L.PLACE },
		{ 78, "RIGHT", function(row) return "|cff9db8ff" .. ns.Group(ns.Round(row.rate)) .. "|r" end, L.REP_HOUR },
		{ 78, "RIGHT", function(row) return ns.Group(ns.Round(row.each)) end, L.REP_EACH },
		{ 70, "RIGHT", function(row) return row.left and "~" .. ns.Group(row.left) .. "x" or "" end, L.REP_LEFT },
		{ 78, "RIGHT", function(row) return ns.Ago(row.last) end, L.LAST },
		{ 30, "RIGHT", function(row) return TRUST[row.trust] end, "" },
	}, {
		head = true, empty = L.TIPS_EMPTY,
		onClick = function(row) UI.ShowPlace(row.key) end,
		onEnter = function(row, frame)
			GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
			GameTooltip:SetText(row.name, 1, 1, 1)
			GameTooltip:AddLine(L.TIPS_TOOLTIP:format(row.count, ns.Duration(row.time)), 0.8, 0.8, 0.8, true)
			GameTooltip:AddLine(L.REP_LEFT_TIP, 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
		end,
	})
	repTips:SetPoint("TOPLEFT", 0, -360)

	Section(page, L.GOAL, 552, -304)
	local panel = W.Panel(page, 320, 206)
	panel:SetPoint("TOPLEFT", 552, -324)
	goal.title = W.Text(panel, "GameFontHighlight")
	goal.title:SetPoint("TOPLEFT", 12, -12)
	goal.title:SetPoint("RIGHT", -12, 0)
	local back = W.Panel(panel, 296, 18)
	back:SetPoint("TOPLEFT", 12, -36)
	W.Skin(back, 0.05, 0.055, 0.07, 1, 0.24)
	goal.bar = back:CreateTexture(nil, "ARTWORK")
	goal.bar:SetPoint("TOPLEFT", 1, -1)
	goal.bar:SetPoint("BOTTOMLEFT", 1, 1)
	goal.bar:SetColorTexture(0.37, 0.83, 0.55, 0.8)
	goal.share = W.Text(back, nil, "CENTER")
	goal.share:SetPoint("CENTER")
	goal.text = W.Text(panel)
	goal.text:SetPoint("TOPLEFT", 12, -64)
	goal.text:SetPoint("RIGHT", -12, 0)
	goal.text:SetWordWrap(true)
	goal.text:SetSpacing(3)
	local set
	set = W.Button(panel, L.GOAL_SET, 140, 22, function(self)
		W.Menu(self, function(root)
			for _, mode in ipairs({ "balance", "earn", "daily" }) do
				root:CreateButton(L["GOAL_" .. mode:upper()], function() AskGoal(mode) end)
			end
		end)
	end)
	set:SetPoint("BOTTOMLEFT", 12, 12)
	goal.clear = W.Button(panel, L.GOAL_CLEAR, 140, 22, function()
		ns.db.goal = nil
		UI.Refresh()
	end)
	goal.clear:SetPoint("BOTTOMRIGHT", -12, 12)
end, function()
	period:Refresh()
	char:Refresh()
	for _, check in ipairs(tips.checks) do check:Refresh() end
	local list = UI.Entries(true)
	local sum = S.Sum(list)
	local runs = 0
	for _, e in ipairs(list) do if e.kind == "run" then runs = runs + 1 end end
	cards[1].value:SetText(ns.Money(sum.net))
	cards[1].more:SetText(L.CARD_SPLIT:format(ns.MoneyShort(sum.coin), ns.MoneyShort(sum.loot)))
	cards[2].value:SetText(sum.time >= 60 and ns.MoneyShort(sum.rate) or "-")
	local costs = 0
	for _, e in ipairs(list) do costs = costs + e.repair + e.use end
	cards[2].more:SetText(L.COSTS .. ": " .. ns.MoneyShort(costs))
	cards[3].value:SetText(ns.Duration(sum.time))
	cards[3].more:SetText(#list > 0 and L.CARD_AVERAGE:format(ns.Duration(sum.time / #list)) or "")
	cards[4].value:SetText(ns.Group(#list))
	local battles = S.Battles(list).count
	cards[4].more:SetText(L.CARD_RUNS:format(runs, #list - runs - battles) .. (battles > 0 and ", " .. L.CARD_BATTLES:format(battles) or ""))

	local bars = {}
	local days = UI.filter.period == 0 and 30 or math.max(UI.filter.period, 7)
	local source = UI.filter.period == 1 and S.Query({ from = UI.PeriodStart(7), char = UI.filter.char }) or list
	for index, day in ipairs(S.Days(source, days)) do
		bars[index] = { day.net, date(L.DATE_DAY, day.day), function(tip)
			tip:SetText(date(L.DATE_LONG, day.day), 1, 1, 1)
			tip:AddLine(ns.Money(day.net), 1, 1, 1)
			if day.time >= 60 then tip:AddLine(ns.Duration(day.time) .. ", " .. ns.MoneyShort(day.net * 3600 / day.time) .. "/" .. L.HOUR, 0.7, 0.7, 0.7) end
		end }
	end
	chart:Set(bars)

	local kinds, top = {}, 0
	for cat, value in pairs(S.SumCats(list)) do kinds[#kinds + 1] = { cat, value } end
	kinds[#kinds + 1] = { "coin", sum.coin }
	kinds[#kinds + 1] = { "quest", sum.quest }
	table.sort(kinds, function(a, b) return a[2] > b[2] end)
	top = kinds[1][2]
	for index, row in ipairs(cats) do
		local kind = kinds[index]
		local shown = kind ~= nil and kind[2] > 0
		row.name:SetShown(shown)
		row.value:SetShown(shown)
		row.bar:SetShown(shown)
		if shown then
			row.name:SetText(L["CAT_" .. kind[1]:upper()])
			row.value:SetText(ns.MoneyShort(kind[2]) .. (" |cff888888%d%%|r"):format(ns.Round(ns.Percent(kind[2], sum.income))))
			row.bar:SetWidth(math.max(kind[2] / top * 100, 1))
			row.bar:SetColorTexture(unpack(W.CATS[kind[1]] or W.CATS.other))
		end
	end

	measure:Refresh()
	local best = S.Tips({ daytime = tips.daytime, solo = tips.solo, group = tips.group, char = UI.filter.char, faction = tips.faction or nil })
	local progress = tips.faction and ns.Rep.Progress(tips.faction)
	for index, row in ipairs(best) do
		row.rank = index
		row.left = progress and progress.left > 0 and row.each >= 1 and math.ceil(progress.left / row.each) or nil
	end
	tipList:SetShown(not tips.faction)
	repTips:SetShown(tips.faction ~= false)
	standing:SetShown(tips.faction ~= false)
	;(tips.faction and repTips or tipList):Set(best)
	if progress then
		local text = ("%s: %s %s/%s"):format(tips.faction, progress.label, ns.Group(progress.have), ns.Group(progress.size))
		standing:SetText(text .. (progress.left > 0 and ", " .. L.REP_TO_GO:format(ns.Group(progress.left), FACTION_STANDING_LABEL8 or "") or ""))
	else
		standing:SetText(tips.faction or "")
	end

	local state = S.Goal()
	goal.clear:SetEnabled(state ~= nil)
	if not state then
		goal.title:SetText(L.GOAL_NONE)
		goal.share:SetText("")
		goal.bar:Hide()
		goal.text:SetText(L.GOAL_HELP)
		return
	end
	goal.title:SetText(L["GOAL_" .. state.mode:upper()] .. ": " .. ns.Money(state.amount))
	goal.share:SetText(math.floor(state.share * 100) .. "%")
	goal.bar:SetShown(state.share > 0)
	goal.bar:SetWidth(math.max(294 * state.share, 1))
	goal.text:SetText(state.missing <= 0 and L.GOAL_DONE
		or L.GOAL_STATE:format(ns.Money(state.have), ns.Money(state.missing)) .. (state.eta and "\n" .. L.GOAL_ETA:format(ns.Duration(state.eta)) or ""))
end)
