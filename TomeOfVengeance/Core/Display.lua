local _, ns = ...

local Display = {}
ns.Display = Display

local function normalized(realm)
  return type(realm) == "string" and realm:gsub("%s+", ""):lower() or ""
end

-- Display only: never use this to key records or authenticate outing senders.
function Display.realm(realm, ownRealm)
  local key = normalized(realm)
  if key == "" or key == "unknown" or key == "unknownrealm" or key == normalized(ownRealm) then return "" end
  return realm
end

function Display.name(name, realm, ownRealm)
  local short, suffix = (name or "Unknown"):match("^([^-]+)%-(.+)$")
  short = short or name or "Unknown"
  local shown = Display.realm(realm or suffix, ownRealm)
  return short .. (shown ~= "" and ("-" .. shown) or "")
end
