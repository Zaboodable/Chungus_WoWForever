-- Chungus Tweaks - the quest chain page of the quest log.
--
-- Optional integration: when the QuestChain addon is installed it exposes
-- QuestChain.buildChain(questID, inLogSet, noLeads) - the ids of the chain's
-- quests, cheapest first, plus its unlocks table - and its data table
-- QuestChainDB (fields below). Both are read at run time and pcalled: it is
-- another addon's internals, so without QuestChain (or if it changes shape)
-- the quest log is exactly as it was: no page, no pad.
--
-- The step list is ours; the data it shows is QuestChain's (GPL-3.0), used,
-- not copied. Compact on purpose: it shows the chain and the key facts, not
-- a second copy of QuestChain's full panel.

local AddonName, Addon = ...

local CT = Addon

local M = {}
CT.Chain = M

local ROW_HEIGHT = 16
local TITLE_HEIGHT = 16
local MAX_ROWS = 48
local CARD_GAP = 4
local CARD_PAD = 3

-- QuestChainDB field order (see its Data.lua).
local NAME, LEVEL, MINLEVEL, SIDE, REQ, REQANY, GIVER, ZONE, X, Y, FINISH, CLASSES, RACES,
	UNUSED, OBJECTIVE, XP, MONEY, CHOICE, GIVEN, FX, FY, FZONE =
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22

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

local widgets   -- { box, detail, scroll, child, title, tabs, rows, card, insets }
local reportedError
local mode = "details"
local selectedStepID
local lastQuest, lastWidth

local function ChainAPI()
	local chain = _G.QuestChain
	if type(chain) == "table" and type(chain.buildChain) == "function"
		and type(_G.QuestChainDB) == "table" then
		return chain
	end
end

local function ChainInfo()
	local chain = _G.QuestChain
	if type(chain) == "table" and type(chain.Info) == "table" then return chain.Info end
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
	if (UnitLevel("player") or 0) < (quest[MINLEVEL] or 0) then return "locked" end
	for _, prereq in ipairs(quest[REQ] or {}) do
		if not IsDone(prereq) then return "locked" end
	end
	return "available"
end

