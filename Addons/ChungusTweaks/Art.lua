-- Chungus Tweaks - classic window art helpers.
--
-- The quest log is a window of this addon's own, drawn in the pre-
-- Dragonflight window frame (the silver metal border, the portrait ring, the
-- rock background). The helpers below are ported from Forevermore Classic UI
-- 1.29.3 (MIT, Akira GTX), which developed them against this client, so the
-- look matches the windows Forevermore reskins and the client quirks stay
-- handled:
--   * C_Texture.GetAtlasInfo is checked before SetAtlas (unknown atlases
--     raise in this client) and legacy files are probed before use,
--   * the classic scroll bar draws a fixed knob over the scroll thumb,
--   * the secure micro-button cover lives on UIParent and copies the
--     button's rect (anchoring it would make the micro button protected).
-- Nothing here registers modules or options; it is a small standalone kit.

local AddonName, Addon = ...

local CT = Addon
local T = CT.T

T.SCROLL_UP   = "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-"   -- + Up / Down / Disabled
T.SCROLL_DOWN = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-" -- + Up / Down / Disabled
T.SCROLL_KNOB = "Interface\\Buttons\\UI-ScrollBar-Knob"
T.PANEL_CLOSE = "Interface\\Buttons\\UI-Panel-MinimizeButton-"       -- + Up / Down / Disabled / Highlight

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

-- Clear anchors and set a single point.
--   CT.Point(region, "TOPLEFT", x, y)
--   CT.Point(region, "TOPLEFT", relativeTo, "BOTTOMLEFT", x, y)
function CT.Point(region, point, relativeTo, relativePoint, x, y)
	region:ClearAllPoints()
	if type(relativeTo) == "number" or relativeTo == nil then
		region:SetPoint(point, relativeTo or 0, relativePoint or 0)
	else
		region:SetPoint(point, relativeTo, relativePoint, x or 0, y or 0)
	end
end

-- Apply a legacy file texture (with optional tex coords) to a texture region.
function CT.SetTexture(texture, path, left, right, top, bottom)
	texture:SetTexture(path)
	if left then
		texture:SetTexCoord(left, right, top, bottom)
	else
		texture:SetTexCoord(0, 1, 0, 1)
	end
end

-- Whether a texture file exists in this client; legacy art is referenced by
-- path, so pieces a client no longer ships need a fallback.
local probe = UIParent:CreateTexture()
probe:Hide()
function CT.HasTexture(path)
	local found = probe:SetTexture(path)
	probe:SetTexture(nil)
	return found == true
end

-- Applies an atlas only if this client has it (SetAtlas errors on unknown
-- names). Returns true when it was applied.
function CT.SetAtlas(texture, name, useAtlasSize)
	if C_Texture.GetAtlasInfo(name) then
		texture:SetAtlas(name, useAtlasSize)
		return true
	end
	return false
end

-- Safe hooksecurefunc wrapper; missing globals/methods are skipped so a
-- rename cannot break the whole addon. Each hook runs protected.
local function Protect(fn)
	return function(...)
		xpcall(fn, geterrorhandler(), ...)
	end
end

function CT.Hook(target, method, fn)
	if type(method) == "function" then
		fn = method
		if type(target) == "string" and type(_G[target]) == "function" then
			hooksecurefunc(target, Protect(fn))
			return true
		end
		return false
	end
	if type(target) == "table" and type(target[method]) == "function" then
		hooksecurefunc(target, method, Protect(fn))
		return true
	end
	return false
end

-- Run now, or after combat when touching protected frames.
local pending = {}
function CT.RunOutOfCombat(fn)
	if InCombatLockdown() then
		table.insert(pending, fn)
	else
		fn()
	end
end

local outOfCombat = CreateFrame("FRAME")
outOfCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
outOfCombat:SetScript("OnEvent", function()
	if #pending == 0 then return end
	local queue = pending
	pending = {}
	for _, fn in ipairs(queue) do
		xpcall(fn, geterrorhandler())
	end
end)

