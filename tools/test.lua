-- Offline tests with a mocked game. Run from the repo: luajit tools/test.lua
local G = dofile("tools/mock.lua")
local write = io.write
local failed, passed = 0, 0
local function Is(what, got, want)
	if got == want then passed = passed + 1 return end
	failed = failed + 1
	write(("FAILED %s: got %s, want %s\n"):format(what, tostring(got), tostring(want)))
end
local ns
local function Fresh() FarmDiaryDB = nil G.instance, G.combat, G.speed, G.guid, G.group, G.afk, G.taxi = nil, false, 0, nil, 1, false, false
	G.zone = { map = 1449, name = "Un'Goro Crater" } G.unloaded = {} G.repair = 0 G.bags = {} G.money = 5000000 G.char = "Tester Example" ns = G.Load() end
local function Reload() G.Event("PLAYER_LOGOUT") ns = G.Load() end
local function Entries() return ns.db.entries end
local function Fight(seconds) G.combat = true G.Wait(seconds) G.combat = false end
local function Creature(inst, copy) G.guid = ("Creature-0-1-%d-%s-9000-000001"):format(inst, copy) G.Event("PLAYER_TARGET_CHANGED") end

-- texts: every language has valid keys and the same placeholders in the same order
do
	local function Spec(s) local out = {} for f in s:gsub("%%%%", ""):gmatch("%%[%+%d]*([%a])") do out[#out + 1] = f end return table.concat(out) end
	local base = {}
	assert(loadfile("Locales/enUS.lua"))("x", base)
	for _, locale in ipairs({ "deDE", "frFR", "esES", "ptBR", "ruRU" }) do
		G.locale = locale
		local other = { L = {} }
		assert(loadfile("Locales/" .. locale .. ".lua"))("x", other)
		for key, text in pairs(other.L) do
			if not base.L[key] then Is(locale .. " unknown key " .. key, true, false)
			elseif not key:find("^DATE_") then
				if Spec(text) ~= Spec(base.L[key]) then Is(locale .. " placeholders " .. key, Spec(text), Spec(base.L[key])) end
			end
		end
		for key, text in pairs(base.L) do
			if #text > 14 and not other.L[key] and not key:find("^SOURCE") then Is(locale .. " missing " .. key, nil, "a text") end
		end
	end
	G.locale = "enUS"
	-- every key used in the code exists
	for line in io.lines("FarmDiary.toc") do
		local file = line:match("^(%S+%.lua)%s*$")
		if file and not file:find("^L[io][bc]") then
			for key in io.open((file:gsub("\\", "/"))):read("*a"):gmatch("%f[%w]L%.([A-Z_%d]+)") do
				if not base.L[key] then Is("text " .. key, nil, "a text") end
			end
		end
	end
end

-- a zone: nothing looted, no entry; travel and the way back do not count; short trips continue
Fresh()
G.speed = 7 G.Wait(300)
G.Go(1450, "Moonglade") G.Wait(400)
Is("no loot, no entry", #Entries(), 0)
G.Go(1449, "Un'Goro Crater")
G.Wait(200)
Fight(60) G.Loot(13464, 2, 11993)
Is("herb kind", ns.db.itemCat[13464], "herb")
G.Wait(120) G.Loot(13464, 1, 2366)
G.Go(1450, "Moonglade") G.Wait(100) G.Go(1449, "Un'Goro Crater")
Is("continued", ns.Tracker.cur.loot, 3 * 8550)
Fight(30) G.Loot(14047, 4)
G.Wait(100)
G.Go(1450, "Moonglade") G.Wait(200)
Is("one entry", #Entries(), 1)
local e = Entries()[1]
Is("loot", e.loot, 3 * 8550 + 4 * 1425)
Is("place", ns.Store.Name(e), "Un'Goro Crater")
Is("active", math.abs(e.active - (30 + 60 + 120 + 30)) <= 3, true)
Is("total about whole stay", e.total > 500 and e.total < 530, true)
local a = 0 for _, s in pairs(ns.Store.Unpack(e.log)) do a = a + s.a end
Is("log knows active time", a, e.active)

-- idle time does not count
Fresh() G.speed = 0
Fight(60) G.Loot(13464) G.Wait(1000) Fight(60) G.Loot(13464)
ns.Tracker.Finish()
Is("idle", math.abs(Entries()[1].active - 120) <= 3, true)

-- flight: the clock stands, zones below get no entry, a landing in the same zone continues
Fresh()
Fight(60) G.Loot(13464, 1)
do
	local cur, active, total = ns.Tracker.cur
	G.speed, G.taxi = 30, true G.Wait(3)
	Is("in flight", ns.Tracker.cur, nil) Is("why flight", ns.Tracker.why, "flight")
	active, total = cur.active, cur.total
	G.Go(1450, "Moonglade") G.Wait(60)
	Is("zone below", ns.Tracker.cur, nil)
	Is("only the farmed zone is parked", #ns.Tracker.parked, 1)
	G.zone = { map = 1449, name = "Un'Goro Crater" } G.Wait(60)
	Is("flight does not count", cur.active == active and cur.total == total, true)
	G.speed, G.taxi = 0, false G.Wait(3)
	Is("landed, continued", ns.Tracker.cur, cur) Is("running again", ns.Tracker.paused, false)
	ns.Tracker.TogglePause() G.taxi = true G.Wait(20) G.taxi = false G.Wait(3)
	Is("pause by hand survives the flight", ns.Tracker.cur == cur and ns.Tracker.paused, true)
	ns.Tracker.TogglePause()
	-- landing somewhere else: a new visit, the old one is written after its grace period
	G.taxi = true G.Wait(100) G.Go(1450, "Moonglade") G.taxi = false G.Wait(200)
	Is("new place after the flight", ns.Tracker.cur and ns.Tracker.cur.key, "z1450") Is("old entry saved", #Entries(), 1)
end

-- city: nothing is tracked
Fresh() G.Go(1453, "Stormwind") G.Loot(13464) G.Wait(5)
Is("city", ns.Tracker.cur, nil) Is("why", ns.Tracker.why, "city")

-- a dungeon run with a corpse run and a reload is one entry
Fresh()
G.Enter(429, "Dire Maul") Creature(429, "77") G.group = 5
Fight(300) G.Event("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 20 Silver, 5 Copper.")
G.Event("ENCOUNTER_END", 345, "Alzzin", 1, 5, 1) G.Event("PLAYER_DEAD")
G.Go(1444, "Feralas") G.Wait(240)
G.Enter(429, "Dire Maul") G.Wait(10)
Is("kept apart until known", ns.Tracker.cur.prev ~= nil, true)
Is("view adds up", ns.Tracker.View().coin, 12005)
G.Loot(12363)
Creature(429, "77")
Is("joined", ns.Tracker.cur.prev, nil)
Reload()
Is("after reload", ns.Tracker.cur.coin, 12005)
Fight(50)
G.Go(1444, "Feralas") G.Wait(1300)
Is("one run", #Entries(), 1)
e = Entries()[1]
Is("run money", e.coin, 12005) Is("run loot", e.loot, 247000) Is("run boss", e.bosses[1][1], "Alzzin") Is("run deaths", e.deaths, 1) Is("run group", e.grp, 5)
Is("run time", math.abs(e.active - 600) <= 4, true) Is("run total", math.abs(e.total - 600) <= 4, true)
Is("one dungeon used", #ns.db.locks, 1)

-- the result is known at the exit, although the run may still go on
Fresh()
G.Enter(429, "Dire Maul") Creature(429, "5") Fight(200) G.Loot(12363) G.prints = {} G.Go(1444, "Feralas")
Is("told at the exit", #G.prints, 1) Is("listed at once", #ns.UI.Entries(), 1) Is("not saved yet", #Entries(), 0)
G.Wait(60) G.Enter(429, "Dire Maul") G.Wait(20) G.Go(1444, "Feralas") G.Wait(30) G.Enter(429, "Dire Maul") Fight(20) Creature(429, "5")
G.Go(1444, "Feralas") G.prints = {} G.Wait(1300)
Is("one run after three visits", #Entries(), 1) Is("told once", #G.prints, 0) Is("time of three visits", math.abs(Entries()[1].active - 330) <= 5, true)

-- reset and back in: two entries; recognised by the message ...
Fresh()
G.Enter(429, "Dire Maul") Fight(200) G.Loot(12363) G.Go(1444, "Feralas") G.Wait(20)
G.Event("CHAT_MSG_SYSTEM", "Dire Maul has been reset.")
Is("reset closes", #Entries(), 1)
G.Enter(429, "Dire Maul") Fight(200) G.Loot(12363) ns.Tracker.Finish()
Is("second run", #Entries(), 2)
local runs, span = ns.Store.Series(Entries()[1])
Is("series", #runs, 2) Is("series span", math.abs(span - 420) <= 4, true)
-- ... or, if that was hidden, by the creatures inside
Fresh()
G.Enter(429, "Dire Maul") Creature(429, "1") Fight(200) G.Loot(12363) G.Go(1444, "Feralas") G.Wait(60)
G.Event("CHAT_MSG_SYSTEM", G.SECRET)
G.Enter(429, "Dire Maul") Fight(30) G.Loot(14047, 2) Creature(429, "2")
Is("new copy closes the old", #Entries(), 1) Is("old loot", Entries()[1].loot, 247000)
Is("old time without way", math.abs(Entries()[1].active - 200) <= 2, true)
Is("new loot", ns.Tracker.cur.loot, 2850) Is("two dungeons used", #ns.db.locks, 2)

-- hidden chat lines: the loot window and the money change step in
Fresh()
G.Enter(429, "Dire Maul") Fight(20)
G.loot = { { 12363, 1 }, { 14047, 3 } }
G.Event("LOOT_READY") G.Event("LOOT_OPENED")
G.Event("LOOT_SLOT_CLEARED", 1) G.Event("CHAT_MSG_LOOT", G.SECRET)
G.Event("CHAT_MSG_LOOT", G.SECRET) G.Event("LOOT_SLOT_CLEARED", 2)
Is("hidden loot", ns.Tracker.cur.loot, 247000 + 3 * 1425)
G.money = G.money + 500 G.Event("PLAYER_MONEY") G.Event("CHAT_MSG_MONEY", G.SECRET)
G.Wait(3)
G.Event("CHAT_MSG_MONEY", G.SECRET) G.money = G.money + 70 G.Event("PLAYER_MONEY")
Is("hidden money", ns.Tracker.cur.coin, 570)
G.Wait(3) G.Event("LOOT_ITEM_ROLL_WON", G.Link(12811), 1) Is("roll won, line readable", ns.Tracker.cur.loot, 251275)
G.Event("CHAT_MSG_LOOT", G.SECRET) G.Event("LOOT_ITEM_ROLL_WON", G.Link(12811), 1) Is("roll won, line hidden", ns.Tracker.cur.loot, 251275 + 380000)

-- values: vendor for bound and grey items and green gear, other players' loot ignored
Fresh() Fight(5)
G.Loot(11815) G.Loot(18945) G.Loot(15000)
Is("vendor values", ns.Tracker.cur.loot, 10000 + 900 + 6000)
G.Event("CHAT_MSG_LOOT", "Someone receives loot: " .. G.Link(12363) .. ".")
Is("not mine", ns.Tracker.cur.loot, 16900)
ns.db.prices[12811] = 5 ns.db.ignoredItems[12363] = true
G.Loot(12811, 2) G.Loot(12363) Is("own price, ignored", ns.Tracker.cur.loot, 16910)
G.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 13262) G.Loot(14047) Is("disenchanting is no loot", ns.Tracker.cur.loot, 16910)
G.Wait(5) G.unloaded[14047] = true G.Loot(14047) Is("waits for item data", ns.Tracker.cur.loot, 16910)
G.unloaded = {} G.Wait(2) Is("then counts", ns.Tracker.cur.loot, 16910 + 1425)
ns.db.prices[12811] = nil ns.Capture.Revalue() Is("valued again", ns.Tracker.cur.loot, 16900 + 760000 + 1425)

-- quests, experience, reputation, consumables, repairs
Fresh() G.bags = { { 13446, 5 } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2)
Fight(10)
G.Event("QUEST_TURNED_IN", 1, 900, 5000) G.xp = 400 G.Event("PLAYER_XP_UPDATE") G.xp, G.xpMax = 100, 1200
local level = UnitLevel UnitLevel = function() return 61 end G.Event("PLAYER_XP_UPDATE") UnitLevel = level
Is("xp over a level", ns.Tracker.cur.xp, 400 + 600 + 100)
G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Argent Dawn increased by 25.") Is("reputation", ns.Tracker.cur.rep["Argent Dawn"], 25)
G.bags = { { 13446, 4 } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2) Is("potion used", ns.Tracker.cur.use, 12000)
G.Event("MERCHANT_SHOW") G.bags = {} G.Event("BAG_UPDATE_DELAYED") G.Wait(2) Is("sold, not used", ns.Tracker.cur.use, 12000)
G.Event("MERCHANT_CLOSED") G.Wait(3)
G.repair = 8000 G.Event("MERCHANT_SHOW") G.repair = 0 G.money = G.money - 8000 G.Event("PLAYER_MONEY") Is("repair", ns.Tracker.cur.repair, 8000)
G.Event("MERCHANT_CLOSED") G.Wait(3)
ns.Tracker.Finish() Is("quest gold alone is no entry", #Entries(), 0)

-- relog after a long break closes the visit; other characters' visits are closed too
Fresh() Fight(60) G.Loot(12363) G.Event("PLAYER_LOGOUT") G.ticker = nil G.now = G.now + 600
ns = G.Load() Is("short break goes on", ns.Tracker.cur.loot, 247000) Is("break is no time", ns.Tracker.cur.total <= 62, true)
G.Event("PLAYER_LOGOUT") G.now = G.now + 4000 G.char = "Other Example"
ns = G.Load() Is("other character", #Entries(), 1) Is("belongs to", Entries()[1].char, "Tester Example")

-- merge, split, remove, delete
Fresh()
Fight(400) G.Loot(12363) ns.Tracker.Finish() G.Wait(5) Fight(700) G.Loot(14047, 2) G.Event("CHAT_MSG_MONEY", "You loot 3 Silver") ns.Tracker.Finish()
Is("two", #Entries(), 2)
local before = ns.Store.Sum(Entries())
local m = ns.Store.Merge({ Entries()[1].id, Entries()[2].id })
Is("merged", #Entries(), 1) Is("merged value", ns.Store.Net(m), before.net) Is("merged time", m.active, before.time)
local x, y = ns.Store.Split(m.id, 2)
Is("split", #Entries(), 2) Is("split value", ns.Store.Net(x) + ns.Store.Net(y), before.net) Is("split time", x.active + y.active, before.time)
ns.Store.RemoveItem(x.id, 12363) Is("item removed", x.loot, 0)
local gone = ns.Store.Delete(x.id) Is("deleted", #Entries(), 1) ns.Store.Restore(gone) Is("restored", Entries()[1], gone)
Is("csv lines", select(2, ns.Store.CSV(Entries()):gsub("\n", "")), 2)

-- money text
Is("parse 1", ns.ParseMoney("12g 50s"), 125000) Is("parse 2", ns.ParseMoney("12,5"), 125000) Is("parse 3", ns.ParseMoney("abc"), nil) Is("parse 4", ns.ParseMoney("80s"), 8000)
Is("parse back", ns.ParseMoney(ns.MoneyInput(1234567)), 1234567)
-- word order of other languages
local match = ns.Matcher("%2$d of %1$s") Is("order", select(2, match("5 of cloth")), "5")
Is("coins", ns.Capture.ParseCoins("2 Gold, 3 Silver, 4 Copper"), 20304)

-- the interface: every tab, menu and dialog without errors
Fresh()
for i = 1, 6 do Fight(400) G.Loot(12363) G.Loot(13464, 3, 2366) ns.Tracker.Finish() G.Wait(700) end
G.Enter(429, "Dire Maul") Fight(400) G.Loot(12363) ns.Tracker.Finish()
Fight(20) G.Loot(14047, 3)
local function Each(frame, f) f(frame) for _, kid in ipairs(frame.kids) do Each(kid, f) end end
local function Click(root)
	local list = {}
	Each(root, function(r) if r.scripts.OnClick and r.shown and r.enabled then list[#list + 1] = r end end)
	for _, r in ipairs(list) do for _, mouse in ipairs({ "LeftButton", "RightButton" }) do
		r:Fire("OnEnter") r:Fire("OnClick", mouse) r:Fire("OnLeave")
		if FarmDiaryWindow then FarmDiaryWindow:Fire("OnUpdate", 0) end
	end end
end
for _, tab in ipairs(ns.UI.order) do
	ns.UI.Open(tab)
	Is("open " .. tab, ns.UI.IsOpen(), true)
end
local count = #Entries()
for _, tab in ipairs(ns.UI.order) do ns.UI.Open(tab) Click(ns.UI.tabs[tab].page) end
ns.UI.Open("TAB_HISTORY")
Is("clicking deletes nothing without asking", #Entries(), count)
FarmDiaryBar:Fire("OnClick", "RightButton")
for _, f in pairs(G.menu) do if f then f() end end
ns.Alerts.Share(Entries()[1], "/p ") Is("share", G.chat:find("^/p Farm Diary: Un'Goro Crater") ~= nil, true)
for _, word in ipairs({ "", "bar", "pause", "finish", "history", "places", "settings", "help" }) do SlashCmdList.FARMDIARY(word) end

-- the small window: its buttons, its states, the minimap button
Fresh()
Fight(40) for _, id in ipairs({ 13464, 13466, 12363, 14047 }) do G.Loot(id) end G.Wait(1)
local bar = FarmDiaryBar
local function Shown() local n = 0 for _, row in ipairs(bar.rows) do if row.left.shown then n = n + 1 end end return n end
local function Press(name) Is(name .. " can be pressed", bar.buttons[name].shown and bar.buttons[name].enabled, true) bar.buttons[name]:Fire("OnClick", "LeftButton") end
Is("running", bar.state, "running") Is("dot", bar.sign.dot.shown, true)
local low, high = 1, 0 for _ = 1, 40 do G.fraction = (G.fraction or 0) + 0.1 bar.sign:Fire("OnUpdate", 0.1) low, high = math.min(low, bar.sign.dot.alpha), math.max(high, bar.sign.dot.alpha) end
Is("blinks", low < 0.35 and high > 0.95, true)
local closed, height = Shown(), bar.h
Press("details") Is("unfolded", Shown() >= closed + 8, true) Is("grew", bar.h > height + 100, true)
Press("details") Is("folded", Shown(), closed) Is("shrank", bar.h, height)
Press("pause") Is("paused", ns.Tracker.paused, true) Is("pause state", bar.state, "paused") Is("pause sign", bar.sign.bars[1].shown and not bar.sign.dot.shown, true)
Is("button says resume", bar.buttons.pause.label.text, ns.L.RESUME)
Is("play sign", bar.buttons.pause.signs.play[1].shown and not bar.buttons.pause.signs.pause[1].shown, true)
Press("pause") Is("resumed", bar.state, "running")
Press("diary") Is("diary opens", ns.UI.IsOpen(), true) Press("diary") Is("diary closes", ns.UI.IsOpen(), false)
G.menu = nil Press("menu") Is("menu", G.menu ~= nil, true)
G.Wait(200) Is("idle", bar.state, "idle")
ns.db.settings.compact = true ns.Bar.Update() Is("one line", bar.h < 30, true) Press("menu") ns.db.settings.compact = false
Is("minimap button", G.icon, true)
G.broker.OnClick(nil, "LeftButton") Is("left hides", bar.shown, false) G.broker.OnClick(nil, "LeftButton") Is("left shows", bar.shown, true)
G.menu = nil G.broker.OnClick(bar, "RightButton") Is("right opens the menu", G.menu ~= nil and G.menu[ns.L.PAUSE] ~= nil, true)
G.menu[ns.L.OPEN_DIARY]() Is("menu opens the diary", ns.UI.IsOpen(), true) ns.UI.Toggle()
G.menu[ns.L.SET_BAR]() Is("menu hides the window", bar.shown, false) G.menu[ns.L.SET_BAR]() Is("menu shows the window", bar.shown, true)
G.broker.OnTooltipShow(GameTooltip)
ns.Bar.ShowMinimap(false) Is("minimap button hidden", G.icon, false) Is("stays hidden", ns.db.minimap.hide, true)
G.Go(1453, "Stormwind") Is("city state", bar.state, "off") Is("no pause in a city", bar.buttons.pause.enabled, false)
ns.db.settings.autoHide = true ns.Bar.Update() Is("hides itself", bar.shown, false)
G.broker.OnClick(nil, "LeftButton") G.Wait(3) Is("shown by hand", bar.shown, true)

-- thousands of entries stay quick
Fresh()
math.randomseed(1)
for i = 1, 5000 do
	local v = { b = {} }
	for s = 0, 8 do local slice = ns.Store.Slice(v.b, s) slice.a = 300 slice.c = math.random(5000)
		for _, id in ipairs({ 13466, 13464, 12363, 14047 }) do ns.Store.AddItem(slice, id, math.random(9), math.random(90000), 500) end end
	ns.db.entries[i] = { id = i, kind = "zone", key = "z" .. (i % 40), char = "Tester Example", start = G.now - (5000 - i) * 4000, stop = G.now - (5000 - i) * 4000 + 2700,
		total = 2700, active = 2700, coin = 20000, loot = 900000, vendor = 5000, quest = 0, repair = 0, use = 0, xp = 0, kills = 5, deaths = 0, grp = 1, log = ns.Store.Pack(v.b) }
	ns.db.places["z" .. (i % 40)] = { name = "Zone " .. (i % 40), kind = "zone" }
end
ns.db.nextID = 5000
ns.UI.filter.period = 0
local function Clock(what, limit, f) local t = os.clock() f() t = os.clock() - t Is(what .. " in time (" .. ("%.0f ms"):format(t * 1000) .. ")", t < limit, true) write(("  %-22s %4.0f ms\n"):format(what, t * 1000)) end
Clock("one tick", 0.01, function() G.ticker() end)
Fight(30) G.Loot(12363)
Clock("save an entry", 0.15, function() ns.Tracker.Finish() end)
for _, tab in ipairs(ns.UI.order) do Clock(tab, 0.5, function() ns.UI.Open(tab) end) end
Clock("redraw overview", 0.3, function() ns.UI.Open("TAB_OVERVIEW") end)
Clock("strip old", 1, function() ns.Store.StripOld() end)
Is("stripped", ns.db.entries[1].log, nil) Is("still knows kinds", next(ns.db.entries[1].cats) ~= nil, true)

write(("%d checks passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
