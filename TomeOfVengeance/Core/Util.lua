local _, ns = ...

local U = {}
ns.CoreUtil = U

function U.integer(v)
  return type(v) == "number" and v >= 0 and v <= 9007199254740991 and v == math.floor(v)
end

function U.copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = U.copy(v) end
  return result
end

-- Length delimiters and sorted keys make every plain-data field unambiguous.
function U.canonical(value, seen)
  seen = seen or {}
  local kind = type(value)
  if kind == "string" then return "s" .. #value .. ":" .. value end
  if kind == "number" and U.integer(value) then return "n" .. string.format("%.0f", value) .. ";" end
  if kind == "boolean" then return value and "t" or "f" end
  if kind ~= "table" or seen[value] then error("invalid saved data") end
  seen[value] = true
  local keys, values, parts = {}, {}, { "{" }
  for key, v in pairs(value) do
    local encoded = U.canonical(key)
    keys[#keys + 1], values[encoded] = encoded, v
  end
  table.sort(keys)
  for _, key in ipairs(keys) do parts[#parts + 1] = key .. U.canonical(values[key], seen) end
  parts[#parts + 1], seen[value] = "}", nil
  return table.concat(parts)
end

-- 256 entries, built once; no client-specific bit helpers or per-byte bit loop.
local xor = {}
for a = 0, 15 do
  xor[a] = {}
  for b = 0, 15 do
    local x, y, r, p = a, b, 0, 1
    for _ = 1, 4 do
      if x % 2 ~= y % 2 then r = r + p end
      x, y, p = math.floor(x / 2), math.floor(y / 2), p * 2
    end
    xor[a][b] = r
  end
end

function U.fnv(text)
  local h = 2166136261
  for i = 1, #text do
    local low, byte = h % 256, text:byte(i)
    h = h - low + xor[low % 16][byte % 16] + 16 * xor[math.floor(low / 16)][math.floor(byte / 16)]
    -- Split prime keeps products below 2^53, preserving exact FNV-1a output.
    h = ((h % 256) * 16777216 + h * 403) % 4294967296
  end
  return string.format("%08x", h)
end