---------------------------------------------------------------------------
-- The UI panel spot
---------------------------------------------------------------------------

-- The top offset the panel manager would use for a panel of this height
-- (CEPanelManager's ClampUIPanelY), in UIParent units.
function CT.PanelTop(yOffset, height, minYOffset, bottomClamp)
	local y = (GetUIPanelLayoutAttribute and GetUIPanelLayoutAttribute("TOP_OFFSET") or -116) + (yOffset or 0)
	local bottom = UIParent:GetTop() + y - height
	bottomClamp = bottomClamp or 140
	if bottom < bottomClamp then
		y = y + bottomClamp - bottom
	end
	return math.min(y, minYOffset or -10)
end

-- The left edge of a "left" area panel, in UIParent units.
function CT.PanelLeft()
	return GetUIPanelLayoutAttribute and GetUIPanelLayoutAttribute("LEFT_OFFSET") or 16
end

---------------------------------------------------------------------------
-- Window frame
---------------------------------------------------------------------------

-- The legacy atlases at the sizes of their texture templates
-- (SharedUIPanelTemplates.xml).
local ART = {
	ring     = { "UI-Frame-Portrait", 78, 78 },
	topLeft  = { "UI-Frame-TopLeftCornerNoPortrait", 33, 33 },
	topRight = { "UI-Frame-TopCornerRight", 33, 33 },
	top      = { "_UI-Frame-TitleTile", nil, 28, "horizontal" },
	titleBg  = { "_UI-Frame-TitleTileBg", nil, 18, "horizontal" },
	botLeft  = { "UI-Frame-BotCornerLeft", 14, 14 },
	botRight = { "UI-Frame-BotCornerRight", 11, 11 },
	bottom   = { "_UI-Frame-Bot", nil, 9, "horizontal" },
	left     = { "!UI-Frame-LeftTile", 16, nil, "vertical" },
	right    = { "!UI-Frame-RightTile", 10, nil, "vertical" },
}

function CT.HasClassicBorderArt()
	for _, art in pairs(ART) do
		if not C_Texture.GetAtlasInfo(art[1]) then
			return false
		end
	end
	return true
end

local function Piece(parent, key, layer, sublevel)
	local art = ART[key]
	local texture = parent:CreateTexture(nil, layer, nil, sublevel)
	texture:SetHorizTile(art[4] == "horizontal")
	texture:SetVertTile(art[4] == "vertical")
	CT.SetAtlas(texture, art[1])
	if art[2] then texture:SetWidth(art[2]) end
	if art[3] then texture:SetHeight(art[3]) end
	return texture
end

-- Shows or hides the border; shown, `portrait` picks the portrait ring or
-- the plain top-left corner (the title bar and the left edge start from it).
local function ShowClassicBorder(border, shown, portrait)
	for _, texture in pairs(border) do
		texture:SetShown(shown)
	end
	if not shown then return end
	border.ring:SetShown(portrait)
	border.topLeft:SetShown(not portrait)
	local corner = portrait and border.ring or border.topLeft
	border.top:ClearAllPoints()
	border.top:SetPoint("TOPLEFT", corner, "TOPRIGHT", 0, portrait and -10 or 0)
	border.top:SetPoint("TOPRIGHT", border.topRight, "TOPLEFT", 0, 0)
	border.left:ClearAllPoints()
	border.left:SetPoint("TOPLEFT", corner, "BOTTOMLEFT", portrait and 8 or 0, 0)
	border.left:SetPoint("BOTTOMLEFT", border.botLeft, "TOPLEFT", 0, 0)
end

-- Draws the pre-Dragonflight PortraitFrameTemplate border around `frame`:
-- the metal on `parent` (a frame over the window's content), the title strip
-- on `frame` behind the title and portrait.
function CT.CreateClassicBorder(parent, frame, portrait)
	local border = {}
	border.titleBg = Piece(frame, "titleBg", "BACKGROUND", 1)
	border.titleBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -3)
	border.titleBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -25, -3)
	border.ring = Piece(parent, "ring", "OVERLAY", 1)
	border.ring:SetPoint("TOPLEFT", frame, "TOPLEFT", -14, 11)
	border.topLeft = Piece(parent, "topLeft", "OVERLAY")
	border.topLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", -6, 1)
	border.topRight = Piece(parent, "topRight", "OVERLAY")
	border.topRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 1)
	border.top = Piece(parent, "top", "OVERLAY")
	border.botLeft = Piece(parent, "botLeft", "OVERLAY")
	border.botLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -6, -5)
	border.botRight = Piece(parent, "botRight", "OVERLAY")
	border.botRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, -5)
	border.bottom = Piece(parent, "bottom", "OVERLAY")
	border.bottom:SetPoint("BOTTOMLEFT", border.botLeft, "BOTTOMRIGHT", 0, 0)
	border.bottom:SetPoint("BOTTOMRIGHT", border.botRight, "BOTTOMLEFT", 0, 0)
	border.left = Piece(parent, "left", "OVERLAY")
	border.right = Piece(parent, "right", "OVERLAY")
	border.right:SetPoint("TOPRIGHT", border.topRight, "BOTTOMRIGHT", 1, 0)
	border.right:SetPoint("BOTTOMRIGHT", border.botRight, "TOPRIGHT", 0, 0)
	ShowClassicBorder(border, true, portrait)
	return border
