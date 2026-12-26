-- A small window with the quick overview of how the list works. Opened from the settings ("Quick
-- overview" button) or with /qcb help; sits beside the settings window when it is open. Escape closes
-- it.
local _, ns = ...

local HelpBox = {}
ns.HelpBox = HelpBox

local WIDTH = 320
local TEXT_TOP = 34 -- below the title bar
HelpBox.LOGO_SIZE = 96
HelpBox.LOGO_GAP = 8 -- under the logo

local function Create()
	local f = CreateFrame("Frame", "QuickConsumBarHelp", UIParent, "BasicFrameTemplateWithInset")
	f:SetWidth(WIDTH)
	f:SetFrameStrata("DIALOG")
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f.Title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.Title:SetPoint("TOP", 0, -5)
	f.Title:SetText(ns.TITLE .. ": quick overview")
	f.Logo = f:CreateTexture(nil, "ARTWORK")
	f.Logo:SetSize(HelpBox.LOGO_SIZE, HelpBox.LOGO_SIZE)
	f.Logo:SetPoint("TOP", 0, -TEXT_TOP)
	f.Logo:SetTexture(ns.Media.Path("logo"))
	f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.Text:SetPoint("TOPLEFT", 16, -(TEXT_TOP + HelpBox.LOGO_SIZE + HelpBox.LOGO_GAP))
	f.Text:SetWidth(WIDTH - 32)
	f.Text:SetJustifyH("LEFT")
	f.Text:SetWordWrap(true)
	table.insert(UISpecialFrames, f:GetName()) -- Escape closes it
	return f
end

-- lines: list of strings, shown as bullet points.
function HelpBox.Show(lines)
	HelpBox.frame = HelpBox.frame or Create()
	local f = HelpBox.frame
	local text = {}
	for i, line in ipairs(lines) do text[i] = "• " .. line end
	f.Text:SetText(table.concat(text, "\n\n"))
	f:SetHeight(f.Text:GetStringHeight() + TEXT_TOP + HelpBox.LOGO_SIZE + HelpBox.LOGO_GAP + 18)
	f:ClearAllPoints()
	if SettingsPanel and SettingsPanel:IsShown() then
		f:SetPoint("TOPLEFT", SettingsPanel, "TOPRIGHT", 4, 0)
	else
		f:SetPoint("CENTER")
	end
	f:Show()
end

function HelpBox.Toggle(lines)
	if HelpBox.frame and HelpBox.frame:IsShown() then HelpBox.frame:Hide() else HelpBox.Show(lines) end
end
