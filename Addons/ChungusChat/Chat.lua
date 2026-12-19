-- Chungus Chat - UI: routing checklist with search, pane selector, apply/reset.

local AddonName, Addon = ...
local M = Addon

local Chungus = _G.Chungus
local API = Chungus.API
local Core = Chungus.Core

local function MakeButton(parent, text, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width or 120, 22)
	b:SetText(text)
	return b
end

local function MakeEdit(parent, width)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(width or 180, 20)
	box:SetAutoFocus(false)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	return box
end

API.RegisterTab("chat", "Chat", "ChungusChat", function(page)
	local header = Core.MakeHeading(page, "Chat Layout")
	local subtitle = Core.MakeLabel(page, "Route message groups into real chat frames. Loot is a separate window next to Main (not a tab).")
	subtitle:SetTextColor(0.6, 0.6, 0.6)

	local searchLabel = Core.MakeLabel(page, "Filter")
	searchLabel:SetTextColor(0.75, 0.75, 0.75)
	local search = MakeEdit(page, 220)
	local searchHint = Core.MakeLabel(page, "try: raid  instance  loot  whisper  trade")
	searchHint:SetTextColor(0.45, 0.45, 0.45)

	local presetLabel = Core.MakeLabel(page, "Panes:")
	local preset2 = MakeButton(page, "2 panes", 72)
	local preset3 = MakeButton(page, "3 panes", 72)

	local applyBtn = MakeButton(page, "Apply routing", 110)
	local snapBtn = MakeButton(page, "Snap windows", 100)
	local resetBtn = MakeButton(page, "Reset to defaults", 120)
	local status = Core.MakeLabel(page, "")

	local rows = {}
	local function Rebuild()
		local cfg = M.GetConfig()
		local filter = search:GetText() or ""
		local active = M.ActivePanes(cfg)

		-- clear old rows
		for _, r in ipairs(rows) do r:Hide(); r:SetParent(nil) end
		rows = {}

		local y = -(Core.GetPagePadding() + 92)
		for _, cat in ipairs(M.CATEGORIES) do
			if M.MatchCategory(cat, filter) then
				local row = CreateFrame("Frame", nil, page)
				row:SetSize(560, 20)
				row:SetPoint("TOPLEFT", page, "TOPLEFT", Core.GetPagePadding(), y)

				local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				label:SetPoint("LEFT", row, "LEFT", 0, 0)
				label:SetWidth(240)
				label:SetJustifyH("LEFT")
				label:SetText(cat.label .. (cat.kind == "channel" and "  |cff888888(channel)|r" or ""))

				if cat.kind == "channel" then
					local note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
					note:SetPoint("LEFT", row, "LEFT", 250, 0)
					note:SetText("|cff888888channel subscriptions: later|r")
				else
				local x = 250
				local choices = {}
				for _, paneId in ipairs(M.PANE_ORDER) do
					local pane = cfg.panes[paneId]
					local isActive = false
					for _, a in ipairs(active) do if a == paneId then isActive = true end end
					choices[#choices+1] = { id = paneId, name = (pane and pane.name or paneId), active = isActive }
				end
				choices[#choices+1] = { id = "none", name = "Off", active = true }

				local current = cfg.routes[cat.id]
				if current == nil then current = "left" end
				for _, choice in ipairs(choices) do
					local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
					cb:SetSize(22, 22)
					cb:SetPoint("LEFT", row, "LEFT", x, 0)
					local text = _G[cb:GetName() and (cb:GetName().."Text") or ""]
					if not text then
						text = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
						text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
						cb.text = text
					end
					text:SetText(choice.name)
					local checked = (current == choice.id)
					cb:SetChecked(checked)
					if not choice.active then
						cb:Disable(); text:SetTextColor(0.4,0.4,0.4)
					else
						text:SetTextColor(choice.id == "none" and 0.75 or 0.9, choice.id == "none" and 0.55 or 0.9, choice.id == "none" and 0.55 or 0.9)
					end
					cb:SetScript("OnClick", function(self)
						if self:GetChecked() then
							M.SetRoute(cat.id, choice.id)
						else
							-- clicking off the selected option disables the category
							M.SetRoute(cat.id, "none")
						end
						Rebuild()
					end)
					x = x + 90
				end
				end
				rows[#rows+1] = row
				y = y - 22
			end
		end

		local _, target = M.GetWriteTarget()
		status:SetText("|cff888888Saving to " .. target .. ". Pick one pane per category (or Off). Apply routing = messages only. Snap = place Loot right of Main. Saves to the active Chungus profile when one is applied.|r")
		status:ClearAllPoints()
		status:SetPoint("TOPLEFT", page, "TOPLEFT", Core.GetPagePadding(), y - 8)
	end

	search:SetScript("OnTextChanged", function() Rebuild() end)

	preset2:SetScript("OnClick", function() M.Set("preset","2"); Rebuild() end)
	preset3:SetScript("OnClick", function() M.Set("preset","3"); Rebuild() end)

	applyBtn:SetScript("OnClick", function()
		M.ApplyRouting()
		Rebuild()
	end)
	snapBtn:SetScript("OnClick", function()
		M.SnapLayout()
		Rebuild()
	end)
	resetBtn:SetScript("OnClick", function()
		M.ResetLayout()
		search:SetText("")
		Rebuild()
	end)

	function page.layout()
		local pad = Core.GetPagePadding()
		header:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -pad)
		subtitle:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 20))
		searchLabel:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 44))
		search:SetPoint("LEFT", searchLabel, "RIGHT", 8, -2)
		searchHint:SetPoint("LEFT", search, "RIGHT", 10, 2)
		presetLabel:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 68))
		preset2:SetPoint("LEFT", presetLabel, "RIGHT", 8, 0)
		preset3:SetPoint("LEFT", preset2, "RIGHT", 6, 0)
		applyBtn:SetPoint("LEFT", preset3, "RIGHT", 18, 0)
		resetBtn:SetPoint("LEFT", applyBtn, "RIGHT", 6, 0)
		Rebuild()
	end
	page.layout()
	page.render = function() Rebuild() end
	if M.InstallHooks then M.InstallHooks() end
