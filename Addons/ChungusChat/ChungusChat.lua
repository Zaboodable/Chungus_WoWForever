-- Chungus Chat (placeholder module of Chungus) — the "Chat" tab.
--
-- Deliberately minimal: exists to prove the module system works end to end.
-- It registers a tab (page content + apply behavior) and is included/excluded
-- per profile via the checkbox in the Profiles tab. Applying a profile with
-- this module checked prints a line so you can watch the dispatch order.
--
-- NOTE: the second vararg of an addon file is PER-ADDON. This child module
-- reaches the core's shared table through Chungus.Core, never through its own
-- local Addon.

local AddonName, Addon = ...

local Chungus = _G.Chungus
local Core = Chungus.Core
local API = Chungus.API
local MakeLabel = Core.MakeLabel

local function OnApply(profileName)
	print("[Chungus Chat] Placeholder apply ran for profile '" .. tostring(profileName) .. "'.")
end

API.RegisterTab("chat", "Chat", "ChungusChat", function(page)
	local header = Core.MakeHeading(page, "Chat")
	local subtitle = MakeLabel(page, "Placeholder module")
	subtitle:SetTextColor(0.6, 0.6, 0.6)

	local rule = Core.MakeDivider(page, nil, 0.08)

	local body = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	body:SetJustifyH("LEFT")
	body:SetSpacing(3)
	body:SetText("Future chat features will live in this module.\n\n"
		.. "This tab proves the module system end to end: the module registers a tab and\n"
		.. "an apply handler, and each profile decides whether to include it. Tick\n"
		.. "'Chat' for a profile, apply the profile, and its apply line appears in chat.")

	function page.layout()
		local pad = Core.GetPagePadding()
		local width = page:GetWidth() or 600
		header:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -pad)
		subtitle:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 20))
		rule:ClearAllPoints()
		rule:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 40))
		rule:SetPoint("TOPRIGHT", page, "TOPRIGHT", -pad, -(pad + 40))
		body:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -(pad + 52))
		body:SetWidth(math.max(160, width - pad * 2))
	end
	page.layout()

	-- Optional: a simple flag so future chat settings have a place to live.
	page.render = function() end
end, OnApply)

print("[Chungus Chat] Module loaded - 'Chat' tab registered with Chungus.")
