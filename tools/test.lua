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
local function Fresh() FarmDiaryDB = nil G.instance, G.combat, G.speed, G.guid, G.group, G.afk, G.taxi, G.dead = nil, false, 0, nil, 1, false, false, false
	G.zone = { map = 1449, name = "Un'Goro Crater" } G.unloaded = {} G.gear, G.noPrice, G.match = {}, nil, nil G.bags = {} G.money = 5000000 G.char = "Tester Example" ns = G.Load() end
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
Is("active", math.abs(e.active - (30 + 120 + 30)) <= 3, true)
Is("total about whole stay", e.total > 500 and e.total < 530, true)
local a = 0 for _, s in pairs(ns.Store.Unpack(e.log)) do a = a + s.a end
Is("log knows active time", a, e.active)

-- waiting for a respawn counts, the time before the first and after the last loot does not
Fresh() G.speed = 0
Fight(60) Is("clock waits for loot", ns.Tracker.cur.active, 0) Is("waiting", ns.Tracker.IsWaiting(), true)
G.Loot(13464) Is("not waiting", ns.Tracker.IsWaiting(), false) G.afk = true G.Wait(1000) G.afk = false Fight(60) G.Loot(13464)
G.Wait(500) Is("goes on after the last loot", math.abs(ns.Tracker.LiveActive(ns.Tracker.cur) - 1590) <= 3, true)
ns.Tracker.Finish()
Is("respawn counts", math.abs(Entries()[1].active - 1090) <= 3, true)
-- leaving cuts the end off, but coming back and looting brings it back
Fresh() G.Loot(13464) G.Wait(100) G.Loot(13464) G.Wait(400)
do
	local cur = ns.Tracker.cur
	G.Go(1450, "Moonglade") Is("cut at the exit", math.abs(cur.active - 100) <= 3, true)
	G.Wait(60) G.Go(1449, "Un'Goro Crater") G.Wait(10) G.Loot(13464) G.Go(1450, "Moonglade") G.Wait(200)
	Is("was in between", math.abs(Entries()[1].active - 510) <= 4, true)
	local sum = 0 for _, s in pairs(ns.Store.Unpack(Entries()[1].log)) do sum = sum + s.a end Is("log fits", sum, Entries()[1].active)