end, function(profileName)
	-- apply handler: re-apply routing when a profile is applied (no surprise move)
	if M.ApplyRouting then M.ApplyRouting() end
end)

function M.PrintStatus()
	M.Print("v" .. M.VERSION)
	local cfg = M.GetConfig()
	local _, target = M.GetWriteTarget()
	M.Print("saving to " .. target .. "  ·  preset " .. tostring(cfg.preset) .. "-pane")
	local active = M.ActivePanes(cfg)
	for _, id in ipairs(active) do
		local p = cfg.panes and cfg.panes[id]
		local frame = M.GetFrame and M.GetFrame(p)
		M.Print(("pane %-6s -> %-11s %s"):format(id,
			tostring(p and p.frame or "?"), frame and "found" or "MISSING"))
	end
	local n = 0
	for _, cat in ipairs(M.CATEGORIES) do
		local dest = cfg.routes and cfg.routes[cat.id]
		if dest then n = n + 1 end
	end
		local off = 0
	for _, cat in ipairs(M.CATEGORIES) do if cfg.routes and cfg.routes[cat.id] == "none" then off = off + 1 end end
	M.Print(n .. " categories routed (" .. off .. " off). /cchat apply | /cchat snap")
end

SLASH_CHUNGUSCHAT1 = "/cchat"
SLASH_CHUNGUSCHAT2 = "/chunguschat"
SlashCmdList["CHUNGUSCHAT"] = function(msg)
	msg = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "snap" then
		if M.SnapLayout then M.SnapLayout() end
		return
	end
	if msg == "apply" or msg == "route" then
		if M.ApplyRouting then M.ApplyRouting() end
		return
	end
	M.PrintStatus()
end

M.Print("loaded v" .. M.VERSION .. " (layout + routing checklist). /cchat for status.")
