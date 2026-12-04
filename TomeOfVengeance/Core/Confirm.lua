local _, ns = ...

-- Pairs held items with confirmations that may arrive just before or after them.
-- Confirmations with nothing to confirm wait as spares for the same window.
local Confirm = {}

function Confirm.new(window)
  return { window = window, held = {}, spares = {} }
end

function Confirm.expire(q, clock)
  local expired = {}
  while q.held[1] and clock - q.held[1].clock > q.window do
    expired[#expired + 1] = table.remove(q.held, 1).item
  end
  while q.spares[1] and clock - q.spares[1] > q.window do table.remove(q.spares, 1) end
  return expired
end

function Confirm.hold(q, item, clock)
  Confirm.expire(q, clock)
  if table.remove(q.spares, 1) then return item end
  q.held[#q.held + 1] = { item = item, clock = clock }
end

function Confirm.tick(q, count, clock)
  Confirm.expire(q, clock)
  local confirmed = {}
  for _ = 1, count do
    local held = table.remove(q.held, 1)
    if held then confirmed[#confirmed + 1] = held.item
    else q.spares[#q.spares + 1] = clock end
  end
  return confirmed
end

function Confirm.drain(q)
  local items = {}
  for i, held in ipairs(q.held) do items[i] = held.item end
  q.held, q.spares = {}, {}
  return items
end

ns.Confirm = Confirm
