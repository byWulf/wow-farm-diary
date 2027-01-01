-- Farm Diary: messages on screen, records, valuable drops, sharing
local _, ns = ...
local L = ns.L
local S = ns.Store
local A = {}
ns.Alerts = A

---------------------------------------------------------------------------
-- Toast: a small note that fades by itself. Several wait for each other.
---------------------------------------------------------------------------

local toast
local queue = {}

local function ShowNext()
	local row = table.remove(queue, 1)
	if not row then return end
	if not toast then
		toast = ns.W.Panel(UIParent, 300, 54, true)
		toast:SetFrameStrata("HIGH")
		toast.icon = toast:CreateTexture(nil, "ARTWORK")
		toast.icon:SetSize(36, 36)
		toast.icon:SetPoint("LEFT", 9, 0)
		toast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		toast.title = ns.W.Text(toast, "GameFontNormal", "LEFT")
		toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 9, -2)
		toast.title:SetPoint("RIGHT", -8, 0)
		toast.text = ns.W.Text(toast, "GameFontHighlightSmall", "LEFT")
		toast.text:SetPoint("BOTTOMLEFT", toast.icon, "BOTTOMRIGHT", 9, 2)
		toast.text:SetPoint("RIGHT", -8, 0)
		toast:SetScript("OnUpdate", function(self, passed)
			self.time = self.time + passed
			if self.time > 5 then
				self:Hide()
				ShowNext()
			elseif self.time > 4.2 then
				self:SetAlpha((5 - self.time) / 0.8)
			end
		end)
	end
	toast.icon:SetTexture(row.icon)
	toast.title:SetText(row.title)
	toast.text:SetText(row.text)
	toast.time = 0
	toast:SetAlpha(1)
	toast:ClearAllPoints()
	toast:SetPoint("TOP", UIParent, "TOP", 0, -170)
	toast:Show()
	if row.sound and ns.db.settings.sound then PlaySound(row.sound, "Master") end
end

function A.Toast(icon, title, text, sound)
	queue[#queue + 1] = { icon = icon, title = title, text = text, sound = sound }
	if not toast or not toast:IsShown() then ShowNext() end
end

local function Sound(name, fallback) return SOUNDKIT and SOUNDKIT[name] or fallback end

---------------------------------------------------------------------------
-- What the tracker reports
---------------------------------------------------------------------------

A.ICON = "Interface\\Icons\\INV_Misc_Coin_01"

-- ", +470 Argent Dawn (+2)"
local function RepPart(e)
	local faction, amount, others = S.TopRep(S.Rep(e))
	if not faction then return "" end
	return ", " .. ns.Gain(amount) .. " " .. faction .. (others > 0 and " (" .. L.REP_MORE:format(others) .. ")" or "")
end

-- "won in 14m, +320 honor, +100 rank points"
local function Battle(e)
	local text = L.BATTLE_IN:format(L[(e.result or "left_early"):upper()], ns.Duration(S.Time(e)))
	if e.honor > 0 then text = text .. ", " .. ns.Gain(e.honor) .. " " .. L.HONOR end
	if e.rank > 0 then text = text .. ", " .. ns.Gain(e.rank) .. " " .. L.RANK_POINTS end
	return text
end

local function Tell(e, average, count)
	if not ns.db.settings.chat then return end
	if e.kind == "battle" then return ns.Print(S.Name(e) .. ": " .. Battle(e) .. RepPart(e)) end
	local rate = S.Rate(e)
	local delta = count >= 2 and ns.Delta(rate, average) or ""
	ns.Print(L.SAVED:format(S.Name(e), ns.Money(S.Net(e)), ns.Duration(S.Time(e)), ns.MoneyShort(rate)) .. (delta ~= "" and " (" .. delta .. ")" or "") .. RepPart(e))
end

-- You walked out of an instance
function A.Left(v)
	local average, _, count = S.Average(S.GroupKey(v))
	Tell(v, average, count)
end

-- An entry was written. average, best, count: this place before it. told: already announced.
function A.Saved(e, average, best, count, told)
	if e.char ~= ns.charKey then return end
	local settings = ns.db.settings
	local rate = S.Rate(e)
	if not told then Tell(e, average, count) end
	if settings.records and e.kind ~= "battle" and count >= 3 and rate > best and S.Time(e) >= S.MIN_RECORD[e.kind] then
		A.Toast("Interface\\Icons\\INV_Misc_Coin_02", L.RECORD, L.RECORD_TEXT:format(S.Name(e), ns.MoneyShort(rate)),
			Sound("UI_EPICLOOT_TOAST", 31578))
	end
	A.CheckGoal()
end

function A.Looted(id, link, count, value)
	local limit = ns.db.settings.dropAlert
	if limit > 0 and value >= limit * 10000 then
		A.Toast(ns.ItemIcon(id), (count > 1 and count .. "x " or "") .. (link:match("|c.-|r") or ns.ItemText(id)), ns.Money(value),
			Sound("UI_LEGENDARY_LOOT_TOAST", 63971))
	end
end

function A.Arrived(v)
	if v.kind ~= "run" or not ns.db.settings.limitWarning then return end
	local count, wait = S.Locks()
	if count >= S.HOUR_LIMIT - 1 then
		ns.Print(L.LIMIT_CHAT:format(count, S.HOUR_LIMIT) .. (wait and " " .. L.LIMIT_WAIT:format(ns.Duration(wait)) or ""))
	end
end

function A.CheckGoal()
	local goal = ns.db.goal
	if not goal then return end
	local state = S.Goal()
	local mark = goal.mode == "daily" and ns.DayStart(time()) or 1
	if state.missing <= 0 and goal.told ~= mark then
		goal.told = mark
		A.Toast("Interface\\Icons\\INV_Misc_Coin_01", L.GOAL_DONE, ns.Money(goal.amount), Sound("UI_EPICLOOT_TOAST", 31578))
	end
end

---------------------------------------------------------------------------
-- Sharing. The text is only put into the chat box, you press Enter yourself.
---------------------------------------------------------------------------

A.CHANNELS = { { "/p ", "PARTY" }, { "/ra ", "RAID" }, { "/g ", "GUILD" }, { "/s ", "SAY" } }

function A.Summary(e)
	local text = e.kind == "battle" and S.Name(e) .. ": " .. Battle(e) or L.SHARE:format(S.Name(e), ns.Duration(S.Time(e)), ns.MoneyPlain(S.Net(e)), ns.MoneyPlain(S.Rate(e)))
	if e.kills > 0 then text = text .. ", " .. L.SHARE_KILLS:format(e.kills) end
	text = text .. RepPart(e)
	local best = S.Items(e)[1]
	if best and best.value > 0 then
		local _, link = C_Item.GetItemInfo(best.id)
		if link then text = text .. ". " .. L.SHARE_BEST:format((best.count > 1 and best.count .. "x " or "") .. link) end
	end
	return "Farm Diary: " .. text
end

function A.Share(e, prefix)
	local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
	if open then open(prefix .. A.Summary(e)) end
end