end

-- The classic round close button (UI-Panel-MinimizeButton, 32x32) on a
-- modern UIPanelCloseButton; the caller positions it.
function CT.SkinCloseButton(close)
	if not close then return end
	close:SetSize(32, 32)
	if CT.HasTexture(T.PANEL_CLOSE .. "Up") then
		close:SetNormalTexture(T.PANEL_CLOSE .. "Up")
		close:SetPushedTexture(T.PANEL_CLOSE .. "Down")
		close:SetDisabledTexture(T.PANEL_CLOSE .. "Disabled")
		close:SetHighlightTexture(T.PANEL_CLOSE .. "Highlight", "ADD")
	end
end

---------------------------------------------------------------------------
-- Classic scroll bar
---------------------------------------------------------------------------

local STEPPER_COORDS = { 0.2, 0.8, 0.25, 0.75 }

local function SkinStepper(button, prefix)
	if not button then return end
	if button.Texture then button.Texture:SetAlpha(0) end
	button:SetSize(16, 16)
	local texture = button:CreateTexture(nil, "ARTWORK")
	texture:SetAllPoints(button)
	local function Update(pushed)
		local state = not button:IsEnabled() and "Disabled" or pushed and "Down" or "Up"
		CT.SetTexture(texture, prefix .. state, unpack(STEPPER_COORDS))
	end
	button:HookScript("OnMouseDown", function() Update(true) end)
	button:HookScript("OnMouseUp", function() Update(false) end)
	button:HookScript("OnEnable", function() Update(false) end)
	button:HookScript("OnDisable", function() Update(false) end)
	if CT.HasTexture(prefix .. "Highlight") then
		button:SetHighlightTexture(prefix .. "Highlight", "ADD")
		local highlight = button:GetHighlightTexture()
		if highlight then highlight:SetTexCoord(unpack(STEPPER_COORDS)) end
	end
	Update(false)
end

