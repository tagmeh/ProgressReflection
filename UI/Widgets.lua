-- Pieces more than one window uses: meter rows, sort headings and the confirmation popup.
-- The API definitions type unit tokens and spell identifiers too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

-- Geometry from Blizzard_DamageMeter's entry template.
local ICON_SIZE = 24

--- An amount as a whole number, abbreviated. Secrets are passed through unrounded.
---@param value number
---@return string
function ns.FormatAmount(value)
  if not issecretvalue(value) then value = math.floor(value + 0.5) end
  return AbbreviateLargeNumbers(value)
end

--- A per second value exactly as the game's damage meter writes it, which keeps the decimal: the game gets
--- it unrounded.
---@param value number
---@return string
function ns.FormatPerSecond(value) return AbbreviateLargeNumbers(value) end

--- The label of a past kill, marked when it is the best or the latest of the earlier ones.
---@param record ProgressReflection.Record
---@param best boolean?
---@param last boolean?
---@param brief boolean? leave the fight's length out of a marked label, for the narrow meter
---@return string
function ns.KillName(record, best, last, brief)
  local date = record.date:sub(6, 16)
  local name = ns.T("kill_row", date, record.duration)
  local tag = best and "tag_best" or last and "tag_last"
  if not tag then return name end
  return ns.T(tag, brief and date or name)
end

--- Adds the icon, bar and texts of a damage meter entry to a frame.
---@param row ProgressReflection.Widget Frame or Button
---@return ProgressReflection.Widget row
function ns.SkinRow(row)
  row:SetClipsChildren(true)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ICON_SIZE, ICON_SIZE)
  row.icon:SetPoint("LEFT")

  local bar = CreateFrame("StatusBar", nil, row)
  local fill = bar:CreateTexture(nil, "ARTWORK")
  fill:SetAtlas("UI-HUD-CoolDownManager-Bar")
  bar:SetStatusBarTexture(fill)

  local shadow = bar:CreateTexture(nil, "BACKGROUND")
  shadow:SetAtlas("ui-damagemeters-bar-shadowbg")
  shadow:SetPoint("TOPLEFT", -2, 2)
  shadow:SetPoint("BOTTOMRIGHT", 2, -2)
  local edge = bar:CreateTexture(nil, "OVERLAY")
  edge:SetAtlas("ui-damagemeters-bar-shadowedge")
  edge:SetPoint("TOPLEFT", -2, 2)
  edge:SetPoint("BOTTOMRIGHT", 2, -2)

  row.value = bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.value:SetPoint("RIGHT", -3, 0)
  row.name = bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.name:SetPoint("LEFT", 2, 0)
  row.name:SetPoint("RIGHT", row.value, "LEFT", -25, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.bar = bar
  return row
end

--- The Edit Mode settings of the game's damage meter, so both windows look alike.
---@return number height
---@return number spacing
---@return number textScale
---@return boolean icons
function ns.MeterStyle()
  local meter = DamageMeter
  return meter and meter:GetBarHeight() or 25,
    meter and meter:GetBarSpacing() or 4,
    meter and meter:GetTextScale() or 1,
    not meter or meter:ShouldShowBarIcons() ~= false
end

--- Applies the current meter style to a skinned row.
---@param row ProgressReflection.Widget
function ns.StyleRow(row)
  local height, _, textScale, icons = ns.MeterStyle()
  row:SetHeight(height)
  row.icon:SetShown(icons)
  row.bar:ClearAllPoints()
  if icons then
    row.bar:SetPoint("LEFT", row.icon, "RIGHT")
  else
    row.bar:SetPoint("LEFT")
  end
  row.bar:SetPoint("TOP", 0, -1)
  row.bar:SetPoint("BOTTOMRIGHT", -4, 1)
  row.name:SetTextScale(textScale)
  row.value:SetTextScale(textScale)
end

--- The player's class color.
---@return table color with r, g, b
function ns.ClassColor()
  local _, class = UnitClass("player")
  return RAID_CLASS_COLORS[class]
end

--- Fills a meter row with one ability, its bar measured against max.
---@param row ProgressReflection.Widget
---@param ability ProgressReflection.Ability
---@param max number
function ns.ShowAbility(row, ability, max)
  local color = ns.ClassColor()
  row.icon:SetTexture((C_Spell.GetSpellTexture(ability.id)))
  row.icon:SetTexCoord(0.0625, 0.9, 0.0626, 0.9)
  row.bar:SetStatusBarColor(color.r, color.g, color.b)
  row.bar:SetMinMaxValues(0, max)
  row.bar:SetValue(ability.total)
  if ability.live then
    -- A secret name cannot be looked at, only handed to the text.
    row.name:SetText(C_Spell.GetSpellName(ability.id))
    row.value:SetFormattedText("%s (%s)", ns.FormatAmount(ability.total), ns.FormatPerSecond(ability.perSecond))
  else
    row.name:SetText(ability.casts and ability.name .. " x" .. ability.casts or ability.name)
    row.value:SetFormattedText(
      "%s (%s) %d%%",
      ns.FormatAmount(ability.total),
      ns.FormatPerSecond(ability.perSecond),
      math.floor(ability.share + 0.5)
    )
  end
end

--- A column heading that sorts on a click, with the arrow of the game's own sortable tables.
--- Its SetSort(label, sort) takes the table's sort if this column leads it, else nil.
---@param parent ProgressReflection.Widget
---@param width number
---@param onClick fun()
---@return ProgressReflection.Widget button
function ns.CreateSortHeading(parent, width, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, 16)
  local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  text:SetPoint("LEFT")
  text:SetWordWrap(false)
  local arrow = button:CreateTexture(nil, "OVERLAY")
  arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
  arrow:SetPoint("LEFT", text, "RIGHT", 3, 0)
  arrow:Hide()
  button:SetScript("OnEnter", function() text:SetFontObject("GameFontHighlightSmall") end)
  button:SetScript("OnLeave", function() text:SetFontObject("GameFontNormalSmall") end)
  button:SetScript("OnClick", onClick)
  -- sort is the table's sort if this column leads it, else nil.
  function button.SetSort(_, label, sort)
    text:SetText(label)
    arrow:SetShown(sort ~= nil)
    if not sort then return end
    if sort.ascending then
      arrow:SetTexCoord(0, 1, 1, 0)
    else
      arrow:SetTexCoord(0, 1, 0, 1)
    end
  end
  return button
end

--- Asks with the game's own popup before doing what a click cannot undo.
---@param text string
---@param action fun()
function ns.Confirm(text, action)
  StaticPopupDialogs.PROGRESSREFLECTION_CONFIRM = StaticPopupDialogs.PROGRESSREFLECTION_CONFIRM
    or {
      text = "%s",
      button1 = YES,
      button2 = NO,
      OnAccept = function(_, onAccept) onAccept() end,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
    }
  StaticPopup_Show("PROGRESSREFLECTION_CONFIRM", text, nil, action)
end
