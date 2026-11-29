local H = dofile('tools/tests/perf-helpers.lua')
local s = H.read('Modules/Minimap.lua')
H.load([[
local repairs, reads, hooks, tickers = 0, 0, 0, {}
local placingSun = false
local function PlaceSun() repairs = repairs + 1 end
local function SunMoved() reads = reads + 1; return true end
local Cluster = {DielFrame = {SetPoint = true, SetAllPoints = true, ClearAllPoints = true, SetScale = true, SetParent = true}}
local MM, MinimapFrame = {}, {}
local EventUtil = {ContinueOnAddOnLoaded = function() end}
local function hooksecurefunc() hooks = hooks + 1 end
local C_Timer = {NewTicker = function(every, fn)
 local t = {every = every, fn = fn}
 function t:Cancel() self.cancelled = true end
 tickers[#tickers + 1] = t
 return t
end}
local function CreateFrame(_, _, parent)
 assert(parent == MinimapFrame)
 return {SetScript = function(self, key, fn) self[key] = fn end, IsVisible = function() return true end}
end
]] .. H.section(s, 'local function KeepSunPlaced()', '--------------------------------------------------\n-- 6b. MOVABLE EDGE ICONS') .. [[
KeepSunPlaced(); assert(repairs == 1 and hooks == 5)
-- (11-29) a timer four times a second while the map shows, no OnUpdate on every frame
assert(MM.sunGuard.OnUpdate == nil and #tickers == 1 and tickers[1].every == 0.25)
tickers[1].fn(); assert(reads == 1 and repairs == 2)
MM.sunGuard.OnHide(MM.sunGuard); assert(tickers[1].cancelled and MM.sunGuard.ticker == nil)
MM.sunGuard.OnShow(MM.sunGuard); assert(repairs == 3 and #tickers == 2 and MM.sunGuard.ticker == tickers[2])
KeepSunPlaced(); assert(hooks == 5)
]])
print('PASS: minimap guard is parented to map visibility, on a timer while shown, repairs on show and hooks once')
