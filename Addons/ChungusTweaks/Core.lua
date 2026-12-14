-- Chungus Tweaks - core: settings store, small widgets.
--
-- Settings model
--   Every tweak declares its values in one flat table (see M.DEFAULTS).
--   Values live where the player expects them:
--     * a profile applied to this character -> profile.moduleData.ChungusTweaks
--     * otherwise                           -> ChungusTweaksDB.defaults
--   Reads merge defaults -> account table -> applied profile, field by field,
--   so a profile only has to store what it changes. Writes go to the applied
--   profile when there is one (creating the table), else to the account table.
--   The Tweaks tab shows which of the two it is writing to.
--
--   The saved variable lands after this file runs (engine overwrites the
--   global), so every access goes through EnsureDB, never through a table
--   captured at load - same rule as the Chungus core.

local AddonName, Addon = ...

local Chungus = _G.Chungus
local API = Chungus.API
local Core = Chungus.Core

local M = Addon

M.TITLE = "Chungus Tweaks"
M.T = M.T or {}         -- legacy texture paths (Art.lua, QuestLog.lua)
M.VERSION = "0.3.3"

local function Clamp(value, low, high)
	if value < low then return low end
	if value > high then return high end
	return value
end
M.Clamp = Clamp

local function Round(value)
	if value >= 0 then return math.floor(value + 0.5) end
	return math.ceil(value - 0.5)
end
M.Round = Round

function M.Print(msg)
	print("|cff33ccff" .. M.TITLE .. "|r: " .. tostring(msg))
end

-- /ctweaks: version and what is actually loaded/placed. In game there is no
-- other way to tell a deployed build from the one before it.
function M.PrintStatus()
	M.Print("v" .. M.VERSION)
	M.Print("quest log: " .. tostring(M.GetQuestLogStatus and M.GetQuestLogStatus() or "not initialised"))
	local cfg = M.GetConfig()
	M.Print(("rows %d  ·  details %dpx  ·  width %dpx  ·  chain page %s"):format(
		cfg.rows, cfg.detailHeight, cfg.width, cfg.chainTab and "on" or "off"))
	M.Print("saving to " .. M.GetWriteTargetName())
	local handles = M.handles
	if handles and handles.splitter then
		local splitter = handles.splitter
		M.Print(("splitter: %s, %sx%s at (%s, %s)"):format(
			splitter:IsShown() and "shown" or "hidden",
			tostring(splitter:GetWidth()), tostring(splitter:GetHeight()),
			tostring(splitter:GetLeft()), tostring(splitter:GetTop())))
	end
	M.Print("chain page: " .. (M.Chain and M.Chain.Available() and "QuestChain found" or "QuestChain not installed"))
end

