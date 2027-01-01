# Farm Diary

Keeps a diary of your farming in WoW Forever, all by itself. Every visit to a zone, every dungeon run and every battleground becomes an entry with gold, time and gold per hour. There is no start button and nothing to forget. Where you loot nothing, there is no entry.

## What it does

**Tracks by itself**

- A new entry for every zone you farm in and for every dungeon run.
- Battlegrounds: one entry per match with result, honor, rank points, reputation and kills. The clock runs from the arrival to the end of the match. They do not lower your gold per hour. The entry you were taken away from goes on when you are back.
- The way back to your body, a trip to a vendor, a `/reload` or a disconnect does not tear a run apart. A reset instance is a new run.
- Honest time: the clock runs from the first to the last loot, in zones and dungeons alike. Waiting for a respawn in between counts, the way there and back does not.
- Money, loot, quest gold, repair costs, used food, potions and reagents (each listed with its price), kills, deaths, bosses, experience and reputation.

**Values your loot**

- Prices from TradeSkillMaster (any price source or formula) or Auctionator, otherwise vendor prices.
- Bound items count at the vendor price, and so do grey items and green gear unless you change it. The auction house cut can be subtracted.
- Your own price for any item, or do not count it at all.
- The value is fixed when you loot. Selling later does not count a second time.

**Counts reputation where you earn it**

- Reputation from kills and quests, and with [Questie](https://www.curseforge.com/wow/addons/questie) installed also the items for repeatable turn-ins: Scourgestones count for the dungeon run in which you loot them, not for the place where you hand them in. Nothing counts twice.
- Knows your rank of the legacy talent Diplomat and stops when a faction is full (Exalted 999/1000).
- Crafting materials such as Runecloth count as gold only.
- Reputation shows up only where there is any: in the small window, the history, the places and the export. "Where is it worth it?" also ranks places by reputation and tells how many visits are left until Exalted.

**Shows what it was worth**

- A small window with gold per hour, your average at this place and whatever else you like to see. While the clock runs its frame is golden and a red dot blinks. Buttons pause the entry, open the diary and unfold the details with everything looted.
- History with filters, search and sorting. Each entry shows its loot and how the gold came in over time.
- Places side by side: average, best, number of visits, trend, time of day.
- "Where is it worth it right now?" ranks your own places, if you like only for this time of day, solo or in a group.
- Series: several runs of the same dungeon in a row, breaks included.
- Compare, merge, split, name and annotate entries.
- Gold goals with the time still needed, messages for records and valuable drops, a warning before the dungeon limit.
- CSV export, a summary for the chat, and data for display bars such as Titan Panel.

Available in English, German, French, Spanish, Portuguese and Russian.

## Minimap button

Left-click shows or hides the small window, right-click opens the menu with the diary, pause and all other actions. The button can be switched off in the settings.

## Commands

- `/farmdiary` or `/fdiary`: opens the diary
- `/farmdiary bar`: shows or hides the small window
- `/farmdiary pause`: pauses or continues the running entry
- `/farmdiary finish`: finishes the running entry now and begins a new one
- `/farmdiary history`, `places`, `settings`: opens that page

## Good to know

- Questie is optional. Without it only the reputation reported by the game counts. Its database is read a few seconds after the login, old entries are completed then.
- Entries of a zone are saved three minutes after you left, those of a dungeon after twenty, in case you come back. They are listed right away. Both times can be changed.
- While you are dead the entry stays open, however long the way back to your body takes. If you take the spirit healer instead, a new entry begins after three minutes in the zone, or as soon as you loot something there.
- Repair costs count where your gear loses durability, at the price the game names for it. So a dungeon run carries its own repairs, although you only pay later in town. Paying at the merchant does not count again, a discount there is not considered.
- Honor cannot be counted once you carry the maximum the game allows.
- Cities, arenas and flights with a flight master are not tracked. Any other place can be excluded with a right-click.
- Different wings of a dungeon are one place for the game. Name an entry to compare a wing or route on its own.
- The newest 2,000 entries keep their full list of items, older ones keep all totals. This can be changed too.

## Supported game versions

WoW Forever only. Classic Era and other versions are not supported.

## Installation

Install it from [CurseForge](https://www.curseforge.com/wow/addons/farm-diary), e.g. with the CurseForge app.

For a manual installation, note that the folder in your AddOns directory **must** be named `FarmDiary`, otherwise WoW will not load the addon:

```bash
cd "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns"
git clone https://github.com/byWulf/wow-farm-diary.git FarmDiary
```

Then `/reload` in game.

## License

MIT, see [LICENSE](LICENSE).
The libraries in `Libs/` (LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0) are third-party code under their own licenses.
