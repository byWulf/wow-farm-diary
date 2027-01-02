# AGENTS.md

Farm Diary is a WoW Forever addon that records gold per hour for every zone visit and every instance run by itself. Documentation, comments and commits in English. WoW Forever only (interface 16001).

**All code, texts and layout are our own.** Never copy from other gold trackers: some are GPL, others all rights reserved. Only the libraries in `Libs/` are third-party.

**Not wanted (decided with the user):** auction house bookkeeping, inventory, monster database. No button for instance resets (the client ignores resets by addons).

## Files

- `Locales/`: `enUS.lua` is the base, the others override it. New text = add it to all six; the test checks keys and placeholders.
- `Util.lua`: `Plain` (secret values), `Matcher` (client chat formats to patterns, any language), money and time as text
- `Prices.lua`: value of an item, kind of an item
- `Store.lua`: entries, compact log, statistics, merge/split, tips, goal, CSV. The entry fields are listed at its top.
- `Tracker.lua`: where you are, life of a visit, time
- `Reputation.lua`: worth of turn-in items (read from Questie), turn-ins, talent, standing. Its fields are listed at its top.
- `Capture.lua`: game events to numbers
- `Alerts.lua`: toasts, chat lines, sharing
- `UI/`: `Widgets.lua` (building blocks), `Bar.lua` (small window, minimap, broker), `Window.lua` (frame, filters), one file per tab
- `tools/` (not packaged): `mock.lua` (mocked game), `test.lua`, `preview.lua` (windows as HTML with made-up data)

## How tracking works

- **Place:** zones `z<mapID>` (caves and floors climb to the zone), instances `i<instanceID>` plus `:<difficulty>` for non-normal dungeons. A label makes a group of its own (`key#label`).
- **Visit:** `T.cur` at the place, `T.parked` left a short while ago. Coming back within the grace period continues it, afterwards `Close` writes it into the diary, if anything was looted. `FarmDiaryDB.live` keeps both across reloads and logouts.
- **Instance copies:** the creature GUID contains the number of the copy (`uid`). On re-entry the continuation is kept apart (`v.prev`) until a creature shows the number: same copy = joined (`Whole`), another copy = the old run is closed (`Part`). Until then only the new part is shown as running, the old run is listed as left: showing both added up looked as if the old run had never ended (reported 2027-01-02). The reset message in the chat closes runs directly, but can be hidden from addons.
- **Dead (decided by the user):** a visit is never parked while you are dead (`died`, `out`; `Holds`). Alive again elsewhere (spirit healer), it is held for another `zoneGrace` minutes (`free`: clock stands), or until something is earned there (`Earning` in Capture.lua) or another instance is entered. The new visit then begins with the revival. Back at the place it simply goes on and learns the number of the copy again.
- **Battlegrounds** (kind `battle`, wanted by the user for the reputation): one match = one entry, no parking, never held while dead. `active` runs from the arrival to `PVP_MATCH_COMPLETE` (`v.over`), a deliberate exception to the first-to-last-loot rule: a match is played as a whole. Honor (currency 1792) and rank points (major faction 2800) are the difference to the values on arrival (`honorFrom`, `rankFrom`), so no message can be missed. The rank point faction is ignored as reputation. A match played to the end is an entry even without any gain. Gold per hour (`S.Sum`, tips) leaves battles out, their columns show the result instead. Arenas are not tracked.
- While `T.match` is set (battleground or arena) the grace period of parked visits stands still and a pause by hand is kept (`held`): with short queues the user picks one herb between two matches, all of that is one visit (2027-01-02). The time of the match never counts for the parked visit. Right after a loading screen the map may only know the continent for a moment (`BLANK`), that is no place.
- **Raids** (`raid`) always continue within the grace period, whatever their copy number: after a wipe with everybody outside the server gives out a new one (seen in Barrow Deeps, 2026-12-30).
- **Time (decided by the user):** `active` runs from the first to the last loot, zones and runs alike, and never pauses by itself in between: camping a respawn is farming. No idle or AFK detection. Leaving cuts the end off (`Crop`), coming back restores it (`Uncrop`). "Loot" = items, money, reputation not from quests (`Earned`). The very first loot counts up to 30 seconds. Not counted: pauses by hand, other zones, cities, flights. The log has slices of five minutes.
- **Loot:** own lines of `CHAT_MSG_LOOT` and `CHAT_MSG_MONEY`. According to the client's API documentation they are not hidden in instances, unlike `CHAT_MSG_SYSTEM`. If a line is secret nevertheless, the loot window, the roll result and the money change replace it.
- **Repairs (wanted by the user)** are charged as wear at the moment durability is lost (`C.Wear`): lost points times `repairCost / missing points` from `C_TooltipInfo`, per item GUID, equipped and in the bags. Paying the merchant changes nothing in the diary. Nothing is charged while paused or where nothing is tracked. Until 1.2.1 the bill was shared among the visits since the last repair by active time, which put raid repairs on short zone visits; old entries keep that.
- **Used items** are kept per item in `used` (`S.Used`); `use` is their sum, plus what entries from before 1.2 used. In the small window the costs always stand under money + loot, and the details list each one.
- **Values** are fixed at looting; settings only change the running visit (`Capture.Revalue`) and what is summed up (`S.Income`, `S.Costs`, `S.Time`).
- Flight paths (`UnitOnTaxi`) are treated like a city: the visit is parked at takeoff and continues if you land in the same zone within the grace period. A pause by hand survives such a flight (`held`).

