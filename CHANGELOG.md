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

# FlareUI 7.1.3

Raid frames you can set up per raid size, nameplates that show the whole plate when the unit itself starts a fight, and borders on the meter's bars. New players now start with a ready-made setup, and yours stays as it is.

**We need your help testing:**
- **Raid frames:** in Edit Mode, pick a **Raid Size** and change something. Join a raid of that size and check your change is there, and only there.
- **Nameplates, Show Whole Plate > When It Fights:** a Name Only plate should show in full while that unit is fighting, even when you aren't.
- **Meters:** each bar has a FlareUI Thin border. Try every bar style, with class icons on and off.

## Heads up
Some things change even if you change nothing:
- **New players only:** FlareUI's defaults changed for new installs. Your setup stays exactly as it is, with one exception:
  - **FlareUI Style, frames you never moved:** focus, pet, target of target, target of focus, totems and flag carriers sit up to 20 pixels from where they were. Move them back in Edit Mode if you like.
- **Nameplates, Show Plates in Combat:** moved. It's now **Name Only Mode > Show Whole Plate > When You Fight**, set for each plate type. What you picked before is kept.
- **Delete Junk When Full:** moved from Quality of Life to **Bags & Looting > Bags > Tweaks**. Your setting is kept.
- **Meters:** each bar now has a FlareUI Thin border in place of Blizzard's bright edge.
- **Totem bar:** its timers read like the unit frames': bare seconds, then "m" and "h".
- **Gryphons on Always:** they now dim with the main action bar when something dims it, like OLEDGuard.
- **Party and raid frames, Tooltips module off:** aura icons now show their tooltips, as on Blizzard's frames.

## Highlights
- **Raid frames, every setting per Raid Size:** up to 10, 25 and 40 players each keep their own Edit Mode settings. A size you never change uses your shared settings.
- **Nameplates, Show Whole Plate:** in Name Only Mode, show the whole plate **When You Fight**, **When It Fights**, or both.

## New

### Nameplates
- **Show Whole Plate** (None): in the Name Only Mode section, for each plate type. **When It Fights** shows the whole plate while that unit is in a fight.
- **Crowd Control, Aura Icon Shape, Aura Swipe and Aura Timer:** back, for the Crowd Control and Defensives icons. Until you pick one, each follows the Auras section.
- **Test in Game:** plates also show sample buffs, debuffs, crowd control and defensives, and the elite and rare dragons.

### Unit Frames
- **Raid frames:** every Edit Mode setting is saved per **Raid Size**, except positions, main tank frames, icons and Fading.

### Meters
- **Bar borders:** each bar in a FlareUI Thin border over a dark fill.

## Changed
- **Unit frames, auras Above the Frame and Below the Frame:** centred on the frame.
- **Auras on two rows:** the icons line up in columns on every frame. Before, the ones after purgeable buffs or weapon enchants sat 2 pixels over.
- **Chat, Modern edit box:** shorter, to fit one line of text.
- **Edit Mode:**
  - A dropdown with several picks reads **None** when nothing is ticked.
  - The Fading box under Blizzard's frames, like the chat, puts its switches two to a line.
  - **Centred Spell Name** is the last choice in the cast bar's **Show** list.
  - **PvP Flag** and **PvP Timer** are the last choices in the unit frames' **Icons** list.
- **Nameplates, Crowd Control and Defensives:** a little further from the plate.
- **Minimap, Info Bar:** **Below the Map** is now a **Position** dropdown (On the Map, Below the Map).
- **Minimap, Addon Buttons:** **Open on Mouseover** is now **Open Drawer on Mouseover**, and **Only on Mouseover** is **Addon Buttons Only on Mouseover**.
- **Meters, Threat Window:** **Off** is now **Meters Tab**, and **In the Meter in Combat** is **Auto-Switch in Combat**.
- **Settings:** many pages reordered so related options sit together, among them Action Bars, XP Bar, Minimap, Quest Tracker, Tooltips, Quality of Life, Meters and Nameplates' Cast Bars.
- **Tooltips:** **Show PvP** shows its line in the preview. **Healing and Damage** takes a full row.

## Fixed
- **Pet frame, Range Check:** stayed faded with your pet right next to you when you weren't in a group.
- **Chat:** a new size in **Settings > Chat > Fonts** didn't reach a window whose size you had picked from its tab.
- **Meters, Bar Texture:** going back to **Blizzard** kept the texture you had picked.
- **Nameplates:** Blizzard's sample auras showed on real plates in Edit Mode.

### Translations
- French updated for 7.1.2. By Brainc3ll.
