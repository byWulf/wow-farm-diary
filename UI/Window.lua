-- Farm Diary: main window with its tabs, and what the overview, history and places have in common
local _, ns = ...
local L, W = ns.L, ns.W
local S, T = ns.Store, ns.Tracker
local UI = { tabs = {}, order = {} }
ns.UI = UI

UI.WIDTH, UI.HEIGHT = 900, 590

local window

-- Filters shared by the tabs
UI.filter = { period = 30, char = nil, kind = nil, key = nil, text = "" }

-- name: key in L; build(page) creates the content once; refresh(page) fills it
function UI.AddTab(name, build, refresh)
	UI.tabs[name] = { build = build, refresh = refresh }
	UI.order[#UI.order + 1] = name
end

local function Draw(name)
	local tab = UI.tabs[name]
	if not tab.page then
		tab.page = CreateFrame("Frame", nil, window)
		tab.page:SetPoint("TOPLEFT", 14, -44)
		tab.page:SetPoint("BOTTOMRIGHT", -14, 14)
		tab.build(tab.page)
	end
	for other, row in pairs(UI.tabs) do
		if row.page then row.page:SetShown(other == name) end
		row.button:Select(other == name)
	end
	tab.refresh(tab.page)
end

local function Create()
	window = W.Panel(UIParent, UI.WIDTH, UI.HEIGHT, true)
	_G.FarmDiaryWindow = window
	tinsert(UISpecialFrames, "FarmDiaryWindow") -- closes with Escape
	window:SetPoint("CENTER")
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	window:Hide()

	local icon = window:CreateTexture(nil, "ARTWORK")
	icon:SetSize(22, 22)
	icon:SetPoint("TOPLEFT", 14, -10)
	icon:SetTexture(ns.Alerts.ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local title = W.Text(window, "GameFontNormalLarge")
	title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
	title:SetText("Farm Diary")
	W.Close(window)

	local x = 190
	for _, name in ipairs(UI.order) do
		local button = W.Button(window, L[name], nil, 24, function() UI.Open(name) end)
		button:SetPoint("TOPLEFT", x, -9)
		UI.tabs[name].button = button
		x = x + button:GetWidth() + 6
	end
	window:SetScript("OnUpdate", function()
		if not UI.dirty then return end
		UI.dirty = false
		Draw(UI.current)
	end)
end

function UI.Open(name)
	if not window then Create() end
	UI.current = name or UI.current or UI.order[1]
	UI.dirty = false
	window:Show()
	Draw(UI.current)
end

function UI.IsOpen() return window ~= nil and window:IsShown() end

function UI.Toggle()
	if UI.IsOpen() then window:Hide() else UI.Open() end
end

-- The diary changed: draw again with the next frame (once, however much changed)
function UI.Refresh()
	if ns.Bar and ns.Bar.ForgetGoal then ns.Bar.ForgetGoal() end
	UI.dirty = true
end

---------------------------------------------------------------------------
-- Filters
---------------------------------------------------------------------------

function UI.PeriodStart(days)
	if days == 0 then return nil end
	return ns.DayStart(ns.DayStart(time()) - (days - 1) * 86400 + 43200)
end

function UI.PeriodOptions()
	return { { 1, L.TODAY_CAP }, { 7, L.LAST_DAYS:format(7) }, { 30, L.LAST_DAYS:format(30) }, { 90, L.LAST_DAYS:format(90) }, { 0, L.ALL_TIME } }
end

function UI.CharOptions()
	local options = {}
	for key in pairs(ns.db.chars) do options[#options + 1] = { key, ns.CharText(key) } end
	table.sort(options, function(a, b) return a[1] < b[1] end)
	table.insert(options, 1, { false, L.ALL_CHARS })
	return options
end

function UI.PeriodDropdown(page, width)
	return W.Dropdown(page, width, UI.PeriodOptions, function() return UI.filter.period end,
		function(value) UI.filter.period = value UI.Refresh() end)
end

function UI.CharDropdown(page, width)
	return W.Dropdown(page, width, UI.CharOptions, function() return UI.filter.char or false end,
		function(value) UI.filter.char = value or nil UI.Refresh() end)
end

-- Entries that fit the shared filter, visits still open first; `wide` leaves out kind, place and text
function UI.Entries(wide)
	local f = UI.filter
	local filter = {
		from = UI.PeriodStart(f.period), char = f.char,
		kind = not wide and f.kind or nil, key = not wide and f.key or nil, text = not wide and f.text or nil,
	}
	local list = {}
	for _, v in ipairs(T.Open()) do if S.Fits(v, filter) then list[#list + 1] = v end end
	for _, e in ipairs(S.Query(filter)) do list[#list + 1] = e end
	return list
end

-- An open visit or saved entry by its number
function UI.Find(id)
	if not id then return nil end
	for _, v in ipairs(T.Open()) do if v.id == id then return v end end
	return (S.Find(id))
end

---------------------------------------------------------------------------
-- Used by several tabs
---------------------------------------------------------------------------

local RESULTS = { won = "|cff5fd38d", lost = "|cffff6b6b", draw = "|cffc9b25a" }
function UI.Result(e) return e.result and RESULTS[e.result] .. L[e.result:upper()] .. "|r" or "|cff777777-|r" end

-- Gold per hour. Battlegrounds show their result instead.
function UI.Rate(e)
	if e.kind == "battle" then return UI.Result(e) end
	if S.Time(e) < 60 then return "|cff777777-|r" end
	return ns.MoneyShort(S.Rate(e))
end

-- Tooltip with all factions of a { faction = amount } table
function UI.RepTooltip(owner, title, rep, seconds)
	local list = S.RepList(rep)
	if #list == 0 then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, 1, 1, 1)
	for _, row in ipairs(list) do
		GameTooltip:AddDoubleLine(row[1], ns.Gain(row[2]) .. (seconds >= 60 and "  " .. L.PER_HOUR:format(ns.Round(row[2] * 3600 / seconds)) or ""),
			0.75, 0.75, 0.78, 0.62, 0.72, 1)
	end
	GameTooltip:Show()
end

-- Choice between gold and the factions that appear in the diary
function UI.FactionOptions(first)
	local options = { { false, first } }
	for _, name in ipairs(S.Factions(UI.Entries(true))) do options[#options + 1] = { name, name } end
	return options
end

function UI.KindOptions() return { { false, L.ALL_KINDS }, { "zone", L.ZONES }, { "run", L.RUNS }, { "battle", L.BATTLES } } end

-- "8 of 12 won, 350 honor/h, 80 rank points/h"
function UI.BattleText(sum)
	local function Hour(value) return ns.Group(ns.Round(value * 3600 / math.max(sum.time, 60))) end
	return L.BATTLE_TEXT:format(sum.won, sum.count, Hour(sum.honor), Hour(sum.rank))
end

function UI.Date(t) return date(L.DATE_TIME, t) end

function ns.IgnorePlace(key)
	W.Confirm(L.IGNORE_ASK:format(S.PlaceName(key)), function()
		ns.db.ignoredPlaces[key] = true
		if T.cur and T.cur.key == key then T.Discard() end
		UI.Refresh()
	end)
end

function ns.AskLabel(e)
	W.Ask(L.SET_LABEL, e.label, function(text)
		text = text:gsub("[#|]", "")
		text = text ~= "" and text or nil
		if T.cur and (e == T.cur or e.id == T.cur.id) then T.SetLabel(text) else
			e.label = text
			S.Changed()
		end
	end, L.LABEL_HINT)
end

function ns.AskPrice(id)
	local own = ns.db.prices[id]
	W.Ask(L.OWN_PRICE_FOR:format(ns.ItemName(id) or id), own and ns.MoneyInput(own) or "", function(text)
		local value = ns.ParseMoney(text)
		if text ~= "" and not value then return ns.Print(L.BAD_MONEY) end
		ns.db.prices[id], ns.db.ignoredItems[id] = value, nil
		ns.Prices.Wipe()
		ns.Capture.Revalue()
		UI.Refresh()
	end, L.OWN_PRICE_HINT)
end

function ns.IgnoreItem(id, on)
	ns.db.ignoredItems[id] = on or nil
	ns.db.prices[id] = nil
	ns.Capture.Revalue()
	UI.Refresh()
end
