-- Chungus Chat - layout: apply pane positions/sizes and message-group routing.

local AddonName, Addon = ...
local M = Addon

local function GetFrame(pane)
	if type(pane) ~= "table" then return nil end
	local name = pane.frame
	if type(name) ~= "string" or name == "" then return nil end
	local f = _G[name]
	if f and f.GetObjectType then return f end
	return nil
end
M.GetFrame = GetFrame

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end

local function ClearGroups(frame)
	-- Remove known groups from this frame (only the ones we manage).
	for _, cat in ipairs(M.CATEGORIES) do
		if cat.kind == "group" then
			for _, g in ipairs(cat.groups) do
				if _G.ChatFrame_RemoveMessageGroup then
					pcall(_G.ChatFrame_RemoveMessageGroup, frame, g)
				end
			end
		end
	end
end

local function AddGroups(frame, groups)
	for _, g in ipairs(groups or {}) do
		if _G.ChatFrame_AddMessageGroup then
			pcall(_G.ChatFrame_AddMessageGroup, frame, g)
		end
	end
end

-- Compute a simple 2-pane layout (left/right) within the screen with margins.
local function ComputeRects(cfg)
	local uiW = (UIParent and UIParent:GetWidth()) or 1024
	local uiH = (UIParent and UIParent:GetHeight()) or 768
	local margin = 24
	local bottom = 140 -- keep above action bars a bit; conservative
	local topPad = 180
	local gap = 8
	local totalW = uiW - margin * 2
	local height = math.max(180, uiH - bottom - topPad)
	local leftW = math.floor(totalW * 0.68)
	local rightW = totalW - leftW - gap
	local midW = math.floor(totalW * 0.28)
	-- 2-pane: left and right
	local rects = {}
	rects.left = { x = margin, y = bottom, w = leftW, h = height }
	rects.right = { x = margin + leftW + gap, y = bottom, w = rightW, h = height }
	-- 3-pane: left, middle, right
	local w3 = math.floor((totalW - gap * 2) / 3)
	rects._3 = {
		left   = { x = margin, y = bottom, w = w3, h = height },
		middle = { x = margin + w3 + gap, y = bottom, w = w3, h = height },
		right  = { x = margin + (w3 + gap) * 2, y = bottom, w = totalW - (w3 + gap) * 2, h = height },
	}
	return rects
end

local function PlaceFrame(frame, rect)
	if not frame or not rect then return end
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.x, rect.y)
	frame:SetSize(rect.w, rect.h)
	if frame.SetUserPlaced then frame:SetUserPlaced(true) end
	if FCF_SavePositionAndDimensions then pcall(FCF_SavePositionAndDimensions, frame) end
end

local function Undock(frame)
	if not frame then return end
	if FCF_UnDockFrame then pcall(FCF_UnDockFrame, frame) end
	if FCF_SetTabPosition then pcall(FCF_SetTabPosition, frame, 0) end
	if frame.SetMovable then frame:SetMovable(true) end
	frame:Show()
	local tab = _G[frame:GetName() .. "Tab"]
	if tab then tab:Show() end
end

local function Dock(frame)
	-- leave docking state alone for now (safer); main stays docked by default
end

function M.ApplyRouting()
	local cfg = M.GetConfig()
	local active = M.ActivePanes(cfg)
	local paneGroups = {}
	for _, id in ipairs(active) do paneGroups[id] = {} end
	for _, cat in ipairs(M.CATEGORIES) do
		local dest = cfg.routes and cfg.routes[cat.id]
		if dest and paneGroups[dest] and cat.kind == "group" then
			for _, g in ipairs(cat.groups) do paneGroups[dest][#paneGroups[dest]+1] = g end
		end
	end
	for _, id in ipairs(active) do
		local p = cfg.panes and cfg.panes[id]
		local frame = GetFrame(p)
		if frame then
			ClearGroups(frame)
			AddGroups(frame, paneGroups[id])
			if FCF_DockUpdate then pcall(FCF_DockUpdate) end
		else
			M.Print("pane '" .. id .. "' frame not found: " .. tostring(p and p.frame))
		end
	end
	M.Print("Routing applied (" .. cfg.preset .. "-pane).")
end

function M.ApplyLayout()
	local cfg = M.GetConfig()
	local active = M.ActivePanes(cfg)
	local rects = ComputeRects(cfg)
	local use3 = (cfg.preset == "3")

	M.ApplyRouting()

	-- Place only non-docked panes by default; moving the main docked frame can
	-- fight the dock manager. "Snap" places every active pane.
	for _, id in ipairs(active) do
		local p = cfg.panes and cfg.panes[id]
		local frame = GetFrame(p)
		if frame and p and p.docked == false then
			Undock(frame)
			local rect = (use3 and rects._3 and rects._3[id]) or rects[id]
			PlaceFrame(frame, rect)
		end
	end
	M.Print("Layout applied (windows placed for non-docked panes).")
end

function M.SnapLayout()
	local cfg = M.GetConfig()
	local active = M.ActivePanes(cfg)
	local rects = ComputeRects(cfg)
	local use3 = (cfg.preset == "3")
	M.ApplyRouting()
	for _, id in ipairs(active) do
		local p = cfg.panes and cfg.panes[id]
		local frame = GetFrame(p)
		if frame then
			if p and p.docked == false then Undock(frame) end
			local rect = (use3 and rects._3 and rects._3[id]) or rects[id]
			PlaceFrame(frame, rect)
		end
	end
	M.Print("Snapped " .. cfg.preset .. "-pane layout.")
end

function M.ResetLayout()
	-- Best-effort reset: put loot/money/skill/currency/xp/rep back on ChatFrame1 and keep ChatFrame5 where it is.
	local frame1 = _G.ChatFrame1
	local frame5 = _G.ChatFrame5
	if frame1 then
		for _, cat in ipairs(M.CATEGORIES) do
			if cat.kind == "group" then AddGroups(frame1, cat.groups) end
		end
	end
	if frame5 and FCF_DockFrame then pcall(FCF_DockFrame, frame5) end
	M.Reset()
	M.Print("Chat settings reset to defaults (groups restored to General).")
end
