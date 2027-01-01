-- Farm Diary: English texts. They are the base; other languages replace what they translate.
local _, ns = ...
local L = {
	-- numbers and units
	DECIMAL = ".", THOUSANDS = ",", GOLD_SHORT = "g", SILVER_SHORT = "s", COPPER_SHORT = "c",
	SEC = "s", MIN = "m", HOUR = "h", MINUTES = "%d min",
	DATE_TIME = "%m/%d/%y %H:%M", DATE_DAY = "%m/%d", DATE_LONG = "%m/%d/%Y",
	TODAY = "today", YESTERDAY = "yesterday", DAYS_AGO = "%d days ago", PER_HOUR = "%d/h",

	-- words used in many places
	PLACE = "Place", DATE = "Date", CHARACTER = "Character", TIME = "Time", EARNED = "Earned", GOLD_HOUR = "Gold/h", ENTRIES = "Entries",
	VISITS = "Visits", LAST = "Last", BEST = "Best", COIN = "Money", LOOT = "Loot", QUESTS = "Quests", COSTS = "Costs", REPAIR = "Repairs",
	CONSUMABLES = "Consumed", KILLS = "Kills", DEATHS = "Deaths", BOSSES = "Bosses", XP = "XP", ITEM = "Item", GROUP = "Group", SOLO = "solo",
	TIME_ACTIVE = "Farming", TIME_TOTAL = "Total", VENDOR_ONLY = "Vendor", VERSUS = "vs. avg", RUNNING = "running", LEFT = "just left", IGNORED = "ignored",
	NO_DATA = "No data", NO_ITEMS = "No items", ALL = "all", OFF = "off", LABEL = "Name", NOTE = "Note", ZONES = "Zones", RUNS = "Instances",
	ALL_CHARS = "All characters", ALL_KINDS = "All kinds", ALL_PLACES = "All places", ALL_TIME = "All time", TODAY_CAP = "Today", LAST_DAYS = "Last %d days",
	SEARCH = "Search", RESET = "Reset", UNDO = "Undo", EXPORT = "Export",

	CAT_COIN = "Money", CAT_QUEST = "Quests", CAT_HERB = "Herbs", CAT_ORE = "Ore", CAT_LEATHER = "Leather", CAT_CLOTH = "Cloth", CAT_FISH = "Fish",
	CAT_GEAR = "Gear", CAT_RECIPE = "Recipes", CAT_GOODS = "Trade goods", CAT_OTHER = "Other",

	-- small window
	BAR_AVERAGE = "Your average here", BAR_SPLIT = "Money + loot", BAR_VENDOR = "At vendor prices", BAR_LIMIT = "Dungeons this hour",
	XP_HOUR = "XP/h", REP_HOUR = "Reputation/h", FIRST_TIME = "first time here", PAUSED = "paused",
	WHY_FLIGHT = "On a flight path", WHY_CITY = "In a city", WHY_PVP = "Arena", WHY_IGNORED = "Ignored place", WHY_UNKNOWN = "Waiting...",
	PAUSE = "Pause", RESUME = "Resume", FINISH = "Finish entry now", DISCARD = "Discard", DISCARD_ASK = "Discard the running entry without saving it?",
	SET_LABEL = "Name this entry", SHARE_MENU = "Share", IGNORE_PLACE = "Never track this place", BAR_SHOW = "Show",
	BAR_COMPACT = "One line only", BAR_LOCK = "Lock position", BAR_AUTOHIDE = "Hide where nothing is tracked", OPEN_DIARY = "Open diary",
	DETAILS = "Details", DIARY = "Diary", MENU = "Menu", MORE_ITEMS = "... and %d more",
	MINIMAP_LEFT = "Left-click: show or hide the small window", MINIMAP_RIGHT = "Right-click: menu",
	BAR_HIDDEN = "Window hidden. A left-click on the minimap button or /farmdiary bar brings it back.",

	-- messages
	SAVED = "%s: %s in %s, %s/h", NOT_SAVED = "Nothing looted here, so there is no entry.",
	RECORD = "New record!", RECORD_TEXT = "%s: %s/h", GOAL_DONE = "Goal reached!",
	LIMIT_CHAT = "%d of %d dungeons entered this hour.", LIMIT_WAIT = "The next one is free in %s.",
	SHARE = "%s, %s: %s (%s/h)", SHARE_KILLS = "%d kills", SHARE_BEST = "Best find: %s",
	IGNORE_ASK = "Never track %s again?\nEntries you already have stay.", LABEL_HINT = "Entries with the same name are compared with each other.",
	BAD_MONEY = "Please enter an amount like 12g 50s.", MONEY_HINT = "For example 500g or 12g 50s",
	OWN_PRICE = "Set own price", OWN_PRICE_FOR = "Own price for %s", OWN_PRICE_HINT = "For example 12g 50s. Leave empty for the normal price.",
	COPY_HINT = "Press Ctrl+C to copy, Escape to close",
	SLASH_HELP = "/farmdiary opens the diary. Also: bar, pause, finish, history, places, settings",

	-- overview
	TAB_OVERVIEW = "Overview", TAB_HISTORY = "History", TAB_PLACES = "Places", TAB_SETTINGS = "Settings",
	PER_DAY = "Per day", KINDS = "What it came from", CARD_SPLIT = "%s money, %s loot", CARD_AVERAGE = "%s per entry", CARD_RUNS = "%d instances, %d zones",
	TIPS = "Where is it worth it right now?", TIPS_DAYTIME = "Around this time of day", TIPS_SOLO = "Solo only", TIPS_GROUP = "Groups only",
	TIPS_EMPTY = "Not enough entries yet. Places appear here after ten minutes of farming.",
	TIPS_TOOLTIP = "From %d entries with %s in total. Recent ones count more.",
	TRUST_1 = "Little data, only a hint", TRUST_2 = "Some data", TRUST_3 = "Plenty of data",
	GOAL = "Gold goal", GOAL_SET = "Set goal", GOAL_CLEAR = "Remove goal", GOAL_NONE = "No goal set", GOAL_HELP = "Set a goal to see how much is missing and how long it will take you.",
	GOAL_BALANCE = "Own this much gold", GOAL_EARN = "Earn from now on", GOAL_DAILY = "Earn every day",
	GOAL_STATE = "You have %s, %s to go.", GOAL_ETA = "About %s of farming left.",

	-- history
	HISTORY_EMPTY = "No entries. Go out and loot something, the rest happens by itself.", CHOOSE = "Click an entry to see its details.",
	SUM = "%d entries, %s, %s, %s/h", SERIES = "Series of %d runs: %s/h including breaks",
	COMPARE = "Compare", COMPARE_TIP = "Choose two entries with Ctrl-click.", MERGE = "Merge", MERGE_TIP = "Choose several entries of the same place with Ctrl-click.",
	MARK_TIP = "Choose entries with Ctrl-click.", EXPORT_TIP = "The entries shown as CSV for spreadsheets",
	MERGE_COUNT = "Choose at least two entries.", MERGE_PLACE = "Only entries of the same place can be merged.", MERGE_OLD = "One of these entries is too old, its items are no longer stored.",
	DELETE_ASK = "Delete this entry?", DELETE_ASK_MANY = "Delete %d entries?",
	SPLIT_ASK = "Split this entry after %s?", SPLIT_FAILED = "One of the two parts would be empty.", SPLIT_HELP = "Click: split the entry here",
	ONLY_PLACE = "Show only this place", IGNORE_ITEM = "Do not count this item", COUNT_ITEM = "Count this item again", REMOVE_ITEM = "Remove from this entry",
	ITEM_HELP = "Right-click: set price, ignore", TODAY_VALUE = "Loot at today's prices: %s", ITEMS_GONE = "Old entry, single items are no longer stored.",

	-- places
	CHOOSE_PLACE = "Click a place to see how it develops.", PLACE_TEXT = "%d visits, average %s/h, last %s", PLACE_TEXT_SHORT = "%d visits, %s/h",
	TREND = "Gold/h of the latest visits", BY_DAYTIME = "Gold/h by time of day", TOP_ITEMS = "Most valuable loot", SHOW_ENTRIES = "Show entries",

	-- settings
	SET_VALUE = "Value of loot", SET_SOURCE = "Prices from", SET_SOURCE_TIP = "Automatic takes TradeSkillMaster, then Auctionator, then the vendor price.",
	SOURCE_AUTO = "Automatic", SOURCE_TSM = "TradeSkillMaster", SOURCE_AUCTIONATOR = "Auctionator", SOURCE_VENDOR = "Vendor only",
	SET_TSM = "TSM price", SET_TSM_TIP = "Any TradeSkillMaster price source or formula, for example dbmarket or min(dbmarket, dbminbuyout).", BAD_TSM = "TradeSkillMaster does not understand \"%s\".",
	MODE_MARKET = "Auction house", MODE_VENDOR = "Vendor", SET_GREEN = "Green weapons and armor", SET_GREEN_TIP = "Often hard to sell, so the vendor price is closer to the truth.",
	SET_CUT = "Subtract auction house cut (5%)", SET_CUT_TIP = "Items never count less than the vendor pays.",
	SET_QUESTS = "Count quest gold", SET_QUESTS_TIP = "Quest gold alone never creates an entry.",
	SET_COSTS = "Subtract costs", SET_COSTS_TIP = "Repairs count where your gear loses durability, not when you pay the merchant. Food, potions and ammunition count when used.",
	SOURCES_FOUND = "Price addons found: %s", SOURCES_NONE = "No price addon found: everything counts at vendor prices. TradeSkillMaster and Auctionator are supported.",
	SET_VALUE_HINT = "The value is fixed when you loot. Changes here affect the running entry and new ones. Selling later does not count again.",
	SET_TRACK = "Tracking", SET_TIME = "Gold/h by", SET_TIME_TIP = "Farming runs from the first to the last loot, waiting in between included. Total also has the time before and after.",
	SET_ZONE_GRACE = "Zone: continue within", SET_ZONE_GRACE_TIP = "Come back within this time and the entry goes on instead of a new one. Time in battlegrounds and arenas does not count towards it.",
	SET_RUN_GRACE = "Instance: continue within", SET_RUN_GRACE_TIP = "Leaves time for a trip to a vendor. While you are dead the entry always stays open. A reset instance is always a new entry.",
	SET_MIN_TIME = "Shortest entry", SET_MIN_VALUE = "Smallest entry", SET_MIN_TIP = "Anything below is not saved. Places without loot never are.",
	SET_KEEP = "Entries with item list", SET_KEEP_TIP = "Older entries keep all totals, but not the single items. This cannot be undone.",
	SET_TRAVEL = "Count time before and after", SET_TRAVEL_TIP = "Farming time then runs from arriving to leaving, not only from the first to the last loot.",
	SET_SHOW = "Display", SET_BAR = "Small window", SET_MINIMAP = "Minimap button", SET_SCALE = "Size of the small window", SET_CHAT = "Chat message for new entries",
	SET_RECORDS = "Announce records", SET_LIMIT = "Warn about the dungeon limit", SET_LIMIT_TIP = "The game lets you enter only five new dungeons per hour.", SET_SOUND = "Sounds",
	SET_DROP = "Announce drops from", SET_DROP_TIP = "Shows a message for loot worth at least this much.",
	OWN_PRICES = "Own prices", OWN_PRICES_ADD = "Item name or ID", OWN_PRICES_WHAT = "Item not found. Its ID always works, or drop the item into the field.",
	OWN_PRICES_EMPTY = "None. Right-click loot in the history to set a price or ignore an item.", OWN_PRICES_HELP = "Click: change. Right-click: remove.",
	IGNORED_PLACES = "Places not tracked", IGNORED_PLACES_EMPTY = "None. Cities are never tracked.", IGNORED_PLACES_HELP = "Click: track again",
	DELETE_ALL = "Delete all entries", DELETE_ALL_ASK = "Really delete the whole diary?", DELETE_ALL_WORD = "delete", DELETE_ALL_HINT = "Type \"%s\" to confirm. This cannot be undone.",

	-- battlegrounds
	BATTLES = "Battlegrounds", RESULT = "Result", WON = "Victory", LOST = "Defeat", DRAW = "Draw", LEFT_EARLY = "Left early", HONOR = "Honor", RANK_POINTS = "Rank points", BATTLE_IN = "%s in %s",
	BATTLE_TEXT = "%d of %d won, %s honor/h, %s rank points/h", TREND_HONOR = "Honor/h of the latest matches", BY_DAYTIME_HONOR = "Honor/h by time of day", CARD_BATTLES = "%d PvP",

	-- reputation
	REP = "Reputation", REP_MORE = "+%d", REP_DIRECT = "Kills and quests",
	REP_ITEMS = "Turn-in items", REP_PAID = "Handed in here", REP_EACH = "Per visit",
	REP_LEFT = "To Exalted", REP_LEFT_TIP = "Visits still needed until Exalted, at your average here.", REP_TO_GO = "%s to %s",
	ALL_FACTIONS = "Highest reputation", BY_GOLD = "By gold", TREND_REP = "Reputation/h of the latest visits",
	BY_DAYTIME_REP = "Reputation/h by time of day", SET_REP = "Count turn-in items when looted", SET_REP_TIP = "Items for repeatable turn-ins count as reputation where you loot them, not where you hand them in. Needs Questie.",
	REP_READY = "Questie found: %d turn-in items known.", REP_LOADING = "Reading Questie's database ...", REP_NONE = "Without Questie only reputation from kills and quests counts.",
}
ns.L = L
