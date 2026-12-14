-- Chungus Tweaks - the quest chain page of the quest log.
--
-- Optional integration: when the QuestChain addon is installed it exposes
-- QuestChain.buildChain(questID, inLogSet, noLeads) (the list of quest ids in
-- the chain, cheapest step first) and its data table QuestChainDB. Both are
-- features of its public table, but it is another addon's internals, so every
-- call is feature-detected and pcalled; without QuestChain the quest log is
-- exactly as it was (no page, no pad).
--
-- Nothing from QuestChain is copied: its data and chain walk are used at
-- run time, the drawing here is ours.

local AddonName, Addon = ...

local CT = Addon

local M = {}
CT.Chain = M

local ROW_HEIGHT = 16
local TITLE_HEIGHT = 16
local MAX_ROWS = 48

local STATE_TEXT = {
	done = "Completed",
	current = "This quest",
	inlog = "In your log",
	available = "Can be taken now",
	locked = "Locked",
	unknown = "No data",
}

local STATE_COLOR = {
	done = "|cff7fbf7f",
	current = "|cffffd100",
	inlog = "|cffe8d98a",
	available = "|cffe6e6e6",
	locked = "|cff8f8f8f",
	unknown = "|cff8f8f8f",
}

local widgets   -- { box, detail, scroll, child, title, toggle, rows, insets }
local mode = "details"
local lastQuest, lastWidth

local function ChainAPI()
	local chain = _G.QuestChain
	if type(chain) == "table" and type(chain.buildChain) == "function"
		and type(_G.QuestChainDB) == "table" then
		return chain
	end
end

function M.Available()
	return ChainAPI() ~= nil
end

local function IsDone(id)
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
		local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
		if ok then return done == true end
	end
	if _G.IsQuestFlaggedCompleted then
		local ok, done = pcall(_G.IsQuestFlaggedCompleted, id)
		return ok and done == true
	end
	return false
end

local function QuestState(id, logSet, selected)
	if IsDone(id) then return "done" end
	if logSet[id] then
		return id == selected and "current" or "inlog"
	end
	local quest = _G.QuestChainDB and _G.QuestChainDB[id]
	if not quest then return "unknown" end
	local minLevel = quest[3] or 0
	if (UnitLevel("player") or 0) < minLevel then return "locked" end
	for _, prereq in ipairs(quest[5] or {}) do
		if not IsDone(prereq) then return "locked" end
	end
	return "available"
end

-- The chain steps for a quest, cheapest first, with the state each is in for
-- this character: { id, name, level, zone, state, inLog }. nil without
-- QuestChain or for a quest its data does not know.
function M.Build(questID)
	local chain = ChainAPI()
	if not chain or type(questID) ~= "number" or questID <= 0 then return nil end
	local logSet = CT.GetLogQuestSet and CT.GetLogQuestSet() or {}
	local ok, list = pcall(chain.buildChain, questID, logSet, false)
	if not ok or type(list) ~= "table" or #list == 0 then return nil end
	local steps = {}
	for _, id in ipairs(list) do
		local quest = _G.QuestChainDB[id]
		steps[#steps + 1] = {
			id = id,
			name = quest and quest[1] or ("Quest " .. tostring(id)),
			level = quest and quest[2],
			zone = quest and quest[8],
			state = QuestState(id, logSet, questID),
			inLog = logSet[id] ~= nil,
			hasData = quest ~= nil,
		}
	end
	return steps
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- Fits `text` into `width` for the font string, ending it with "...".
local function Fit(fontString, text, width)
	text = text or ""
	fontString:SetText(text)
	if fontString:GetStringWidth() <= width then return text end
	local cut = #text
	while cut > 1 do
		cut = math.floor(cut * 0.85)
		if cut < 1 then cut = 1 end
		local candidate = text:sub(1, cut) .. "..."
		fontString:SetText(candidate)
		if fontString:GetStringWidth() <= width then return candidate end
	end
	fontString:SetText("...")
	return "..."
end

