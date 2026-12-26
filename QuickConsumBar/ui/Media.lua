-- The image files the addon ships, in media/. Each is a copy, made by hand, of `source` in the
-- repo's logos/ folder. The client finds a new file only after a full restart.
local addonName, ns = ...

local Media = {}
ns.Media = Media

Media.FOLDER = "Interface\\AddOns\\" .. addonName .. "\\media\\"

Media.FILES = {
	minimap = { file = "Minimap.tga", source = "QuickConsumBar-Icons/QuickConsumBar-Minimap-64.tga" },
	logo = { file = "Logo.png", source = "QuickConsumBar-Icons/QuickConsumBar-Logo-256x256.png" },
}

-- The texture path of image `key`.
function Media.Path(key)
	return Media.FOLDER .. Media.FILES[key].file
end