-- Re-skins a MinimalScrollBar into the classic knob bar: the track is faded,
-- a fixed 18x24 knob is drawn on the thumb and the steppers become the
-- classic arrow buttons. Only the look changes; the bar keeps its logic.
function CT.SkinScrollBar(scrollBar)
	if not scrollBar then return end
	scrollBar:SetWidth(16)
	local track = scrollBar.Track
	if track then
		for _, key in ipairs({ "Begin", "End", "Middle" }) do
			if track[key] then track[key]:SetAlpha(0) end
		end
		local thumb = track.Thumb
		if thumb then
			for _, key in ipairs({ "Begin", "End", "Middle" }) do
				if thumb[key] then thumb[key]:SetAlpha(0) end
			end
			-- The knob is a fixed 18x24 whatever the thumb's extent; it runs
			-- along the thumb with the scroll position, flush at both ends.
			local knob = thumb:CreateTexture(nil, "ARTWORK")
			CT.SetTexture(knob, T.SCROLL_KNOB, 0.2, 0.8, 0.125, 0.875)
			knob:SetSize(18, 24)
			knob:SetPoint("CENTER", thumb, "CENTER", 0, 0)
			local function PlaceKnob()
				local percentage = scrollBar.GetScrollPercentage and scrollBar:GetScrollPercentage() or 0
				local travel = math.max(0, thumb:GetHeight() - knob:GetHeight())
				CT.Point(knob, "TOP", thumb, "TOP", 0, -travel * percentage)
			end
			if not scrollBar.isHorizontal and CT.Hook(scrollBar, "Update", PlaceKnob) then
				thumb:HookScript("OnSizeChanged", PlaceKnob)
				PlaceKnob()
			end
		end
	end
	SkinStepper(scrollBar.Back, T.SCROLL_UP)
	SkinStepper(scrollBar.Forward, T.SCROLL_DOWN)
end

---------------------------------------------------------------------------
-- A secure button laid over another button (the quest log micro button).
-- Anchoring a protected frame to another frame makes that frame protected
-- too, so the cover lives on UIParent, anchored to nothing but UIParent, and
-- copies the target's screen rect, strata and level out of combat.
---------------------------------------------------------------------------

local covers = {}
local coverTicker

local function SyncCover(cover, target)
	local left, bottom, width, height
	if target:IsVisible() then
		left, bottom, width, height = target:GetRect()
	end
	local state = covers[cover]
	if left then
		-- In UIParent units, cut to the screen: where a frame reaches past
		-- the screen's edge the client hit-tests only part of it.
		local scale = target:GetEffectiveScale() / cover:GetEffectiveScale()
		local right, top = (left + width) * scale, (bottom + height) * scale
		left, bottom = math.max(left * scale, 0), math.max(bottom * scale, 0)
		right, top = math.min(right, UIParent:GetWidth()), math.min(top, UIParent:GetHeight())
		width, height = right - left, top - bottom
		if width <= 0 or height <= 0 then
			left = nil
		end
	end
	if not left then
		left, bottom, width, height = -1000, -1000, 1, 1
	end
	local strata, level = target:GetFrameStrata(), target:GetFrameLevel() + 5
	if state.left == left and state.bottom == bottom and state.width == width and state.height == height
		and state.strata == strata and state.level == level then
		return
	end
	state.left, state.bottom, state.width, state.height, state.strata, state.level =
		left, bottom, width, height, strata, level
	cover:ClearAllPoints()
	cover:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
	cover:SetSize(width, height)
	cover:SetFrameStrata(strata)
	cover:SetFrameLevel(level)
end

-- Call out of combat (the cover is a secure button). `hideWhen` (macro
-- conditions) hides it in combat through a state driver, for targets
-- Blizzard moves there (the micro buttons go onto the vehicle bar).
function CT.FollowWithCover(cover, target, hideWhen)
	covers[cover] = { target = target }
	SyncCover(cover, target)
	if hideWhen then
		RegisterStateDriver(cover, "visibility", hideWhen .. " hide; show")
	end
	if not coverTicker then
		local elapsed = 0
		coverTicker = CreateFrame("Frame")
		coverTicker:SetScript("OnUpdate", function(_, delta)
			elapsed = elapsed + delta
			if elapsed < 0.2 then return end
			elapsed = 0
			if InCombatLockdown() then return end
			for each, state in pairs(covers) do
				SyncCover(each, state.target)
			end
		end)
	end
end
