-- Preview canvases use simulated data and render into ordinary mouse-free frames.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S, P = ui.env, ns.Settings, ns.SettingsPreview
local profile = ns.db.profile
E.UnitName = function(unit) assert(unit == "player"); return "Tester" end
ns.HEALTH_GREEN = { 0.2, 0.8, 0.2 }
ui:load("Settings/PreviewSamples.lua", ns)

local c = P.Create(E.UIParent, 280, 270)
local o = c.objects
local function draw(kind, key, value, path)
    assert(P.Show(c, { kind = kind, key = key, value = value, path = path }), kind)
    assert(c.frame:IsShown())
end
local function shown(object) return object and object:IsVisible() end
local function text(object, value) return object and object:GetText():find(value, 1, true) end

profile.chat, profile.minimap = { copyButton = true }, { buttonBag = true, bagHover = true }

profile.tweaks = { bagColumns = 6, bagKeyring = true, bagReagent = true, bagButtons = true, bagJunkIcon = true, petFood = true, bagThickBorders = true }
draw("lootFeed", "bl.lootFeed")
assert(text(o.feedOff, "Disabled"))
draw("lootFeed", "bl.lootFeedQuality", 3, "tweaks.lootFeedQuality")
assert(text(o.feedText1, "Robes of the Archmage") and not text(o.feedText1, "Linen Cloth") and c.used > 0)
P.paused = true
c.frame:RunScript("OnUpdate", 2.75)
assert(o.feedText1:GetAlpha() == 1, "pausing stops an active preview animation")
P.paused = false
c.frame:RunScript("OnUpdate", 2.75)
assert(o.feedText1:GetAlpha() == 0.5)
-- the icons take the feed's own shape: Round Icons draws the round border
ns.modules = ns.modules or {}
ui:load("Modules/LootFeed.lua", ns)
profile.tweaks.lootFeed, profile.tweaks.lootFeedQuality = true, 0
draw("lootFeed", "bl.lootFeed", "round")
assert(o.feedLine1.border:GetAtlas() == "talents-node-circle-gray", "Round Icons previews round")
draw("lootFeed", "bl.lootFeed", "square")
assert(o.feedLine1.border:GetTexture():find("IconBorder", 1, true), "Square Icons previews square")
profile.tweaks.lootFeed, profile.tweaks.lootFeedQuality = nil, nil
draw("lootRolls", "bl.lootRolls")
assert(text(o.rollsOff, "Disabled"))
draw("lootRolls", "bl.lootRolls", true, "tweaks.lootRolls")
-- (no Background Opacity, the window always full)
assert(o.rollsWin.rock:GetAlpha() == 1 and text(o.rollsRowResulta, "Tester") and text(o.rollsRowResultb, "Miri"))
c.frame:RunScript("OnUpdate", 6)
assert(o.rollsTime:GetText() == "15" and o.rollsTimer:GetValue() == 0.5)
-- the loot window: off says so; on, its rows take the Bags marks; Show Free Bag Slots adds
-- the footer in place of the money row
draw("lootWindow", "bl.lootWindow")
assert(text(o.lootWinOff, "Disabled"))
profile.tweaks.lootWindow, profile.tweaks.bagItemLevel, profile.tweaks.bagBoE = true, true, false
draw("lootWindow", "bl.lootWindow")
assert(shown(o.lootWinPanel) and text(o.lootWinName1, "Silver") and o.lootWinPanel.rock:GetAlpha() == 1)
assert(shown(o.lootWinMarks2.ilvl) and not shown(o.lootWinMarks2.boe) and shown(o.lootWinMarks4.junk))
assert(text(o.lootWinName3, "(4)"), "the owned count always shows")
profile.tweaks.lootWindowFreeSlots = true
draw("lootWindow", "bl.lootWindowFreeSlots")
assert(shown(o.lootWinFree) and not text(o.lootWinName1, "Silver"), "the footer takes the money row's room")
profile.tweaks.lootWindowFreeSlots = nil
-- Row Order: Bottom to Top puts the first row (the money) at the bottom
draw("lootWindow", "bl.lootWindowOrder", "bottom", "tweaks.lootWindowOrder")
assert(text(o.lootWinName4, "Silver") and text(o.lootWinName1, "Large Bear Tooth"), "Bottom to Top: the first row at the bottom")
draw("lootWindow", "bl.lootWindowOrder", "top", "tweaks.lootWindowOrder")
assert(text(o.lootWinName1, "Silver") and text(o.lootWinName4, "Large Bear Tooth"), "Top to Bottom: the first row on top")
-- Growth: a short loot hanging from the top, or standing on the picture's bottom with room above
draw("lootWindow", "bl.lootWindow", "down")
local _, _, downY = o.lootWinPanel:GetPoint()
assert(downY == -30 and shown(o.lootWinName2) and not shown(o.lootWinName3), "Down: two rows at the top")
draw("lootWindow", "bl.lootWindow", "up")
local _, _, upY = o.lootWinPanel:GetPoint()
assert(upY < downY and upY - o.lootWinPanel:GetHeight() >= -c.height, "Up: at the bottom, inside the picture: " .. tostring(upY))
assert(c.used == -upY + o.lootWinPanel:GetHeight(), "the picture takes the window's bottom")
profile.tweaks.lootWindow = nil
-- the Buff Reminders page's own rows route to its preview (they kept old au.* keys before)
for _, key in ipairs({ "br.group", "br.before", "br.consumables", "br.upkeepPick" }) do
    local spec = P.Resolve({ key = key, Get = function() return nil end })
    assert(spec and spec.kind == "reminders", key .. " has no preview")
