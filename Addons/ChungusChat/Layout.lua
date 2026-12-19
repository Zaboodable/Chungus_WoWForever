-- Chungus Chat - layout: route message groups and position chat panes.
--
-- We own layout, not message rendering. Panes are real Blizzard ChatFrames.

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

local function FrameRect(frame)
	if not frame or not frame.GetLeft then return nil end
	local okL, left = pcall(frame.GetLeft, frame)
	local okB, bottom = pcall(frame.GetBottom, frame)
	local okW, width = pcall(frame.GetWidth, frame)
	local okH, height = pcall(frame.GetHeight, frame)
	if not (okL and okB and okW and okH) then return nil end
	if not (left and bottom and width and height) then return nil end
	if width <= 0 or height <= 0 then return nil end
	return { left = left, bottom = bottom, width = width, height = height,
		right = left + width, top = bottom + height }
end

local function SaveFrame(frame)
	if not frame then return end
	if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, true) end
	-- Don't force-save every time for docked main; saving is useful for undocked loot.
	local name = frame.GetName and frame:GetName()
	if name ~= "ChatFrame1" and FCF_SavePositionAndDimensions then
		pcall(FCF_SavePositionAndDimensions, frame)
	end
end

local function PlaceFrame(frame, rect)
	if not frame or not rect then return end
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left or rect.x, rect.bottom or rect.y)
	frame:SetSize(rect.width or rect.w, rect.height or rect.h)
	SaveFrame(frame)
end

local function EnsureMainVisible()
	local main = _G.ChatFrame1
	if not main then return end
	if main.Show then pcall(main.Show, main) end
	-- Re-select main in the dock so it isn't hidden behind another docked tab.
	if FCF_SelectDockFrame then pcall(FCF_SelectDockFrame, main) end
	local dock = _G.GENERAL_CHAT_DOCK or _G.GeneralDockManager
	if dock and dock.SelectWindow then pcall(dock.SelectWindow, dock, main) end
	if FCFDock_SelectWindow and dock then pcall(FCFDock_SelectWindow, dock, main) end
end

local function Undock(frame)
	if not frame then return end
	-- Make it a real separate window (not a docked tab).
	if FCF_UnDockFrame then pcall(FCF_UnDockFrame, frame) end
	if FCF_SetTabPosition then pcall(FCF_SetTabPosition, frame, 0) end
	if frame.SetMovable then pcall(frame.SetMovable, frame, true) end
	if frame.SetClampedToScreen then pcall(frame.SetClampedToScreen, frame, true) end
	if frame.Show then frame:Show() end
	local tab = frame.GetName and _G[frame:GetName() .. "Tab"]
	if tab and tab.Show then tab:Show() end
	-- Keep the main chat visible (selecting a docked tab can hide it).
	EnsureMainVisible()
end

local function ActivePaneIds(cfg)
	cfg = cfg or M.GetConfig()
	return M.ActivePanes(cfg)
end

local function PaneFrame(cfg, id)
	local p = cfg.panes and cfg.panes[id]
	return p, GetFrame(p)
end

