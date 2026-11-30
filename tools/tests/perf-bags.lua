-- Run from the repository root: luajit tools/tests/perf-bags.lua
-- Bag slot item loads (Bags.DecorateButton): the whole of Bags.lua loaded with client doubles (#185).
-- One load request per slot generation, stale callbacks rejected, the paint uses the current settings,
-- and a finished or abandoned request is cleared.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
env.Enum = { ItemQuality = { Poor = 0, Uncommon = 2 }, ItemClass = { Weapon = 2, Armor = 4 }, ItemBind = { OnEquip = 2 } }

local info = { hyperlink = "A", itemID = 1, quality = 2 }
local cached = false
local callbacks, reads = {}, 0
env.C_Item = {
    IsItemDataCachedByID = function() return cached end,
    GetItemInfoInstant = function() return nil, nil, nil, "INVTYPE_WEAPON", nil, 2 end,
    GetDetailedItemLevelInfo = function() return 50 end,
    GetItemQualityColor = function() return 1, 1, 1 end,
}
env.C_Container = { GetContainerItemInfo = function() return info end }
env.Item = { CreateFromItemLink = function()
    reads = reads + 1
    return { ContinueOnItemLoad = function(_, fn) callbacks[#callbacks + 1] = fn end }
end }

local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {}, db = { profile = { tweaks = {} } },
}
ui:load("Modules/Bags.lua", ns)
local Bags = assert(ns.Bags)

local button = env.CreateFrame("ItemButton", nil, env.UIParent)
button.GetBagID = function() return 0 end
button.GetID = function() return 1 end
local db = { bagItemLevel = true, bagSkinSlots = false }
ui.time = 0
local function draw() Bags.DecorateButton(button, db, info, 0, 1) end

draw()
-- the slot's overlay is the frame FlareUI made on the button
local ov
for _, child in ipairs(button.children) do if child.ilvl then ov = child end end
assert(ov, "overlay made on the button")
local paints = 0
ov.ilvl.SetText = function() paints = paints + 1 end

for i = 2, 20 do draw() end
assert(reads == 1, "redrawing the same item asks for its data once")
info = { hyperlink = "B", itemID = 2 }; draw()
info = { hyperlink = "A", itemID = 1 }; draw()
assert(reads == 3, "A -> B -> A is a new request each time")
callbacks[1](); assert(paints == 0 and ov.itemLoad, "an older A request cannot paint or clear the newer one")
callbacks[2](); assert(paints == 0 and ov.itemLoad, "the B request is stale")
-- the settings table is swapped before the item loads: the paint follows the current one
local old = db
db = { bagItemLevel = true, bagSkinSlots = false }; draw()
old.bagItemLevel = false
callbacks[3](); assert(paints == 1 and not ov.itemLoad, "the current request paints and clears")
draw(); assert(reads == 4, "a finished request is asked again on the next draw")
db.bagItemLevel = false; draw(); callbacks[4](); assert(paints == 1, "no item data wanted: the request is dropped")
db.bagItemLevel = true; draw(); assert(reads == 5)
info = nil; draw(); callbacks[5](); assert(paints == 1, "an emptied slot drops its request")
info = { hyperlink = "C", itemID = 3 }; draw(); cached = true; draw()
assert(paints == 2 and not ov.itemLoad, "cached data paints at once and clears the pending request")
callbacks[6](); assert(paints == 2, "the cleared request does not paint again")
cached = false; draw(); assert(reads == 7)
ui.time = 5; draw(); assert(reads == 8, "a request older than five seconds is asked again")
callbacks[7](); assert(paints == 2 and ov.itemLoad, "the timed-out request is stale")
callbacks[8](); assert(paints == 3 and not ov.itemLoad, "the fresh request paints")
print("PASS: bag item loads deduplicate, reject stale generations, follow current settings and clear completed requests")
