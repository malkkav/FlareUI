# FlareUI 7.2.5

Arrow keys for chat history, Threat Text with your pet, a Quest Progress font for nameplates, and fixes for jumping recipe tooltips and flickering buffs.

Please tell us on Discord if any recipe tooltip still jumps.

## New
- **Chat, Arrow Keys for History** (off), in the **Edit Box** section. Up and Down alone go through the messages you sent, instead of Alt + Up and Alt + Down.
- **Nameplates, Threat Text:** new choice **In a Group or with a Pet**. It also shows your threat when you're solo with your pet out.
- **Nameplates, Fonts:** new **Quest Progress** font for the quest count beside the quest mark, like "3/8". It starts as your Health Text font.

## Fixed
- **Tooltips:** recipe tooltips no longer jump between two widths with lines spilling out of the border.
- **Buffs:** a buff that is re-applied over and over, such as Demonic Knowledge, no longer replays **Arrival Animation** and makes the whole row flicker. New buffs still play it.
- **Resource Bars:** the breath timer no longer counts past 1:00 while your breath refills.
- **French:** translations for the 7.2.4 changes. By Brainc3ll.

# FlareUI 7.2.4

Name and health on two lines, health numbers on tooltips, a slower Loot Feed, and fixes for minimap addon buttons.

## New
- **Unit frames, Two-Line Text** (off), in each frame's Edit Mode **Text** section. It puts the name on top and the numbers under it, inside the health bar.
  - On the player, target, focus, pet, target of target, target of focus, party, boss and flag carrier frames.
  - FlareUI and Modern styles only.
  - It needs a tall enough health bar. Raise **Height** if the text stays on one line.
- **Tooltips, Health Bar:** new **Health Numbers** tick (off). It shows current and maximum health on the tooltip's health bar.
- **Loot Feed, Line Time** (3 s), on the Bags & Looting page. It sets how long each line takes to rise and fade, up to 15 seconds. Raise it if lines go by too fast to read.

## Fixed
- **Minimap:** with HidingBar installed, FlareUI no longer moves addon buttons away from the map, so HidingBar collects them all.
- **Minimap:** when an addon moves the map somewhere else, no black square is left where it was. By jonasherfort.
- **Minimap drawer:** buttons from addons that bring their own copy of LibDBIcon now go in the drawer like other addon buttons. They no longer disappear or jump around when that addon moves or hides them. By jonasherfort.
- **/way** accepts coordinates copied from websites: decimal commas (`/way 70,0 51,0`) and a note after the numbers.
- **French:** translations for the 7.2.3 changes. By Brainc3ll.

# FlareUI 7.2.3

Debuff filters, tooltips that leave your cursor in a fight, a mob colour option for tanks, and quivers in the backpack.

A big thank you to jonasherfort, who sent seven of this update's changes, from Syndicator search in your bags to quiver sections.

Please tell us on Discord how these work for you:
- Quiver and ammo pouch sections in the backpack.
- Syndicator's search words in the bag and bank search box.
- The Collapsible Micro Menu.

## Heads up
Some things change even if you change nothing:
- **Nameplates:** buff and debuff icons no longer show tooltips or catch the mouse, as on Blizzard's plates.
- **Party and raid frames:** aura icons now show their timer, following **Aura Timer** on the Unit Frames page (Centre of the Icon by default). Inside the frame, the timer sits in the middle of the icon.

## New
- **Filter Debuffs** (Off), right below Filter Buffs, with the same choices. On every frame that has Filter Buffs:
  - Unit frames, party, raid and boss frames, in their Edit Mode window.
  - Nameplates, in the Debuffs section.
- **Tooltips, At the Cursor:** new **Out of Combat** tick (off). In a fight, every tooltip goes back to its fixed spot.
  - All Tooltips and None don't clear it.
- **Nameplates, Keep Mob Colour** (off), in **Threat Effects** on the Extras tab, for each plate type:
  - As a tank, a mob you hold keeps its normal colour. If you start losing it, the threat colour comes back.
  - Needs **Colour by Threat** on.
- **Bags:** quivers and ammo pouches get their own backpack section, like soul bags. By jonasherfort.
  - With **Crafting Bag in Backpack** on, or in the **By Category** view.
- **Bags:** with Syndicator installed, the bag and bank search boxes understand its search words, like "boe", "junk" or ">400". By jonasherfort.
- **Quest Tracker:** the right-click menu shows other addons' quest actions. By jonasherfort.

## Changed
- **Buffs:** **Hide Buffs** is now called **Filter Buffs**. Your setting carries over.
- **Tooltips, Compare with Shift** is now **Hold Shift for Details** (off), on the Tweaks tab:
  - Item and spell IDs and item level also wait for Shift, along with your worn gear.
  - The tooltip updates as soon as you press Shift.
- **Action Bars, Borderless Micro Menu** is now **Collapsible Micro Menu**. Your setting carries over.
  - An arrow beside the menu shows or hides it. Each character remembers whether it's open.
- **Polestar:** /way goes to Polestar when it's installed, as it does for TomTom. By jonasherfort.
- **Plumber:** By jonasherfort.
  - The pet food menu shows on FlareUI's pet frame right after login.
  - FlareUI's loot window steps aside while Plumber's loot window is on.
- **OpenMap:** FlareUI's zone levels and world map coordinates step aside for it. By jonasherfort.
- **Translations:** French updated. By Brainc3ll.
- **Translations:** Hungarian updated. By Xentinus.
- **Translations:** Russian updated, 596 new phrases. By tierggg.

