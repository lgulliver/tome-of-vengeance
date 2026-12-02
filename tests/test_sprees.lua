local ns, T = ...
local S = ns.Sprees
T.test("sprees_tiers_and_only_new_tiers", function()
  T.ok(S, "Sprees module missing")
  local s = S.new(9)
  local tiers = { [3] = "Killing Spree", [5] = "Rampage", [10] = "Unstoppable", [15] = "Godlike" }
  for i = 1, 17 do
    T.eq(S.kill(s), tiers[i]); T.eq(s.streak, i); T.eq(s.best, math.max(9, i))
  end
  T.eq(S.death(s), "Godlike"); T.eq(s.streak, 0); T.eq(s.best, 17)
  T.eq(S.death(s), nil)
  T.eq(S.new(s.best).streak, 0)
end)
T.test("sprees_remote_changes_and_per_member_five_second_limit", function()
  T.ok(S, "Sprees module missing")
  local seen = {}
  T.eq(S.remote(seen, "Bob", 0, 3, 100), "Killing Spree")
  T.eq(S.remote(seen, "Bob", 3, 4, 101), nil)
  T.eq(S.remote(seen, "Bob", 4, 5, 104), nil)
  T.eq(S.remote(seen, "Sue", 0, 10, 104), "Unstoppable")
  T.eq(S.remote(seen, "Bob", 5, 0, 105), "ended")
  T.eq(S.remote(seen, "Bob", 0, 0, 110), nil)
  T.eq(S.remote(seen, "Bob", 0, 15, 110), "Godlike")
end)
