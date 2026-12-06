-- menu.lua: a small vertical menu (trainers, mod settings), drawn with DRAW_RECT and text.
--
--   local Menu = require("menu")
--   local main = Menu.new("My Mod")
--   main:Toggle("God mode", false, function(on) ... end)
--   main:Action("Spawn car", function() ... end)
--   main:List("Weather", {"CLEAR", "RAIN", "THUNDER"}, 1, function(value, index) ... end)
--   main:Submenu("Teleports", teleports)          -- another Menu.new(...)
--   function tick() Menu.Update("F7", main) end    -- F7 opens and closes it
--
-- Keys while open: Up/Down choose, Left/Right change a list, Return selects, Backspace goes back.
-- Mouse (and touch on phones, which arrives as the left button): the cursor is freed while a menu
-- is open; hover chooses, left click selects (on a list: the left/right half steps it), right
-- click goes back, the wheel scrolls. Game controls are disabled while a menu is open.

local Menu = {}
Menu.__index = Menu

local style = {
  x = 0.17, y = 0.18, width = 0.25, title_h = 0.06, item_h = 0.035, max_visible = 12,
  title_bg = {20, 90, 160, 230}, item_bg = {0, 0, 0, 170}, select_bg = {240, 240, 240, 230},
  text = {255, 255, 255, 255}, select_text = {0, 0, 0, 255},
}
Menu.style = style

function Menu.new(title, subtitle)
  return setmetatable({title = title, subtitle = subtitle, items = {}, index = 1, top = 1}, Menu)
end