local function AcquireRow(index)
	local rows = widgets.rows
	local row = rows[index]
	if row then return row end
	row = CreateFrame("Button", nil, widgets.child)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", widgets.child, "TOPLEFT", 2, -(TITLE_HEIGHT + (index - 1) * ROW_HEIGHT))
	row:SetPoint("RIGHT", widgets.child, "RIGHT", -2, 0)
	row.text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row.level = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.level:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.level:SetJustifyH("RIGHT")
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints(row)
	highlight:SetColorTexture(1, 1, 1, 0.06)
	row:SetScript("OnEnter", function(self)
		local step = self.step
		if not step then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(step.name, 1, 1, 1)
		GameTooltip:AddLine(("Level %s%s"):format(
			tostring(step.level or "?"),
			step.zone and ("  ·  " .. step.zone) or ""), 0.7, 0.7, 0.7)
		GameTooltip:AddLine(STATE_TEXT[step.state] or "", 1, 0.82, 0, true)
		if step.inLog and step.state ~= "current" then
			GameTooltip:AddLine("Click to show it in the log.", 0.6, 0.6, 0.6)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:SetScript("OnClick", function(self)
		local step = self.step
		if not step then return end
		if step.state == "current" then
			M.SetMode("details")
		elseif step.inLog and CT.SelectQuestByID and CT.SelectQuestByID(step.id) then
			M.SetMode("details")
		end
	end)
	rows[index] = row
	return row
end

local function SetTitle(text)
	widgets.title:SetText(text)
end

function M.Render(questID, force)
	if not widgets then return end
	local width = widgets.scroll:GetWidth()
	if not width or width <= 0 then width = 300 end
	if not force and questID == lastQuest and width == lastWidth then return end
	lastQuest, lastWidth = questID, width
	widgets.child:SetWidth(math.max(10, width - 4))

	local steps = M.Build(questID)
	if not steps then
		SetTitle(questID and "|cffffd100Quest chain|r |cff8f8f8f(no chain data for this quest)|r"
			or "|cff8f8f8fSelect a quest to see its chain.|r")
		for index = 1, #widgets.rows do widgets.rows[index]:Hide() end
		return
	end

	local position
	for index, step in ipairs(steps) do
		if step.id == questID then position = index end
	end
	SetTitle(("|cffffd100Quest chain|r |cff8f8f8f· %d step%s%s|r"):format(
		#steps, #steps == 1 and "" or "s",
		position and ("  ·  you are at step " .. position) or ""))

	local shown = math.min(#steps, MAX_ROWS)
	for index = 1, shown do
		local step = steps[index]
		local row = AcquireRow(index)
		local color = STATE_COLOR[step.state] or STATE_COLOR.unknown
		local prefix = step.state == "current" and "> " or "  "
		row.level:SetText(("|cff8f8f8f%s|r"):format(step.level or ""))
		row.level:SetWidth(30)
		local room = width - 4 - 34
		Fit(row.text, prefix .. color .. step.name .. "|r", room)
		row.step = step
		row:Show()
	end
	for index = shown + 1, #widgets.rows do widgets.rows[index]:Hide() end

	local used = TITLE_HEIGHT + shown * ROW_HEIGHT + 4
	if shown < #steps then
		local more = AcquireRow(shown + 1)
		more.step = nil
		more.level:SetText("")
		more.text:SetText(("|cff8f8f8f... %d more steps|r"):format(#steps - shown))
		more:Show()
		used = used + ROW_HEIGHT
	end
	widgets.child:SetHeight(math.max(widgets.scroll:GetHeight(), used))
end

function M.Refresh(force)
	if mode == "chain" then M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), force) end
end

---------------------------------------------------------------------------
-- Attachment and the Details / Chain toggle
---------------------------------------------------------------------------

local function UpdateToggle()
	if not widgets then return end
	local enabled = M.Available() and CT.GetConfig().chainTab ~= false
	widgets.toggle:SetShown(enabled)
	widgets.toggle.text:SetText(mode == "chain" and "Details" or "Chain")
	widgets.toggle.text:SetTextColor(1, 0.82, 0)
	widgets.toggle.text:SetAlpha(enabled and 1 or 0.5)
end

-- Re-anchors the details and the chain page for the current setting and
-- draws the chain page if it is the one showing.
function M.Layout()
	if not widgets then return end
	local enabled = M.Available() and CT.GetConfig().chainTab ~= false
	local insets = widgets.insets
	local pad = enabled and insets.pad or 0
	local function Anchor(scroll, right)
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", widgets.box, "TOPLEFT", insets.left, -(insets.top + pad))
		scroll:SetPoint("BOTTOMRIGHT", widgets.box, "BOTTOMRIGHT", -right, insets.bottom)
	end
	Anchor(widgets.detail, insets.right)
	Anchor(widgets.scroll, insets.right)
	widgets.child:SetWidth(math.max(10, (widgets.box:GetWidth() or 200) - insets.left - insets.right - 10))
end

function M.Apply()
	if not widgets then return end
	M.Layout()
	if not (M.Available() and CT.GetConfig().chainTab ~= false) and mode == "chain" then
		M.SetMode("details")
	end
	UpdateToggle()
	if mode == "chain" then
		widgets.detail:Hide()
		widgets.scroll:Show()
		M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
	end
end

function M.IsActive()
	return mode == "chain"
end

function M.SetMode(nextMode)
	if nextMode == "chain" and not (M.Available() and CT.GetConfig().chainTab ~= false) then
		nextMode = "details"
	end
	mode = nextMode == "chain" and "chain" or "details"
	if not widgets then return end
	UpdateToggle()
	if mode == "chain" then
		widgets.detail:Hide()
		widgets.scroll:Show()
		M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
	else
		widgets.scroll:Hide()
		widgets.detail:Show()
		if CT.UpdateDetails then CT.UpdateDetails(true) end
	end
end

-- Creates the chain page and the toggle on `box`; `detail` is the quest
-- details scroll frame the box already has.
function M.Attach(box, detail, insets)
	if not M.Available() then return end
	widgets = { box = box, detail = detail, insets = insets, rows = {} }

	local toggle = CreateFrame("Button", nil, box)
	toggle:SetSize(54, 14)
	toggle:SetPoint("TOPRIGHT", box, "TOPRIGHT", -8, -3)
	toggle.text = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	toggle.text:SetPoint("RIGHT", toggle, "RIGHT", 0, 0)
	toggle.text:SetText("Chain")
	toggle:SetScript("OnClick", function()
		M.SetMode(mode == "chain" and "details" or "chain")
	end)
	toggle:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Quest chain", 1, 0.82, 0)
		GameTooltip:AddLine("The steps of this quest's chain, done and still to come.",
			0.9, 0.9, 0.9, true)
		GameTooltip:AddLine("From QuestChain's data; click a step to open it.",
			0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
	widgets.toggle = toggle

	local scroll = CreateFrame("ScrollFrame", nil, box, "ScrollFrameTemplate")
	scroll.child = CreateFrame("Frame", nil, scroll)
	scroll:SetScrollChild(scroll.child)
	scroll:HookScript("OnSizeChanged", function(self, _, height)
		self.child:SetHeight(height)
		-- a width change reflows the rows
		if mode == "chain" then M.Refresh(true) end
	end)
	if scroll.ScrollBar then
		scroll.ScrollBar:SetParent(box)
		scroll.ScrollBar:ClearAllPoints()
		scroll.ScrollBar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -insets.inset, -insets.inset)
		scroll.ScrollBar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -insets.inset, insets.inset)
		CT.SkinScrollBar(scroll.ScrollBar)
	end
	scroll:Hide()
	widgets.scroll = scroll
	widgets.child = scroll.child

	widgets.title = scroll.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	widgets.title:SetPoint("TOPLEFT", scroll.child, "TOPLEFT", 2, -2)
	widgets.title:SetJustifyH("LEFT")

	M.handles = widgets
	M.Apply()
end

CT.OnChange(function()
	if widgets then M.Apply() end
end)
