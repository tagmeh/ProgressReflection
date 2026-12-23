-- A button on the minimap's rim, drawn with Blizzard's art at the sizes other minimap buttons use.
local _, ns = ...

local RADIUS_PADDING = 5
local DEFAULT_ANGLE = 225 -- degrees counter-clockwise from east: bottom left

local button

local function place(angle)
  local radians = math.rad(angle)
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER",
    math.cos(radians) * (Minimap:GetWidth() / 2 + RADIUS_PADDING),
    math.sin(radians) * (Minimap:GetHeight() / 2 + RADIUS_PADDING))
end

local function followCursor()
  local centerX, centerY = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local cursorX, cursorY = GetCursorPosition()
  local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
  ProgressReflectionSettings.minimapAngle = angle
  place(angle)
end

local function texture(layer, file, size, point)
  local t = button:CreateTexture(nil, layer)
  t:SetTexture(file)
  t:SetSize(size, size)
  t:SetPoint(point)
  return t
end

local function build()
  button = CreateFrame("Button", "ProgressReflectionMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  texture("BACKGROUND", "Interface\\Minimap\\UI-Minimap-Background", 24, "CENTER")
  texture("ARTWORK", "Interface\\Icons\\INV_Misc_PocketWatch_01", 18, "CENTER")
    :SetTexCoord(0.05, 0.95, 0.05, 0.95)
  texture("OVERLAY", "Interface\\Minimap\\MiniMap-TrackingBorder", 50, "TOPLEFT")

  button:SetScript("OnClick", ns.OpenSettings)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.T("title"), 1, 1, 1)
    GameTooltip:AddLine(ns.T("minimap_click"))
    GameTooltip:AddLine(ns.T("minimap_drag"))
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
  button:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:SetScript("OnUpdate", followCursor)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

  place(ProgressReflectionSettings.minimapAngle or DEFAULT_ANGLE)
end

-- The button is only built once it is wanted.
function ns.SetMinimapButtonShown(shown)
  if shown and not button then build() end
  if button then button:SetShown(shown) end
end
