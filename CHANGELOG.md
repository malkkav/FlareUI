# FlareUI 7.1.8

A clearer Nameplates page: pick the plate type in a list, and see which one you're editing above the settings. Each type gets its own Scale, Minor plates start smaller, and Name Only plates show only the name.

## Heads up
Some things change even if you change nothing:
- **Nameplates, Minor:** Minor plates are now 80% of their size. Set **Scale** on the Plate tab back to 100% for the old size.
- **Nameplates, Always Show Plates:** removed. **Always** in **Show Enemy Plates** or **Show Friendly Plates** now shows plates out of combat too.
- **Nameplates, Name Only:** a Name Only plate shows only its name, the line under it, its level and the raid marker. No cast bar, auras or quest marks until the whole plate shows.
- **Gryphons:** FlareUI no longer touches them. Their Scale, **Behind Bars** and FlareUI's **Hidden** are gone: hide them in Edit Mode with Blizzard's own option. Only their **Fading** stays. If you hid them with FlareUI, they show again until you hide them there.
- **Gryphons and Action Bar 1's Icon Size:** if bar 1 isn't at 100%, the gryphons may move around in Edit Mode. That's a Blizzard bug, and we won't be working around it any more. Also gone: FlareUI bringing them back after Alt+Z with Blizzard's **Hide Bar Art** on.
- **Buff Reminders, Blessing:** **Automatic** now gives hunters Wisdom instead of Might, which doesn't raise ranged attacks.

## New
- **Nameplates, Scale** (100%): the size of the whole plate, text and auras included, for each plate type. On the Plate tab, first in Frame. Your target's Scale applies on top.
- **For addon authors:** FlareUI's player, target and focus portraits can be found through `FlareUI_UnitFramesAPI`, so portrait icon addons such as MiniAuras can draw on them. See API.md.

## Changed
- **Nameplates page:**
  - **Plate Types**, top right: the five types in a list, each with its preset. Click one to edit it.
  - Under the tabs: the type you're editing, with its **Preset** and **Copy From**. The shared tabs (Targeting, Visibility, Fonts) say they change every type.
  - Friendly types show **RESTRICTED BY BLIZZARD IN INSTANCES** there, in place of the warning rows.
- **FlareUI Edit Mode layout:** Action Bar 1 is now at 100%, so the gryphons stay in place. Import it again from Settings > About to get it.

## Fixed
- **Edit Mode, Chat:** the chat could fade away while Edit Mode was open. It now stays shown until you close Edit Mode, whatever its Visibility.
- **Edit Mode, Action Bars:** bars could jump to a corner of the screen after **Save**.
- **Player Cast Bar:** with **Craft Batch** off, the whole batch's time left shows after the timer again, like "6.1 (0:38)".
- **Nameplates, Name Only:** a cast bar, auras or quest marks could show under the name.
- **Unit Frames, Leader icon:** the crown only showed for the leader of your own group. Your target now shows it when they lead any group.
- **Reload:** pressing Reload in a fight did nothing. It now waits until the fight ends.
- **Move Any Frame, barber shop:** its buttons and body types could vanish after a drag or Ctrl + mouse wheel there. Full-screen windows are no longer moved, and a broken barber window is put back.
- **French:** the 7.1.7 phrases are translated. By Brainc3ll.

# FlareUI 7.1.7

Your Blizzard settings stop resetting after a login or reload. Leftover buff icons clear themselves, and Stormstrike's reset glow is reliable. Also new: pet XP on the XP bar, Soul Shards on the minimap, and nameplate auras you can line up left or right.

**We need your help testing:**
- **Blizzard settings:** after a login, are your nameplate, camera and chat settings still as you left them? If something still resets, type **/fui cvarlog** in the first 3 minutes and post what it shows.
- **Buffs:** with two feral druids in a group, does Leader of the Pack still show more than once?

## Heads up
Some things change even if you change nothing:
- **Blizzard settings FlareUI sets** (camera zoom, Cast on Key Press, map fade, item compare, tutorials, chat bubbles, the nameplate switches): they're now set a moment after the loading screen, once the game has loaded its own. You may see one change a second after you log in.
- **Aura icons:** a moment after a buff or debuff goes, FlareUI's icons check every aura again. With **Arrival Animation** on, icons may play it again then.

## New

### Unit Frames
- **Class Colour Name Box** (off): your own name box in your class colour, as on the target and party frames. Forever Style only, in the player frame's Edit Mode window under **Look**. In a fight, Combat Glow's red shows instead.

### Nameplates
- **Aura Alignment** (Centre): where the Buffs and Debuffs rows start above the plate. Left, Centre or Right, on the Auras tab, per plate type.

### Minimap
- **Info Bar, Soul Shards:** the shards in your bags, red when you have none.

### XP Bar
- **Show Pet XP** (off): your pet's XP in the bar's second part, in place of reputation or honor. With no pet out, the bar shows them as before.

## Changed
- **Performance:** less work while you play: the minimap, the Buff Reminders countdown, nameplate cast glows, the loot window, the quest tracker at vendors and the Auction House, tooltips and bags. The settings window costs less memory at login.
- **Bags, Equipment Set Icon:** the padlock is a little bigger and red, easier to see on dark items.
- **Settings, Profiles:** a warning on top: FlareUI profiles save only FlareUI's frames. Action bars, chat, minimap and Blizzard's other frames are saved in your Edit Mode layout.
- **Settings, Nameplates:** a warning while you edit Friendly Player or Friendly NPC: no addon can touch friendly plates in instances.