end
assert(P.Module("br").kind == "reminders")
-- every preview route names a row that still exists: a merged or renamed row needs its route moved
for key in pairs(P.routes) do
    assert(ns.Copy.rows[key], "a preview route to a row that is gone: " .. key)
end
for key, kind in pairs({ ["tt.guild"] = "tooltip", ["ch.names"] = "chat", ["dm.pullWarning"] = "meter", ["dm.pullSound"] = "meter",
    ["ab.buttonEffects"] = "actions", ["ab.buttonTextShow"] = "actions", ["uf.pickColors"] = "unit" }) do
    assert(P.Resolve({ key = key, Get = function() return nil end }).kind == kind, key)
end

local function sampleFrame(parent, kind)
    local frame = E.CreateFrame("Frame", nil, parent)
    frame.sampleKind = kind
    return frame
end
ns.UnitFrames = {
    CreateSample = function(parent, unit)
        local frame = sampleFrame(parent, unit)
        frame.Health = E.CreateFrame("StatusBar", nil, frame)
        frame.Power = E.CreateFrame("StatusBar", nil, frame)
        return frame
    end,
    DrawSample = function(frame, style, opts)
        frame.drawnStyle, frame.usedPreset = style, opts and opts.preset
        frame.Health:SetStatusBarColor(0, 0.8, 0)
        frame.Power:SetStatusBarColor(0, 0, 1)
        return { width = 340, height = 52, left = 20, top = 10 }
    end,
    CreateCastSample = sampleFrame,
    DrawCastSample = function() return 200, 45 end,
}
ns.UFRing = { Style = function() return "forever" end, Overhang = function() return 18 end }
local card = P.Create(E.UIParent, 200, 100)
assert(P.Show(card, { kind = "unit", key = "uf.frameStyle", value = "flareui" }))
local sample = card.objects["playerSample:player"]
assert(sample:GetScale() < 1 and sample.drawnStyle == "flareui" and sample.usedPreset,
    "style cards show a scaled preview of the candidate preset")
