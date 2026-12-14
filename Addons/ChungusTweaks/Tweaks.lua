-- Chungus Tweaks - the Tweaks tab.
--
-- One page for every tweak this addon carries. Each tweak's values are
-- declared in Core.lua (M.DEFAULTS) and its controls are built here, so the
-- tab, the quest log's splitter and its corner grip all write the same
-- settings through Core.Set. The page stays under 350px so it fits the
-- Chungus window at its smallest height.

local AddonName, Addon = ...

local CT = Addon
local Chungus = _G.Chungus
local API = Chungus.API
local Core = Chungus.Core

local PAGE_PADDING = 12

local function Text(page, text, width, height, color)
	local label = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetWidth(width or 580)
	label:SetJustifyH("LEFT")
	label:SetSpacing(2)
	label:SetText(text)
	label:SetHeight(height or 12)
	if color then label:SetTextColor(unpack(color)) end
	return label
end

local function BuildPage(page)
	local col = Core.NewColumn(page, PAGE_PADDING)

	col:Add(Core.MakeHeading(page, "Quest Log"), 18, 4)
	col:Add(Text(page, "Chungus Tweaks owns the quest log window: 1.12's window with the "
		.. "sizes you choose. Drag the splitter for the line count, the corner grip to resize.",
		580, 26), 26, 6)

	local status = Text(page, "", 580, 12)
	col:Add(status, 12, 2)
	local where = Text(page, "", 580, 12)
	col:Add(where, 12, 8)

	col:Add(Core.MakeDivider(page, nil, 0.1), 1, 6)
	col:Add(Core.MakeHeading(page, "Size"), 16, 4)

	local rows = CT.CreateStepper(page, {
		label = "Quest lines",
		tooltip = "Rows shown in the quest list at once. The list scrolls for the rest.",
		min = function() return CT.GetConfig().minRows end,
		max = function() return CT.GetConfig().maxRows end,
		step = 1,
		get = function() return CT.GetConfig().rows end,
		set = function(value) CT.Set("rows", value) end,
	})
	col:Add(rows, 22, 4)

	local detailHeight = CT.CreateStepper(page, {
		label = "Details height (px)",
		tooltip = "Height of the quest details pane. The window grows to make room for it.",
		min = CT.DETAIL_LIMITS[1],
		max = function() return CT.GetMaxDetailHeight() end,
		step = 8,
		get = function() return CT.GetConfig().detailHeight end,
		set = function(value) CT.Set("detailHeight", value) end,
	})
	col:Add(detailHeight, 22, 4)

	local width = CT.CreateStepper(page, {
		label = "Window width (px)",
		tooltip = "Width of the whole window. The details text rewraps; the reward icons "
			.. "keep their size.",
		min = CT.WIDTH_LIMITS[1],
		max = CT.WIDTH_LIMITS[2],
		step = 8,
		get = function() return CT.GetConfig().width end,
		set = function(value) CT.Set("width", value) end,
	})
	col:Add(width, 22, 8)

	-- Optional integration: the chain page needs QuestChain's data.
	local chain
	if CT.Chain and CT.Chain.Available() then
		chain = CT.CreateToggle(page, {
			label = "Quest chain page (QuestChain)",
			tooltip = "A Details/Chain toggle in the quest log's detail box, showing this "
				.. "quest's chain from QuestChain's data. Click a step to open it in the log.",
			get = function() return CT.GetConfig().chainTab end,
			set = function(value) CT.Set("chainTab", value) end,
		})
		col:Add(chain, 22, 8)
	else
		col:Add(Text(page, "|cff8f8f8fQuest chain page: QuestChain addon not installed.|r",
			580, 12), 12, 8)
	end

	col:Add(Core.MakeDivider(page, nil, 0.1), 1, 6)
	col:Add(Core.MakeHeading(page, "Bounds"), 16, 4)

	local minRows = CT.CreateStepper(page, {
		label = "Minimum lines",
		tooltip = "Lowest line count the splitter and the steppers allow.",
		min = CT.ROW_LIMITS[1],
		max = CT.ROW_LIMITS[2],
		step = 1,
		get = function() return CT.GetConfig().minRows end,
		set = function(value) CT.Set("minRows", value) end,
	})
	col:Add(minRows, 22, 4)

	local maxRows = CT.CreateStepper(page, {
		label = "Maximum lines",
		tooltip = "Highest line count the splitter and the steppers allow.",
		min = CT.ROW_LIMITS[1],
		max = CT.ROW_LIMITS[2],
		step = 1,
		get = function() return CT.GetConfig().maxRows end,
		set = function(value) CT.Set("maxRows", value) end,
	})
	col:Add(maxRows, 22, 8)

	col:Add(Core.MakeDivider(page, nil, 0.1), 1, 6)

	local y = col:Reserve(20, 0)
	local resetSize = Core.MakeButton(page, nil, 96, 20, "Reset size")
	resetSize:SetScript("OnClick", function() CT.ResetGeometry(false) end)
	col:Place(resetSize, 0, y)

	local resetPosition = Core.MakeButton(page, nil, 106, 20, "Reset position")
	resetPosition:SetScript("OnClick", function() CT.ResetGeometry(true) end)
	col:Place(resetPosition, 100, y)

	local resetAll = Core.MakeButton(page, nil, 130, 20, "Reset all tweaks")
	resetAll:SetScript("OnClick", function() CT.ResetAll() end)
	resetAll:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Reset all tweaks", 1, 0.82, 0)
		GameTooltip:AddLine("Every value on this page back to its default, including the "
			.. "line bounds and the window position.", 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	resetAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
	col:Place(resetAll, 210, y)

	local open = Core.MakeButton(page, nil, 110, 20, "Open quest log")
	open:SetScript("OnClick", function() CT.OpenQuestLog() end)
	col:Place(open, 344, y)

	-- Live refresh: values change from the steppers, the splitter, the grip
	-- and profile application. Nothing here is stamped from transient state
	-- but the labels, so a render is cheap enough to run on every drag step
	-- (the tab bar is not rebuilt).
	function page.render()
		local cfg = CT.GetConfig()
		rows:Refresh()
		detailHeight:Refresh()
		width:Refresh()
		minRows:Refresh()
		maxRows:Refresh()
		if chain then chain:Refresh() end

		if CT.IsQuestLogActive and CT.IsQuestLogActive() then
			local frameWidth, frameHeight = CT.GetQuestLogSize()
			status:SetFormattedText("Quest log: |cff33ff33active|r  (%d x %d px, %d lines)",
				frameWidth, frameHeight, cfg.rows)
		else
			status:SetFormattedText("Quest log: |cffff9933%s|r",
				tostring(CT.GetQuestLogStatus and CT.GetQuestLogStatus() or "inactive"))
		end
		where:SetFormattedText("Chungus Tweaks v%s · saving to %s.", CT.VERSION, CT.GetWriteTargetName())
		open:SetEnabled(CT.IsQuestLogActive and CT.IsQuestLogActive() or false)
	end

	page.render()
end

API.RegisterTab("tweaks", "Tweaks", AddonName, BuildPage, function()
	-- A profile was applied for this character: reread its values.
	CT.Apply()
end)

-- Refresh just the tab page (no tab-bar rebuild) after a value changes.
function Addon.RefreshPage()
	local page = Core.ui and Core.ui.pages and Core.ui.pages.tweaks
	if page and page.render then
		local ok, err = pcall(page.render)
		if not ok then CT.Print("tab refresh error: " .. tostring(err)) end
	end
end

function CT.OpenQuestLog()
	if CT.IsQuestLogActive and CT.IsQuestLogActive() then
		CT.ToggleQuestLog(true)
	else
		CT.Print("the quest log is not active on this client.")
	end
end
