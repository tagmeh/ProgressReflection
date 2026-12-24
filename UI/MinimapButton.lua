-- A button on the minimap's rim, drawn with Blizzard's art at the sizes other minimap buttons use.
---@class ProgressReflection
local ns = select(2, ...)

local RADIUS_PADDING = 5
local DEFAULT_ANGLE = 225 -- degrees counter-clockwise from east: bottom left

local button

--- Puts the button on the minimap's rim.
---@param angle number degrees counter-clockwise from east
local function place(angle)
  local radians = math.rad(angle)
  button:ClearAllPoints()
  button:SetPoint(
    "CENTER",
    Minimap,
    "CENTER",
    math.cos(radians) * (Minimap:GetWidth() / 2 + RADIUS_PADDING),
    math.sin(radians) * (Minimap:GetHeight() / 2 + RADIUS_PADDING)
  )
end

--- Moves the button along the rim with the cursor while dragged.
local function followCursor()
  local centerX, centerY = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local cursorX, cursorY = GetCursorPosition()
  local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
  ProgressReflectionSettings.minimapAngle = angle
  place(angle)
end

--- Adds one of the button's textures.
---@param layer string
---@param file string
---@param size number
---@param point string
---@return ProgressReflection.Widget
local function texture(layer, file, size, point)
  local t = button:CreateTexture(nil, layer)
  t:SetTexture(file)
  t:SetSize(size, size)
  t:SetPoint(point)
  return t
end

--- Creates the button.
local function build()
  button = CreateFrame("Button", "ProgressReflectionMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  texture("BACKGROUND", "Interface\\Minimap\\UI-Minimap-Background", 24, "CENTER")
  texture("ARTWORK", "Interface\\Icons\\INV_Misc_PocketWatch_01", 18, "CENTER"):SetTexCoord(0.05, 0.95, 0.05, 0.95)
  texture("OVERLAY", "Interface\\Minimap\\MiniMap-TrackingBorder", 50, "TOPLEFT")

  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "RightButton" then
      ns.ToggleKills()
    else
      ns.OpenSettings()
    end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.T("title"), 1, 1, 1)
    GameTooltip:AddLine(ns.T("minimap_click"))
    GameTooltip:AddLine(ns.T("minimap_right_click"))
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

--- Shows or hides the button, which is only built once wanted.
---@param shown boolean?
function ns.SetMinimapButtonShown(shown)
  if shown and not button then build() end
  if button then button:SetShown(shown) end
end