-- What the key is actually doing: the binding, the secure button it clicks,
-- and whether the window exists at all. `/ctweaks bind` in the game.
function M.PrintBindStatus()
	local questLog = M.GetQuestLog
	local frame = questLog and questLog()
	M.Print("quest log frame: " .. (frame and (frame:IsShown() and "shown" or "hidden") or "MISSING"))
	local keys = { GetBindingKey("TOGGLEQUESTLOG") }
	M.Print("TOGGLEQUESTLOG bound to: " .. (keys[1] and table.concat(keys, ", ") ~= "" and table.concat(keys, ", ") or "nothing"))
	local button = _G.ChungusTweaksQuestLogButton
	M.Print("secure toggle button: " .. (button and "present" or "MISSING"))
	if button then
		local macro = button:GetAttribute("macrotext")
		M.Print("macro: " .. tostring(macro and #macro or 0) .. " chars" ..
			(macro and ("  first line: " .. (macro:match("^[^\n]*") or "")) or ""))
	end
	M.Print("status: " .. tostring(M.GetQuestLogStatus and M.GetQuestLogStatus() or "?"))
end

SLASH_CHUNGUSTWEAKS1 = "/ctweaks"
SlashCmdList["CHUNGUSTWEAKS"] = function(input)
	local command = tostring(input or ""):lower():match("^%s*(.-)%s*$")
	if command == "open" then
		if M.ToggleQuestLog then M.ToggleQuestLog(true) end
	elseif command == "close" then
		if M.ToggleQuestLog then M.ToggleQuestLog(false) end
	elseif command == "bind" or command == "debug" then
		M.PrintStatus()
		M.PrintBindStatus()
		if M.Chain and M.Chain.Debug then M.Chain.Debug() end
	else
		M.PrintStatus()
	end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- All tweak values. Bounds are values too (rows can never leave minRows /
-- maxRows, and both are editable in the Tweaks tab).
M.DEFAULTS = {
	rows = 12,          -- quest list rows shown at once
	minRows = 1,        -- lower bound of `rows`, editable
	maxRows = 32,       -- upper bound of `rows`, editable
	detailHeight = 372, -- quest details pane, pixels
	width = 338,        -- window width, pixels (1.12's)
	chainTab = true,    -- Details/Chain toggle in the quest log (needs QuestChain)
	-- x / y: window TOPLEFT offset from UIParent's TOPLEFT; nil = panel spot
}

M.WIDTH_LIMITS = { 300, 900 }
M.DETAIL_LIMITS = { 120, 1000 }
M.ROW_LIMITS = { 1, 64 }      -- absolute bounds of minRows / maxRows themselves

local NUMERIC_FIELDS = { "rows", "minRows", "maxRows", "detailHeight", "width" }
local BOOLEAN_FIELDS = { "chainTab" }

-- Per-field sanitisers for values whose real limit depends on the screen:
-- the module that owns a window registers one, and GetConfig applies it
-- after the plain bounds (so a stored value from a bigger screen is still
-- shown and dragged as it will actually draw).
M.sanitizers = {}

-- The addon's own saved table: defaults plus bookkeeping flags.
function M.EnsureDB()
	if type(ChungusTweaksDB) ~= "table" then ChungusTweaksDB = {} end
	local db = ChungusTweaksDB
	if type(db.defaults) ~= "table" then db.defaults = {} end
	return db
end

-- The profile this character has applied, if it still exists.
function M.GetAppliedProfileName()
	local charDB = ChungusCharDB
	local name = type(charDB) == "table" and charDB.applied or nil
	if name and API.GetProfile(name) then return name end
	return nil
end

-- The table writes go to (the applied profile's module data), or nil when
-- no profile is applied. `create` makes the tables when missing.
function M.GetWriteTarget(create)
	local name = M.GetAppliedProfileName()
	if not name then return nil end
	local profile = API.GetProfile(name)
	if not profile then return nil end
	if type(profile.moduleData) ~= "table" then
		if not create then return nil end
		profile.moduleData = {}
	end
	local data = profile.moduleData.ChungusTweaks
	if type(data) ~= "table" then
		if not create then return nil end
		data = {}
		profile.moduleData.ChungusTweaks = data
	end
	return data
end

-- Where edits are saved right now, for the tab's status line.
function M.GetWriteTargetName()
	local name = M.GetAppliedProfileName()
	if name then return "profile '" .. name .. "'" end
	return "account defaults"
end

local function ReadPosition(cfg)
	if type(cfg.x) ~= "number" or type(cfg.y) ~= "number" then
		cfg.x, cfg.y = nil, nil
		return
	end
	local uiWidth = UIParent:GetWidth()
	local uiHeight = UIParent:GetHeight()
	cfg.x = Clamp(cfg.x, 40 - cfg.width, uiWidth - 60)
	cfg.y = Clamp(cfg.y, 60 - uiHeight, -20)
end

-- The effective settings: defaults, then the account table, then the
-- applied profile, each field independent. Returned table is a copy; write
-- with M.Set so the value reaches the right place.
function M.GetConfig()
	local cfg = {}
	for key, value in pairs(M.DEFAULTS) do cfg[key] = value end

	local defaults = M.EnsureDB().defaults
	for _, key in ipairs(NUMERIC_FIELDS) do
		local value = defaults[key]
		if type(value) == "number" then cfg[key] = value end
	end
	for _, key in ipairs(BOOLEAN_FIELDS) do
		local value = defaults[key]
		if type(value) == "boolean" then cfg[key] = value end
	end
	if type(defaults.x) == "number" and type(defaults.y) == "number" then
		cfg.x, cfg.y = defaults.x, defaults.y
	end

	local target = M.GetWriteTarget(false)
	if target then
		for _, key in ipairs(NUMERIC_FIELDS) do
			local value = target[key]
			if type(value) == "number" then cfg[key] = value end
		end
		for _, key in ipairs(BOOLEAN_FIELDS) do
			local value = target[key]
			if type(value) == "boolean" then cfg[key] = value end
		end
		if type(target.x) == "number" and type(target.y) == "number" then
			cfg.x, cfg.y = target.x, target.y
		end
	end

	-- Sanitise the limits first, then the values that depend on them.
	cfg.minRows = Round(Clamp(cfg.minRows, M.ROW_LIMITS[1], M.ROW_LIMITS[2]))
	cfg.maxRows = Round(Clamp(cfg.maxRows, cfg.minRows, M.ROW_LIMITS[2]))
	cfg.rows = Round(Clamp(cfg.rows, cfg.minRows, cfg.maxRows))
	cfg.detailHeight = Round(Clamp(cfg.detailHeight, M.DETAIL_LIMITS[1], M.DETAIL_LIMITS[2]))
	cfg.width = Round(Clamp(cfg.width, M.WIDTH_LIMITS[1], M.WIDTH_LIMITS[2]))
	-- A field the owning window can size against the screen caps itself here.
	local sanitizer = M.sanitizers and M.sanitizers.detailHeight
	if sanitizer then cfg.detailHeight = Round(sanitizer(cfg)) end
	ReadPosition(cfg)
	return cfg
end

local listeners = {}

-- Register a callback run after any setting changes: fn(key).
function M.OnChange(fn)
	if type(fn) == "function" then table.insert(listeners, fn) end
end

local function Notify(key)
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn, key)
		if not ok then M.Print("change handler error: " .. tostring(err)) end
	end
	if M.RefreshPage then M.RefreshPage() end
end

local function Write(key, value)
	local target = M.GetWriteTarget(true)
	if target then
		target[key] = value
	else
		M.EnsureDB().defaults[key] = value
	end
end

-- Set one value. Bounds are enforced here as well as in the widgets, so a
-- stale profile can never make the window impossible to use.
function M.Set(key, value)
	local before = (key == "minRows" or key == "maxRows") and M.GetConfig() or nil
	if type(value) == "number" then
		if key == "minRows" or key == "maxRows" then
			value = Round(Clamp(value, M.ROW_LIMITS[1], M.ROW_LIMITS[2]))
		elseif key == "rows" then
			local cfg = M.GetConfig()
			value = Round(Clamp(value, cfg.minRows, cfg.maxRows))
		elseif key == "detailHeight" then
			value = Round(Clamp(value, M.DETAIL_LIMITS[1], M.DETAIL_LIMITS[2]))
		elseif key == "width" then
			value = Round(Clamp(value, M.WIDTH_LIMITS[1], M.WIDTH_LIMITS[2]))
		end
	end
	Write(key, value)
	-- Keep the bounds a real range: lowering the maximum below the minimum
	-- lowers the minimum (the maximum wins); raising the minimum above the
	-- maximum raises the maximum. Rows follow their new range.
	if before then
		if key == "maxRows" and value < before.minRows then
			Write("minRows", value)
		elseif key == "minRows" and value > before.maxRows then
			Write("maxRows", value)
		end
		local cfg = M.GetConfig()
		if cfg.rows < cfg.minRows or cfg.rows > cfg.maxRows then
			Write("rows", Round(Clamp(cfg.rows, cfg.minRows, cfg.maxRows)))
		end
	end
	Notify(key)
end

-- Set several values with one change notification (drag operations).
function M.SetMany(values)
	for key, value in pairs(values) do Write(key, value) end
	Notify("many")
end

function M.SetPosition(x, y)
	if type(x) == "number" and type(y) == "number" then
		Write("x", Round(x))
		Write("y", Round(y))
	else
		Write("x", nil)
		Write("y", nil)
	end
	Notify("position")
end

-- Restore the geometry defaults (leaves the window position alone unless
-- `withPosition`). Does not touch the bounds vars.
function M.ResetGeometry(withPosition)
	M.SetMany({ rows = M.DEFAULTS.rows, detailHeight = M.DEFAULTS.detailHeight, width = M.DEFAULTS.width })
	if withPosition then M.SetPosition(nil, nil) end
end

-- Everything this module stores, back to defaults.
function M.ResetAll()
	local values = {}
	for key, value in pairs(M.DEFAULTS) do values[key] = value end
	M.SetMany(values)
	M.SetPosition(nil, nil)
end

-- Pull the applied profile's values into a live window (called when a
-- profile is applied, and once at login).
function M.Apply()
	Notify("apply")
end

---------------------------------------------------------------------------
-- Widgets shared by the tab pages.
---------------------------------------------------------------------------

-- A numeric setting row: label, value, - and +. Click a button for one
-- step, hold it to repeat; drag the value left/right to scrub. Every entry
-- point writes through `set`, so nothing can disagree.
function M.CreateStepper(parent, opts)
	local row = CreateFrame("FRAME", nil, parent)
	row:SetSize(360, 22)

	local label = Core.MakeLabel(row, opts.label or "")
	label:SetPoint("LEFT", row, "LEFT", 0, 0)

	local plus = Core.MakeButton(row, nil, 22, 20, "+")
	plus:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
	local minus = Core.MakeButton(row, nil, 22, 20, "-")
	minus:SetPoint("TOPRIGHT", plus, "TOPLEFT", -4, 0)
	local value = Core.MakeLabel(row, "", "RIGHT")
	value:SetPoint("RIGHT", minus, "LEFT", -8, 0)
	value:SetWidth(40)
	value:SetTextColor(1, 0.82, 0)
	value:EnableMouse(true)

	local function Limits()
		local low = type(opts.min) == "function" and opts.min() or opts.min or 0
		local high = type(opts.max) == "function" and opts.max() or opts.max or 100
		if high < low then high = low end
		return low, high
	end

	local function Format(number)
		if opts.format then return opts.format(number) end
		return tostring(number)
	end

	local function Refresh()
		local current = opts.get()
		value:SetText(Format(current))
	end

	local function Bump(delta)
		local low, high = Limits()
		local current = opts.get()
		local nextValue = Clamp(current + delta, low, high)
		if nextValue ~= current then
			opts.set(nextValue)
			Refresh()
		end
	end

	local function Hold(button, delta)
		button:SetScript("OnMouseDown", function(self)
			self.holding = true
			self.holdDelay = 0.4
			self.repeatIn = 0
			Bump(delta)
		end)
		button:SetScript("OnMouseUp", function(self) self.holding = nil end)
		button:SetScript("OnHide", function(self) self.holding = nil end)
		button:SetScript("OnUpdate", function(self, elapsed)
			if not self.holding then return end
			self.holdDelay = self.holdDelay - elapsed
			if self.holdDelay > 0 then return end
			self.repeatIn = self.repeatIn - elapsed
			if self.repeatIn <= 0 then
				self.repeatIn = 0.08
				Bump(delta)
			end
		end)
	end

	Hold(minus, -math.abs(opts.step or 1))
	Hold(plus, math.abs(opts.step or 1))

	-- Drag the value: step per 6px, so a long drag crosses a useful range.
	value:SetScript("OnMouseDown", function(self)
		local scale = UIParent:GetEffectiveScale()
		self.dragX = select(1, GetCursorPosition()) / scale
		self.dragValue = opts.get()
		self.dragging = true
		self:SetScript("OnUpdate", function(me)
			if not me.dragging then return end
			local cursorX = select(1, GetCursorPosition()) / scale
			local steps = math.floor((cursorX - me.dragX) / 6 + 0.5)
			if steps == 0 then return end
			local low, high = Limits()
			local nextValue = Clamp(me.dragValue + steps * (opts.step or 1), low, high)
			if nextValue ~= opts.get() then
				opts.set(nextValue)
				Refresh()
			end
		end)
	end)
	value:SetScript("OnMouseUp", function(self)
		self.dragging = nil
		self:SetScript("OnUpdate", nil)
	end)

	if opts.tooltip then
		for _, widget in ipairs({ minus, plus, value }) do
			widget:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(opts.label or "", 1, 0.82, 0)
				GameTooltip:AddLine(opts.tooltip, 0.9, 0.9, 0.9, true)
				GameTooltip:AddLine("Click for one step, hold or drag to scrub.", 0.6, 0.6, 0.6)
				GameTooltip:Show()
			end)
			widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
	end

	row.Refresh = Refresh
	row.value = value
	Refresh()
	return row
end

-- An on/off row: label and an On/Off button.
function M.CreateToggle(parent, opts)
	local row = CreateFrame("FRAME", nil, parent)
	row:SetSize(360, 22)
	local label = Core.MakeLabel(row, opts.label or "")
	label:SetPoint("LEFT", row, "LEFT", 0, 0)
	local button = Core.MakeButton(row, nil, 46, 20, "Off")
	button:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)

	local function Refresh()
		local on = opts.get() and true or false
		button:SetText(on and "On" or "Off")
		row.on = on
	end
	button:SetScript("OnClick", function()
		opts.set(not (opts.get() and true or false))
		Refresh()
	end)
	if opts.tooltip then
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(opts.label or "", 1, 0.82, 0)
			GameTooltip:AddLine(opts.tooltip, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	row.Refresh = Refresh
	row.button = button
	Refresh()
	return row
end