draw("unit", "uf.simplePet", false, "unitframes.simplePet")
assert(o["petSample:pet"].drawnStyle == "forever")
draw("unit", "uf.simpleTargetOf", true, "unitframes.simpleTargetOf")
assert(o["totSample:targettarget"].drawnStyle == "addon" and o["tofSample:focustarget"].drawnStyle == "addon")
draw("unit", "uf.pickColors")
local r, g = o["playerSample:player"].Health:GetStatusBarColor()
assert(r > 0 and g < 0.8, "the FlareUI palette washes the unit colors")
draw("frames", "uf.main")
assert(shown(o["framePlayer:player"]) and shown(o["frameTarget:target"]))
draw("frames", "uf.castbar")
assert(shown(o.castSample) and not shown(o["frameTarget:target"]))
-- the Player Cast Bar's font rows preview the bar itself, not a line of sample text
local castFont = P.Resolve({ key = "uf.playercast.cast.face", previewFont = {}, previewKind = "castbar", Get = function() return nil end })
assert(castFont.kind == "castbar" and P.renderers.castbar, "the Player Cast Bar fonts route to the cast bar")
draw("castbar", "uf.playercast.cast")
assert(shown(o.castSample))

ns.PartyFrames = {
    SampleTile = function(parent, context, data, index)
        local frame = sampleFrame(parent, context and context.kind or "party")
        frame.data, frame.index = data, index
        return frame
    end,
    DrawSampleTile = function(frame)
        frame.ringKind, frame.ringSide = "party", "LEFT"
        return 65, 45
    end,
}
ns.RaidFrames = { PreviewCtx = { kind = "raid" }, PreviewSamples = { { name = "Raid Sample" } } }
ns.BossFrames = { PreviewCtx = { kind = "boss" }, PreviewSamples = { { name = "Boss Sample" } } }
draw("frames", "uf.raid")
local tiles = o["tiles:raid"].tiles
assert(#tiles == 25 and tiles[1].data.name == "Raid Sample" and select(5, tiles[1]:GetPoint()) > select(5, tiles[6]:GetPoint()))
draw("frames", "uf.boss")
assert(#o["tiles:boss"].tiles == 3 and o["tiles:boss"].tiles[1].sampleKind == "boss" and not shown(o["tiles:raid"]))

ns.ActionBars = {
    CreateSampleButton = function(parent)
        local frame = sampleFrame(parent)
        frame.icon = frame:CreateTexture()
        frame.cooldown = E.CreateFrame("Cooldown", nil, frame)
        return frame
    end,
    DrawSampleButton = function(frame, icon, _, skinned)
        frame.icon:SetTexture(icon)
        frame.skinned = skinned
        return 45
    end,
    PaintStatus = function(texture, state) texture.status = state end,
}
profile.actionbars = { procGlow = true, colors = { enableRange = true } }
draw("actions", "ab.overview")
local actions = o.actionRow
assert(#actions.buttons == 5 and actions.buttons[2].cooldown.cooldown[2] == 12 and actions.buttons[3].icon.status == "range"
    and actions.buttons[4].icon.status == "mana" and actions.glow:IsShown())
profile.actionbars.procGlow = false
draw("actions", "ab.overview")
assert(o.actionRow == actions and not actions.glow:IsShown())
draw("actionSkin", "ab.flareBorders", false, "actionbars.flareBorders")
local skins = o.actionSkinRows.rows
assert(not skins[1].buttons[1].skinned and skins[1].buttons[1]:GetAlpha() == 1 and skins[2].buttons[1]:GetAlpha() == 0.55)
assert(skins[2].buttons[1].skinned and not skins[2].buttons[3].icon:GetTexture(), "both styles show the empty action slot")

profile.cooldownmanager = { enabled = true, skin = true, keybinds = true, effectCooldown = true, press = true, softOverlay = true }
c.cdmTime = 0.1
draw("cdm", "cdm.press")
assert(shown(o.cdmPush) and text(o.cdmKey4, "4") and o.cdmBar:GetValue() == 0.6)
c.frame:RunScript("OnUpdate", 0.6)
assert(not shown(o.cdmPush) and o.cdmActive:GetText() == "8" and o.cdmEffect:GetText() == "12")
c.frame:RunScript("OnUpdate", 8)
assert(o.cdmActive:GetText() == "4" and o.cdmEffect:GetText() == "", "the corner timer appears only during the effect")
c.frame:RunScript("OnUpdate", 4)
assert(o.cdmActive:GetText() == "")
profile.cooldownmanager.enabled = false
draw("cdm", "cdm.overview")
assert(not shown(o.cdmKey4) and shown(o.cdmRing4) and not shown(o.cdmBarEdge))

ns.Minimap = {
    CreateSample = sampleFrame,
    DrawSample = function(frame, kind, spec)
        frame.candidate = spec.value
        return kind == "drawer" and 400 or 100, 60
    end,
}
draw("minimapDrawer", "mm.bagButtonSize", 125, "minimap.bagButtonSize")
assert(o["Minimap:drawer"].candidate == 125 and o["Minimap:drawer"]:GetScale() < 1 and profile.minimap.bagButtonSize == nil)

S:Module{ key = "ch", group = "interface" }
local face = S:Row{ key = "ch.font.text.face", previewFont = "chat.textFont", path = "chat.textFont.face", kind = "choice" }
local toggle = S:Row{ key = "ch.copyButton", invert = true, path = "chat.copyButton" }
assert(P.Resolve(toggle, true).value == false and P.Resolve(toggle, true).temporary, "an inverted toggle previews the stored value")
assert(P.Style(c, face, "Custom") and o.fontSample:GetFont() == "Fonts/Custom" and face:Get() == nil,
    "font picker preview shows the candidate face without saving it")
-- Unit frame auras: Timer Colour (a switch) and the player frame's own Aura Timers / Aura Counts fonts
do
    local styled
    local wasLook, wasUF, wasSample = ns.AuraLook, ns.UnitFrames, ns.AuraTimeSample
    ns.AuraLook = { Style = function(b, opts)
        styled = opts
        if not b.FlareUI_Icon then
            b.FlareUI_Icon, b.FlareUI_Border = b:CreateTexture(), b:CreateTexture()
            b.FlareUI_Count, b.FlareUI_Duration, b.FlareUI_PreviewTimer = b:CreateFontString(), b:CreateFontString(), b:CreateFontString()
            b.FlareUI_Cooldown = E.CreateFrame("Frame", nil, b)
        end
    end }
    ns.AuraTimeSample = function(value) return value end
    ns.UnitFrames = { Font = function(key, element)
        assert(key == "player")
        return element == "auras" and { face = "Fonts/Timer", size = 15 } or { face = "Fonts/Count", size = 11 }
    end }
    profile.unitframes = profile.unitframes or {}
    profile.unitframes.auraFont = { face = "Fonts/Old", size = 9 }
    draw("unitAuras", "uf.auraTimerColor", true, "unitframes.auraTimerColor")
    assert(select(2, o.aura1.FlareUI_PreviewTimer:GetTextColor()) < 1, "Timer Colour on: the short timer turns red")
    assert(styled.timerSize == 15 and styled.font.face == "Fonts/Timer" and styled.countFont.face == "Fonts/Count",
        "the player frame's Aura Timers and Aura Counts, not the first-copy auraFont")
    draw("unitAuras", "uf.auraTimerColor", false, "unitframes.auraTimerColor")
    assert(select(2, o.aura1.FlareUI_PreviewTimer:GetTextColor()) == 1, "Timer Colour off: plain timers")
    ns.AuraLook, ns.UnitFrames, ns.AuraTimeSample = wasLook, wasUF, wasSample
end

local errors = {}
E.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
P.renderers.broken = function(canvas) canvas:Text("partial", "Partial", 1, 1); error("broken preview") end
assert(not P.Show(c, { kind = "broken" }) and not P.Show(c, { kind = "broken" }))
assert(not c.frame:IsShown() and not o.partial:IsShown() and #errors == 1 and P.activeSpec == nil,
    "a preview exception hides partial output, restores context and reports once")
assert(not P.Show(c, nil) and not c.frame:IsShown())

print("PASS: settings preview states, animations, cache and fault isolation")