## Fixed
- **Visibility, Never:** the micro menu and the bag bar were invisible but still clickable.

# FlareUI 7.2.2

Fixes from your reports, a clearer bag count in the Loot Feed, and a Player Cast Bar that flinches when you get kicked.

Please tell us on Discord whether these are fixed for you:
- Recipe tooltips jumping around.
- A meter row with Blizzard's flat bar after someone joins the group.
- Totem buffs on the party and raid frames.

## New
- **Cast Bar:** the standalone **Player Cast Bar** shakes when your cast is interrupted or fails, as Blizzard's does.
  - Only while Accessibility > Camera Shake is on.
  - The cast bar on the player frame stays still.

## Changed
- **Loot Feed, Owned Count** (off): your bag count now follows the looted amount, in grey: "Linen Cloth x3 (25 in bags)".
  - The number in the icon's corner is gone.
- **Nameplates, Plate Types:** the last type is now called **Minor NPC**.
- **Nameplates, Combo Points** and **Combo Point Scale** no longer show for Friendly Player and Friendly NPC.
- **Translations:** Korean updated. By ithiel.
- **Translations:** French phrases from 7.2.1 translated. By Brainc3ll.

## Fixed
- **Tooltips and portraits:** neutral and hostile colours were sometimes swapped. By jdrobertso.
- **Proc Glow:** Maelstrom Weapon lights up Lightning Bolt only at 5 stacks. By jonasherfort.
- **Unit Frames, Portrait Scale:** under 100%, the portrait covered the start of the health and power bars.
- **Unit Frames:** party and raid buffs follow Blizzard's rules again, so totem buffs show as they do on Blizzard's frames.
- **Text Scale:** Blizzard's combat text letters were spread apart.
- **Damage Meter:** a player joining mid-fight could still get Blizzard's flat bar.
- **Wider Vendor:** didn't work with **Sync to Blizzard UI** on.
- **Buff Reminders:** the Elixir reminder showed under **Only Items in Your Bags** with no elixir in your bags.
- **Tooltips:** recipe tooltips should no longer jump.
- **Korean:** the search results title caused an error.

# FlareUI 7.2.1

A batch of your ideas and fixes: a third threat colour for healers and damage dealers, nameplates that follow Blizzard's action targeting, a minimap you can resize without shrinking its border, and more.

Please tell us on Discord whether these are fixed for you:
- Show Enemy Plates switching itself off from In Combat.
- A meter row with Blizzard's flat bar after someone joins the group.
- Weapon reminders missing on one hand, or in battlegrounds.
- Kerzo Classic Quest Log not opening from the tracker.

## Heads up
Some things change even if you change nothing:
- **Nameplates, Show Enemy Plates / Show Friendly Plates, In Combat:** now only changes when you change it in FlareUI. Plates turned on or off outside a fight, with Blizzard's keys or settings, stay that way until your next fight ends. Before, that quietly switched In Combat off.
- **Nameplates, Crowd Control & Defensives:** their timers and stacks have their own font now, starting at FlareUI's default. Before, they used the unit frames' aura font.

## New
- **Nameplates, Safe Colour** (off), in **Threat Effects** on the Extras tab, for each plate type:
  - As a damage dealer or healer, a mob fighting someone else turns green.
  - Its colour is **On Someone Else** in the nameplate colours.
  - Needs **Colour by Threat** on.
- **Nameplates, Action Target:** the plate Blizzard's action targeting has picked gets a lighter version of your target's border, as on Blizzard's plates.
  - Targeting tab, Scale & Opacity: **State** gets **Action Target**, with its own **Scale** and **Opacity** (both Off).
- **Nameplates, Crowd Control & Defensives** font, on the Fonts tab.
- **Minimap, Map Size** (100%), in the minimap's Edit Mode window under Scale:
  - The map gets bigger or smaller while its border and text keep their size.
  - Square styles only. Kept per Edit Mode layout, like Scale.
- **Damage Meter, Auto Reset:** new choice **Each Fight**. A new fight clears the meter.
- **Cooldowns, Growth** (Edit Mode, Essential and Utility): new choice **From the Middle, Rows Up**. The next row goes above the first. On a vertical layout it's **From the Middle, Columns Left**.
- **XP Bar:** snaps in Edit Mode, with Snap to Elements on, onto or under the bottom action bars and to the top and bottom of the screen.
- **World map, Zone Levels on the World Map:** a zone's own map shows its level range at the top.
- **Tooltips:** the MultiLanguage addon's translation tooltip takes FlareUI's look.

## Changed
- **Nameplates, Faction Icon** (Extras tab) is now a choice: **Off**, **All Players** or **Only Flagged for PvP**. Your setting carries over.

## Fixed
- **Nameplates:** Show Enemy Plates could switch itself from In Combat to Always or Off.
- **Damage Meter:** a player joining the group could get Blizzard's flat bar instead of your **Bar Texture**.
- **Buff Reminders:** weapon reminders (poisons, imbues, stones) didn't show in battlegrounds.
- **Buff Reminders:** when both weapon buffs wore off, often only one hand reminded you.
- **Quest Tracker:** with Kerzo Classic Quest Log, some quests opened Blizzard's details window instead of Kerzo's log.
- **Minimap, drawer:** an addon you left out of the drawer showed a second icon inside it.
- **Minimap, drawer:** a button faded at the map's edge left an empty cell in the drawer.
- **Minimap, Addons in the Drawer:** some addons were listed twice.
- **Wider Vendor Window:** the vendor window updating in a fight caused an "action blocked" error.
- **French:** the 7.2 phrases are translated. By Brainc3ll.

