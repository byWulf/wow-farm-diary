-- Draws the windows with made-up data as an HTML page, to check the layout without the game.
-- Run from the repo: luajit tools/preview.lua <tab or bar> <locale> > preview.html
local G = dofile("tools/mock.lua")
local tab, locale = arg[1] or "TAB_OVERVIEW", arg[2] or "enUS"
G.locale = locale
FarmDiaryDB = nil
if locale == "deDE" then
	G.factions[529][1], G.factions[576][1], G.factions[93][1] = "Argentumdämmerung", "Holzschlundfeste", "Magramklan"
	FACTION_STANDING_INCREASED = "Euer Ruf bei der Fraktion '%s' hat sich um %d verbessert."
	FACTION_STANDING_LABEL5, FACTION_STANDING_LABEL8 = "Freundlich", "Ehrfürchtig"
end
local ns = G.Load()
G.Wait(8)
local de = locale == "deDE"
math.randomseed(7)
local zones = { { "z1", "Un'Goro Crater", "zone" }, { "z2", "Winterspring", "zone" }, { "z3", "Felwood", "zone" }, { "z4", "Eastern Plaguelands", "zone" }, { "i5", "Stratholme", "run" }, { "i6", "Dire Maul", "run" } }
ns.db.chars["Other Example"] = { class = "PALADIN" }
local ids = { 13466, 13464, 12363, 14047, 8170, 18945, 11815, 15000, 12811 }
for id in pairs(G.items) do ns.db.itemCat[id] = ns.Prices.Category(id) end
for i = 70, 1, -1 do
	local z = zones[math.random(#zones)]
	local v, loot, coin, active = { b = {} }, 0, 0, 0
	local slices = math.random(2, 11)
	for s = 0, slices - 1 do
		local slice = ns.Store.Slice(v.b, s)
		slice.a, slice.c = math.random(200, 300), math.random(1000, 9000)
		active, coin = active + slice.a, coin + slice.c
		for _ = 1, 3 do
			local id = ids[math.random(#ids)]
			local n = math.random(4) local value = ns.Prices.Get(id) * n
			if math.random(4) > 1 and value < 300000 or math.random(9) == 1 then ns.Store.AddItem(slice, id, n, value, G.items[id][3] * n) loot = loot + value end
		end
	end
	ns.db.places[z[1]] = { name = z[2], kind = z[3] }
	local start = G.now - i * 36000 + math.random(9000)
	ns.db.entries[#ns.db.entries + 1] = { id = 1000 - i, kind = z[3], key = z[1], char = i % 5 == 0 and "Other Example" or "Tester Example", level = 60, start = start, stop = start + slices * 300,
		total = slices * 300, active = active, coin = coin, loot = loot, vendor = math.floor(loot / 9), quest = i % 9 == 0 and 9500 or 0, repair = i % 3 == 0 and 7300 or 0, use = i % 4 == 0 and 12000 or 0,
		used = i % 4 == 0 and { [13446] = { 1, 12000 } } or nil, xp = 0, kills = math.random(20, 160), deaths = i % 7 == 0 and 1 or 0, grp = z[3] == "run" and 5 or 1, log = ns.Store.Pack(v.b), note = i == 3 and "Mit Trank des Kräuterkundigen" or nil,
		rp = true, rep = z[1] == "i5" and { [G.factions[529][1]] = math.random(100, 400) } or z[1] == "z3" and { [G.factions[576][1]] = 450, [G.factions[529][1]] = 20 } or nil,
		irep = z[1] == "i5" and { [G.factions[529][1]] = math.random(20, 200) } or nil,
		bosses = z[3] == "run" and { { "Baron Rivendare", 700 } } or nil }
end
local bg = de and { { "i529", "Arathibecken" }, { "i2997", "Darkspear-Inseln" } } or { { "i529", "Arathi Basin" }, { "i2997", "Darkspear Islands" } }
local guard = de and "Der Bund von Arathor" or "The League of Arathor"
for i = 1, 14 do
	local z, start, active, won = bg[i % 2 + 1], G.now - i * 40000, math.random(500, 1500), i % 3 == 0
	ns.db.places[z[1]] = { name = z[2], kind = "battle" }
	ns.db.entries[#ns.db.entries + 1] = { id = 1100 - i, kind = "battle", key = z[1], char = "Tester Example", level = 60, start = start, stop = start + active + 40, total = active + 40, active = active,
		coin = 0, loot = 0, vendor = 0, quest = 0, repair = 0, use = i % 4 == 0 and 9000 or 0, xp = 0, kills = math.random(5, 40), deaths = math.random(0, 6), grp = 15, log = "0@" .. active .. "$0", rp = true,
		honor = math.random(90, 420), rank = won and 100 or 25, result = won and "won" or (i == 7 and "draw" or "lost"), rep = { [guard] = math.random(20, 160) } }
end
table.sort(ns.db.entries, function(a, b) return a.start < b.start end)
ns.db.nextID = 2000
ns.db.goal = { mode = "balance", amount = 10000000 }
ns.db.prices[18945] = 0 ns.db.prices[14047] = 1800 ns.db.ignoredItems[8170] = true
ns.db.places.z9 = { name = "Teldrassil", kind = "zone" } ns.db.ignoredPlaces.z9 = true
ns.db.settings.lines.kills, ns.db.settings.lines.xp = true, true
ns.db.places.z1449 = { name = "Un'Goro Crater", kind = "zone" }
G.combat = true G.Wait(700) G.Loot(13464, 3, 2366) G.Loot(13466, 2) G.Event("CHAT_MSG_MONEY", "You loot 2 Gold, 5 Silver") for _ = 1, 40 do G.Event("PARTY_KILL") end
G.Loot(12843, 3) G.Loot(273050, 4) for _ = 1, 3 do G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", FACTION_STANDING_INCREASED:format(G.factions[529][1], 110)) end
G.Wait(3) G.Event("QUEST_TURNED_IN", 5402, 0, 0) G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", FACTION_STANDING_INCREASED:format(G.factions[529][1], 25)) G.Wait(3)
ns.Tracker.cur.repair, ns.Tracker.cur.use = 4200, 36900 ns.Store.AddUsed(ns.Tracker.cur, 13446, 3, 36000) ns.Store.AddUsed(ns.Tracker.cur, 14047, 5, 900)
ns.UI.filter.period = 30
if arg[3] == "battle" or arg[4] == "battle" then
	if tab ~= "bar" then ns.UI.filter.kind = "battle" end
	G.Battle(529, bg[1][2]) G.Wait(400) G.honor, G.points = G.honor + 320, { 3, 600 }
	G.Event("CHAT_MSG_COMBAT_FACTION_CHANGE", FACTION_STANDING_INCREASED:format(guard, 120)) G.MatchEnd(1) G.Wait(2)
end
local root
if tab == "bar" then
	local mode = arg[3]
	ns.db.settings.expanded, ns.db.settings.compact = mode == "open", mode == "compact"
	if mode == "paused" then ns.Tracker.TogglePause() end
	if mode == "city" then G.Go(1453, "Stormwind") end
	ns.Bar.Update() root = FarmDiaryBar
else
	if arg[3] == "rep" then -- everything about one faction
		local old = ns.UI.FactionOptions
		ns.UI.Open(tab)
		for _, button in ipairs(ns.UI.tabs[tab].page.kids) do
			if button.scripts.OnClick then G.menu = {} button:Fire("OnClick", "LeftButton") if G.menu[G.factions[529][1]] then G.menu[G.factions[529][1]]() end end
		end
	end
	ns.UI.Open(tab)
	if tab ~= "TAB_OVERVIEW" and tab ~= "TAB_SETTINGS" then
		-- choose the third row
		local n = 0
		local function Find(f) for _, kid in ipairs(f.kids) do if kid.item and kid.scripts.OnClick then n = n + 1 if n == 5 then kid:Fire("OnClick", "LeftButton") return true end end if Find(kid) then return true end end end
		Find(ns.UI.tabs[tab].page) ns.UI.Open(tab)
	end
	root = FarmDiaryWindow
end

-- layout
local FONT = { GameFontNormalLarge = 16, GameFontHighlightLarge = 16, GameFontNormal = 12, GameFontHighlight = 12, GameFontDisable = 12 }
local GOLDEN = { GameFontNormal = true, GameFontNormalLarge = true, GameFontNormalSmall = true }
local AX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local AY = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
local memo = {}
local function Rect(r)
	if r == root then return 0, 0, r.w, r.h end
	if memo[r] then return unpack(memo[r]) end
	local w, h = r.w, r.h
	local size = FONT[r.font] or 10
	if r.kind == "FontString" then if w == 0 then w = r:GetStringWidth() * size / 10 end if h == 0 then h = size + 1 end end
	local xs, ys = {}, {}
	for _, p in ipairs(r.points) do
		local px, py, pw, ph = Rect(p[2] or r.parent)
		local x, y = px + (AX[p[3]] or 0.5) * pw + p[4], py + (AY[p[3]] or 0.5) * ph - p[5]
		xs[#xs + 1] = { AX[p[1]] or 0.5, x } ys[#ys + 1] = { AY[p[1]] or 0.5, y }
	end
	local function Solve(list, length)
		local low, high for _, a in ipairs(list) do if a[1] == 0 then low = a[2] elseif a[1] == 1 then high = a[2] end end
		if low and high then return low, high - low end
		if low then return low, length end
		if high then return high - length, length end
		return (list[1] and list[1][2] or 0) - length / 2, length
	end
	local x, nw = Solve(xs, w) local y, nh = Solve(ys, h)
	memo[r] = { x, y, nw, nh }
	return x, y, nw, nh
end
local function Css(c, a) return ("rgba(%d,%d,%d,%.2f)"):format(c[1] * 255, c[2] * 255, c[3] * 255, c[4] or a or 1) end
local function Html(text)
	text = text:gsub("&", "&amp;"):gsub("<", "&lt;")
	text = text:gsub("|T(.-)|t", function(t) return ('<i style="background:%s"></i>'):format(t:find("Gold") and "#e8b923" or (t:find("Silver") and "#b5b5bd" or "#b8733a")) end)
	return (text:gsub("|c%x%x(%x%x%x%x%x%x)", '<b style="color:#%1">'):gsub("|r", "</b>"):gsub("\n", "<br>"))
end
local out = { '<!doctype html><meta charset=utf8><style>body{margin:0;background:#3b4a3c}div{position:absolute;box-sizing:border-box;overflow:hidden;font-family:Arial;white-space:nowrap}b{font-weight:400}i{display:inline-block;width:.8em;height:.8em;border-radius:50%;margin:0 1px;vertical-align:-1px}</style><div style="left:12px;top:12px;overflow:visible">' }
local function Draw(r)
	if not r.shown then return end
	local x, y, w, h = Rect(r)
	local style = ("left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;"):format(x, y, math.max(w, 0), math.max(h, 0))
	if r.kind == "FontString" then
		local size = FONT[r.font] or 10
		local color = r.textColor and Css(r.textColor) or (r.font and r.font:find("Disable") and "#808080" or (GOLDEN[r.font] and "#ffd100" or "#fff"))
		out[#out + 1] = ('<div style="%sfont-size:%dpx;line-height:%dpx;color:%s;text-align:%s;%s">%s</div>'):format(style, size + 1, size + 3, color, (r.align or "CENTER"):lower(),
			(r.wrap and "white-space:normal;overflow:visible;" or "text-overflow:ellipsis;"), Html(r.text or ""))
	elseif r.kind == "Texture" then
		if r.layer ~= "HIGHLIGHT" then out[#out + 1] = ('<div style="%sbackground:%s"></div>'):format(style, r.color and Css(r.color) or (tostring(r.texture):find("AlphaMask") and "#ff2929;border-radius:50%" or "#6b5a3a")) end
	elseif r.backdrop then
		out[#out + 1] = ('<div style="%sbackground:%s;border:1px solid %s"></div>'):format(style, Css(r.bg), Css(r.edge))
	end
	for _, kid in ipairs(r.kids) do if kid.kind == "Texture" and kid.layer == "BACKGROUND" then Draw(kid) end end
	for _, kid in ipairs(r.kids) do if kid.kind ~= "Texture" and kid.kind ~= "FontString" then Draw(kid) end end
	for _, kid in ipairs(r.kids) do if kid.kind == "Texture" and kid.layer ~= "BACKGROUND" then Draw(kid) end end
	for _, kid in ipairs(r.kids) do if kid.kind == "FontString" then Draw(kid) end end
end
Draw(root)
io.write(table.concat(out, "\n"), "</div>")
