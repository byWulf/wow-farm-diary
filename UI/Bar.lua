-- Farm Diary: the small window for the screen while you play
local _, ns = ...
local L, W = ns.L, ns.W
local S, T = ns.Store, ns.Tracker
local B = {}
ns.Bar = B

local WIDTH = 260
local frame

-- Costs have a minus only if they are subtracted (setting deductCosts)
local function Cost(copper) return ns.db.settings.deductCosts and -copper or copper end

-- Gold, or what a battleground is about: honor
local function PerHour(v, value) return L.PER_HOUR:format(ns.Round(value * 3600 / math.max(S.Time(v), 60))) end
local function Headline(v)
	if v.kind == "battle" then return ns.Group(v.honor) .. " " .. L.HONOR, PerHour(v, v.honor) end
	-- (a rate from a few seconds says nothing)
	return S.Time(v) >= 30 and ns.MoneyShort(S.Rate(v)) .. "|cff999999/" .. L.HOUR .. "|r" or "|cff999999...|r", ns.MoneyShort(S.Net(v))
end
local function NoGold(v) return v.kind == "battle" and v.coin + v.loot == 0 end

-- Optional lines under the main numbers: key, title, text (nil hides the line) and another title
B.LINES = {
	{ "average", L.BAR_AVERAGE, function(v)
		if v.kind == "battle" then return nil end
		local average, _, count = S.Average(S.GroupKey(v))
		if count == 0 then return L.FIRST_TIME end
		local delta = S.Time(v) >= 60 and ns.Delta(S.Rate(v), average) or ""
		return ns.MoneyShort(average) .. (delta ~= "" and "  " .. delta or "")
	end },
	{ "loot", L.BAR_SPLIT, function(v) return not NoGold(v) and ns.MoneyShort(v.coin) .. " + " .. ns.MoneyShort(v.loot) or nil end },
	{ "costs", L.COSTS, function(v) return v.repair + v.use > 0 and ns.MoneyShort(Cost(v.repair + v.use)) or nil end },
	{ "vendor", L.BAR_VENDOR, function(v) return not NoGold(v) and ns.MoneyShort(v.coin + v.vendor) or nil end },
	{ "kills", L.KILLS, function(v)
		if v.kills == 0 then return nil end
		return v.kills .. "  |cff999999" .. L.PER_HOUR:format(ns.Round(v.kills * 3600 / math.max(S.Time(v), 60))) .. "|r"
	end },
	{ "xp", L.XP_HOUR, function(v)
		return v.xp > 0 and ns.Group(ns.Round(v.xp * 3600 / math.max(S.Time(v), 60))) or nil
	end },
	{ "rank", L.RANK_POINTS, function(v)
		return (v.rank or 0) > 0 and ns.Group(v.rank) .. "  |cff999999" .. PerHour(v, v.rank) .. "|r" or nil
	end },
	{ "rep", L.REP, function(v)
		local faction, amount, others = S.TopRep(S.Rep(v))
		if not faction then return nil end
		local rate = L.PER_HOUR:format(ns.Round(amount * 3600 / math.max(S.Time(v), 60)))
		return ns.RepText(amount) .. "  |cff999999" .. rate .. (others > 0 and "  " .. L.REP_MORE:format(others) or "") .. "|r", faction
	end },
	{ "limit", L.BAR_LIMIT, function(v)
		local count, wait = S.Locks()
		if count == 0 and v.kind ~= "run" or v.kind == "battle" then return nil end
		return count .. "/" .. S.HOUR_LIMIT .. (wait and "  |cffff6b6b" .. ns.Duration(wait) .. "|r" or "")
	end },
	{ "goal", L.GOAL, function()
		local goal = B.Goal()
		return goal and ("%d%%%s"):format(math.floor(goal.share * 100), goal.eta and "  |cff999999~" .. ns.Duration(goal.eta) .. "|r" or "") or nil
	end },
}

-- (adds up the whole diary, so not on every update)
local goal, goalTime = nil, -100
function B.Goal()
	if GetTime() - goalTime > 5 then goal, goalTime = S.Goal(), GetTime() end
	return goal
end
function B.ForgetGoal() goalTime = -100 end