## Reputation (decided by the user)

- **Questie only**, read at runtime through `GetLibQuestieDB` as an optional addon. No own item list, no AllTheThings, and never ship data taken from Questie (its license is unclear). No learning or self-correction from turn-ins: too hard to retrace when something is wrong.
- Exceptions, active only with Questie: `EXTRA` (seven turn-ins whose item Questie lacks) and `TOKEN` (Argent Dawn Valor Token, worth 25 on top of every Scourgestone turn-in).
- Pieces per turn-in come from the game (`C_QuestLog.GetQuestObjectives` after `RequestLoadQuestByID`).
- Crafting goods never count (by item class). Turn-ins that also take a recipe, weapon or armor are left out completely (librams of Dire Maul, else every Blood of Heroes would count).
- Kills: the game reports the final amount. Items: times the rank of the legacy talent Diplomat (spell 1225485, 2% per rank, read per character). A faction stops counting at 42999.
- Several factions take an item: the one with the higher standing gets it.
- `paid` (handed in, already counted as items) is only shown, never added. Entries from before 1.1.0 contain turn-ins as `rep`, they cannot be told apart.
- Reputation never changes gold/h. It creates an entry even without gold, reputation from quests alone does not.

## Small window (decided by the user)

Everything is reachable by visible buttons, no hidden click shortcuts and no tooltip with the numbers: details unfold below the buttons. Golden frame and blinking red dot = running (dark and steady until the first loot), inconspicuous black frame and gray pause sign = paused. The pause button carries a pause or play sign. Minimap button: left = small window, right = context menu (diary on top), coin icon.

## Testing

`luajit tools/test.lua` from the repo. Layout: `luajit tools/preview.lua TAB_HISTORY deDE > preview.html` (also `TAB_OVERVIEW`, `TAB_PLACES`, `TAB_SETTINGS`, `bar`), then a screenshot with headless Chrome. Text widths are only estimated there.

Confirmed in the game (2026-12-26): zone visit with herbs and money, prices from TSM, pause, reload. (2026-12-28): dungeon runs, reputation from kills. Not yet confirmed: reputation from items, order of the messages when handing in, use of the token (spell 17047), the talent; loot lines inside instances, group loot by roll, corpse run, reset, repair and consumable costs, subclass numbers of trade goods in Forever.

## Installed copy

Plain copy (not a clone) of the `.toc`, all `.lua` files, `Locales`, `UI` and `Libs` in `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\FarmDiary`. Then `/reload` (new files in an existing addon need a restart).

## Releasing

CurseForge project 1906703 (`farm-diary`), ID in the TOC as `X-Curse-Project-ID`. The upload needs the repository secret `CF_API_TOKEN`. A pushed tag `vX.Y.Z` builds and uploads the release (`.github/workflows/release.yml`, BigWigs packager). Never edit `## Version` by hand.
