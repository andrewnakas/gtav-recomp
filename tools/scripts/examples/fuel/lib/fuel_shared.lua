-- lib/fuel_shared.lua: state shared between fuel.lua, fuel_test.lua and speedo.lua's fuel gauge
-- (libraries load once, so every script that requires this gets the same table).
-- Install as scripts/lib/fuel_shared.lua. fuel.lua fills it: vehicles[handle] = {level, cap, model, empty}.
return {}
