local _, ns = ...
local locale = GetLocale() == "enGB" and "enUS" or GetLocale()

local S = {
  enUS = { status = "|cff33ff99Progress Reflection|r %s loaded." },
}

function ns.T(key, ...)
  local s = (S[locale] and S[locale][key]) or S.enUS[key] or key
  return select("#", ...) > 0 and s:format(...) or s
end
