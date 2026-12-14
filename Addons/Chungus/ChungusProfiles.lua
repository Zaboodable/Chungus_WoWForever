-- Chungus (Profiles tab) — profile list, create/rename/delete, defaults
-- (global / class / role), per-module include flags, apply buttons, status.
--
-- The ACTIONS of a profile live in the modules' own tabs (e.g. the "Setup"
-- tab of ChungusSetup edits profile.moduleData.ChungusSetup.actions).
-- This tab is the manager: what profiles exist, which modules they include,
-- and what gets applied for this character.
--
-- Layout is two fixed columns: a scrolling profile list on the left, the
-- selected profile editor on the right, and a single footer. Everything is
-- anchored so wide or narrow windows never overlap controls.

local AddonName, Addon = ...

local Chungus = _G.Chungus
local API = Chungus.API
local MakeButton = Addon.MakeButton
local MakeEditBox = Addon.MakeEditBox
local MakeLabel = Addon.MakeLabel

local function DB()
	return API.EnsureDB()
end

local function Trim(s)
	return type(s) == "string" and string.trim(s) or ""
end

API.RegisterTab("profiles", "Profiles", "Chungus", function(page)

	-- ------------------------------------------------------------------
	-- Left column: profile list (scrollable, so any number of profiles
	-- fits) with creation/detect controls pinned above the footer.
	-- ------------------------------------------------------------------
	local pad = Addon.GetPagePadding()
	local LEFT_W = 200

	local listHeader = Addon.MakeHeading(page, "Profiles")
	listHeader:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -pad)

	local profileScroll = CreateFrame("ScrollFrame", "_ChungusProfileScroll", page,
		"UIPanelScrollFrameTemplate")
	profileScroll:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 22))
	profileScroll:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad, 92)
	profileScroll:SetWidth(LEFT_W)
	profileScroll:EnableMouseWheel(true)

	local profileContent = CreateFrame("FRAME", nil, profileScroll)
	profileContent:SetSize(LEFT_W - 18, 1)
	profileScroll:SetScrollChild(profileContent)

	local leftRule = Addon.MakeDivider(page, 1, 0.09)
	leftRule:SetPoint("TOPLEFT", page, "TOPLEFT", pad + LEFT_W + 10, -(pad + 20))
	leftRule:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad + LEFT_W + 10, 40)

	local function ListBar()
		return profileScroll.ScrollBar or _G["_ChungusProfileScrollScrollBar"]
	end

	local function SyncListScroll()
		local bar = ListBar()
		if not bar then return end
		local maxScroll = math.max(0, (profileContent:GetHeight() or 0) - (profileScroll:GetHeight() or 0))
		bar:SetMinMaxValues(0, maxScroll)
		local value = profileScroll:GetVerticalScroll() or 0
		if value > maxScroll then value = maxScroll end
		bar:SetValue(value)
	end

	profileScroll:SetScript("OnMouseWheel", function(self, delta)
		local maxScroll = math.max(0, (profileContent:GetHeight() or 0) - (self:GetHeight() or 0))
		local value = (self:GetVerticalScroll() or 0) - (delta or 0) * 42
		if value < 0 then value = 0 end
		if value > maxScroll then value = maxScroll end
		self:SetVerticalScroll(value)
		SyncListScroll()
	end)

	local PROFILE_ROW_H = 21
	local profileRows = {}
	local listNote  -- created below the list; RenderProfileList updates it

	local function BuildProfileRow(i)
		local btn = MakeButton(profileContent, nil, 166, 20, "")
		btn:SetNormalFontObject("GameFontHighlightSmall")
		btn:SetScript("OnClick", function(self)
			if self.profileName then
				Addon.ui.selected = self.profileName
				Addon.RefreshUI()
			end
		end)
		btn:SetScript("OnEnter", function(self)
			local name = self.profileName
			if not name then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(name, 1, 0.82, 0)
			local profile = API.GetProfile(name)
			if profile then
				if profile.meta and profile.meta.detectedAt then
					GameTooltip:AddLine("Detected " .. profile.meta.detectedAt
						.. (profile.meta.detectedFrom and (" from " .. profile.meta.detectedFrom) or ""),
						0.75, 0.75, 0.85)
				end
				if profile.onLogin then GameTooltip:AddLine("Runs at login", 0.9, 0.9, 0.9) end
				local mods = {}
				for key, on in pairs(profile.modules or {}) do
					if on then tinsert(mods, key) end
				end
				if #mods > 0 then
					GameTooltip:AddLine("Modules: " .. table.concat(mods, ", "), 0.9, 0.9, 0.9)
				end
				if profile.snapshots then
					for sv in pairs(profile.snapshots) do
						GameTooltip:AddLine("snapshot: " .. sv, 0.7, 0.7, 0.9)
					end
				end
			end
			local db = DB()
			if db.globalDefault == name then GameTooltip:AddLine("Global default", 1, 0.82, 0) end
			if API.GetDefaultTier("class") == name then GameTooltip:AddLine("Class default", 1, 0.8, 0.4) end
			if API.GetDefaultTier("role") == name then GameTooltip:AddLine("Role default", 0.6, 1, 0.6) end
			if ChungusCharDB.applied == name then GameTooltip:AddLine("Applied for this character", 0.4, 1, 0.4) end
			GameTooltip:Show()
		end)
		btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		return btn
	end

	local function RenderProfileList()
		local db = DB()
		local names = API.GetProfiles()
		local width = math.max(150, math.floor((profileScroll:GetWidth() or 166) - 18))
		for i, name in ipairs(names) do
			local btn = profileRows[i]
			if not btn then
				btn = BuildProfileRow(i)
				profileRows[i] = btn
			end
			btn:SetWidth(width)
			btn.profileName = name
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", profileContent, "TOPLEFT", 0, -((i - 1) * PROFILE_ROW_H))
			local label = name
			if db.globalDefault == name then label = label .. " |cffffd100G|r" end
			if API.GetDefaultTier("class") == name then label = label .. " |cff8ff0ffC|r" end
			if API.GetDefaultTier("role") == name then label = label .. " |cffaaffaaR|r" end
			if ChungusCharDB.applied == name then label = label .. " |cff55ff55*|r" end
			btn:SetText(label)
			btn:Show()
		end
		for i = #names + 1, #profileRows do
			profileRows[i].profileName = nil
			profileRows[i]:Hide()
		end
		profileContent:SetHeight(math.max(1, #names * PROFILE_ROW_H + 2))
		SyncListScroll()
		listNote:SetText(#names .. " profile" .. (#names == 1 and "" or "s")
			.. " - type a name, press New")
	end

	profileScroll:SetScript("OnSizeChanged", SyncListScroll)

	-- Detect: build a profile from the live state of loaded addons.
	local detectBtn = MakeButton(page, nil, LEFT_W, 22, "Detect from loaded addons...")
	detectBtn:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad, 64)
	detectBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Detect current settings", 1, 0.82, 0)
		GameTooltip:AddLine("Reads every loaded addon's current profile (and,", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("optionally, their saved variables) and turns that", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("snapshot into a Chungus profile or recaptures", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("the selected one.", 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)
	detectBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- new profile row: editbox + New button side by side
	local newProfileBox = MakeEditBox(page, "_ChungusNewBox", LEFT_W - 62)
	newProfileBox:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad, 38)
	newProfileBox:SetScript("OnEnterPressed", function(self)
		local name = Trim(self:GetText())
		if name ~= "" then
			local _, status = API.CreateProfile(name)
			if status == "created" or status == "exists" then
				Addon.ui.selected = name
				self:SetText("")
				self:ClearFocus()
			end
			Addon.RefreshUI()
		end
	end)
	local newProfileBtn = MakeButton(page, nil, 54, 22, "New")
	newProfileBtn:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad + LEFT_W - 54, 37)
	newProfileBtn:SetScript("OnClick", function()
		newProfileBox:GetScript("OnEnterPressed")(newProfileBox)
	end)

	listNote = Addon.MakeLabel(page, "", "LEFT")
	listNote:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad, 20)
	listNote:SetWordWrap(false)
	listNote:SetTextColor(0.55, 0.55, 0.55)

	-- ------------------------------------------------------------------
	-- Right column: selected profile editor, stacked in stable rows so
	-- headings, controls and the footer can never overlap.
	-- ------------------------------------------------------------------
	local RIGHT_X = pad + LEFT_W + 22

	local editorHeading = Addon.MakeHeading(page, "Selected profile")
	editorHeading:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -pad)

	local nameBox = MakeEditBox(page, "_ChungusNameBox", 170)
	nameBox:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -(pad + 20))
	nameBox:SetScript("OnEnterPressed", function(self)
		local old = Addon.ui.selected
		local newName = Trim(self:GetText())
		if old and newName ~= "" then
			API.RenameProfile(old, newName)
			Addon.ui.selected = newName
		end
		self:ClearFocus()
		Addon.RefreshUI()
	end)

	-- Confirm-armed delete: first click arms, second click within 3s deletes.
	local deleteBtn = MakeButton(page, nil, 56, 22, "Delete")
	deleteBtn:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X + 176, -(pad + 19))
	deleteBtn:SetScript("OnClick", function(self)
		local name = Addon.ui.selected
		if not name then return end
		if not self.armed or self.armed ~= name or GetTime() - (self.armedAt or 0) > 3 then
			self.armed = name
			self.armedAt = GetTime()
			self:SetText("Sure?")
			return
		end
		self.armed = nil
		self:SetText("Delete")
		API.DeleteProfile(name)
		Addon.ui.selected = nil
		Addon.RefreshUI()
	end)

	local defLabel = Addon.MakeLabel(page, "Set default")
	defLabel:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -(pad + 48))
	local defaultButtons = {}
	for i, def in ipairs({ { "Global", "global" }, { "Class", "class" }, { "Role", "role" } }) do
		local btn = MakeButton(page, nil, 54, 20, def[1])
		btn:SetNormalFontObject("GameFontNormalSmall")
		btn:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X + 74 + (i - 1) * 58, -(pad + 48))
		btn.tier = def[2]
		btn:SetScript("OnClick", function(self)
			if Addon.ui.selected then
				API.SetDefaultTier(self.tier, Addon.ui.selected)
				Addon.RefreshUI()
			end
		end)
		defaultButtons[i] = btn
	end

	local onLoginCheck = Addon.MakeCheck(page, "Run actions at login")
	onLoginCheck:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -(pad + 74))
	onLoginCheck:SetScript("OnClick", function(self)
		local profile = API.GetProfile(Addon.ui.selected)
		if profile then
			profile.onLogin = self:GetChecked() and true or false
		end
	end)

	local roleLabel = Addon.MakeLabel(page, "Character role")
	roleLabel:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -(pad + 100))
	local roleBtn = MakeButton(page, "_ChungusRoleBtn", 92, 20, "Role: none")
	roleBtn:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X + 96, -(pad + 100))
	roleBtn:SetScript("OnClick", function()
		local current = ChungusCharDB.role or "none"
		local nextIdx = 2
		for i, r in ipairs(API.ROLES) do
			if r == current then nextIdx = (i % #API.ROLES) + 1 end
		end
		local nextRole = API.ROLES[nextIdx]
		ChungusCharDB.role = (nextRole ~= "none") and nextRole or nil
		Addon.RefreshUI()
	end)
	roleBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Role for this character", 1, 0.82, 0)
		GameTooltip:AddLine("Used by the role default when resolving Auto.", 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)
	roleBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local modsLabel = Addon.MakeLabel(page, "Modules included in this profile")
	modsLabel:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X, -(pad + 126))

	-- ------------------------------------------------------------------
	-- Module include flags: one checkbox per registered module (the Profiles
	-- tab itself has nothing to apply, so it is not listed).
	-- ------------------------------------------------------------------
	local MOD_CHECKS = 8
	local MOD_COLS = 2
	local modChecks = {}
	for i = 1, MOD_CHECKS do
		local cb = Addon.MakeCheck(page, "")
		local col = (i - 1) % MOD_COLS
		local row = math.floor((i - 1) / MOD_COLS)
		cb:SetPoint("TOPLEFT", page, "TOPLEFT",
			RIGHT_X + col * 186, -(pad + 146 + row * 22))
		cb:SetScript("OnClick", function(self)
			local profile = API.GetProfile(Addon.ui.selected)
			if self.modKey and profile then
				profile.modules[self.modKey] = self:GetChecked() and true or false
			end
		end)
		modChecks[i] = cb
	end

	-- Minimap button visibility (shared with ChungusMinimap.lua).
	local minimapCheck = Addon.MakeCheck(page, "Minimap button")
	minimapCheck:SetPoint("TOPLEFT", page, "TOPLEFT", RIGHT_X,
		-(pad + 146 + math.ceil(MOD_CHECKS / MOD_COLS) * 22 + 6))
	minimapCheck:SetScript("OnClick", function(self)
		local s = API.GetSettings()
		s.showMinimap = self:GetChecked() and true or false
		if Addon.UpdateMinimapVisibility then Addon.UpdateMinimapVisibility()
		elseif Chungus.Core and Chungus.Core.UpdateMinimapVisibility then Chungus.Core.UpdateMinimapVisibility() end
	end)

	-- ------------------------------------------------------------------
	-- Detect popup: previews the live state of loaded addons, then creates a
	-- profile from it or recaptures the selected one. Rows keep each addon's
	-- exact current profile name, so the result reproduces this character.
	-- ------------------------------------------------------------------
	local detect = CreateFrame("FRAME", "_ChungusDetectPopup", page,
		BackdropTemplateMixin and "BackdropTemplate" or nil)
	detect:SetSize(440, 430)
	detect:SetPoint("CENTER", page, "CENTER", 0, 0)
	if detect.SetBackdrop then
		detect:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 32,
			insets = { left = 11, right = 12, top = 12, bottom = 11 },
		})
		detect:SetBackdropColor(0, 0, 0, 0.97)
	end
	detect:SetFrameLevel(page:GetFrameLevel() + 30)
	detect:EnableMouse(true)
	detect:Hide()

	detect.title = MakeLabel(detect, "Detect profile from loaded addons")
	detect.title:SetPoint("TOPLEFT", detect, "TOPLEFT", 16, -14)

	local detectNameLabel = MakeLabel(detect, "Name:")
	detectNameLabel:SetPoint("TOPLEFT", detect, "TOPLEFT", 16, -40)
	local detectNameBox = MakeEditBox(detect, "_ChungusDetectName", 250)
	detectNameBox:SetPoint("LEFT", detectNameLabel, "RIGHT", 6, 0)

	local detectFilter = MakeEditBox(detect, "_ChungusDetectFilter", 230)
	detectFilter:SetPoint("TOPLEFT", detect, "TOPLEFT", 16, -66)

	local detectFilterHint = MakeLabel(detect, "filter: type to search", "LEFT")
	detectFilterHint:SetPoint("LEFT", detectFilter, "RIGHT", 8, 0)
	detectFilterHint:SetTextColor(0.6, 0.6, 0.6)

	local detectList = CreateFrame("ScrollFrame", "_ChungusDetectScroll", detect,
		"UIPanelScrollFrameTemplate")
	detectList:SetPoint("TOPLEFT", detect, "TOPLEFT", 20, -90)
	detectList:SetPoint("BOTTOMRIGHT", detect, "BOTTOMRIGHT", -34, 132)
	detectList:EnableMouseWheel(true)

	local detectContent = CreateFrame("FRAME", nil, detectList)
	detectContent:SetSize(350, 1)
	detectList:SetScrollChild(detectContent)

	detectList:SetScript("OnMouseWheel", function(self, delta)
		local maxScroll = math.max(0, (detectContent:GetHeight() or 0) - (self:GetHeight() or 0))
		local value = (self:GetVerticalScroll() or 0) - (delta or 0) * 42
		if value < 0 then value = 0 end
		if value > maxScroll then value = maxScroll end
		self:SetVerticalScroll(value)
		local bar = self.ScrollBar or _G["_ChungusDetectScrollScrollBar"]
		if bar then bar:SetValue(value) end
	end)

	detect.targets = {}
	detect.targetChecks = {}
	detect.snapGroups = {}
	detect.snapChecks = {}
	detect.includeSnapshots = false
	detect.filterText = ""
	detect.entries = {}
	detect.rows = {}
	detect.headers = {}

	local function MatchAllWords(text, words)
		local lower = string.lower(text or "")
		for _, w in ipairs(words) do
			if not string.find(lower, w, 1, true) then return false end
		end
		return true
	end

	local function CreateDetectRow(index)
		local name = "_ChungusDetectCheck" .. index
		local cb = CreateFrame("CHECKBUTTON", name, detectContent, "UICheckButtonTemplate")
		cb:SetSize(20, 20)
		local fs = _G[name .. "Text"]
		if fs then
			fs:SetFontObject("GameFontHighlightSmall")
			fs:SetPoint("LEFT", cb, "RIGHT", 0, 0)
			fs:SetJustifyH("LEFT")
			fs:SetWordWrap(false)
			fs:SetWidth(320)
		end
		cb:SetScript("OnClick", function(self)
			local entry = self.entry
			if not entry then return end
			local checked = self:GetChecked() and true or false
			if entry.target then
				detect.targetChecks[entry.target.key] = checked
			elseif entry.snap then
				detect.snapChecks[entry.snap] = checked
			end
			detect:UpdateCount()
		end)
		return cb
	end

	function detect:UpdateCount()
		local profiles, snaps = 0, 0
		for _, on in pairs(self.targetChecks) do if on then profiles = profiles + 1 end end
		if self.includeSnapshots then
			for _, on in pairs(self.snapChecks) do if on then snaps = snaps + 1 end end
		end
		self.countLabel:SetText(("%d profile(s), %d savedvar(s) checked")
			:format(profiles, snaps))
	end

	function detect:BuildEntries()
		local words = {}
		for w in ((self.filterText or ""):gmatch("%S+")) do
			tinsert(words, string.lower(w))
		end
		local entries = {}
		local function AddSection(title, items)
			if #items == 0 then return end
			tinsert(entries, { header = title })
			for _, item in ipairs(items) do tinsert(entries, item) end
		end

		local targetItems = {}
		for _, t in ipairs(self.targets) do
			if MatchAllWords(t.label .. " " .. tostring(t.current), words) then
				tinsert(targetItems, { target = t })
			end
		end
		AddSection(("Addon profiles (%d)"):format(#targetItems), targetItems)

		if self.includeSnapshots then
			local snapItems = {}
			for _, group in ipairs(self.snapGroups) do
				for _, sv in ipairs(group.savedvars) do
					if MatchAllWords(sv .. " " .. tostring(group.addon), words) then
						tinsert(snapItems, { snap = sv, addon = group.addon })
					end
				end
			end
			AddSection(("Saved-variable snapshots (%d) - need /reload"):format(#snapItems), snapItems)
		end

		if #entries == 0 then
			tinsert(entries, { header = "Nothing matches the filter" })
		end
		self.entries = entries
		self:Layout()
		if detectList.SetVerticalScroll then detectList:SetVerticalScroll(0) end
	end

	function detect:Layout()
		local y = 0
		local rowIndex, headerIndex = 0, 0
		for _, entry in ipairs(self.entries) do
			if entry.header then
				headerIndex = headerIndex + 1
				local fs = self.headers[headerIndex]
				if not fs then
					fs = detectContent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
					fs:SetTextColor(1, 0.82, 0)
					self.headers[headerIndex] = fs
				end
				fs:SetText(entry.header)
				fs:ClearAllPoints()
				fs:SetPoint("TOPLEFT", detectContent, "TOPLEFT", 2, -y)
				fs:Show()
				y = y + 18
			else
				rowIndex = rowIndex + 1
				local cb = self.rows[rowIndex]
				if not cb then
					cb = CreateDetectRow(rowIndex)
					self.rows[rowIndex] = cb
				end
				cb.entry = entry
				if entry.target then
					local suffix = entry.target.requiresReload and "   (reload)" or ""
					cb:SetText(entry.target.label .. "   ->   " .. tostring(entry.target.current) .. suffix)
					cb:SetChecked(self.targetChecks[entry.target.key] ~= false)
				else
					cb:SetText(entry.snap .. "   (" .. tostring(entry.addon) .. ")")
					cb:SetChecked(self.snapChecks[entry.snap] == true)
				end
				cb:ClearAllPoints()
				cb:SetPoint("TOPLEFT", detectContent, "TOPLEFT", 2, -y)
				cb:Show()
				y = y + 20
			end
		end
		for i = rowIndex + 1, #self.rows do
			self.rows[i].entry = nil
			self.rows[i]:Hide()
		end
		for i = headerIndex + 1, #self.headers do
			self.headers[i]:Hide()
		end
		detectContent:SetHeight(math.max(1, y + 2))
		local bar = detectList.ScrollBar or _G["_ChungusDetectScrollScrollBar"]
		if bar then
			local maxScroll = math.max(0, (detectContent:GetHeight() or 0) - (detectList:GetHeight() or 0))
			bar:SetMinMaxValues(0, maxScroll)
			bar:SetValue(math.min(detectList:GetVerticalScroll() or 0, maxScroll))
		end
		self:UpdateCount()
	end

	local snapToggle = Addon.MakeCheck(detect, "Also capture saved-variable snapshots")
	snapToggle:SetPoint("BOTTOMLEFT", detect, "BOTTOMLEFT", 18, 104)
	snapToggle:SetScript("OnClick", function(self)
		detect.includeSnapshots = self:GetChecked() and true or false
		detect:BuildEntries()
	end)
	snapToggle:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Saved-variable snapshots", 1, 0.82, 0)
		GameTooltip:AddLine("Copies the raw settings tables of addons that have", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("no profile API. Restoring them needs a /reload.", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("Large addons (Details, Questie) grow the profile file.", 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)
	snapToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

	detect.countLabel = MakeLabel(detect, "", "LEFT")
	detect.countLabel:SetPoint("BOTTOMLEFT", detect, "BOTTOMLEFT", 18, 80)
	detect.countLabel:SetTextColor(0.65, 0.65, 0.65)

	local function MakeDetectName()
		local className = UnitClass("player") or "profile"
		local base = ("Detected %s %s"):format(className, date("%d/%m %H:%M"))
		local db = DB()
		local name, n = base, 1
		while db.profiles[name] do
			n = n + 1
			name = base .. " " .. n
		end
		return name
	end

	local function DetectSelection()
		local targets, snapshots, count = {}, {}, 0
		for _, t in ipairs(detect.targets) do
			if detect.targetChecks[t.key] then
				targets[t.key] = true
				count = count + 1
			end
		end
		if detect.includeSnapshots then
			for sv, on in pairs(detect.snapChecks) do
				if on then snapshots[sv] = true end
			end
		end
		return targets, snapshots, count
	end

	local createBtn = MakeButton(detect, nil, 104, 22, "Create new")
	createBtn:SetPoint("BOTTOMLEFT", detect, "BOTTOMLEFT", 18, 40)
	createBtn:SetScript("OnClick", function()
		local name = Trim(detectNameBox:GetText())
		if name == "" then
			print("[Chungus] Type a profile name first.")
			return
		end
		local targets, snapshots, count = DetectSelection()
		if count == 0 and next(snapshots) == nil then
			print("[Chungus] Nothing checked - tick at least one addon.")
			return
		end
		local ok, err = API.DetectIntoProfile(name, {
			targets = targets, snapshots = snapshots, createOnly = true,
		})
		if not ok then
			print("[Chungus] " .. tostring(err) .. " - use Update selected to overwrite it.")
			return
		end
		Addon.ui.selected = name
		detect:Hide()
		Addon.RefreshUI()
	end)

	local updateBtn = MakeButton(detect, nil, 150, 22, "Update selected")
	updateBtn:SetPoint("BOTTOMLEFT", detect, "BOTTOMLEFT", 128, 40)
	updateBtn:SetScript("OnClick", function(self)
		local name = Addon.ui.selected
		if not name or not API.GetProfile(name) then
			print("[Chungus] Select a profile first, then update it with Detect.")
			return
		end
		if not self.armed or GetTime() - (self.armedAt or 0) > 4 then
			self.armed = true
			self.armedAt = GetTime()
			self:SetText("Sure? Recapture")
			return
		end
		self.armed = nil
		local targets, snapshots, count = DetectSelection()
		if count == 0 and next(snapshots) == nil then
			print("[Chungus] Nothing checked - tick at least one addon.")
			return
		end
		API.DetectIntoProfile(name, { targets = targets, snapshots = snapshots })
		detect:Hide()
		Addon.RefreshUI()
	end)
	updateBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Recapture the selected profile", 1, 0.82, 0)
		GameTooltip:AddLine("Rewrites its 'switch profile' rows from the live", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("addon state. Command, function-call and snapshot", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("rows are kept. Click twice to confirm.", 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)
	updateBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local detectCloseBtn = MakeButton(detect, nil, 70, 22, "Close")
	detectCloseBtn:SetPoint("BOTTOMLEFT", detect, "BOTTOMLEFT", 284, 40)
	detectCloseBtn:SetScript("OnClick", function() detect:Hide() end)

	local function ResetDetectButtons()
		updateBtn.armed = nil
		updateBtn:SetText("Update selected")
	end
	detect:SetScript("OnHide", ResetDetectButtons)

	detectFilter:SetScript("OnTextChanged", function(self)
		detect.filterText = string.lower((self:GetText() or ""):match("^%s*(.-)%s*$") or "")
		detect:BuildEntries()
	end)

	function detect:Open()
		-- Force a rescan so addons that load late show up.
		self.targets = API.GetDetectableTargets()
		self.snapGroups = API.GetSavedvarCandidates()
		self.targetChecks = {}
		for _, t in ipairs(self.targets) do self.targetChecks[t.key] = true end
		self.snapChecks = {}
		self.includeSnapshots = false
		snapToggle:SetChecked(false)
		self.filterText = ""
		detectFilter:SetText("")
		detectNameBox:SetText(MakeDetectName())
		ResetDetectButtons()
		self:BuildEntries()
		if detectList.SetVerticalScroll then detectList:SetVerticalScroll(0) end
		local pageHeight = page:GetHeight() or 430
		local height = math.max(240, math.min(560, pageHeight - 8))
		self:SetHeight(height)
		updateBtn:SetText("Update selected")
		self:Show()
		detectNameBox:SetFocus()
	end

	detectBtn:SetScript("OnClick", function() detect:Open() end)

	-- ------------------------------------------------------------------
	-- Footer: one status line above a divider, apply controls right-aligned.
	-- ------------------------------------------------------------------
	local footerRule = Addon.MakeDivider(page, nil, 0.1)
	footerRule:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 36)
	footerRule:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 36)

	local statusText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	statusText:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 44)
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(false)
	statusText:SetTextColor(0.7, 0.7, 0.7)

	local footerButtons = {}
	local lastFooterBtn

	local function FooterButton(label, width)
		local btn = MakeButton(page, nil, width, 22, label)
		if lastFooterBtn then
			btn:SetPoint("RIGHT", lastFooterBtn, "LEFT", -6, 0)
		else
			btn:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 4)
		end
		lastFooterBtn = btn
		tinsert(footerButtons, 1, btn)
		return btn
	end

	local function MakeApplyButton(label, tier, tip)
		local btn = FooterButton(label, 62)
		btn:SetScript("OnClick", function()
			local name = tier and API.GetDefaultTier(tier) or nil
			if tier and not name then
				print("[Chungus] No " .. tier .. " default set (select a profile, then press its Set-as-default button).")
				return
			end
			API.ApplyProfile(name)
		end)
		if tip then
			btn:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(label, 1, 0.82, 0)
				GameTooltip:AddLine(tip, 0.9, 0.9, 0.9)
				GameTooltip:Show()
			end)
			btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
		return btn
	end

	MakeApplyButton("Auto", nil, "Resolves applied > class > role > global and applies that profile.")
	MakeApplyButton("Global", "global", "Applies the global default profile.")
	MakeApplyButton("Class", "class", "Applies this character's class default.")
	MakeApplyButton("Role", "role", "Applies this character's role default.")

	local clearBtn = FooterButton("Clear", 62)
	clearBtn:SetScript("OnClick", function() API.ClearApplied() end)

	-- Confirm-armed reset of THIS character only: applied profile + role back to
	-- unset, so Auto falls through to class/role/global defaults again. Global
	-- profiles and defaults are untouched.
	local resetBtn = FooterButton("Reset Char", 76)
	resetBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Reset this character", 1, 0.82, 0)
		GameTooltip:AddLine("Clears the applied profile and the role for this", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("character only. Profiles and global defaults stay.", 0.9, 0.9, 0.9)
		GameTooltip:AddLine("Auto then resolves from class > role > global.", 0.9, 0.9, 0.9)
		GameTooltip:Show()
	end)
	resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	resetBtn:SetScript("OnClick", function(self)
		if not self.armed or GetTime() - (self.armedAt or 0) > 3 then
			self.armed = true
			self.armedAt = GetTime()
			self:SetText("Sure?")
			return
		end
		self.armed = nil
		self:SetText("Reset Char")
		ChungusCharDB.applied = nil
		ChungusCharDB.role = nil
		print("[Chungus] This character's applied profile and role were reset.")
		Addon.RefreshUI()
	end)

	function page.layout()
		local p = Addon.GetPagePadding()
		local width = page:GetWidth() or 600
		local rx = p + LEFT_W + 22

		listHeader:SetPoint("TOPLEFT", page, "TOPLEFT", p, -p)
		profileScroll:ClearAllPoints()
		profileScroll:SetPoint("TOPLEFT", page, "TOPLEFT", p, -(p + 22))
		profileScroll:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p, 92)
		leftRule:ClearAllPoints()
		leftRule:SetPoint("TOPLEFT", page, "TOPLEFT", p + LEFT_W + 10, -(p + 20))
		leftRule:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p + LEFT_W + 10, 40)
		detectBtn:ClearAllPoints()
		detectBtn:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p, 64)
		newProfileBox:ClearAllPoints()
		newProfileBox:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p, 38)
		newProfileBtn:ClearAllPoints()
		newProfileBtn:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p + LEFT_W - 54, 37)
		listNote:ClearAllPoints()
		listNote:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p, 20)

		editorHeading:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -p)
		nameBox:ClearAllPoints()
		nameBox:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -(p + 20))
		deleteBtn:ClearAllPoints()
		deleteBtn:SetPoint("TOPLEFT", page, "TOPLEFT", rx + 176, -(p + 19))
		defLabel:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -(p + 48))
		for i, btn in ipairs(defaultButtons) do
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", page, "TOPLEFT", rx + 74 + (i - 1) * 58, -(p + 48))
		end
		onLoginCheck:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -(p + 74))
		roleLabel:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -(p + 100))
		roleBtn:ClearAllPoints()
		roleBtn:SetPoint("TOPLEFT", page, "TOPLEFT", rx + 96, -(p + 100))
		modsLabel:SetPoint("TOPLEFT", page, "TOPLEFT", rx, -(p + 126))
		for i, cb in ipairs(modChecks) do
			local col = (i - 1) % MOD_COLS
			local row = math.floor((i - 1) / MOD_COLS)
			cb:ClearAllPoints()
			cb:SetPoint("TOPLEFT", page, "TOPLEFT", rx + col * 186, -(p + 146 + row * 22))
		end
		minimapCheck:ClearAllPoints()
		minimapCheck:SetPoint("TOPLEFT", page, "TOPLEFT", rx,
			-(p + 146 + math.ceil(MOD_CHECKS / MOD_COLS) * 22 + 6))

		footerRule:ClearAllPoints()
		footerRule:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 36)
		footerRule:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 36)
		statusText:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", p, 44)

		local total = 0
		for _, btn in ipairs(footerButtons) do
			total = total + (btn:GetWidth() or 62) + 6
		end
		statusText:SetWidth(math.max(120, width - total - 8))
	end
	page.layout()

	-- ------------------------------------------------------------------
	-- Rendering.
	-- ------------------------------------------------------------------
	local function RenderEditor()
		local db = DB()
		local selected = Addon.ui.selected
		local profile = selected and db.profiles[selected] or nil

		-- Disarm a pending delete when the selection changes.
		if deleteBtn.armed and deleteBtn.armed ~= selected then
			deleteBtn.armed = nil
			deleteBtn:SetText("Delete")
		end

		-- if nothing is selected yet, pick the first profile
		if not profile and not selected then
			local names = API.GetProfiles()
			if names[1] then
				selected = names[1]
				Addon.ui.selected = selected
				profile = db.profiles[selected]
			end
		end

		nameBox:SetText(profile and selected or "")
		-- Enable/Disable instead of SetEnabled: present on every client generation.
		if profile then nameBox:Enable() else nameBox:Disable() end
		if profile then deleteBtn:Enable() else deleteBtn:Disable() end

		if profile then
			onLoginCheck:Enable()
			onLoginCheck:SetChecked(profile.onLogin)
		else
			onLoginCheck:Disable()
			onLoginCheck:SetChecked(false)
		end

		-- module checkboxes
		local idx = 0
		for _, tab in ipairs(Addon.Tabs) do
			if tab.key ~= "profiles" and idx < MOD_CHECKS then
				idx = idx + 1
				modChecks[idx].modKey = tab.key
				modChecks[idx]:Show()
				if modChecks[idx].label then modChecks[idx].label:SetText(tab.title) end
				if profile then
					modChecks[idx]:Enable()
					if profile.modules[tab.key] == nil then profile.modules[tab.key] = true end
					modChecks[idx]:SetChecked(profile.modules[tab.key])
				else
					modChecks[idx]:Disable()
					modChecks[idx]:SetChecked(false)
				end
			end
		end
		for i = idx + 1, MOD_CHECKS do
			modChecks[i].modKey = nil
			modChecks[i]:Hide()
		end

		if minimapCheck then
			minimapCheck:SetChecked(API.GetSettings().showMinimap ~= false)
		end
	end

	local function RenderStatus()
		local db = DB()
		local resolved, via = API.GetResolvedProfile()
		local role = ChungusCharDB.role or "none"
		statusText:SetText(("Applied: %s   |   Auto: %s   |   Global: %s"):format(
			ChungusCharDB.applied or "-",
			resolved and (resolved .. " (" .. via .. ")") or "-",
			db.globalDefault or "-"))
		roleBtn:SetText("Role: " .. role)
	end

	page.render = function()
		RenderProfileList()
		RenderEditor()
		RenderStatus()
	end
end)
