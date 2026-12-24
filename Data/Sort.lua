-- Column sorting for the list windows.
---@class ProgressReflection
local ns = select(2, ...)

--- The sort after a click on a column: one way, then the other, then nil for the list's own order.
---@param sort ProgressReflection.Sort?
---@param column integer|string
---@param ascendingFirst boolean?
---@return ProgressReflection.Sort?
function ns.NextSort(sort, column, ascendingFirst)
  local first = ascendingFirst == true
  if not sort or sort.column ~= column then return { column = column, ascending = first } end
  if sort.ascending == first then return { column = column, ascending = not first } end
end

--- Sorts a list of tables in place by value(item). Items without a value go last, and ties keep
--- their order. Does nothing without a sort.
---@param list table[]
---@param sort ProgressReflection.Sort?
---@param value fun(item: any): any
function ns.SortBy(list, sort, value)
  if not sort then return end
  local order = {}
  for i, item in ipairs(list) do
    order[item] = i
  end
  table.sort(list, function(a, b)
    local x, y = value(a), value(b)
    if x == y then return order[a] < order[b] end
    if x == nil or y == nil then return y == nil end
    if sort.ascending then return x < y end
    return x > y
  end)
end
