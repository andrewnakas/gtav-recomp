-- Shared state of Beat Patrol (require'd by the mod and by its test: libraries are loaded once).
return {
  on_duty = false,
  call = nil,       -- active call
  offer = nil,      -- call being offered
  stop = nil,       -- traffic / pedestrian stop
  pursuit = nil,
  prisoners = {},   -- cuffed peds
  units = {},       -- backup units
  stats = {arrests = 0, tickets = 0, calls = 0, pursuits_won = 0, pursuits_lost = 0},
  api = {},         -- functions the mod exposes (menus call them; the test calls them too)
}
