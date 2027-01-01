-- Farm Diary: start, saved data, slash commands
local ADDON, ns = ...
local L = ns.L

ns.ADDON_TITLE = "Farm Diary"

local DEFAULTS = {
	version = 2, nextID = 0,
	entries = {}, places = {}, chars = {}, live = {}, locks = {}, itemCat = {},
	prices = {}, ignoredItems = {}, ignoredPlaces = {}, minimap = {}, bar = {},
	settings = {
		source = "auto", tsmSource = "dbmarket", greenGear = "vendor", ahCut = true, countQuests = true, deductCosts = true, repItems = true,
		quality = { [0] = "vendor", [1] = "market", [2] = "market", [3] = "market", [4] = "market" },
		timeBase = "active", zoneGrace = 3, runGrace = 20, minTime = 0, minValue = 0, travel = false, keepItems = 2000,
		bar = true, barScale = 100, compact = false, expanded = false, locked = false, autoHide = false,
		lines = { average = true, loot = true, vendor = false, costs = true, kills = false, xp = false, rank = true, rep = true, limit = true, goal = true },
		chat = true, records = true, sound = true, limitWarning = true, dropAlert = 5,
	},
}

-- WoW Forever has no realms, characters are told apart by their surname
local function CharKey()
	if RegionalUniqueNamesEnabled and ns.Call(RegionalUniqueNamesEnabled) then
		local name, surname = UnitNameUnmodified("player")
		if surname and surname ~= "" then return name .. " " .. surname end
		return name
	end
	return UnitName("player") .. "-" .. (GetRealmName() or "")
end

local function Start()
	ns.charKey = CharKey()
	local char = ns.db.chars[ns.charKey] or {}
	ns.db.chars[ns.charKey] = char
	char.class = select(2, UnitClass("player"))
	ns.Tracker.Load()
	ns.Capture.Start()
	ns.Rep.Start()
	ns.Bar.StartBroker()
	ns.Tracker.Update()
	ns.Bar.Update()
	local ticks = 0
	C_Timer.NewTicker(1, function()
		ticks = ticks + 1
		ns.Tracker.Tick()
		ns.Capture.Tick()
		ns.Rep.Tick()
		-- (the zone events sometimes come before the map knows the new zone)
		if ticks % 2 == 0 then ns.Tracker.Update() end
		-- (keeps the running entry in the open history up to date)
		if ticks % 5 == 0 and ns.UI.IsOpen() and ns.UI.current == "TAB_HISTORY" then ns.UI.Refresh() end
		if ticks % 30 == 0 then ns.Alerts.CheckGoal() end
		ns.Bar.Update()
	end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" then
		if name ~= ADDON then return end
		local old = FarmDiaryDB and FarmDiaryDB.version or 3
		FarmDiaryDB = ns.Fill(FarmDiaryDB or {}, DEFAULTS)
		ns.db = FarmDiaryDB
		-- 2: the reputation line, off so far, is shown wherever there is any reputation
		if old < 2 then ns.db.settings.lines.rep = true end
		-- 3: so are the costs, the gold per hour cannot be understood without them
		if old < 3 then ns.db.version, ns.db.settings.lines.costs = 3, true end
	elseif event == "PLAYER_LOGIN" then
		Start()
	elseif event == "PLAYER_LOGOUT" then
		if ns.charKey then ns.Tracker.Logout() end
	elseif ns.charKey then
		if event == "PLAYER_ENTERING_WORLD" then ns.Tracker.Loaded() end
		ns.Tracker.Update()
	end
end)

SLASH_FARMDIARY1 = "/farmdiary"
SLASH_FARMDIARY2 = "/fdiary"
SlashCmdList.FARMDIARY = function(text)
	text = strtrim(text or ""):lower()
	if text == "" then ns.UI.Toggle()
	elseif text == "bar" then ns.Bar.Toggle()
	elseif text == "pause" then ns.Tracker.TogglePause()
	elseif text == "finish" or text == "new" then ns.Tracker.Finish()
	elseif text == "history" then ns.UI.Open("TAB_HISTORY")
	elseif text == "places" then ns.UI.Open("TAB_PLACES")
	elseif text == "settings" or text == "config" then ns.UI.Open("TAB_SETTINGS")
	else ns.Print(L.SLASH_HELP) end
end