local function Menu(owner)
	local db = ns.db
	W.Menu(owner, function(root)
		local v = T.cur
		root:CreateTitle(v and S.Name(v) or "Farm Diary")
		root:CreateButton(L.OPEN_DIARY, function() ns.UI.Open() end)
		root:CreateDivider()
		if v then
			root:CreateButton(T.paused and L.RESUME or L.PAUSE, T.TogglePause)
			root:CreateCheckbox(L.DETAILS, function() return db.settings.expanded end, B.ToggleDetails)
			root:CreateButton(L.FINISH, T.Finish)
			root:CreateButton(L.SET_LABEL, function() ns.AskLabel(v) end)
			root:CreateButton(L.DISCARD, function() W.Confirm(L.DISCARD_ASK, T.Discard) end)
			local share = root:CreateButton(L.SHARE_MENU)
			for _, channel in ipairs(ns.Alerts.CHANNELS) do
				share:CreateButton(_G[channel[2]] or channel[2], function() ns.Alerts.Share(T.View(), channel[1]) end)
			end
			root:CreateButton(L.IGNORE_PLACE, function() ns.IgnorePlace(v.key) end)
			root:CreateDivider()
		end
		local lines = root:CreateButton(L.BAR_SHOW)
		for _, line in ipairs(B.LINES) do
			lines:CreateCheckbox(line[2], function() return db.settings.lines[line[1]] end, function()
				db.settings.lines[line[1]] = not db.settings.lines[line[1]]
				B.Update()
			end)
		end
		local function Toggle(text, key)
			root:CreateCheckbox(text, function() return db.settings[key] end, function()
				db.settings[key] = not db.settings[key]
				B.Update()
			end)
		end
		Toggle(L.BAR_COMPACT, "compact")
		Toggle(L.BAR_LOCK, "locked")
		Toggle(L.BAR_AUTOHIDE, "autoHide")
		root:CreateDivider()
		-- (the menu also opens from the minimap, where the window may be hidden)
		root:CreateCheckbox(L.SET_BAR, function() return frame ~= nil and frame:IsShown() end, function()
			B.Toggle()
			if not frame:IsShown() then ns.Print(L.BAR_HIDDEN) end
		end)
	end)
end

-- What unfolds under the buttons: { left, right } per line, "" for a gap
local MOST_ITEMS, MOST_FACTIONS = 10, 3
local function Part(rep, faction)
	local sum = 0
	for key, amount in pairs(rep or {}) do if ns.Rep.Name(key) == faction then sum = sum + amount end end
	return sum