local function add(self, item)
  self.items[#self.items + 1] = item
  return item
end
function Menu:Action(label, fn) return add(self, {kind = "action", label = label, fn = fn}) end
function Menu:Toggle(label, value, fn) return add(self, {kind = "toggle", label = label, value = value, fn = fn}) end
function Menu:List(label, values, index, fn)
  return add(self, {kind = "list", label = label, values = values, index = index or 1, fn = fn})
end
function Menu:Submenu(label, sub) return add(self, {kind = "submenu", label = label, sub = sub}) end
function Menu:Clear() self.items, self.index, self.top = {}, 1, 1 end

-- This library is loaded once for every script, so each script has its own stack of open menus,
-- and only the script that opened a menu most recently takes input (opening one closes the others).
local stacks, active = {}, nil
local function my_stack()
  local name = script_name()
  stacks[name] = stacks[name] or {}
  return stacks[name], name
end
function Menu.IsOpen()
  local st, name = my_stack()
  return #st > 0 and active == name
end
-- The script whose menu takes input now (nil: none), e.g. for tests driving another script's menu.
function Menu.Active() return active end
function Menu.Open(m)
  local _, name = my_stack()
  stacks[name] = {m}
  if active and active ~= name then stacks[active] = {} end
  active = name
  mouse.release()
end
function Menu.Close()
  local _, name = my_stack()
  stacks[name] = {}
  if active == name then
    active = nil
    mouse.capture()
  end
end

local function rect(x, y, w, h, c) N.DRAW_RECT(x + 0.0, y + 0.0, w + 0.0, h + 0.0, c[1], c[2], c[3], c[4]) end
local function text(s, x, y, scale, c, font, right_edge)
  N.SET_TEXT_FONT(font or 0)
  N.SET_TEXT_SCALE(0.0, scale + 0.0)
  N.SET_TEXT_COLOUR(c[1], c[2], c[3], c[4])
  if right_edge then
    N.SET_TEXT_WRAP(0.0, right_edge + 0.0)
    N.SET_TEXT_RIGHT_JUSTIFY(true)
  end
  N.BEGIN_TEXT_COMMAND_DISPLAY_TEXT("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(tostring(s))
  N.END_TEXT_COMMAND_DISPLAY_TEXT(x + 0.0, y + 0.0)
end
local function sound(name) N.PLAY_SOUND_FRONTEND(-1, name, "HUD_FRONTEND_DEFAULT_SOUNDSET", true) end

local function draw(m)
  local s = style
  local left, right = s.x - s.width / 2, s.x + s.width / 2
  local y = s.y
  rect(s.x, y + s.title_h / 2, s.width, s.title_h, s.title_bg)
  text(m.title, left + 0.008, y + 0.008, 0.7, s.text, 1)
  y = y + s.title_h
  if m.subtitle then
    rect(s.x, y + s.item_h / 2, s.width, s.item_h, {0, 0, 0, 230})
    text(m.subtitle, left + 0.006, y + 0.004, 0.33, s.text)
    text(m.index .. " / " .. #m.items, left, y + 0.004, 0.33, s.text, 0, right - 0.006)
    y = y + s.item_h
  end
  m.rows = {}  -- screen rows of the visible items, for the mouse: {y0, y1, index}
  m.left, m.right = left, right
  if m.index < m.top then m.top = m.index end
  if m.index >= m.top + s.max_visible then m.top = m.index - s.max_visible + 1 end
  for i = m.top, math.min(#m.items, m.top + s.max_visible - 1) do
    local it, sel = m.items[i], i == m.index
    m.rows[#m.rows + 1] = {y, y + s.item_h, i}
    rect(s.x, y + s.item_h / 2, s.width, s.item_h, sel and s.select_bg or s.item_bg)
    local c = sel and s.select_text or s.text
    text(it.label, left + 0.006, y + 0.004, 0.35, c)
    local value
    if it.kind == "toggle" then value = it.value and "ON" or "OFF"
    elseif it.kind == "list" then value = "< " .. tostring(it.values[it.index]) .. " >"
    elseif it.kind == "submenu" then value = ">>" end
    if value then text(value, left, y + 0.004, 0.35, c, 0, right - 0.006) end
    y = y + s.item_h
  end
end

local function call(fn, ...)
  if not fn then return end
  local ok, err = pcall(fn, ...)
  if not ok then log("menu action failed: " .. tostring(err)) end
end

-- Call every frame (from tick): opens/closes with toggle_key, handles input, draws.
function Menu.Update(toggle_key, root)
  if toggle_key and key.pressed(toggle_key) then
    if Menu.IsOpen() then
      Menu.Close()
      sound("BACK")
    else
      Menu.Open(root)
      sound("SELECT")
    end
  end
  local stack = my_stack()
  if not Menu.IsOpen() then return end
  local m = stack[#stack]
  N.DISABLE_ALL_CONTROL_ACTIONS(0)
  local n = #m.items
  -- Mouse: hover picks the row under the cursor (layout from the last frame drawn).
  local mx, my = mouse.pos()
  local hover
  if m.rows and mx >= m.left and mx <= m.right then
    for _, r in ipairs(m.rows) do
      if my >= r[1] and my < r[2] then hover = r[3] end
    end
  end
  -- Only when the mouse moves (or clicks): a cursor resting on a row must not undo the arrow keys.
  local moved = Menu._mx ~= mx or Menu._my ~= my
  Menu._mx, Menu._my = mx, my
  if hover and hover ~= m.index and (moved or mouse.pressed("left")) then m.index = hover end
  local wheel = mouse.wheel()
  if n > 0 and wheel ~= 0 then
    m.index = math.max(1, math.min(n, m.index + (wheel > 0 and -1 or 1)))
  end
  local click = hover and mouse.pressed("left")
  if n > 0 then
    if key.pressed("Down") then m.index = m.index % n + 1 sound("NAV_UP_DOWN") end
    if key.pressed("Up") then m.index = (m.index - 2) % n + 1 sound("NAV_UP_DOWN") end
    local it = m.items[m.index]
    local step = (key.pressed("Right") and 1) or (key.pressed("Left") and -1) or 0
    if it.kind == "list" and click then step = mx > (m.left + m.right) / 2 and 1 or -1 end
    if it.kind == "list" and step ~= 0 then
      local k = #it.values
      it.index = (it.index - 1 + step) % k + 1
      sound("NAV_LEFT_RIGHT")
      call(it.fn, it.values[it.index], it.index)
    end
    if key.pressed("Return") or (click and it.kind ~= "list") then
      sound("SELECT")
      if it.kind == "action" then call(it.fn)
      elseif it.kind == "toggle" then it.value = not it.value call(it.fn, it.value)
      elseif it.kind == "list" then call(it.fn, it.values[it.index], it.index)
      elseif it.kind == "submenu" then stack[#stack + 1] = it.sub end
    end
  end
  if key.pressed("Backspace") or mouse.pressed("right") then
    sound("BACK")
    stack[#stack] = nil
    if #stack == 0 then Menu.Close() end
  end
  m = stack[#stack]
  if m then draw(m) end
end

return Menu