-- The chain steps for a quest, cheapest first, with the state each is in for
-- this character: { id, name, level, zone, state, inLog }. Second return:
-- the quests the chain unlocks ({ id, kind }), from QuestChain.
function M.Build(questID)
	local chain = ChainAPI()
	if not chain or type(questID) ~= "number" or questID <= 0 then return nil end
	local logSet = CT.GetLogQuestSet and CT.GetLogQuestSet() or {}
	local ok, list, _soft, _dropped, _hidden, unlocks = pcall(chain.buildChain, questID, logSet, false)
	if not ok or type(list) ~= "table" or #list == 0 then return nil end
	local steps = {}
	local info = ChainInfo()
	for _, id in ipairs(list) do
		local quest = _G.QuestChainDB[id]
		local dungeon, drops = false, false
		if quest then
			drops = (type(quest[CHOICE]) == "table" and #quest[CHOICE] > 0)
				or (type(quest[GIVEN]) == "table" and #quest[GIVEN] > 0)
			-- QuestChain marks drop/mob/dungeon data per quest.
			if info and type(info.dungeonTag) == "function" then
				local ok, tag = pcall(info.dungeonTag, id)
				dungeon = ok and type(tag) == "string" and tag ~= ""
			end
			if not drops and info and type(info.dropText) == "function" then
				local ok, tag = pcall(info.dropText, id)
				drops = ok and type(tag) == "string" and tag ~= ""
			end
		end
		steps[#steps + 1] = {
			id = id,
			name = quest and quest[NAME] or ("Quest " .. tostring(id)),
			level = quest and quest[LEVEL],
			zone = quest and quest[ZONE],
			state = QuestState(id, logSet, questID),
			inLog = logSet[id] ~= nil,
			hasData = quest ~= nil,
			dungeon = dungeon,
			hasItems = drops == true,
		}
	end
	return steps, type(unlocks) == "table" and unlocks or nil
end

---------------------------------------------------------------------------
-- Text helpers
---------------------------------------------------------------------------

local function MoneyText(copper)
	if type(copper) ~= "number" or copper <= 0 then return nil end
	local gold = math.floor(copper / 10000)
	local silver = math.floor((copper % 10000) / 100)
	local rest = copper % 100
	local parts = {}
	if gold > 0 then parts[#parts + 1] = gold .. "g" end
	if silver > 0 then parts[#parts + 1] = silver .. "s" end
	if rest > 0 and gold == 0 then parts[#parts + 1] = rest .. "c" end
	return #parts > 0 and table.concat(parts, " ") or nil
end

local function Coord(x, y)
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	return ("%.1f, %.1f"):format(x, y)
end

local function QuestName(id)
	local quest = _G.QuestChainDB and _G.QuestChainDB[id]
	return quest and quest[NAME] or ("Quest " .. tostring(id))
end

---------------------------------------------------------------------------
-- The step card
---------------------------------------------------------------------------

local function CardBlocks(step, unlocks)
	local blocks = {}
	local quest = _G.QuestChainDB and _G.QuestChainDB[step.id]
	local function Line(text, font)
		if text and text ~= "" then blocks[#blocks + 1] = { text = text, font = font } end
	end

	local heading = "|cffffd100" .. (quest and quest[NAME] or step.name) .. "|r"
	if quest and quest[LEVEL] then
		heading = heading .. ("  |cff8f8f8fLevel %s%s|r"):format(
			quest[LEVEL], quest[ZONE] and ("  ·  " .. quest[ZONE]) or "")
	end
	Line(heading, "GameFontNormal")

	Line((STATE_COLOR[step.state] or STATE_COLOR.unknown) .. (STATE_TEXT[step.state] or "") .. "|r")

	if quest then
		local giver, finish = quest[GIVER], quest[FINISH]
		local startCoord = Coord(quest[X], quest[Y])
		local endCoord = Coord(quest[FX], quest[FY])
		if giver and giver ~= "" then
			Line(("|cff8f8f8fStart:|r %s%s"):format(giver, startCoord and ("  |cff8f8f8f(" .. startCoord .. ")|r") or ""))
		end
		if finish and finish ~= "" and finish ~= giver then
			Line(("|cff8f8f8fTurn in:|r %s%s"):format(finish, endCoord and ("  |cff8f8f8f(" .. endCoord .. ")|r") or ""))
		end

		local objective = quest[OBJECTIVE]
		if type(objective) == "string" and objective ~= "" then
			Line("|cff8f8f8fObjective:|r " .. objective)
		end

		local rewards = {}
		if type(quest[XP]) == "number" and quest[XP] > 0 then rewards[#rewards + 1] = quest[XP] .. " XP" end
		local money = MoneyText(quest[MONEY])
		if money then rewards[#rewards + 1] = money end
		if #rewards > 0 then Line("|cff8f8f8fRewards:|r " .. table.concat(rewards, " · ")) end
	end

	-- Requirements, for a quest not taken yet.
	if step.state == "available" or step.state == "locked" then
		local lines = {}
		local function Need(id, optional)
			local done = IsDone(id)
			local mark = done and "|cff7fbf7f✓|r" or "|cffff8080✗|r"
			lines[#lines + 1] = mark .. " " .. QuestName(id) .. (optional and " |cff8f8f8f(any)|r" or "")
		end
		for _, id in ipairs((quest and quest[REQ]) or {}) do
			if #lines < 6 then Need(id) end
		end
		for _, id in ipairs((quest and quest[REQANY]) or {}) do
			if #lines < 6 then Need(id, true) end
		end
		if (quest and quest[MINLEVEL] or 0) > 0 then
			local level = UnitLevel("player") or 0
			lines[#lines + 1] = ((level >= quest[MINLEVEL] and "|cff7fbf7f✓|r" or "|cffff8080✗|r")
				.. (" Level %s"):format(quest[MINLEVEL]))
		end
		if #lines > 0 then Line("|cff8f8f8fRequires:|r " .. table.concat(lines, "   ")) end
	end

	-- What the chain opens up (QuestChain's own unlock walk).
	if unlocks then
		local lines = {}
		for index, unlock in ipairs(unlocks) do
			if index > 4 then break end
			local label = unlock.kind == "needs" and "needs" or "leads to"
			lines[#lines + 1] = ("%s |cff8f8f8f(%s)|r"):format(QuestName(unlock.id), label)
		end
		if #lines > 0 then Line("|cff8f8f8fOpens:|r " .. table.concat(lines, ", ")) end
	end

	-- Whatever QuestChain exposes about this quest, when it does.
	local info = ChainInfo()
	local fields = {
		{ "dungeonTag" },                     -- Dungeon: Deadmines
		{ "sideTag" },                        -- Alliance only
		{ "mobLevels" },                      -- Mobs: level 14-16
		{ "dropText", "|cff8f8f8fDrop chance:|r " },
	}
	for _, field in ipairs(fields) do
		local fn = info and info[field[1]]
		if type(fn) == "function" then
			local ok, text = pcall(fn, step.id)
			if ok and type(text) == "string" and text ~= "" then
				Line((field[2] or "") .. text)
			end
		end
	end

	return blocks
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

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
	row.text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row.level = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.level:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.level:SetJustifyH("RIGHT")
	row.mark = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.mark:SetPoint("RIGHT", row.level, "LEFT", -4, 0)
	row.mark:SetJustifyH("RIGHT")
	row.mark:SetWidth(26)
	row.mark:SetWordWrap(false)
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	row.selected:SetBlendMode("ADD")
	row.selected:Hide()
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
		if step.dungeon then
			GameTooltip:AddLine("Dungeon / raid quest", 0.6, 0.8, 1)
		end
		if step.hasItems then
			GameTooltip:AddLine("Gives or chooses an item", 0.95, 0.85, 0.55)
		end
		if step.inLog then
			GameTooltip:AddLine("Click to show this step; click it again to open it in the log.",
				0.6, 0.6, 0.6)
		else
			GameTooltip:AddLine("Click for the step's details.", 0.6, 0.6, 0.6)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:SetScript("OnClick", function(self)
		local step = self.step
		if not step then return end
		if selectedStepID == step.id and step.inLog then
			if CT.SelectQuestByID and CT.SelectQuestByID(step.id) then
				M.SetMode("details")
			end
			return
		end
		selectedStepID = step.id
		M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
	end)
	rows[index] = row
	return row
end

-- One pool per font: FontString:SetFontObject with a name is not a safe
-- call on this client, and SetSpacing does not exist there at all, so the
-- font is picked at creation time and never changed.
local function CardLine(index, font)
	local card = widgets.card
	font = font or "GameFontNormalSmall"
	local pool = card.pools[font]
	if not pool then
		pool = {}
		card.pools[font] = pool
	end
	local line = pool[index]
	if not line then
		line = card:CreateFontString(nil, "OVERLAY", font)
		line:SetJustifyH("LEFT")
		line:SetWordWrap(true)
		pool[index] = line
	end
	return line
end

-- Height of a wrapped line, with a fallback for the frame the string was
-- just shown in (until it is drawn once, GetStringHeight can be 0).
local function MeasureLine(line, width)
	local height = line:GetStringHeight()
	if height and height > 0 then return math.max(height, 12) end
	local unwrapped = line:GetStringWidth() or 0
	local rows = math.max(1, math.ceil(unwrapped / math.max(width, 1)))
	return rows * 14
end

local ITEM_SIZE = 28

local function RequestItem(itemID)
	if not itemID then return end
	if C_Item and C_Item.RequestLoadItemDataByID then
		pcall(C_Item.RequestLoadItemDataByID, itemID)
	end
end

local function ItemInfo(itemID)
	local name, link, quality, texture
	if GetItemInfo then
		name, link, quality, _, _, _, _, _, _, texture = GetItemInfo(itemID)
	end
	if not name and C_Item and C_Item.GetItemInfo then
		local ok, a, b, c, d, e, f, g, h, i, j = pcall(C_Item.GetItemInfo, itemID)
		if ok and a then
			name, link, quality, texture = a, b, c, j
		end
	end
	return name, link, quality, texture
end

local function SetItemButton(button, itemID)
	button.itemID = itemID
	local name, link, quality, texture = ItemInfo(itemID)
	if name then
		button.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
		local r, g, b = 1, 1, 1
		if GetItemQualityColor then
			r, g, b = GetItemQualityColor(quality or 1)
		end
		button.border:SetVertexColor(r or 1, g or 1, b or 1, 0.9)
		button.name:SetText(name)
		button.name:SetTextColor(r or 1, g or 1, b or 1)
		button.link = link
	else
		RequestItem(itemID)
		button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		button.border:SetVertexColor(0.6, 0.6, 0.6, 0.7)
		button.name:SetText(("Loading item %d..."):format(itemID))
		button.name:SetTextColor(0.75, 0.75, 0.75)
		button.link = nil
	end
end

local function AcquireItemButton(index)
	local card = widgets.card
	local button = card.items[index]
	if button then return button end
	button = CreateFrame("Button", nil, card)
	button:SetSize(ITEM_SIZE, ITEM_SIZE)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints(button)
	button.border = button:CreateTexture(nil, "OVERLAY")
	button.border:SetPoint("TOPLEFT", -2, 2)
	button.border:SetPoint("BOTTOMRIGHT", 2, -2)
	button.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	button.name = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	button.name:SetPoint("LEFT", button, "RIGHT", 6, 0)
	button.name:SetJustifyH("LEFT")
	button.name:SetWordWrap(false)
	button:SetScript("OnEnter", function(self)
		local id = self.itemID
		if not id then return end
		-- refresh now that we may have the data
		SetItemButton(self, id)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local shown = false
		if self.link and GameTooltip.SetHyperlink then
			shown = pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
		end
		if not shown and GameTooltip.SetHyperlink then
			shown = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id)
		end
		if not shown then
			GameTooltip:SetText(self.name:GetText() or ("Item " .. id), 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", function(self)
		local name, link = ItemInfo(self.itemID or 0)
		if link then
			self.link = link
			if HandleModifiedItemClick then
				HandleModifiedItemClick(link)
			end
			return
		end
		-- not cached yet: ask for it and show what we know
		RequestItem(self.itemID)
		SetItemButton(self, self.itemID)
	end)
	card.items[index] = button
	return button
end

local function RenderItemGroup(label, ids, y, width)
	local card = widgets.card
	if type(ids) ~= "table" or #ids == 0 then return y end
	local line = CardLine("itemhdr-" .. label, "GameFontNormalSmall")
	line:SetWidth(width - 18)
	line:SetText("|cff8f8f8f" .. label .. "|r")
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -y)
	line:Show()
	y = y + MeasureLine(line, width - 18) + 2
	for _, itemID in ipairs(ids) do
		local index = #card.itemsUsed + 1
		local button = AcquireItemButton(index)
		card.itemsUsed[index] = button
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -y)
		button.name:SetWidth(math.max(60, width - 26 - ITEM_SIZE - 10))
		SetItemButton(button, itemID)
		if not button.link then RequestItem(itemID) end
		button:Show()
		y = y + ITEM_SIZE + 4
	end
	return y
end

-- Draws the card for `step` at `y`, returns its height.
local function RenderCard(step, y, width)
	local card = widgets.card
	local blocks = CardBlocks(step, widgets.unlocks)
	local quest = _G.QuestChainDB and _G.QuestChainDB[step.id]

	-- `y` counts downwards from the scroll child's top (rows use -y); the
	-- card hangs below the selected row, so the anchor needs -y as well.
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", widgets.child, "TOPLEFT", 4, -y)
	card:SetPoint("RIGHT", widgets.child, "RIGHT", -4, 0)
	card:Show()

	for _, pool in pairs(card.pools) do
		for _, line in pairs(pool) do line:Hide() end
	end

	local lineWidth = width - 36
	local used = CARD_PAD + 4
	for index, block in ipairs(blocks) do
		local line = CardLine(index, block.font)
		line:SetWidth(lineWidth)
		line:SetText(block.text)
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -used)
		line:Show()
		used = used + MeasureLine(line, lineWidth) + 3
	end

	-- Buttons: waypoint gets the turn-in spot when there is one, else the start.
	-- Real, hoverable item rows for what the quest gives / lets you choose.
	card.itemsUsed = {}
	local bottom = used
	if quest then
		bottom = RenderItemGroup("Choose one:", quest[CHOICE], bottom, width)
		bottom = RenderItemGroup("You receive:", quest[GIVEN], bottom, width)
	end
	for index = #card.itemsUsed + 1, #card.items do card.items[index]:Hide() end

	local height = bottom + CARD_PAD + 10
	card:SetHeight(height)
	return height
end

local function SetTitle(text)
	widgets.title:SetText(text)
end

local function RenderNow(questID, force)
	if not widgets then return end
	local width = widgets.scroll:GetWidth()
	if not width or width <= 0 then width = 300 end
	if not force and questID == lastQuest and width == lastWidth then return end
	local previous = lastQuest
	lastQuest, lastWidth = questID, width
	widgets.child:SetWidth(math.max(10, width - 4))
	if widgets.card then widgets.card:Hide() end

	local steps, unlocks = M.Build(questID)
	widgets.unlocks = unlocks
	if not steps then
		selectedStepID = nil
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

	-- The card shows the selected step; a new quest resets it to the quest.
	local known = false
	if previous ~= questID then selectedStepID = nil end
	for _, step in ipairs(steps) do
		if step.id == selectedStepID then known = true end
	end
	if not known then
		selectedStepID = questID
		for _, step in ipairs(steps) do
			if step.id == questID then known = true end
		end
		if not known then selectedStepID = steps[1].id end
	end

	local shown = math.min(#steps, MAX_ROWS)
	local y = TITLE_HEIGHT
	for index = 1, shown do
		local step = steps[index]
		local row = AcquireRow(index)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", widgets.child, "TOPLEFT", 2, -y)
		row:SetPoint("RIGHT", widgets.child, "RIGHT", -2, 0)
		local color = STATE_COLOR[step.state] or STATE_COLOR.unknown
		local prefix = step.state == "current" and "> " or "  "
		row.level:SetText(("|cff8f8f8f%s|r"):format(step.level or ""))
		row.level:SetWidth(30)
		local mark = (step.dungeon and "|cff7fb2ffD|r" or "") .. (step.hasItems and "|cffffd200I|r" or "")
		row.mark:SetText(mark)
		local markWidth = mark ~= "" and 26 or 0
		row.mark:SetWidth(markWidth)
		Fit(row.text, prefix .. color .. step.name .. "|r", width - 4 - 34 - markWidth)
		row.step = step
		row.selected:SetShown(step.id == selectedStepID)
		row:Show()
		y = y + ROW_HEIGHT
		if step.id == selectedStepID then
			y = y + RenderCard(step, y, width - 8) + CARD_GAP
		end
	end
	for index = shown + 1, #widgets.rows do widgets.rows[index]:Hide() end

	local used = y + 4
	if shown < #steps then
		local more = AcquireRow(shown + 1)
		more:ClearAllPoints()
		more:SetPoint("TOPLEFT", widgets.child, "TOPLEFT", 2, -used)
		more:SetPoint("RIGHT", widgets.child, "RIGHT", -2, 0)
		more.step = nil
		more.level:SetText("")
		more.text:SetText(("|cff8f8f8f... %d more steps|r"):format(#steps - shown))
		more.selected:Hide()
		more:Show()
		used = used + ROW_HEIGHT
	end
	widgets.child:SetHeight(math.max(widgets.scroll:GetHeight() or 0, used))
end

-- Render, then once more on the next frame: a page that was just shown has
-- never been drawn, and font strings only measure correctly after one draw.
function M.Render(questID, force)
	if not widgets then return end
	local ok, err = pcall(RenderNow, questID, force)
	if not ok then
		if not reportedError then
			reportedError = true
			CT.Print("quest chain page error: " .. tostring(err) .. " (back to Details)")
		end
		M.SetMode("details")
		return
	end
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function()
			if not widgets or mode ~= "chain" then return end
			pcall(RenderNow, questID, true)
		end)
	end
end

function M.Refresh(force)
	if mode == "chain" then M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), force) end
end

---------------------------------------------------------------------------
-- Attachment and the Details / Chain toggle
---------------------------------------------------------------------------

local TAB_TEXTURES = {
	up = "Interface\\Buttons\\UI-Panel-Button-Up",
	down = "Interface\\Buttons\\UI-Panel-Button-Down",
	disabled = "Interface\\Buttons\\UI-Panel-Button-Disabled",
}

local function UpdateToggle()
	if not widgets then return end
	local enabled = M.Available() and CT.GetConfig().chainTab ~= false
	widgets.chainTab:SetShown(enabled)
	widgets.detailsTab:SetShown(enabled)
	if not enabled then return end
	-- The page you are on reads as pressed; the other reads as raised.
	for key, tab in pairs({ details = widgets.detailsTab, chain = widgets.chainTab }) do
		local selected = (key == "chain") == (mode == "chain")
		tab:SetNormalTexture(TAB_TEXTURES[selected and "down" or "up"])
		tab:SetPushedTexture(TAB_TEXTURES.down)
		tab:SetDisabledTexture(TAB_TEXTURES[selected and "down" or "disabled"])
	end
end

-- Each page owns one scroll bar: the hidden page's bar must not hover over
-- the other page's text (both are anchored on the same box edge).
local function UpdateBars()
	if not widgets then return end
	local chain = mode == "chain"
	if widgets.detailBar then widgets.detailBar:SetShown(not chain) end
	if widgets.scrollBar then widgets.scrollBar:SetShown(chain) end
end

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
		if widgets.detail.child then widgets.detail.child:Hide() end
		widgets.scroll:Show()
		M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
	end
	UpdateBars()
end

function M.IsActive()
	return mode == "chain"
end

local function SetModeNow(nextMode)
	if nextMode == "chain" and not (M.Available() and CT.GetConfig().chainTab ~= false) then
		nextMode = "details"
	end
	mode = nextMode == "chain" and "chain" or "details"
	if not widgets then return end
	UpdateToggle()
	if mode == "chain" then
		widgets.detail:Hide()
		if widgets.detail.child then widgets.detail.child:Hide() end
		widgets.scroll:Show()
		M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
	else
		widgets.scroll:Hide()
		widgets.detail:Show()
		if widgets.detail.child then widgets.detail.child:Show() end
		if CT.UpdateDetails then CT.UpdateDetails(true) end
	end
	UpdateBars()
end

function M.SetMode(nextMode)
	local ok, err = pcall(SetModeNow, nextMode)
	if not ok then
		mode = "details"
		if not reportedError then
			reportedError = true
			CT.Print("quest chain page error: " .. tostring(err) .. " (back to Details)")
		end
	end
end

-- Creates the chain page and the toggle on `box`; `detail` is the quest
-- details scroll frame the box already has.
function M.Attach(box, detail, insets)
	if not M.Available() then return end
	widgets = { box = box, detail = detail, insets = insets, rows = {} }

	-- Two real buttons in the box's top-left: the top-right corner belongs
	-- to the scroll bar, and floating text there sat behind it.
	local function MakeTab(label, x, onClick, tooltip)
		local ok, button = pcall(CreateFrame, "Button", nil, box, "UIPanelButtonTemplate")
		if not ok or not button then
			-- No template: a plain button with its own plate, so the tabs
			-- exist even on a client without UIPanelButtonTemplate.
			button = CreateFrame("Button", nil, box)
			local plate = button:CreateTexture(nil, "BACKGROUND")
			plate:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
			plate:SetAllPoints(button)
		end
		button:SetSize(label == "Chain" and 54 or 62, 18)
		button:SetPoint("TOPLEFT", box, "TOPLEFT", x, -4)
		button:SetFrameLevel(box:GetFrameLevel() + 10)
		button:SetText(label)
		button:SetScript("OnClick", onClick)
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(label, 1, 0.82, 0)
			GameTooltip:AddLine(tooltip, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function() GameTooltip:Hide() end)
		return button
	end
	local detailsTab = MakeTab("Details", 8, function() M.SetMode("details") end,
		"The quest's text, objective and rewards, as the game gives it.")
	local chainTab = MakeTab("Chain", 74, function() M.SetMode("chain") end,
		"The steps of this quest's chain, done and still to come; click a step "
		.. "for its card.")
	widgets.detailsTab = detailsTab
	widgets.chainTab = chainTab
	widgets.toggle = chainTab

	local scroll = CreateFrame("ScrollFrame", nil, box, "ScrollFrameTemplate")
	scroll.child = CreateFrame("Frame", nil, scroll)
	scroll:SetScrollChild(scroll.child)
	scroll:HookScript("OnSizeChanged", function(self, _, height)
		self.child:SetHeight(height)
		if mode == "chain" then M.Refresh(true) end
	end)
	if scroll.ScrollBar then
		scroll.ScrollBar:SetParent(box)
		scroll.ScrollBar:ClearAllPoints()
		scroll.ScrollBar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -insets.inset, -insets.inset)
		scroll.ScrollBar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -insets.inset, insets.inset)
		CT.SkinScrollBar(scroll.ScrollBar)
		widgets.scrollBar = scroll.ScrollBar
	end
	scroll:Hide()
	widgets.scroll = scroll
	widgets.child = scroll.child
	widgets.detailBar = detail.ScrollBar

	widgets.title = scroll.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	widgets.title:SetPoint("TOPLEFT", scroll.child, "TOPLEFT", 2, -2)
	widgets.title:SetJustifyH("LEFT")

	widgets.card = CreateFrame("Frame", nil, scroll.child)
	widgets.card.lines = {}   -- kept for the old tests; pools[font] is what is used
	widgets.card.pools = {}
	widgets.card.items = {}
	widgets.card.itemsUsed = {}
	-- A tooltip-style panel: the parchment is light, so the card's gold and
	-- white lines need something dark behind them to read.
	local plated = pcall(function()
		widgets.card:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		widgets.card:SetBackdropColor(0, 0, 0, 0.62)
		widgets.card:SetBackdropBorderColor(1, 0.82, 0, 0.35)
	end)
	if not plated then
		local flat = widgets.card:CreateTexture(nil, "BACKGROUND")
		flat:SetAllPoints(widgets.card)
		flat:SetColorTexture(0, 0, 0, 0.62)
		widgets.card.plate = flat
	end
	widgets.card:Hide()

	-- Item names/icons arrive async. Re-render the card when they do.
	local loader = CreateFrame("Frame", nil, box)
	loader:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	loader:SetScript("OnEvent", function()
		if mode == "chain" and widgets and widgets.card:IsShown() then
			M.Render(CT.GetSelectedQuest and CT.GetSelectedQuest(), true)
		end
	end)
	widgets.loader = loader

	M.handles = widgets
	M.Apply()
end

function M.Debug()
	local lines = { "mode=" .. tostring(mode) }
	if widgets then
		lines[#lines + 1] = "detail shown=" .. tostring(widgets.detail:IsShown())
		lines[#lines + 1] = "scroll shown=" .. tostring(widgets.scroll:IsShown())
		lines[#lines + 1] = ("scroll %.0fx%.0f"):format(widgets.scroll:GetWidth(), widgets.scroll:GetHeight())
		lines[#lines + 1] = ("box %.0fx%.0f"):format(widgets.box:GetWidth(), widgets.box:GetHeight())
		lines[#lines + 1] = ("card shown=%s h=%.0f"):format(
			tostring(widgets.card:IsShown()), widgets.card:GetHeight() or 0)
		local shown = 0
		for _, row in ipairs(widgets.rows) do
			if row:IsShown() then shown = shown + 1 end
		end
		lines[#lines + 1] = "rows shown=" .. shown
		local toggle = widgets.toggle
		lines[#lines + 1] = ("toggle at %s,%s"):format(
			tostring(toggle:GetLeft()), tostring(toggle:GetTop()))
	end
	CT.Print("chain: " .. table.concat(lines, "  ·  "))
end

CT.OnChange(function()
	if widgets then M.Apply() end
end)
