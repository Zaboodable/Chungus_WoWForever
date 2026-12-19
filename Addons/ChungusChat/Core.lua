-- Chungus Chat - core: profile-backed settings, category registry, filter.
--
-- This module owns the LAYOUT of Blizzard chat frames (not message rendering).
-- Each "pane" is a real ChatFrame: Blizzard still handles editbox, links,
-- channels, combat log, timestamps. We control position/size, docking, and
-- which message groups land in which pane.
--
-- Config is stored per applied profile in profile.moduleData.ChungusChat,
-- falling back to account defaults in ChungusChatDB.defaults (same model as
-- ChungusTweaks).

local AddonName, Addon = ...

local Chungus = _G.Chungus
local API = Chungus.API
local Core = Chungus.Core

local M = Addon
M.TITLE = "Chungus Chat"
M.VERSION = "0.2.8"

function M.Print(msg)
	print("|cff33ccff" .. M.TITLE .. "|r: " .. tostring(msg))
end

local function Clone(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, val in pairs(v) do out[k] = Clone(val) end
	return out
end
M.Clone = Clone

---------------------------------------------------------------------------
-- Pane model (2 now, N later)
-- A pane is a named slot. Preset picks which slots are active.
-- Each pane maps to a real chat frame (by frame name, resolved at apply).
---------------------------------------------------------------------------

M.PANE_ORDER = { "left", "right", "middle" }

M.DEFAULT_PANES = {
	left   = { name = "Main",  frame = "ChatFrame1", enabled = true,  docked = true  },
	right  = { name = "Loot",  frame = "ChatFrame5", enabled = true,  docked = false },
	middle = { name = "Mid",   frame = "ChatFrame6", enabled = false, docked = false },
}

M.PRESET_2 = { "left", "right" }
M.PRESET_3 = { "left", "middle", "right" }

---------------------------------------------------------------------------
-- Message categories (rows in the routing matrix)
-- kind = "group"  -> ChatFrame_AddMessageGroup / RemoveMessageGroup
-- kind = "channel" -> channel subscription (handled separately; listed for UI)
---------------------------------------------------------------------------

local CATS = {
	{ id = "say",       label = "Say / Yell / Emote", kind = "group",
	  tags = "say yell emote text",
	  groups = { "SAY", "EMOTE", "YELL", "TEXT_EMOTE", "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_BOSS_EMOTE", "MONSTER_BOSS_WHISPER" } },
	{ id = "whisper",   label = "Whispers", kind = "group",
	  tags = "whisper tell bn bnet",
	  groups = { "WHISPER", "WHISPER_INFORM", "BN_WHISPER", "BN_WHISPER_INFORM", "BN_CONVERSATION", "BN_INLINE_TOAST_ALERT", "BN_WHISPER_PLAYER_OFFLINE" } },
	{ id = "party",     label = "Party / Raid / Instance", kind = "group",
	  tags = "party raid instance leader warning battleground bg pvp",
	  groups = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "BG_HORDE", "BG_ALLIANCE", "BG_NEUTRAL" } },
	{ id = "guild",     label = "Guild / Officer", kind = "group",
	  tags = "guild officer",
	  groups = { "GUILD", "OFFICER", "GUILD_ACHIEVEMENT", "GUILD_ITEM_LOOTED" } },
	{ id = "system",    label = "System / Errors", kind = "group",
	  tags = "system error afk dnd ignored",
	  groups = { "SYSTEM", "SYSTEM_NOMENU", "ERRORS", "AFK", "DND", "IGNORED" } },
	{ id = "achievement", label = "Achievements", kind = "group",
	  tags = "achievement",
	  groups = { "ACHIEVEMENT" } },
	{ id = "loot",      label = "Loot (items)", kind = "group",
	  tags = "loot item items receive",
	  groups = { "LOOT" } },
	{ id = "money",     label = "Money", kind = "group",
	  tags = "money gold silver copper",
	  groups = { "MONEY" } },
	{ id = "currency",  label = "Currency", kind = "group",
	  tags = "currency points",
	  groups = { "CURRENCY" } },
	{ id = "rolls",     label = "Loot rolls / Group loot", kind = "group",
	  tags = "roll need greed loot group",
	  groups = { "LOOT_ROLL", "LOOT_MONEY", "LOOT_ITEM" } }, -- some clients use these
	{ id = "xp",        label = "XP / Honor", kind = "group",
	  tags = "xp experience honor",
	  groups = { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN" } },
	{ id = "reputation", label = "Reputation / Faction", kind = "group",
	  tags = "reputation rep faction standing",
	  groups = { "COMBAT_FACTION_CHANGE" } },
	{ id = "skill",     label = "Skill-ups / Tradeskills", kind = "group",
	  tags = "skill skillup profession tradeskill craft",
	  groups = { "SKILL", "TRADESKILLS" } },
	{ id = "misc",      label = "Misc info (pet/opening)", kind = "group",
	  tags = "pet opening misc info",
	  groups = { "PET_INFO", "OPENING", "COMBAT_MISC_INFO" } },
	{ id = "channels",  label = "Numbered channels (Trade/General/...)", kind = "channel",
	  tags = "channel trade general localdefense services lookingforgroup lfg world",
	  groups = {} },
}
M.CATEGORIES = CATS
M.CAT_BY_ID = {}
for _, c in ipairs(CATS) do M.CAT_BY_ID[c.id] = c end

-- Which pane gets each category by default (2-pane loot split).
M.DEFAULT_ROUTE = {
	say="left", whisper="left", party="left", guild="left", system="left", achievement="left",
	loot="right", money="right", currency="right", rolls="right", xp="right", reputation="right", skill="right", misc="right",
	channels="left",
}

M.DEFAULTS = {
	preset = "2",
	panes = Clone(M.DEFAULT_PANES),
	routes = Clone(M.DEFAULT_ROUTE),
	mode = "move", -- "move" = only destination pane gets group; "copy" = allow multiples (future)
	filter = "",
	layout = {
		gap = 6,
		lootWidth = 320,
		matchHeight = true,
		snapMain = false, -- keep main frame where the user put it
		snapOnApply = false,
		dockSnap = true,  -- drag a pane near another edge -> snap into a split
		dockTolerance = 28,
	},
}

function M.ActivePanes(cfg)
	cfg = cfg or M.GetConfig()
	local preset = (cfg.preset == "3") and M.PRESET_3 or M.PRESET_2
	local out = {}
	for _, id in ipairs(preset) do
		local p = cfg.panes and cfg.panes[id]
		if p and p.enabled ~= false then out[#out+1] = id end
	end
	if #out == 0 then out = { "left", "right" } end
	return out
end

function M.EnsureDB()
	if type(ChungusChatDB) ~= "table" then ChungusChatDB = {} end
	local db = ChungusChatDB
	if type(db.defaults) ~= "table" then db.defaults = {} end
	return db
end

local function GetAppliedProfileTable(create)
	local db = _G.ChungusDB
	local charDB = _G.ChungusCharDB
	local name = type(charDB) == "table" and charDB.applied or nil
	if type(name) ~= "string" or name == "" then return nil, nil end
	if type(db) ~= "table" or type(db.profiles) ~= "table" then return nil, name end
	local profile = db.profiles[name]
	if type(profile) ~= "table" then return nil, name end
	if type(profile.moduleData) ~= "table" then
		if not create then return nil, name end
		profile.moduleData = {}
	end
	local t = profile.moduleData.ChungusChat
	if type(t) ~= "table" then
		if not create then return nil, name end
		t = {}
		profile.moduleData.ChungusChat = t
	end
	return t, name
end

local function Merge(dst, src)
	if type(src) ~= "table" then return dst end
	for k, v in pairs(src) do
		if type(v) == "table" and type(dst[k]) == "table" then
			Merge(dst[k], v)
		else
			dst[k] = Clone(v)
		end
	end
	return dst
end

function M.GetConfig()
	local cfg = Clone(M.DEFAULTS)
	Merge(cfg, M.EnsureDB().defaults)
	local pt = GetAppliedProfileTable(false)
	if pt then Merge(cfg, pt) end
	return cfg
end

function M.GetWriteTarget()
	local pt, name = GetAppliedProfileTable(true)
	if pt then return pt, "profile '" .. name .. "'" end
	return M.EnsureDB().defaults, "account defaults"
end

function M.SetRoute(catId, paneId)
	local t = M.GetWriteTarget()
	t.routes = type(t.routes) == "table" and t.routes or {}
	-- paneId: "left"/"right"/"middle" or "none" (disabled)
	t.routes[catId] = paneId
end

function M.Set(path, value)
	local t = M.GetWriteTarget()
	t[path] = value
end

function M.SetPane(paneId, key, value)
	local t = M.GetWriteTarget()
	t.panes = type(t.panes) == "table" and t.panes or {}
	t.panes[paneId] = type(t.panes[paneId]) == "table" and t.panes[paneId] or {}
	t.panes[paneId][key] = value
end

function M.Reset()
	local pt = GetAppliedProfileTable(false)
	if pt then
		local _, name = GetAppliedProfileTable(false)
		local db=_G.ChungusDB
		if db and db.profiles and name and db.profiles[name] and db.profiles[name].moduleData then
			db.profiles[name].moduleData.ChungusChat = nil
		end
	end
	M.EnsureDB().defaults = {}
end

function M.MatchCategory(cat, filter)
	filter = tostring(filter or ""):lower():gsub("^%s+",""):gsub("%s+$","")
	if filter == "" then return true end
	local hay = (cat.label .. " " .. (cat.tags or "") .. " " .. cat.id):lower()
	for token in filter:gmatch("%S+") do
		if not hay:find(token, 1, true) then return false end
	end
	return true
end