end
local function Details(v)
	local lines = {}
	if v.kind == "battle" then
		if v.over then lines[1] = { L.RESULT, ns.UI.Result(v) } end
		lines[#lines + 1] = { L.HONOR, ns.Group(v.honor) }
		lines[#lines + 1] = { L.RANK_POINTS, ns.Group(v.rank) }
	end
	if not NoGold(v) then
		lines[#lines + 1] = { L.COIN, ns.Money(v.coin) }
		lines[#lines + 1] = { L.LOOT, ns.Money(v.loot) }
	end
	if v.quest > 0 then lines[#lines + 1] = { L.QUESTS, ns.Money(v.quest) } end
	lines[#lines + 1] = { L.TIME_ACTIVE, ns.Duration(T.cur == v and T.LiveActive(v) or v.active) }
	lines[#lines + 1] = { L.TIME_TOTAL, ns.Duration(v.total) }
	-- reputation by faction, and where it came from
	local reps = S.RepList(S.Rep(v))
	if #reps > 0 then lines[#lines + 1] = "" end
	for index = 1, math.min(#reps, MOST_FACTIONS) do
		local faction = reps[index][1]
		lines[#lines + 1] = { "|cffffffff" .. faction .. "|r", ns.RepText(reps[index][2]) }
		local items = ns.db.settings.repItems and Part(v.irep, faction) or 0
		if items >= 1 then
			local direct = Part(v.rep, faction)
			if math.abs(direct) >= 1 then lines[#lines + 1] = { "   " .. L.REP_DIRECT, ns.Gain(direct) } end
			lines[#lines + 1] = { "   " .. L.REP_ITEMS, ns.Gain(items) }
		end
	end
	if #reps > MOST_FACTIONS then lines[#lines + 1] = { L.MORE_ITEMS:format(#reps - MOST_FACTIONS), "" } end
	if ns.db.settings.repItems then
		local faction, paid, others = S.TopRep(v.paid or {})
		if faction then
			lines[#lines + 1] = { L.REP_PAID, ns.Gain(paid) .. (others > 0 and " (" .. L.REP_MORE:format(others) .. ")" or "") }
		end
	end
	-- every single cost
	if v.repair + v.use > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = { L.COSTS, ns.Money(Cost(v.repair + v.use)) }
		if v.repair > 0 then lines[#lines + 1] = { "   |cffffffff" .. L.REPAIR .. "|r", ns.MoneyShort(Cost(v.repair)) } end
		local used, rest = S.Used(v)
		for index = 1, math.min(#used, MOST_ITEMS) do
			local item = used[index]
			lines[#lines + 1] = { "   |cffffffff" .. item.count .. "x|r " .. ns.ItemText(item.id), ns.MoneyShort(Cost(item.value)) }
		end
		if #used > MOST_ITEMS then lines[#lines + 1] = { "   " .. L.MORE_ITEMS:format(#used - MOST_ITEMS), "" } end
		if rest > 0 then lines[#lines + 1] = { "   |cffffffff" .. L.CONSUMABLES .. "|r", ns.MoneyShort(Cost(rest)) } end
	end
	local items = S.Items(T.cur)
	if #items > 0 then lines[#lines + 1] = "" end
	for index = 1, math.min(#items, MOST_ITEMS) do
		local item = items[index]
		lines[#lines + 1] = { "|cffffffff" .. item.count .. "x|r " .. ns.ItemText(item.id), ns.MoneyShort(item.value) }
	end
	if #items > MOST_ITEMS then lines[#lines + 1] = { L.MORE_ITEMS:format(#items - MOST_ITEMS), "" } end
	return lines
end

function B.ToggleDetails()
	local settings = ns.db.settings
	settings.expanded = not settings.expanded
	B.Update()
end

-- Sign in the upper right corner: blinking red dot = running, gray pause sign = paused
local function CreateSign()
	local sign = CreateFrame("Frame", nil, frame)
	sign:SetSize(12, 12)
	sign:SetPoint("TOPRIGHT", -8, -7)
	sign.dot = sign:CreateTexture(nil, "OVERLAY")
	sign.dot:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") -- (a plain white disc)
	sign.dot:SetVertexColor(1, 0.16, 0.16)
	sign.dot:SetSize(10, 10)
	sign.dot:SetPoint("CENTER")
	sign.bars = {}
	for index, x in ipairs({ -3, 3 }) do
		local bar = sign:CreateTexture(nil, "OVERLAY")
		bar:SetColorTexture(0.68, 0.68, 0.71, 1)
		bar:SetSize(3, 10)
		bar:SetPoint("CENTER", x, 0)
		sign.bars[index] = bar
	end
	sign:SetScript("OnUpdate", function(self)
		-- (until the first loot the clock stands, and so does the dot)
		self.dot:SetAlpha(self.state == "running" and 0.25 + 0.75 * math.abs(math.sin(GetTime() * 2.6)) or 0.45)
	end)
	return sign
end

local EDGES = { running = { 0.95, 0.74, 0.2 }, waiting = { 0.45, 0.35, 0.1 }, paused = { 0, 0, 0 }, off = { 0, 0, 0 } }
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 }

local function SetState(state)
	if frame.state == state then return end
	frame.state, frame.sign.state = state, state
	local edge = EDGES[state]
	frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
	frame.sign:SetShown(state ~= "off")
	frame.sign.dot:SetShown(state ~= "paused")
	for _, bar in ipairs(frame.sign.bars) do bar:SetShown(state == "paused") end
end

-- One line of text, left and right. Lines are made as they are needed.
local function Row(index, y, left, right)
	local row = frame.rows[index]
	if not row then
		row = { left = W.Text(frame, "GameFontDisableSmall"), right = W.Text(frame, nil, "RIGHT") }
		row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
		frame.rows[index] = row
	end
	row.right:SetPoint("TOPRIGHT", -8, y)
	row.left:SetPoint("TOPLEFT", 8, y)
	row.left:SetText(left)
	row.right:SetText(right)
	row.left:Show()
	row.right:Show()
end

local function CreateButtons()
	local buttons = {}
	frame.buttons = buttons
	local function Button(name, text, width, onClick)
		local button = W.Button(frame, text, width, 20, onClick)
		button.label:SetPoint("LEFT", 3, 0)
		button.label:SetPoint("RIGHT", -3, 0)
		buttons[name] = button
		return button
	end
	local pause = Button("pause", L.PAUSE, 84, T.TogglePause)
	pause.label:SetPoint("LEFT", 19, 0)
	pause.label:SetJustifyH("LEFT")
	-- what a click does, as a sign: two bars, or a triangle made of ever shorter bars
	pause.signs = { pause = {}, play = {} }
	local function Bar(sign, x, width, height)
		local bar = pause:CreateTexture(nil, "OVERLAY")
		bar:SetColorTexture(0.86, 0.86, 0.88, 1)
		bar:SetSize(width, height)
		bar:SetPoint("LEFT", x, 0)
		sign[#sign + 1] = bar
	end
	Bar(pause.signs.pause, 7, 3, 9)
	Bar(pause.signs.pause, 12, 3, 9)
	for step = 0, 7 do Bar(pause.signs.play, 7 + step, 1.4, 10 - step * 1.25) end
	Button("diary", L.DIARY, 62, function() ns.UI.Toggle() end)
	local details = Button("details", L.DETAILS, 62, B.ToggleDetails)
	details.label:SetPoint("RIGHT", -14, 0)
	details.arrow = details:CreateTexture(nil, "OVERLAY")
	details.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow") -- (points to the right)
	details.arrow:SetSize(11, 11)
	details.arrow:SetPoint("RIGHT", -3, 0)
	local menu = Button("menu", "", 24, function(self) Menu(self) end)
	for index = -1, 1 do
		local line = menu:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(0.86, 0.86, 0.88, 1)
		line:SetSize(10, 1)
		line:SetPoint("CENTER", 0, index * 4)
	end
	W.Tooltip(menu, L.MENU)
end

local function Create()
	frame = CreateFrame("Button", "FarmDiaryBar", UIParent, "BackdropTemplate")
	frame:SetBackdrop(BACKDROP)
	frame:SetBackdropColor(0.055, 0.06, 0.075, 0.9)
	frame:SetSize(WIDTH, 60)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:RegisterForClicks("RightButtonUp")
	frame:SetScript("OnDragStart", function(self) if not ns.db.settings.locked then self:StartMoving() end end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		-- keep the upper left corner, so that the window grows downwards
		ns.db.bar.x, ns.db.bar.y = self:GetLeft(), self:GetTop()
		B.Place()
	end)
	frame:SetScript("OnClick", Menu)

	frame.sign = CreateSign()
	frame.time = W.Text(frame, nil, "RIGHT")
	frame.time:SetPoint("TOPRIGHT", -26, -7)
	frame.place = W.Text(frame, "GameFontNormalSmall")
	frame.place:SetPoint("TOPLEFT", 8, -7)
	frame.place:SetPoint("RIGHT", frame.time, "LEFT", -6, 0)
	frame.rate = W.Text(frame, "GameFontHighlightLarge")
	frame.rate:SetPoint("TOPLEFT", 8, -23)
	frame.net = W.Text(frame, "GameFontHighlight", "RIGHT")
	frame.net:SetPoint("TOPRIGHT", -8, -26)
	frame.rows = {}
	CreateButtons()
	B.Place()
end

function B.Place()
	local position = ns.db.bar
	frame:SetScale(ns.db.settings.barScale / 100)
	frame:ClearAllPoints()
	if position.x then frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
	else frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -220) end
end

local peek -- shown by hand although it would hide itself here

function B.Update()
	local v, settings = T.View(), ns.db.settings
	B.UpdateBroker(v)
	if v then peek = nil end
	if not settings.bar or (settings.autoHide and not v and not peek) then
		if frame then frame:Hide() end
		return
	end
	if not frame then Create() end
	frame:Show()
	SetState(not v and "off" or (T.paused and "paused" or (T.IsWaiting() and "waiting" or "running")))
	frame.place:SetText(v and S.Name(v) or L["WHY_" .. (T.why or "unknown"):upper()])

	local compact, buttons = settings.compact, frame.buttons
	local seconds = v and S.Time(v) or 0
	local rate, net = "", ""
	if v then rate, net = Headline(v) end
	frame.rate:SetShown(not compact)
	frame.net:SetShown(not compact)
	frame.rate:SetText(rate)
	frame.net:SetText(net)
	frame.time:SetText(compact and rate or (v and (T.paused and L.PAUSED .. "  " or "") .. ns.Clock(seconds) or ""))
	for _, name in ipairs({ "pause", "diary", "details" }) do buttons[name]:SetShown(not compact) end
	buttons.menu:ClearAllPoints()

	local used, y = 0, v and -45 or -24
	if compact then
		-- one line: only the menu is left as a button, everything else is in there
		frame.time:SetPoint("TOPRIGHT", -54, -7)
		buttons.menu:SetPoint("TOPRIGHT", -25, -3)
		y = -21
	else
		frame.time:SetPoint("TOPRIGHT", -26, -7)
		if v then
			for _, line in ipairs(B.LINES) do
				local text, title
				if settings.lines[line[1]] then text, title = line[3](v) end
				if text then
					used = used + 1
					Row(used, y, title or line[2], text)
					y = y - 14
				end
			end
		end
		y = y - 3
		local open = settings.expanded and v ~= nil
		buttons.pause:Set(T.paused and L.RESUME or L.PAUSE)
		buttons.pause:SetEnabled(v ~= nil)
		for name, sign in pairs(buttons.pause.signs) do
			for _, bar in ipairs(sign) do
				bar:SetShown((name == "play") == T.paused)
				bar:SetAlpha(v and 1 or 0.4)
			end
		end
		buttons.details:SetEnabled(v ~= nil)
		buttons.details:Select(open)
		buttons.details.arrow:SetRotation(open and math.pi / 2 or -math.pi / 2)
		local x = 8
		for _, name in ipairs({ "pause", "diary", "details", "menu" }) do
			buttons[name]:SetPoint("TOPLEFT", x, y)
			x = x + buttons[name]:GetWidth() + 4
		end
		y = y - 24
		if open then
			y = y - 3
			for _, line in ipairs(Details(v)) do
				if line == "" then
					y = y - 6
				else
					used = used + 1
					Row(used, y, line[1], line[2])
					y = y - 14
				end
			end
		end
	end
	for index = used + 1, #frame.rows do
		frame.rows[index].left:Hide()
		frame.rows[index].right:Hide()
	end
	frame:SetHeight(-y + 5)
end

-- Shows or hides the window. Judged by what is on the screen, not by the setting.
function B.Toggle(on)
	if on == nil then on = not (frame and frame:IsShown()) end
	ns.db.settings.bar, peek = on, on
	B.Update()
	if ns.UI.IsOpen() then ns.UI.Refresh() end
end

---------------------------------------------------------------------------
-- Minimap button and data for display bars (Titan Panel, ...)
---------------------------------------------------------------------------

local object
function B.UpdateBroker(v)
	if not object then return end
	local text = v and (v.kind == "battle" and Headline(v) or S.Time(v) >= 30 and ns.MoneyShort(S.Rate(v)) .. "/" .. L.HOUR) or "-"
	if text ~= object.text then object.text = text end
end

function B.StartBroker()
	local broker = LibStub("LibDataBroker-1.1", true)
	if not broker then return end
	object = broker:NewDataObject("Farm Diary", {
		type = "data source", label = "Farm Diary", text = "-", icon = ns.Alerts.ICON,
		OnClick = function(self, mouse)
			if mouse == "RightButton" then Menu(self) else B.Toggle() end
		end,
		OnTooltipShow = function(tip)
			tip:AddLine("Farm Diary", 1, 1, 1)
			local v = T.View()
			if v then tip:AddLine(S.Name(v) .. ": " .. (v.kind == "battle" and Headline(v) or ns.MoneyShort(S.Net(v))) .. ", " .. ns.Duration(S.Time(v))) end
			tip:AddLine(L.MINIMAP_LEFT, 0.5, 0.75, 0.6)
			tip:AddLine(L.MINIMAP_RIGHT, 0.5, 0.75, 0.6)
		end,
	})
	local icon = LibStub("LibDBIcon-1.0", true)
	if icon then icon:Register("Farm Diary", object, ns.db.minimap) end
end

function B.ShowMinimap(on)
	ns.db.minimap.hide = not on
	local icon = LibStub("LibDBIcon-1.0", true)
	if icon then icon[on and "Show" or "Hide"](icon, "Farm Diary") end
end
