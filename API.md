# FlareUI public API

What other addons can rely on. Each part has a version number. Within a version we only add
fields; we never remove or change one. A change that would break an addon gets a new version,
and the old one keeps working for at least one major FlareUI release.

Ask for more in a GitHub issue. Please tell us what your addon needs, not how to build it.

## Quest tracker rows: `FlareUI_QuestTrackerAPI` (version 1)

Put a button of your own beside a quest's row in FlareUI's quest tracker, the way the tracker
places its quest item buttons. FlareUI only tells you where. You make, show, hide and secure your
buttons yourself.

```lua
local api = FlareUI_QuestTrackerAPI
if api and api.version >= 1 then
    api:RegisterCallback("MyAddon", function(rows)
        -- hide all your buttons first: a quest missing from rows has no row now
        for _, row in ipairs(rows) do
            local b = MyButtonFor(row.questID)
            b:SetSize(row.size, row.size)
            b:ClearAllPoints()
            b:SetPoint(row.point, UIParent, "BOTTOMLEFT", row.x, row.y)
            b:Show()
        end
    end)
end
```

| Function | What it does |
|---|---|
| `api:RegisterCallback(owner, callback)` | `callback(rows)` runs each time the tracker places its rows. One callback per `owner` (any value of yours). |
| `api:UnregisterCallback(owner)` | Stops it. |
| `api:GetRows()` | The rows as last placed. |
| `api:IsActive()` | `true` while FlareUI's tracker is on and showing. |

Each row:

| Field | Meaning |
|---|---|
| `questID` | The quest. |
| `point`, `x`, `y` | Where your button's corner goes: `SetPoint(point, UIParent, "BOTTOMLEFT", x, y)`. The spot is outside the tracker, on the side its item buttons use, already past the quest's own item button. |
| `size` | The item buttons' size: use it for yours. |
| `hasItem` | The quest has its own item button beside it. |
| `line` | The row's frame. Read it only: don't move, hide or hook it. |

When it runs:
- After every redraw, scroll, collapse, sort or resize, out of a fight only. Our item buttons are
  protected and can't move in a fight, and yours can't either.
- With an empty list when the tracker hides, is minimized or nothing is in view.
- Only rows fully in view are listed. Quests scrolled out of sight are left out.

Don't change the `rows` table, or what is in it. It is reused for the next call.

## Unit frame portraits: `FlareUI_UnitFramesAPI` (version 1)

FlareUI hides Blizzard's player, target and focus frames, so an addon that draws on Blizzard's
portraits (crowd control or defensive icons, for example) shows nothing on FlareUI's. These lookups
tell you where FlareUI's portraits are. They only read; FlareUI never changes what you draw.

```lua
local api = FlareUI_UnitFramesAPI
if api and api.version >= 1 then
    local portrait, mask = api:GetPortrait("target")   -- "player", "target" or "focus"
    if portrait then
        icon:SetParent(portrait)
        icon:SetAllPoints(portrait)
        if mask then icon.Texture:AddMaskTexture(mask) end   -- round in the ring styles
    end
end
```

- `api:GetFrame(unit)`: FlareUI's unit frame for `"player"`, `"target"` or `"focus"`, or nil when
  FlareUI's unit frames (or that frame) are off. The frames are also named `FlareUI_UF_Player`,
  `FlareUI_UF_Target` and `FlareUI_UF_Focus`.
- `api:GetPortrait(unit)`: the portrait frame while that frame shows a portrait, else nil (the player
  can set Portrait to None). The second value is the round mask
  texture the portrait uses in the ring styles (FlareUI Style and Forever Style), or nil when the
  portrait is square.
- `api:RegisterCallback(owner, callback)`: `callback(unit, portrait, mask)` runs when a portrait's size
  or shape changes, or it shows or hides (`portrait` is nil when none shows now). That covers a new
  frame style, a new frame size and Portrait turned on or off. It runs on the next frame, once per unit
  however many changes came together. One callback per `owner` (any value of yours). The first time
  each frame lays out after you register, it runs once with the current portrait; ask `GetPortrait`
  yourself at the start too, as a frame may not lay out again soon.
- `api:UnregisterCallback(owner)`: stops it.
- While a callback is registered, the ring styles draw the level disc, PvP crest and small icons 21 or more
  frame levels above the portrait. Keep your icon under that and it won't cover them.
- The portrait moves with the frame's style and size, so re-read it in your callback. In the ring styles
  the ring's rim and FlareUI's combat text are drawn over the portrait; keep your icon's frame level
  close to the portrait's if you want them to stay on top.

## Nameplates: `FlareUI_NameplatesAPI` (version 1)

FlareUI draws its own nameplates over the game's. An addon that changes Blizzard's nameplates (their name
text, colours or parts) changes plates nobody sees while FlareUI's are on, and can step aside then.

```lua
local api = FlareUI_NameplatesAPI
if api and api.version >= 1 and api:IsActive() then
    -- FlareUI's plates are showing: leave Blizzard's alone
end
```

- `api:IsActive()`: `true` while FlareUI's nameplates are on and drawing. `false` when the player turned
  them off, or FlareUI stepped aside for another nameplate addon (Plater, Platynator, ...). It can change
  at a reload.

Total RP 3: FlareUI already shows TRP3's roleplay names, titles, icons and colours on its plates, from
TRP3's own nameplate data and settings (the same data TRP3 gives Platynator). From TRP3 3.5.7, FlareUI
also sets TRP3's global `TRP3_NAMEPLATES_ADDON` when its settings load while its nameplates are on, so
TRP3's Blizzard nameplates module turns itself off.
