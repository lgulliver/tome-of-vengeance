local _, ns = ...

local S = {}
local tiers = { { 15, "Godlike" }, { 10, "Unstoppable" }, { 5, "Rampage" }, { 3, "Killing Spree" } }
function S.tier(streak)
  for _, tier in ipairs(tiers) do if streak >= tier[1] then return tier[2] end end
end
function S.new(best) return { streak = 0, best = best or 0 } end
function S.kill(state)
  local before = S.tier(state.streak)
  state.streak = state.streak + 1
  state.best = math.max(state.best, state.streak)
  local tier = S.tier(state.streak)
  if tier ~= before then return tier end
end
function S.death(state)
  local tier = S.tier(state.streak)
  state.streak = 0
  return tier
end
function S.remote(seen, member, before, after, now)
  local old, tier = S.tier(before), S.tier(after)
  local event = after == 0 and old and "ended" or (tier ~= old and tier or nil)
  if not event or (seen[member] and now - seen[member] < 5) then return end
  seen[member] = now
  return event
end
ns.Sprees = S