end
-- everything from the arrival to the exit, if wanted
Fresh() ns.db.settings.travel = true G.Wait(100) G.Loot(13464) G.Wait(300) ns.Tracker.Finish() Is("whole stay", math.abs(Entries()[1].active - 400) <= 3, true)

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
Is("the old one is not shown as running", ns.Tracker.cur.coin, 0) Is("but still listed", #ns.Tracker.Open() == 1 and ns.Tracker.Open()[1].coin, 12005)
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
Is("run time", math.abs(e.active - 280) <= 4, true) Is("run total", math.abs(e.total - 600) <= 4, true)
Is("one dungeon used", #ns.db.locks, 1)

-- dead: the run stays open however long the way back takes, even if the copy got a new number
local function Die() G.dead = true G.Event("PLAYER_DEAD") end
local function Revive() G.dead = false end
for _, kind in ipairs({ "party", "raid" }) do
	Fresh()
	local function In() G.instance = { id = 429, name = "Dire Maul", type = kind } G.Event("PLAYER_ENTERING_WORLD") end
	In() Creature(429, "77") Fight(100) G.Loot(12363) Fight(50)
	local cur = ns.Tracker.cur
	Die() G.Go(1444, "Feralas") G.Wait(900) G.Go(1449, "Un'Goro Crater") G.Wait(1000)
	Is(kind .. " still open", ns.Tracker.cur, cur) Is(kind .. " nothing parked", #ns.Tracker.parked, 0)
	Reload() cur = ns.Tracker.cur Is(kind .. " open after a reload", cur.key, "i429") G.Wait(5)
	In() Revive() G.Wait(3) Creature(429, "78")
	Is(kind .. " same run", ns.Tracker.cur, cur) Is(kind .. " new number", cur.uid, "78") Is(kind .. " alive", cur.died, nil)
	G.Loot(12363) G.Go(1444, "Feralas") G.Wait(100) In() G.Wait(5) Creature(429, "78") G.Wait(2)
	Is(kind .. " later way out", ns.Tracker.cur.coin == 0 and ns.Tracker.cur.loot, 494000)
	G.Go(1444, "Feralas") G.Wait(1300)
	Is(kind .. " one entry", #Entries(), 1) Is(kind .. " deaths", Entries()[1].deaths, 1)
	Is(kind .. " way back is part of it", math.abs(Entries()[1].active - (30 + 50 + 1900 + 8)) <= 5, true)
end
-- revived by the spirit healer: another three minutes, then the zone gets its own visit
local function Healer() Fresh() G.Enter(429, "Dire Maul") Creature(429, "77") Fight(100) G.Loot(12363) Fight(50) Die() G.Go(1444, "Feralas") G.Wait(400) Revive() end
Healer() local held = ns.Tracker.cur
G.Wait(170) Is("not yet", ns.Tracker.cur, held) G.Wait(15)
Is("switched", ns.Tracker.cur.key, "z1444") Is("the zone began with the revival", math.abs(ns.Tracker.cur.total - 183) <= 4, true)
Is("run is parked", ns.Tracker.parked[1], held) Is("away since the revival", math.abs(held.away - 183) <= 4, true)
Is("total ends with the revival", math.abs(held.total - 550) <= 4, true) Is("run cut", math.abs(held.active - 30) <= 2, true)
G.Wait(1050) Is("then saved", #Entries(), 1)
-- back in within that time
Healer() held = ns.Tracker.cur G.Wait(100) G.Enter(429, "Dire Maul") G.Wait(4) G.Loot(12363)
Is("back in", ns.Tracker.cur, held) Is("all of it counts", math.abs(held.active - (30 + 50 + 400 + 104)) <= 4, true) Is("total too", math.abs(held.total - 654) <= 4, true)
-- loot in the zone belongs to the zone
Healer() held = ns.Tracker.cur G.Wait(20) G.Loot(13464)
Is("loot switches", ns.Tracker.cur.key, "z1444") Is("zone loot", ns.Tracker.cur.loot, 8550) Is("run loot unchanged", held.loot, 247000)
-- money or a quest in the city: no visit there, no error either
Healer() G.Wait(5) G.Go(1453, "Stormwind") G.Event("QUEST_TURNED_IN", 1, 900, 5000) G.Loot(13464) G.Wait(3)
Is("city after the healer", ns.Tracker.cur, nil) Is("why city", ns.Tracker.why, "city")
-- straight into another dungeon, a reset while dead, pause and finish while held open
Healer() G.Wait(20) G.Enter(230, "Blackrock Depths") G.Wait(3) Is("other dungeon at once", ns.Tracker.cur.key, "i230")
Healer() G.dead = true G.Event("CHAT_MSG_SYSTEM", "Dire Maul has been reset.") Is("reset while dead", #Entries(), 1)
G.Wait(3) G.Enter(429, "Dire Maul") G.dead = false G.Wait(3) Is("fresh run after it", ns.Tracker.cur.key .. ns.Tracker.cur.loot, "i4290")
Healer() held = ns.Tracker.cur G.Wait(20) ns.Tracker.TogglePause() G.Wait(20) Is("pause while held", ns.Tracker.paused and ns.Tracker.cur == held, true)
ns.Tracker.TogglePause() ns.Tracker.Finish() Is("finish while held", #Entries(), 1) Is("then the zone", ns.Tracker.cur.key, "z1444")
-- dead in a zone, the graveyard lies in the next one
Fresh() Fight(20) G.Loot(13464) held = ns.Tracker.cur Die() G.Go(1450, "Moonglade") G.Wait(500) Is("zone stays open", ns.Tracker.cur, held)
G.Go(1449, "Un'Goro Crater") Revive() G.Wait(3) Is("zone goes on", ns.Tracker.cur, held) G.Go(1450, "Moonglade") G.Wait(3) Is("alive it switches as ever", ns.Tracker.cur.key, "z1450")
-- a raid left alive: a new number is no new raid
Fresh() G.instance = { id = 409, name = "Molten Core", type = "raid" } G.Event("PLAYER_ENTERING_WORLD") Creature(409, "1") Fight(50) G.Loot(12363)
held = ns.Tracker.cur G.Go(1444, "Feralas") G.Wait(400) G.instance = { id = 409, name = "Molten Core", type = "raid" } G.Event("PLAYER_ENTERING_WORLD") Creature(409, "2")
Is("same raid", ns.Tracker.cur, held) Is("raids use up no dungeon", #ns.db.locks, 0)

-- the result is known at the exit, although the run may still go on
Fresh()
G.Enter(429, "Dire Maul") Creature(429, "5") Fight(200) G.Loot(12363) G.prints = {} G.Go(1444, "Feralas")
Is("told at the exit", #G.prints, 1) Is("listed at once", #ns.UI.Entries(), 1) Is("not saved yet", #Entries(), 0)
G.Wait(60) G.Enter(429, "Dire Maul") G.Wait(20) G.Go(1444, "Feralas") G.Wait(30) G.Enter(429, "Dire Maul") Fight(20) Creature(429, "5")
G.Go(1444, "Feralas") G.prints = {} G.Wait(1300)
Is("one run after three visits", #Entries(), 1) Is("told once", #G.prints, 0) Is("time of three visits", math.abs(Entries()[1].active - 30) <= 5, true)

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
Is("old time without way", math.abs(Entries()[1].active - 30) <= 2, true)
Is("new loot", ns.Tracker.cur.loot, 2850) Is("two dungeons used", #ns.db.locks, 2)
-- back for the next run after almost 20 minutes outside: on its own from the first second
local function Again()
	Fresh() G.Enter(429, "Dire Maul") Creature(429, "1") Fight(200) G.Loot(12363) ns.Tracker.SetLabel("first") G.Go(1444, "Feralas") G.Wait(1190) G.Enter(429, "Dire Maul") G.Wait(40)
end
Again()
Is("new run shown alone", ns.Tracker.cur.loot, 0) Is("its own time", ns.Store.Time(ns.Tracker.cur) <= 42, true) Is("no label", ns.Tracker.cur.label, nil)
Is("old one left", #ns.Tracker.Open() == 1 and ns.Tracker.Open()[1].loot, 247000)
Creature(429, "2")
Is("old one saved", #Entries(), 1) Is("its time", math.abs(Entries()[1].active - 30) <= 2, true) Is("its label", Entries()[1].label, "first")
Is("clock waits for loot", ns.Tracker.IsWaiting() and ns.Tracker.cur.active, 0)
G.Wait(60) G.Loot(12363) Is("like any first loot", ns.Tracker.cur.active, 30)
-- the same copy after all, and by hand before that is known
Again() Creature(429, "1") Is("same copy goes on", ns.Tracker.cur.loot, 247000) Is("keeps its label", ns.Tracker.cur.label, "first") Is("nothing saved", #Entries(), 0)
Again() G.Loot(14047) ns.Tracker.Finish() Is("finished by hand", #Entries(), 2)
for _, e in ipairs(Entries()) do if e.loot == 247000 then Is("without the time outside", e.total < 300 and e.stop - e.start < 300, true) end end
Again() ns.Tracker.Discard() Is("discard spares the old one", #Entries() == 1 and Entries()[1].loot, 247000)
Again() ns.Tracker.FinishParked(ns.Tracker.cur.prev.id) Is("old one finished by hand", #Entries() == 1 and ns.Tracker.cur.prev, nil)
Again() Reload() G.Wait(5) Creature(429, "2") Is("after a reload", #Entries() == 1 and ns.Tracker.cur.loot, 0)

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
ns.Tracker.Finish() Is("quest gold alone is no entry", #Entries(), 0)

-- repairs are charged where the durability is lost
do
	local function Wear(slot, points) G.gear[slot][2] = G.gear[slot][2] - points G.Event("UPDATE_INVENTORY_DURABILITY") end
	local function Cost() return ns.Tracker.cur.repair end
	G.gear = {}
	Fresh() G.gear = { [5] = { "chest", 80, 100, 50 }, [16] = { "staff", 100, 100, 200 } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2)
	Is("old damage is free", Cost(), 0)
	Wear(5, 1) G.Wait(1) Is("one point", Cost(), 50)
	Wear(5, 2) Wear(16, 1) G.Wait(1) Is("two items", Cost(), 50 + 100 + 200)
	G.noPrice = true Wear(16, 1) G.Wait(1) Is("price not known", Cost(), 350) G.noPrice = nil
	Wear(16, 1) G.Wait(1) Is("made up later", Cost(), 350 + 400)
	-- other gear: from the bag, from the bank
	G.bags = { { 11815, 1, gear = { "old chest", 10, 100, 70 } } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2)
	G.gear[5], G.bags[1].gear = G.bags[1].gear, G.gear[5] G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(1) Is("changed gear", Cost(), 750)
	G.bags[1].gear[2] = G.bags[1].gear[2] - 25 G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(1) Is("spirit healer damages the bags", Cost(), 750 + 25 * 50)
	-- the merchant: cheaper there, paid, nothing counts again
	G.Event("MERCHANT_SHOW") G.gear[5][4] = 60 G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(1)
	G.gear[5][2], G.gear[16][2], G.bags[1].gear[2] = 100, 100, 100 G.money = G.money - 9000 G.Event("PLAYER_MONEY") G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(1)
	G.Event("MERCHANT_CLOSED") G.gear[5][4] = 70 G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(3) Is("paying is free", Cost(), 2000)
	Wear(5, 1) G.Wait(1) Is("and on it goes", Cost(), 2070)
	-- paused
	ns.Tracker.TogglePause() Wear(5, 5) ns.Tracker.TogglePause() G.Wait(1) Is("paused", Cost(), 2070)
	Wear(5, 1) ns.Tracker.TogglePause() G.Wait(1) Is("just before the pause", Cost(), 2140) ns.Tracker.TogglePause()
	Reload() G.Wait(2) Is("reload", Cost(), 2140)
	-- a death in a dungeon, repaired in town: the run pays
	G.Enter(329, "Stratholme") G.Wait(5) G.Loot(12363)
	Wear(16, 10) G.dead = true G.Event("PLAYER_DEAD") G.Go(1423, "Eastern Plaguelands") G.Wait(5)
	Is("death in the run", Cost(), 2000) Is("still the run", ns.Tracker.cur.key, "i329")
	G.dead = false Wear(16, 25) G.Wait(1) Is("spirit healer too", Cost(), 7000)
	G.Go(1453, "Stormwind City") G.Wait(200) Is("run is over", ns.Tracker.cur, nil)
	Wear(16, 3) G.Wait(1) G.Event("MERCHANT_SHOW") G.gear[16][2] = 100 G.money = G.money - 7600 G.Event("PLAYER_MONEY") G.Event("UPDATE_INVENTORY_DURABILITY") G.Wait(1) G.Event("MERCHANT_CLOSED")
	G.Wait(1300) local found for _, e in ipairs(Entries()) do if e.key == "i329" then found = e end end
	Is("saved with its repairs", found and found.repair, 7000) Is("net", found and ns.Store.Net(found), 247000 - 7000)
	-- the last blow right before leaving belongs to the place you leave
	Fresh() G.gear = { [5] = { "chest", 100, 100, 50 } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2) Fight(40) G.Loot(12363)
	Wear(5, 1) G.Go(1450, "Moonglade") G.Wait(2) Is("left behind", ns.Tracker.parked[1].repair, 50) Is("not taken along", Cost(), 0)
end

-- battlegrounds: honor, rank points, reputation, result; the clock runs the whole match
do
	local function Rep(faction, amount) G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", FACTION_STANDING_INCREASED:format(faction, amount)) end
	local function Last() local e = Entries()[#Entries()] return e end
	Fresh() G.honor, G.points = 1000, { 3, 950 }
	G.instance = { id = 559, name = "Nagrand Arena", type = "arena" } G.Event("PLAYER_ENTERING_WORLD") Is("arena", ns.Tracker.why, "pvp")
	G.Battle(529, "Arathi Basin") G.Wait(5) local cur = ns.Tracker.cur
	Is("battle", cur and cur.kind, "battle") Is("clock runs at once", ns.Tracker.IsWaiting(), false)
	G.Wait(295) G.honor = 1120 Rep("The League of Arathor", 30) G.Wait(300)
	G.dead = true G.Event("PLAYER_DEAD") G.Wait(20) G.dead = false G.Wait(2)
	Is("open in the diary", ns.Tracker.Open()[1] == ns.Tracker.cur, true)
	-- over: rank points across a rank, the scoreboard stays open for a while
	G.honor, G.points = 1300, { 4, 50 } Rep("PvP Rank Points", 100) G.MatchEnd(1) G.Wait(1)
	for _, tab in ipairs({ "TAB_OVERVIEW", "TAB_HISTORY", "TAB_PLACES" }) do ns.UI.Open(tab) end
	ns.db.settings.expanded = true ns.Bar.Update() ns.db.settings.expanded = false ns.Bar.Update()
	Is("window shows honor", FarmDiaryBar.rate.text:find("300 Honor", 1, true) ~= nil, true)
	G.Wait(60) local before = #Entries() G.prints = {} G.Go(1453, "Stormwind City") G.Wait(1)
	Is("written at once", #Entries(), before + 1) local e = Last()
	Is("result", e.result, "won") Is("honor", e.honor, 300) Is("rank points", e.rank, 100) Is("battle reputation", e.rep["The League of Arathor"], 30)
	Is("rank points are no reputation", e.rep["PvP Rank Points"], nil) Is("kills", e.kills, 17) Is("battle deaths", e.deaths, 1)
	Is("time until the end of the match", math.abs(e.active - 622) <= 3, true) Is("with the scoreboard", e.total > 675, true)
	Is("battle message", (G.prints[#G.prints] or ""):find("Victory in 10", 1, true) ~= nil and G.prints[#G.prints]:find("+100 Rank points", 1, true) ~= nil, true)
	Is("no colors in the chat", ns.Alerts.Summary(e):find("|c", 1, true), nil)
	-- lost, nothing earned: still a match. Straight into the next one on the same battleground.
	G.Battle(529, "Arathi Basin") G.Wait(400) G.MatchEnd(0) G.Wait(5) G.Battle(529, "Arathi Basin") G.Wait(5)
	Is("lost", Last().result, "lost") Is("next match", ns.Tracker.cur.active < 10, true) Is("not over", ns.Tracker.cur.over, nil)
	-- reload in the middle, rank points unknown for a moment
	G.honor = 1350 G.Wait(100) local points = G.points G.points = nil Reload() G.Wait(5) G.points = points G.Wait(5)
	Is("reload in a match", ns.Tracker.cur.honor, 50) Is("no rank points out of nothing", ns.Tracker.cur.rank, 0)
	-- dead and out of there: no way back
	G.dead = true G.Event("PLAYER_DEAD") G.Go(1449, "Un'Goro Crater") G.Wait(3) G.dead = false
	Is("left early", Last().result, nil) Is("left early, honor", Last().honor, 50) Is("new place", ns.Tracker.cur.key, "z1449")
	-- entered and left right away: nothing
	before = #Entries() G.Battle(489, "Warsong Gulch") G.Wait(20) G.Go(1449, "Un'Goro Crater") G.Wait(5) Is("nothing happened", #Entries(), before)
	-- draw
	G.Battle(30, "Alterac Valley") G.Wait(90) G.MatchEnd(255) G.Wait(2) G.Go(1449, "Un'Goro Crater") G.Wait(3) Is("draw", Last().result, "draw")
	-- sums: time in battlegrounds does not lower the gold per hour
	Fight(400) G.Loot(12363) G.Wait(2) ns.Tracker.Finish()
	local S, all = ns.Store, ns.Store.Query({}) local gold = S.Sum(S.Query({ kind = "zone" })).rate
	Is("gold per hour without battles", gold > 0 and S.Sum(all).rate == gold, true)
	local sum = S.Battles(all) Is("battles", sum.count, 4) Is("battles won", sum.won, 1) Is("battle honor", sum.honor, 350)
	for _, tip in ipairs(S.Tips({})) do Is("no battle among the gold tips", tip.kind ~= "battle", true) end
	Is("csv", S.CSV({ e }):find("won,300,100", 1, true) ~= nil, true)
	ns.UI.filter.period, ns.UI.filter.kind = 0, "battle" ns.UI.Open("TAB_HISTORY") ns.UI.filter.kind = nil ns.UI.Open("TAB_OVERVIEW") ns.UI.Open("TAB_PLACES") ns.UI.Toggle()
	local a, b = S.Split(e.id, 1) Is("split battle", a.honor + b.honor, 300) local m = S.Merge({ a.id, b.id }) Is("merged battle", m.honor, 300)
end

-- queueing for battlegrounds while farming: the zone goes on after every match
do
	Fresh() G.Go(1449, "Un'Goro Crater") G.Wait(5) G.Loot(12363) G.Wait(20) local id, before = ns.Tracker.cur.id, #Entries()
	for round = 1, 3 do
		G.Battle(2997, "Darkspear Islands") G.Wait(300)
		if round == 2 then -- reload in a match, the whole match longer than any limit
			G.Wait(2400) Reload() G.Wait(5)
			Is("zone still open", #ns.Tracker.parked, 1)
		end
		G.MatchEnd(1) G.Wait(20)
		-- (for a moment the map only knows the continent)
		G.instance, G.zone = nil, { map = 1414, name = "Kalimdor", type = 2 } G.Event("PLAYER_ENTERING_WORLD") G.Wait(3)
		G.Go(1449, "Un'Goro Crater") G.Wait(60) G.Loot(12363) G.Wait(40)
		Is("same entry after match " .. round, ns.Tracker.cur.id, id)
	end
	Is("only the matches are written", #Entries(), before + 3)
	Is("no continent", ns.db.places.z1414, nil)
	Is("matches do not count for the zone", ns.Tracker.cur.active < 500, true)
	-- paused by hand before the match: still paused
	ns.Tracker.TogglePause() G.Battle(2997, "Darkspear Islands") G.Wait(5) Is("match not paused", ns.Tracker.paused, false)
	G.Wait(300) G.MatchEnd(1) G.Go(1449, "Un'Goro Crater") G.Wait(3) Is("paused again", ns.Tracker.paused, true) ns.Tracker.TogglePause()
	-- dead when the match begins
	G.dead = true G.Event("PLAYER_DEAD") G.Battle(2997, "Darkspear Islands") G.Wait(3) Is("match while dead", ns.Tracker.cur.kind, "battle")
	G.dead = false G.Wait(300) G.Go(1449, "Un'Goro Crater") G.Wait(3) Is("back from it", ns.Tracker.cur.id, id)
	-- an excluded battleground and an arena hold the time as well
	ns.db.ignoredPlaces.i2997 = true G.Battle(2997, "Darkspear Islands") G.Wait(400) G.Go(1449, "Un'Goro Crater") G.Wait(3) Is("excluded battleground", ns.Tracker.cur.id, id)
	ns.db.ignoredPlaces.i2997 = nil G.instance = { id = 559, name = "Nagrand Arena", type = "arena" } G.Event("PLAYER_ENTERING_WORLD") G.Wait(400)
	G.Go(1449, "Un'Goro Crater") G.Wait(3) Is("after an arena", ns.Tracker.cur.id, id)
	-- back somewhere else: the usual three minutes
	before = #Entries() G.Battle(2997, "Darkspear Islands") G.Wait(300) G.MatchEnd(1) G.Go(1448, "Felwood") G.Wait(100) Is("not yet", #Entries(), before + 1)
	G.Wait(120) Is("then written", #Entries(), before + 2) Is("as one visit", ns.Store.Find(id) ~= nil, true)
	-- a dungeon run too, the match is no part of it
	G.Enter(329, "Stratholme") G.Wait(5) G.Loot(12363) G.Wait(60) local run = ns.Tracker.cur.id
	G.Battle(2997, "Darkspear Islands") G.Wait(1500) G.MatchEnd(1) G.Enter(329, "Stratholme") G.Wait(60) G.Loot(12363) G.Wait(2)
	ns.Tracker.Finish() local e = ns.Store.Find(run) Is("run over a match", e ~= nil, true) Is("run without the match", e.active < 300, true)
end

-- every cost by itself
Fresh() G.bags = { { 13446, 5 } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2) Fight(40) G.Loot(12363)
do
	local function Text(part) for _, row in ipairs(FarmDiaryBar.rows) do if row.left.shown and row.left.text:find(part, 1, true) then return row.right.text end end end
	ns.db.settings.expanded = true ns.Bar.Update() Is("no costs, no line", Text(ns.L.COSTS), nil)
	for left = 4, 2, -1 do G.bags = { { 13446, left } } G.Event("BAG_UPDATE_DELAYED") G.Wait(2) end
	local cur = ns.Tracker.cur
	Is("used count", cur.used[13446][1], 3) Is("used value", cur.used[13446][2], 36000)
	cur.repair, cur.use = 5000, cur.use + 700 ns.Bar.Update() -- 700: used before the items were kept
	Is("costs above", Text(ns.L.COSTS), ns.MoneyShort(-41700)) Is("repair listed", Text(ns.L.REPAIR), ns.MoneyShort(-5000))
	Is("item listed", Text("3x|r"), ns.MoneyShort(-36000)) Is("rest listed", Text(ns.L.CONSUMABLES), ns.MoneyShort(-700))
	ns.db.settings.deductCosts = false ns.Bar.Update() Is("no minus if not subtracted", Text(ns.L.COSTS), ns.MoneyShort(41700)) ns.db.settings.deductCosts = true
	ns.db.settings.expanded = false ns.Bar.Update() Is("costs without details", Text(ns.L.COSTS), ns.MoneyShort(-41700)) Is("repair only in the details", Text(ns.L.REPAIR), nil)
	Fight(400) G.Loot(12363) G.Wait(2) ns.Tracker.Finish()
	local e = Entries()[1] Is("saved", e.used[13446][1], 3) local use = e.use
	local a, b = ns.Store.Split(e.id, 1) Is("split keeps the sum", a.use + b.use, use)
	Is("split keeps the count", (a.used and a.used[13446][1] or 0) + (b.used and b.used[13446][1] or 0), 3)
	local whole = ns.Store.Merge({ a.id, b.id }) Is("merged count", whole.used[13446][1], 3) Is("merged value", whole.used[13446][2], 36000) Is("merged sum", whole.use, use)
	ns.UI.Open("TAB_HISTORY") ns.UI.Toggle()
end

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
G.Wait(400) Is("still running", bar.state, "running")
G.Go(1450, "Moonglade") G.Wait(3) Is("waits for the first loot", bar.state, "waiting") G.Loot(13464) G.Wait(1) Is("then runs", bar.state, "running")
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

-- reputation
local AD, TH = "Argent Dawn", "Timbermaw Hold"
local function Near(what, got, want) Is(what, got and math.floor(got * 1000 + 0.5) / 1000, want) end
local function Gain(faction, amount) G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", ("Reputation with %s increased by %d."):format(faction, amount)) end
local function Rep(e, faction) return ns.Store.Rep(e)[faction] end
local function Base() G.factions[529][2], G.factions[576][2], G.factions[92][2], G.factions[93][2] = 5000, 100, 500, 100 G.diplomat, G.silent, G.questie, G.loaded = 0, nil, true, {} Fresh() G.Wait(8) end
Base()
Is("Questie read", ns.Rep.state, "ready") Is("turn-in items", ns.Rep.Known(), 7)
G.Enter(329, "Stratholme") Fight(60)
G.Loot(12840, 4) G.Loot(12843, 1) G.Loot(14047, 8) G.Loot(12363, 10) G.Loot(12938, 2) G.Wait(5)
local cur = ns.Tracker.cur
-- (a turn-in also brings a token worth 25)
Near("stones with tokens", Rep(cur, AD), 4 * 50 / 20 + 50) Is("no ore", cur.irep["Thorium Brotherhood"], nil) Is("nothing for a part of a libram", cur.irep["#809"], nil)
Gain(AD, 5) Near("kills add up", Rep(cur, AD), 65) G.Wait(3)
G.Loot(13357, 3) G.Wait(3) Near("materials get no share", Rep(cur, AD), 65 + 3 * 25 / 6)
G.Loot(235256, 1) G.Wait(3) Near("added by hand", Rep(cur, TH), 20)
G.Loot(254432, 1) G.Wait(3) Near("the faction that likes you more", Rep(cur, "Gelkis Clan Centaur"), 150) Is("only one of them", Rep(cur, "Magram Clan Centaur"), nil)
Is("gold untouched", cur.loot, ns.Store.Income(cur) - cur.coin)
G.Loot(273050, 1) G.Wait(2) Near("tradeable: reputation", Rep(cur, TH), 40) Is("tradeable: gold", ns.Store.Items(cur)[1].value > 0, true)
local text = ns.Store.TopRep(ns.Store.Rep(cur)) Is("best faction", text, "Gelkis Clan Centaur")
ns.db.settings.expanded = true ns.Bar.Update() ns.db.settings.expanded = false
-- handing in counts nowhere twice, whichever message comes first
G.Go(1423, "Eastern Plaguelands") Fight(20) G.Loot(13464, 1) G.Wait(3) cur = ns.Tracker.cur
Gain(AD, 25) G.Event("QUEST_TURNED_IN", 5402, 0, 0) Is("reputation first", Rep(cur, AD), nil) Is("handed in", cur.paid[AD], 25) G.Wait(3)
G.Event("QUEST_TURNED_IN", 5404, 0, 0) Gain(AD, 25) Is("quest first", Rep(cur, AD), nil) Is("handed in twice", cur.paid[AD], 50) G.Wait(3)
G.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 17047) Gain(AD, 25) Is("token used", cur.paid[AD], 75) G.Wait(3)
Gain(AD, 7) Is("a kill afterwards counts", Rep(cur, AD), 7) G.Wait(3)
G.Event("QUEST_TURNED_IN", 777, 0, 0) Gain(AD, 100) Is("a normal quest counts", Rep(cur, AD), 107) Is("but not as farming", cur.krep, 7)
ns.db.settings.repItems = false Is("switched off: what was handed in", Rep(cur, AD), 182) ns.db.settings.repItems = true
-- an entry without money, but not for a quest alone
Base() ns.db.settings.minValue = 1
G.Enter(329, "Stratholme") Fight(60) Gain(AD, 5) G.Wait(3) G.Enter(289, "Scholomance") Fight(60) G.Loot(12840, 20) G.Wait(3) G.Go(1450, "Moonglade") G.Wait(1300)
Is("entries for reputation", #Entries(), 2) Near("kills saved", Rep(Entries()[1], AD), 5) Near("items saved", Rep(Entries()[2], AD), 50) ns.db.settings.minValue = 0
Fight(60) G.Event("QUEST_TURNED_IN", 777, 0, 0) Gain(AD, 100) G.Wait(3) G.Go(1449, "Un'Goro Crater") G.Wait(400) Is("no entry for a quest", #Entries(), 2)
ns.UI.filter.period = 0
for _, tab in ipairs(ns.UI.order) do ns.UI.Open(tab) end
Is("CSV", ns.Store.CSV(Entries()):find('"Argent Dawn 50"', 1, true) ~= nil or ns.Store.CSV(Entries()):find("Argent Dawn 50", 1, true) ~= nil, true)
Is("places", ns.Store.Places(Entries(), AD)[1].rep > 0, true) Is("factions", ns.Store.Factions(Entries())[1], AD)
local progress = ns.Rep.Progress(AD) Is("standing", progress.label, "Friendly") Is("left", progress.left, 37000)
G.Go(1449, "Un'Goro Crater") Fight(60) G.Loot(13920, 1) G.Loot(12844, 1) G.Wait(5) Is("worth nothing here", ns.Tracker.cur.wait, nil) Is("no reputation", next(ns.Store.Rep(ns.Tracker.cur)), nil)
G.Go(1450, "Moonglade") G.Wait(400) Is("so no entry", #Entries(), 2)
-- removing, splitting, merging
local e = Entries()[2]
ns.Store.RemoveItem(e.id, 12840) Is("item removed", Rep(e, AD), nil)
Base() G.Enter(329, "Stratholme") Fight(290) G.Loot(12843, 1) Fight(400) G.Loot(12843, 2) Gain(AD, 10) Fight(100) G.Wait(3) ns.Tracker.Finish()
Near("before splitting", Rep(Entries()[1], AD), 160)
local a, b = ns.Store.Split(Entries()[1].id, 1) Near("split items", a.irep[AD] * 10 + b.irep[AD], 600) Near("split sum", Rep(a, AD) + Rep(b, AD), 160)
ns.Store.RemoveItem(a.id, 12843) Near("parts are independent", b.irep[AD], 100) Is("other part empty", a.irep[AD], nil)
local whole = ns.Store.Merge({ a.id, b.id }) Near("merged", Rep(whole, AD), 110)
-- the talent, the end of the way
Base() G.diplomat = 5 G.Enter(329, "Stratholme") G.Loot(12843, 1) G.Wait(3) Near("with talent", Rep(ns.Tracker.cur, AD), 55)
Gain(AD, 5) Near("kills are complete already", Rep(ns.Tracker.cur, AD), 60)
Base() G.factions[529][2] = 42998 G.Enter(329, "Stratholme") G.Loot(12843, 1) G.Wait(3) Near("exalted, not full", Rep(ns.Tracker.cur, AD), 50)
G.factions[529][2] = 42999 G.Loot(12843, 1) G.Wait(3) Near("full", Rep(ns.Tracker.cur, AD), 50)
Base() G.factions[529][2] = 100 G.Enter(329, "Stratholme") G.Loot(12843, 1) G.Wait(3) Near("turn-in only for beginners", Rep(ns.Tracker.cur, AD), 500)
-- quantity not known: waits, nothing breaks; the next session knows it
Base() G.silent = true G.Enter(329, "Stratholme") Fight(60) G.Loot(12843, 1) G.Wait(60) Is("waits", Rep(ns.Tracker.cur, AD), nil) Is("waiting", ns.Tracker.cur.wait[12843], 1)
G.silent = nil Reload() G.Loot(12843, 1) G.Wait(10) Near("after a reload", Rep(ns.Tracker.cur, AD), 100)
-- without Questie, and old entries once it is there
G.questie = false Fresh() G.Wait(8) Is("no Questie", ns.Rep.state, "none")
G.Enter(329, "Stratholme") Fight(60) G.Loot(12843, 2) Gain(AD, 5) G.Wait(3) Is("kills only", Rep(ns.Tracker.cur, AD), 5)
G.Event("QUEST_TURNED_IN", 5404, 0, 0) Gain(AD, 25) Is("turn-ins count as before", Rep(ns.Tracker.cur, AD), 30) G.Wait(3)
G.Go(1450, "Moonglade") G.Wait(1300) Is("saved", #Entries(), 1)
for _, tab in ipairs(ns.UI.order) do ns.UI.Open(tab) end
G.questie = true Reload() G.Wait(12) Near("added later", Rep(Entries()[1], AD), 130)
local first, second = ns.Store.Rep(Entries()[1])[AD], nil
Is("talks about it", ns.db.version, 3)
FarmDiaryDB.version, FarmDiaryDB.settings.lines.rep = 1, false Reload() Is("line switched on once", ns.db.settings.lines.rep, true)
FarmDiaryDB.version, FarmDiaryDB.settings.lines.rep, FarmDiaryDB.settings.lines.costs = 2, false, false Reload() Is("costs line switched on once", ns.db.settings.lines.costs, true) Is("others stay", ns.db.settings.lines.rep, false)
FarmDiaryDB.settings.lines.costs = false Reload() Is("stays off by hand", ns.db.settings.lines.costs, false)
ns.db.settings.lines.rep = false Reload() Is("and stays off", ns.db.settings.lines.rep, false)

-- thousands of entries stay quick
Fresh()
math.randomseed(1)
for i = 1, 5000 do
	local v = { b = {} }
	for s = 0, 8 do local slice = ns.Store.Slice(v.b, s) slice.a = 300 slice.c = math.random(5000)
		for _, id in ipairs({ 13466, 13464, 12363, 14047 }) do ns.Store.AddItem(slice, id, math.random(9), math.random(90000), 500) end end
	ns.db.entries[i] = { id = i, kind = "zone", key = "z" .. (i % 40), char = "Tester Example", start = G.now - (5000 - i) * 4000, stop = G.now - (5000 - i) * 4000 + 2700, rp = true, rep = { ["Argent Dawn"] = i % 90 }, irep = { ["Timbermaw Hold"] = 2.5 * (i % 7) },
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
