# FlareUI 7.2.7

Pick which side Threat Text sits on, centre both lines of Two-Line Text, buff food reminders for any food in your bags, and fixes for loot, chat links, the minimap drawer and controller rumble.

## Heads up
- **Nameplates, Threat Text:** it now always sits further out than the level, on the side you pick (default **Right**). If your level is on the right, the threat text moves from the left side over to the right, past the level. Pick **Left** to have it back where it was.

## New
- **Nameplates, Threat Text:** new **Left** and **Right** choices under the line in the dropdown. The text always sits further out than the level box: past it when both are on the same side, beside the bar when the level is across or set to Follow Name.
- **Unit Frames and Party Frames, Two-Line Text:** with it on, a name can share a Health Text slot with numbers, with the name on top and the numbers under it. Put both in the Centre slot to centre both lines.

## Changed
- **Unit Frames, Tint Health:** with **By Health** and Class Colours both on, players start from their class colour instead of green. They still turn yellow at half health and red near death.
- **Buff Reminders, Food:** any food in your bags that gives Well Fed counts, not only the last one you ate. This matters most with **Only Items in Your Bags** on.
- **Cast Bars:** timers over a minute now read in minutes, like "80:00", so a long **Show Craft Batch** timer no longer shows as "4800.0".
- **Chat:** with IM style and the edit box **Inside**, the box stays faintly in sight when you're not typing, and the chat lines stay pushed up above it.

## Fixed
- **Bags & Looting, Faster Auto Loot:** the loot window no longer stays open now and then on corpses. Slots the server turned down are asked for again.
- **Chat:** with IM style and the edit box **Inside**, a link on the bottom chat line can be clicked again.
- **Minimap drawer:** Dungeon Journal opens from the drawer again and has its round icon back.
- **Quality of Life, Rumble:** with **Procs** picked, the controller now rumbles on FlareUI's **Proc Glow** glows, which are most procs in Forever.
- **Buffs:** auras that refresh over and over, like Demonic Knowledge's, no longer make the row flash with **Arrival Animation** on.
- **Buff Reminders, Weapon Oil / Stone:** with **Only Items in Your Bags** on, the reminder stays quiet while you carry no oil or stone that suits your weapon.
- **Tooltips, At the Cursor:** a world tooltip no longer lingers on the pointer for a second after you move off the unit.
- **Nameplates, Total RP 3:** TRP3's Original Name setting turns roleplay names off again. With **Colour By Class**, plates use TRP3's custom health colour. By z0n.

# FlareUI 7.2.6

Smooth Animated Bars on every nameplate, and fixes for the 7.2.5 login error and arrow-key chat history.

A big thank you to Jordanburch101, the author of Smooth Animated Bars, who added nameplate support to their addon and sent FlareUI's side of it too.

Please tell us on Discord if **Arrow Keys for History** misbehaves with your keyboard layout.

## New
- **Nameplates:** with Smooth Animated Bars 1.16.0 or later, every FlareUI nameplate gets its liquid health bar, and its DoT marker shows on every mob you've dotted, not only your target. By Jordanburch101.

## Changed
- **Action Bars:** while DruidActionBarPager is loaded, FlareUI leaves druid form paging to it, so your bar no longer lands on the wrong page.

## Fixed
- **Buffs & Debuffs:** no more "Cannot assign script handler for 'onhide'" Lua error at login and on /reload. It came with 7.2.5's **Arrival Animation** change.
- **Chat:** **Arrow Keys for History** now works. With it ticked, Up and Down alone go through the messages you sent.
- **Bags:** with **Skin Item Slots** set to **Plain Empty Slots**, empty slots light up again when you point at them, or at their bag on the bag bar.
- **Minimap drawer:** clicking ItemRack in the drawer no longer closes the drawer, and ItemRack's set list with it.
- **Minimap drawer:** TomTom's waypoint pins no longer show up as an addon in **Addons in the Drawer**.
- **French:** translations for the 7.2.5 changes. By Brainc3ll.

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
