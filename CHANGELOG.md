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

# FlareUI 7.2

This update is about stability. We are putting a lot of work into making FlareUI steadier, faster and cleaner. We checked the whole addon against the best addons out there, and wherever FlareUI did something its own way while a proven way existed, we switched to the proven way. FlareUI should feel smoother now, with fewer bugs.

We're sorry for the problems many of you ran into after the last updates. Thank you for your patience, and for your reports: most of the fixes below started with one.

Please tell us on Discord whether these are fixed for you:
- Nameplates behind walls showing in full while you have a target.
- Druid bar 1 not changing in Cat Form or Bear Form.
- Quest marks missing on mobs that only drop a quest item.
- A white health bar on tooltips, and tooltips jumping around.
- The totem timer showing "6s" in fights.
- Raid settings from Edit Mode not reaching 40-player raids.

## Heads up
Some things change even if you change nothing:
- **Raid frames, Raid Size** (Edit Mode): new first choice **All Sizes**, now the default. Changes made with it reach every raid size. Pick a size to change only that size.
- **Party and raid frames, Only My Buffs:** now shows every buff you cast, totem buffs included. Your own frame also shows the buffs you cast on yourself.
- **Chat, Alt+Up:** now uses Blizzard's own message history. A half-typed line is no longer kept, and /cast lines aren't saved between sessions.
- **Menus:** in a fight, FlareUI's right-click menus show no divider lines or headings. This stops the "Interface action failed" message.
- **Quest Tracker:** clicking a quest with no row in the tracker opens its details window instead of the map.
- **Action Bars, Hide Bars:** hiding Blizzard's pet bar can leave an empty gap where it sat.

## Changed
- **Error log** (`/fui errors`): catches every FlareUI error, including errors while loading. Keeps the last 50 (was 20).
- **Updates:** FlareUI tells you to restart the game when an update needs it and you only reloaded.
- **Login popups:** FlareUI's popups wait their turn instead of replacing each other.
- **UI Scale:** set at login only after the game has loaded its own settings.
- **Performance:**
  - Action Bars: **Active Highlight** no longer checks every button twice on each cast.
  - Nameplates: plate size is set only when it changes, and never in a fight.
  - Nameplates: quest marks remember NPCs with no quest for you until your quest log changes.

## Fixed
- **Nameplates:** plates behind walls showed in full while you had a target. They now fade like Blizzard's.
- **Nameplates:** mobs that only drop a quest item had no quest mark. The target frame's quest icon had the same problem.
- **Nameplates:** the game could put back its own click area, so **Click-Through** and hidden plates took clicks again.
- **Action Bars:** druid bar 1 could stay on the caster page after shifting into Cat Form or Bear Form.
- **Action Bars, Hide Bars:** hidden bars were also hidden a second way that could block actions in a fight.
- **Tooltips:** the health bar was white instead of green.
- **Tooltips:** tooltips at the mouse jumped around, and recipe tooltips glitched.
- **Tooltips:** item and spell tooltips could flicker.
- **Totem bar:** the timer showed "6s" again in fights. It now follows the game's own timer.
- **Raid frames:** since 7.1.3, Edit Mode changes went to one raid size only, so settings such as Buffs Off didn't reach big raids.
- **Party and raid frames, Only My Buffs:** totem buffs were missing.
- **Damage Meter, Threat:** a healer targeting the tank saw a frozen threat list until they joined the fight.
- **Damage Meter, Threat:** one group member the game hides blanked the whole threat list.
- **Loot rolls:** a roll running during a /reload or loading screen never showed who won.
- **Chat:** Alt+Up stopped working in some fights and instances.
- **Bags:** closing the backpack after opening all bags could cause errors later.
- **Profiles:** after a profile switch, FlareUI could offer a keyboard Edit Mode layout while you used the Gamepad UI, or the reverse.
- **Gamepad UI:** the target frame could stay on screen with no target.
- **French:** the 7.1.10 phrases are translated. By Brainc3ll.

