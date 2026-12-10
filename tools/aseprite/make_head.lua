-- Cut a 64x64 circular head from portrait.png and save <id>.aseprite.
-- Tags: portrait, head. The game reads the PNGs, not the aseprite file.
-- Param: char (one character directory) or root (assets/characters). Forward slashes.
-- The crop window is the figure, from the first opaque row to the last, so a
-- shared portrait canvas with empty space above a shorter body still finds the head.

local function param(name)
  local value = app.params[name]
  if value == nil or value == "" then
    return nil
  end
  return value
end

local function process(char)
char = char:gsub("\\", "/"):gsub("/+$", "")
local id = char:match("([^/]+)$")
local portrait = Image { fromFile = char .. "/portrait.png" }
if portrait == nil then
  error("missing portrait.png")
end

local function opaqueRows(image)
  local rows = {}
  for y = 0, image.height - 1 do
    local left = nil
    local right = nil
    local count = 0
    for x = 0, image.width - 1 do
      if app.pixelColor.rgbaA(image:getPixel(x, y)) > 16 then
        if left == nil then
          left = x
        end
        right = x
        count = count + 1
      end
    end
    if left ~= nil then
      table.insert(rows, { y = y, left = left, right = right, n = count })
    end
  end
  return rows
end

local rows = opaqueRows(portrait)
if #rows == 0 then
  error("portrait is empty")
end

local y0 = rows[1].y
local yLast = rows[#rows].y
local figure = math.max(1, yLast - y0 + 1)
local limit = y0 + math.floor(figure * 0.08)
local spans = {}
for _, row in ipairs(rows) do
  if row.y < limit then
    table.insert(spans, row.right - row.left + 1)
  end
end
table.sort(spans)
local base = 1
if #spans > 0 then
  base = spans[math.floor(#spans / 2) + 1]
end

local y1 = y0
local stopAfter = y0 + math.floor(figure * 0.12)
local hardStop = y0 + math.floor(figure * 0.24)
for _, row in ipairs(rows) do
  local span = row.right - row.left + 1
  if row.y > stopAfter and span > base * 1.45 and row.n > base then
    break
  end
  y1 = row.y
  if row.y > hardStop then
    break
  end
end

local x0 = portrait.width
local x1 = 0
for _, row in ipairs(rows) do
  if row.y >= y0 and row.y <= y1 then
    x0 = math.min(x0, row.left)
    x1 = math.max(x1, row.right)
  end
end

local side = math.max(x1 - x0 + 1, y1 - y0 + 1)
local top = math.max(0, y0 - 4)
local cx = math.floor((x0 + x1) / 2)
local left = math.max(0, cx - math.floor(side / 2))
if left + side > portrait.width then
  left = math.max(0, portrait.width - side)
end
if top + side > portrait.height then
  top = math.max(0, portrait.height - side)
end
side = math.min(side, portrait.width - left, portrait.height - top)

local crop = Image(side, side, ColorMode.RGB)
crop:drawImage(portrait, Point(-left, -top))

local head = Image(64, 64, ColorMode.RGB)
local radius = 32
local center = 31.5
for y = 0, 63 do
  local sy = math.min(side - 1, math.floor((y + 0.5) * side / 64))
  for x = 0, 63 do
    local sx = math.min(side - 1, math.floor((x + 0.5) * side / 64))
    local color = crop:getPixel(sx, sy)
    local dx = x - center
    local dy = y - center
    if dx * dx + dy * dy > radius * radius then
      color = app.pixelColor.rgba(
        app.pixelColor.rgbaR(color),
        app.pixelColor.rgbaG(color),
        app.pixelColor.rgbaB(color),
        0
      )
    end
    head:drawPixel(x, y, color)
  end
end

head:saveAs(char .. "/head.png")

local sprite = Sprite(portrait.width, portrait.height, ColorMode.RGB)
sprite.filename = char .. "/" .. id .. ".aseprite"
local layer = sprite.layers[1]
layer.name = "art"
local portraitFrame = sprite.frames[1]
portraitFrame.duration = 1
local portraitCel = layer:cel(portraitFrame)
portraitCel.image = portrait
portraitCel.position = Point(0, 0)

local headFrame = sprite:newFrame()
headFrame.duration = 1
local headPos = Point(
  math.floor((portrait.width - head.width) / 2),
  math.floor((portrait.height - head.height) / 2)
)
local headCel = layer:cel(headFrame)
if headCel == nil then
  sprite:newCel(layer, headFrame, head, headPos)
else
  headCel.image = head
  headCel.position = headPos
end

local portraitTag = sprite:newTag(1, 1)
portraitTag.name = "portrait"
portraitTag.repeats = 1
local headTag = sprite:newTag(2, 2)
headTag.name = "head"
headTag.repeats = 1

sprite:saveAs(sprite.filename)
sprite:close()
print(string.format("HEAD %s box %d,%d %d side saved", id, left, top, side))
print("HEAD_OK")
end

local root = param("root")
if root ~= nil then
  root = root:gsub("\\", "/"):gsub("/+$", "")
  for _, name in ipairs(app.fs.listFiles(root)) do
    local dir = root .. "/" .. name
    if app.fs.isDirectory(dir) and app.fs.isFile(dir .. "/portrait.png") then
      process(dir)
    end
  end
else
  local char = param("char")
  if char == nil then
    error("missing --script-param char or root")
  end
  process(char)
end