function M.ApplyRouting()
	local cfg = M.GetConfig()
	local active = ActivePaneIds(cfg)
	local paneGroups = {}
	for _, id in ipairs(active) do paneGroups[id] = {} end
	for _, cat in ipairs(M.CATEGORIES) do
		local dest = cfg.routes and cfg.routes[cat.id]
		if dest == nil then dest = "left" end
		if dest ~= "none" and paneGroups[dest] and cat.kind == "group" then
			for _, g in ipairs(cat.groups) do paneGroups[dest][#paneGroups[dest]+1] = g end
		end
	end
	for _, id in ipairs(active) do
		local p, frame = PaneFrame(cfg, id)
		if frame then
			ClearGroups(frame)
			AddGroups(frame, paneGroups[id])
			if FCF_DockUpdate then pcall(FCF_DockUpdate) end
		else
			M.Print("pane '" .. tostring(id) .. "' frame not found: " .. tostring(p and p.frame))
		end
	end
	M.Print("Routing applied (" .. tostring(cfg.preset) .. "-pane).")
	M.InstallHooks()
end

local function LayoutForTwo(cfg)
	local _, main = PaneFrame(cfg, "left")
	local _, loot = PaneFrame(cfg, "right")
	local mainRect = FrameRect(main)
	local lootRect = FrameRect(loot)
	-- Fallback: if main has no rect (rare/unanchored), use a safe default.
	if not mainRect then
		local uiW = (UIParent and UIParent:GetWidth()) or 1024
		local uiH = (UIParent and UIParent:GetHeight()) or 768
		mainRect = { left = 35, bottom = 120, width = 430, height = 200, right = 465, top = 320 }
		-- keep within screen
		if mainRect.right > uiW - 40 then mainRect.width = math.max(200, uiW - 360) mainRect.right = mainRect.left + mainRect.width end
		if mainRect.top > uiH - 40 then mainRect.bottom = 80 end
	end
	local layout = cfg.layout or {}
	local gap = tonumber(layout.gap) or 6
	local width = tonumber(layout.lootWidth) or 320
	local matchHeight = layout.matchHeight ~= false
	local bottom = mainRect.bottom
	local height = matchHeight and mainRect.height or (lootRect and lootRect.height) or mainRect.height
	local left = mainRect.right + gap
	-- keep on screen
	local uiW = (UIParent and UIParent:GetWidth()) or 1024
	if left + width > uiW - 8 then
		width = math.max(180, uiW - 8 - left)
	end
	return {
		left = { left = mainRect.left, bottom = mainRect.bottom, width = mainRect.width, height = mainRect.height },
		right = { left = left, bottom = bottom, width = width, height = height },
	}
end

function M.SnapLayout()
	local cfg = M.GetConfig()
	M.ApplyRouting()
	local active = ActivePaneIds(cfg)
	local use3 = (cfg.preset == "3")
	local layout = cfg.layout or {}

	if not use3 then
		local rects, err = LayoutForTwo(cfg)
		if not rects then
			M.Print("Snap failed: " .. tostring(err))
			return
		end
		local _, main = PaneFrame(cfg, "left")
		local _, loot = PaneFrame(cfg, "right")
		if loot then
			Undock(loot)
			PlaceFrame(loot, rects.right)
		end
		-- only move main when explicitly requested; it is docked and users place it.
		if layout.snapMain and main then
			PlaceFrame(main, rects.left)
		end
		EnsureMainVisible()
		M.Print("Snapped loot pane to the right of main (gap " .. tostring(layout.gap or 6) .. ", width " .. tostring(rects.right.width) .. ").")
		M.InstallHooks()
		return
	end

	-- 3-pane: simple horizontal split across the screen, conservative.
	local _, leftF = PaneFrame(cfg, "left")
	local _, midF = PaneFrame(cfg, "middle")
	local _, rightF = PaneFrame(cfg, "right")
	local base = FrameRect(leftF) or { left = 24, bottom = 140, width = 420, height = 240, right = 444, top = 380 }
	local gap = tonumber(layout.gap) or 6
	local totalW = ((UIParent and UIParent:GetWidth()) or 1024) - 48
	local w = math.floor((totalW - gap * 2) / 3)
	local bottom = base.bottom
	local height = base.height
	local rects = {
		left   = { left = 24, bottom = bottom, width = w, height = height },
		middle = { left = 24 + w + gap, bottom = bottom, width = w, height = height },
		right  = { left = 24 + (w + gap) * 2, bottom = bottom, width = totalW - (w + gap) * 2, height = height },
	}
	for _, id in ipairs(active) do
		local p, frame = PaneFrame(cfg, id)
		if frame then
			if p and p.docked == false then Undock(frame) end
			PlaceFrame(frame, rects[id])
		end
	end
	M.Print("Snapped 3-pane layout.")
	M.InstallHooks()
end

-- Back-compat name used by button/profile apply: route only, no surprise move.
function M.ApplyLayout()
	local cfg = M.GetConfig()
	M.ApplyRouting()
	if cfg.layout and cfg.layout.snapOnApply then
		M.SnapLayout()
	end
end

function M.ResetLayout()
	local frame1 = _G.ChatFrame1
	if frame1 then
		for _, cat in ipairs(M.CATEGORIES) do
			if cat.kind == "group" then AddGroups(frame1, cat.groups) end
		end
	end
	M.Reset()
	M.Print("Chat settings reset to defaults (groups restored to General).")
end

---------------------------------------------------------------------------
-- Drag-snap: when a managed pane is dropped near another, join them.
---------------------------------------------------------------------------

local function IsManagedFrame(frame)
	if not frame or not frame.GetName then return nil end
	local name = frame:GetName()
	local cfg = M.GetConfig()
	for _, id in ipairs(ActivePaneIds(cfg)) do
		local p = cfg.panes and cfg.panes[id]
		if p and p.frame == name then return id, p end
	end
	return nil
end

local function Near(a, b, tol)
	return math.abs((a or 0) - (b or 0)) <= (tol or 20)
end

local function OverlapY(a, b)
	return a.bottom < b.top and a.top > b.bottom
end

function M.MaybeSnapDragged(frame)
	local ok = pcall(function()
		local cfg = M.GetConfig()
		local layout = cfg.layout or {}
		if layout.dockSnap == false then return end
		local id = IsManagedFrame(frame)
		if not id then return end
		local rect = FrameRect(frame)
		if not rect then return end
		local tol = tonumber(layout.dockTolerance) or 28
		local gap = tonumber(layout.gap) or 6

		for _, otherId in ipairs(ActivePaneIds(cfg)) do
			if otherId ~= id then
				local _, other = PaneFrame(cfg, otherId)
				local o = FrameRect(other)
				if o and OverlapY(rect, o) then
					-- dragged frame's left edge near other's right edge -> snap right of other
					if Near(rect.left, o.right + gap, tol) or Near(rect.left, o.right, tol) then
						PlaceFrame(frame, { left = o.right + gap, bottom = o.bottom, width = rect.width, height = o.height })
						M.Print("Snapped " .. id .. " to the right of " .. otherId .. ".")
						EnsureMainVisible()
						return
					end
					-- dragged frame's right edge near other's left edge -> snap left of other
					if Near(rect.right, o.left - gap, tol) or Near(rect.right, o.left, tol) then
						PlaceFrame(frame, { left = o.left - gap - rect.width, bottom = o.bottom, width = rect.width, height = o.height })
						M.Print("Snapped " .. id .. " to the left of " .. otherId .. ".")
						EnsureMainVisible()
						return
					end
					-- align heights when edges are close
					if Near(rect.left, o.right + gap, tol * 2) or Near(rect.right, o.left - gap, tol * 2) then
						PlaceFrame(frame, { left = rect.left, bottom = o.bottom, width = rect.width, height = o.height })
						EnsureMainVisible()
						return
					end
				end
			end
		end
	end)
	-- swallow errors so we never break chat dragging
	if not ok then end
end

local hooksInstalled = false
function M.InstallHooks()
	if hooksInstalled then return end
	hooksInstalled = true
	if type(hooksecurefunc) == "function" and type(_G.FCF_StopDragging) == "function" then
		hooksecurefunc("FCF_StopDragging", function(frame)
			M.MaybeSnapDragged(frame)
		end)
	end
end