# FlareUI 7.1.10

Name colours and faction crests for nameplates, equipment sets in the radial, a chat font size that stays put, and a long list of fixes.

## Heads up
Some things change even if you change nothing:
- **Restart the game fully** after updating, not just /reload: this update adds a file.
- **Nameplates, Colour Names by Class:** replaced by **Name Colour**. If you had it on, you start on **Class & Reaction**: players keep their class colour, and NPC names on full plates now show their reaction colour instead of white.
- **Chat, Font Size:** each chat window's size is now saved per character. Your current sizes carry over.
- **Bags, Junk Coin:** junk items worth money now also turn grey in your bags. The coin keeps its colour.
- **Action Bars, Equipped Item Border:** the button of the equipment set you're wearing now lights up too.

## New
- **Nameplates, Name Colour** (Off), on the Plate tab, for each plate type:
  - **Reaction:** red for enemies, yellow for neutral, green for friends.
  - **Class & Reaction:** players by class, everyone else by reaction.
  - **Same as Bar:** the health bar's colour.
  - On a bar of the same colour, the name is drawn lighter so you can still read it.
- **Nameplates, Faction Icon** (off), on the Extras tab: the Alliance or Horde crest on Friendly Player and Enemy Player plates, where the elite dragon sits on NPC plates. It replaces Elite & Rare on those two types.
- **Nameplates, Combo Point Scale** (100%), on the Extras tab, for each plate type. Shown when **Combo Points** is on. At 100% the points still follow the plate's Width.
- **Radial menus:**
  - **Equipment Sets** in the editor's Items list: one click swaps to that set.
  - **My Professions**, first in the editor's Professions list: one button that fills itself with every profession the character knows, at its current rank. Scroll the mouse wheel, or LB / RB, to pick one.

## Changed
- **Chat, Font Size:** right-click a chat tab > **Font Size** for FlareUI's own list: **Same as Chat Text** first, then 8 to 24. Whisper windows keep their size until you log out.
- **Performance:**
  - Faded frames no longer check for changes every frame when nothing on them reacts to the mouse.
  - Party and raid frames do less work after group changes and after fights.
  - Swing timer range, proc glows and the totem timer do less work while you play.

## Fixed
- **Bags:** with **Keyring in Backpack** on, items in your bags could be blocked from use after you visited the bank.
- **Raid frames:** **Health Text** and **Power Text** choices didn't save. This started in 7.1.3.
- **Raid frames:** **Copy Look to All Frames** skipped raid sizes that have their own settings.
- **Chat:** window font sizes went back to 12 or 14 at login.
- **Chat:** opening the chat box could cause an error.
- **Chat:** a font size picked with a controller wasn't kept, and **Mute** didn't work on whisper windows.
- **Buffs & Debuffs:** party and raid buff icons blinked after group changes and after fights.
- **Buffs & Debuffs:** getting a second weapon enchant replayed the **Arrival Animation** on every buff.
- **Party and raid frames:** in a fight, members the game can't measure (another zone, your own frame) faded as if out of range.
- **Party, boss and flag carrier frames:** the name ran under health numbers placed in the centre.
- **Party frames:** someone who joined during a ready check showed the last player's answer.
- **Boss frames:** **High Level Skull** was ignored.
- **Totem bar:** the timer showed "6s" again in fights. It now stays "6".
- **Minimap:** some addon buttons lost their icons in the drawer or above the minimap.
- **Radial menus:** profession buttons disappeared after you trained a new rank.
- **Tooltips:** tooltips that follow the mouse could lose lines, such as money.
- **Tooltips:** some units' health in instances could cause an error.
- **Action Bars:** with another addon moving your bar buttons (such as ClassicUI), fading brought back buttons hidden by **Show Only When Ready**.
- **French:** the 7.1.9 phrases are translated. By Brainc3ll.