## Fixed
- **Blizzard settings:** some reset after a login or reload, because FlareUI set them before the game loaded its own. **Show Enemy Plates: In Combat** could also switch itself back to **Always**.
- **Buffs & Debuffs, unit frames, party frames:** copies of a buff stayed on the frame until a /reload, seen with Leader of the Pack from two feral druids.
- **Proc Glows:** a Stormstrike reset sometimes didn't light the button, often right after a global cooldown.
- **Damage Meter, Fade Delay:** after you pointed at the meter, it faded out at once instead of waiting.
- **Nameplates:** a newly tamed pet could show another hunter's name as its owner. By z0n.

### Translations
- French updated for 7.1.6. By Brainc3ll.

# FlareUI 7.1.6

A quick fix for the damage meter's new **Beside the Meter**, and finer minimap sizes.

## Heads up
- **Damage Meter, Threat Window: Beside the Meter:** now splits the meter in two, damage on the left and threat on the right, in one window. If you picked it in 7.1.5, your meter switches over by itself.

## New
- **Minimap, Scale** (your current size): in the minimap's Edit Mode window, in 5% steps from 50% to 200%, saved per Edit Mode layout. It replaces Blizzard's **Size** row, which only had 10% steps. Square minimap only.

## Fixed
- **Damage Meter, Beside the Meter:** the threat window showed as a second box over the meter instead of next to it.

# FlareUI 7.1.5

Smoother nameplates. FlareUI's plates do much less work when they appear and disappear as you turn the camera, and when you pick a target. Also new: an Ammo count on the minimap, a borderless minimap, and the threat meter next to your damage meter.

**We need your help testing:**
- **Nameplates:** turn the camera around near a group of mobs out of combat, then pick and clear targets. Does it feel smoother than before?
- **Damage Meter, Threat Window: Beside the Meter:** does the threat column sit right next to the meter and resize with it?

## Heads up
Some things change even if you change nothing:
- **Nameplates, Target Scale:** only the plate you target, and the one you stop targeting, grow or shrink smoothly. The other plates change size in one step.
- **Game menu (ESC):** the FlareUI button shows in Gamepad mode again.

## New

### Minimap
- **Info Bar, Ammo:** your arrows, bullets or thrown weapons, with their icon. Orange under 200, red under 50.
- **Border, None:** no frame, only the map.

### Damage Meter
- **Threat Window, Beside the Meter:** threat as a second column on the meter's right. Damage on the left, threat on the right.
- **Opacity** (100%) under **Faded Opacity**: how see-through the meter is when it shows.

### Resource Bars
- **Visibility**, new choices in each bar's **Fading** section in Edit Mode:
  - Power bar: **Missing Power** (mana or energy below full) or **Not Empty** (rage above 0).
  - Mana bar: **Missing Mana**.

### Buffs & Debuffs
- **Totem bar, Growth** (Right): which way the totems go. Right, Left, Down or Up. In the totem bar's Edit Mode window.
- **Buff Reminders, Only Items in Your Bags** (off): Food and Flask remind you only while you carry one. Food counts the last buff food you ate.

## Changed
- **Nameplates:** less work each time a plate appears or disappears, and when you change target.
- **Loot Feed:** lines fade in and out smoothly instead of vanishing at the top. By liarbeast.

## Fixed
- **Edit Mode:** an error ("Cannot anchor to a region dependent on it") when some frames' windows opened.
- **Radial Menu:** an error from the world marker buttons.
- **Damage Meter:** Blizzard's own **Transparency** (50% in Blizzard's Modern layout) kept the meter see-through, with no way to change it. FlareUI now warns you, and the setting shows in the meter's Edit Mode window until it's back at 100%.

### Translations
- French updated for 7.1.4. By Brainc3ll.

# FlareUI 7.1.4

Your bags can now mark the gear in your equipment sets, and the Loot Feed shows how many of each item you already have. Auras above and below the unit frames go back to the corner.

**We need your help testing:**
- **Bags, Equipment Set Icon:** turn it on in **Item Icons**. Items in any of your equipment sets should show a small padlock in the top left corner, and nothing else should.
- **Loot Feed, Owned Count:** loot an item you already carry. Its icon should show your new total.

## Heads up
Some things change even if you change nothing:
- **Unit frames, auras Above the Frame and Below the Frame:** back in the corner, as before 7.1.3.
- **Loot Feed:** item icons now show how many you have in your bags. Turn it off under **Show**.
- **Bags & Looting, Item Slots:** six switches became one **Item Icons** dropdown, and **Plain Empty Slots** moved into **Skin Item Slots**. What you picked is kept.
- **New players only:** **Chat Style** starts on **Classic Style**. Your setup stays as it is.

## New

### Bags & Looting
- **Equipment Set Icon** (off): a small padlock on bag items in one of your equipment sets. It's only a marker: you can still sell the item.
- **Loot Feed, Owned Count** (on): how many you have in your bags, on each item's icon.

## Changed
- **Bags & Looting, Item Icons:** one dropdown in place of **Junk Coin**, **Item Level**, **Uncollected Appearances**, **Pet Food Marker** and **BoE Text**, with the new **Equipment Set Icon**.
- **Bags & Looting, Skin Item Slots:** **Plain Empty Slots** is now a choice here. It works with the skin **Off** too.
- **Loot Feed, Show:** one dropdown in place of **Show Money** and **Show Skill-Ups**, with the new **Owned Count**.
- **Chat Style:** **Reset** goes to **Classic Style**.

## Fixed
- **Proc glows:** Stormstrike and other spells with their own cooldown glowed as if their cooldown had reset.
- **Nameplates, hunters below level 12:** plates out of range didn't fade.

### Translations
- French updated for 7.1.3. By Brainc3ll.
- Simplified and Traditional Chinese updated for 7.1.3. By AreChen.

