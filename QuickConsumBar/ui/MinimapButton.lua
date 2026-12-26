-- A round button on the edge of the minimap (Options "minimapButton"): a left-click and a
-- right-click each run an action, and a drag moves it round the minimap (Options "minimapAngle").
-- An own frame with Minimap as its parent: no Blizzard frame is changed. The client has no
-- GetMinimapShape, so the minimap counts as round.
local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

MinimapButton.SIZE = 31
MinimapButton.GAP = 5 -- the button's middle sits this far outside the minimap's edge
MinimapButton.LEVELS_UP = 8 -- frame levels above the minimap, so its border does not cover the button

local HIGHLIGHT = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight" -- round
local BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder" -- the ring fills the top left of the texture
local BACKGROUND = "Interface\\Minimap\\UI-Minimap-Background"
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local BORDER_SIZE, ICON_SIZE, ICON_LEFT, ICON_TOP = 53, 20, 7, 5 -- for a button of SIZE
local ART_INSET = 0.13 -- how much of the art, from each side, is its own ring
local TIPS = { "Left-click: open the list", "Right-click: settings", "Drag: move" }

local function Place(button)
	local angle = math.rad(ns.Options.Get("minimapAngle"))
	local radius = Minimap:GetWidth() / 2 + MinimapButton.GAP
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While dragged: stay on the edge, at the angle of the cursor from the minimap's middle.
local function Follow(button)
	local scale = Minimap:GetEffectiveScale()
	local x, y = GetCursorPosition()
	local centerX, centerY = Minimap:GetCenter()
	local angle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
	ns.Options.Set("minimapAngle", math.floor(angle + 0.5) % 360)
	Place(button)
end

local function ShowTip(button)
	if not GameTooltip then return end
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:AddLine(ns.TITLE)
	for _, tip in ipairs(TIPS) do GameTooltip:AddLine(tip, 1, 1, 1) end
	GameTooltip:Show()
end

-- actions: { OnLeft(), OnRight() }. Returns the button, or nil when the client has no minimap.
function MinimapButton.Create(actions)
	if not Minimap then return nil end
	local button = CreateFrame("Button", "QuickConsumBarMinimapButton", Minimap)
	button:SetSize(MinimapButton.SIZE, MinimapButton.SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + MinimapButton.LEVELS_UP)
	-- The look of the game's own minimap buttons: a dark disc, the icon, the gold tracking border.
	button.Back = button:CreateTexture(nil, "BACKGROUND")
	button.Back:SetSize(ICON_SIZE, ICON_SIZE)
	button.Back:SetPoint("TOPLEFT", ICON_LEFT, -ICON_TOP)
	button.Back:SetTexture(BACKGROUND)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetSize(ICON_SIZE, ICON_SIZE)
	button.Icon:SetPoint("TOPLEFT", ICON_LEFT, -ICON_TOP)
	button.Icon:SetTexture(ns.Media.Path("minimap"))
	-- The art has a gold ring of its own: cut to the picture inside it, round.
	button.Icon:SetTexCoord(ART_INSET, 1 - ART_INSET, ART_INSET, 1 - ART_INSET)
	button.IconMask = button:CreateMaskTexture()
	button.IconMask:SetAllPoints(button.Icon)
	button.IconMask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	button.Icon:AddMaskTexture(button.IconMask)
	button.Border = button:CreateTexture(nil, "OVERLAY")
	button.Border:SetSize(BORDER_SIZE, BORDER_SIZE)
	button.Border:SetPoint("TOPLEFT")
	button.Border:SetTexture(BORDER)
	button:SetHighlightTexture(HIGHLIGHT, "ADD")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then actions.OnRight() else actions.OnLeft() end
	end)
	button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Follow) end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnEnter", ShowTip)
	button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	MinimapButton.frame = button
	MinimapButton.Refresh()
	return button
end

-- Show or hide the button as the options say, at its saved place.
function MinimapButton.Refresh()
	local button = MinimapButton.frame
	if not button then return end
	Place(button)
	button:SetShown(ns.Options.Get("minimapButton"))
end
