# FlareUI 7.2.11

This update is mostly things I said I wouldn't do, or said couldn't be done. Raid groups in lines? "We won't be adding that." Centred party frames? "Not possible." Hiding friendly players in cities? Turned down. It turns out you can be very persuasive. On top of that: centred buffs, and a batch of fixes.

## Heads up
- **Restart the game fully** after updating. There's a new bar texture.
- **Raid Frames:** **Frame Gap** and **Group Gap** now default to **10** (was 18) on every raid size. The **Frame Gap** on main tanks does too. This only changes them if you never set them yourself.
- **Main Tank Frames:** the default position is a little lower. Frames you've moved stay where you put them.
- **Unit Frames:** the new **FlareUI Shield** texture is the **Absorb Texture** default everywhere.
  - If you used **FlareUI Striped** as an Absorb Texture, it switches to Shield once.
  - FlareUI Striped is still there to pick.

## New
- **Raid Frames:** **Groups per Line** (8) in Edit Mode starts a new line of groups after that many. Set it to 4 for two lines of four in a 40-player raid.
  - Each raid size keeps its own value.
  - The lowest setting is 1 for 10 players, 3 for 25 and 4 for 40.
  - It needs **Group Order** set to Group.
- **Party Frames:** **Growth** in Horizontal gains **Centre**. The members present close up around the middle of the party frame, in fights too.
- **Buffs & Debuffs:** **Growth** gains **Centre**.
- **Nameplates:** **Hide Friendly Players in Cities** (off), in Visibility, hides friendly player plates in cities and inns. Friendly NPC and pet plates stay as you set them.
- **Buff Reminders:** a group buff's tooltip lists who is missing it, with anyone out of range in grey. Open world only.
- **Info Bar:** the Guild and Friends tooltips show a zone in green when it matches yours.

## Changed
- **Unit Frames:** shields over a full health bar are easier to see.
- **Meters:** when your own bar is pinned at the bottom, it has a solid background and lines up with the row under it.
- **Translations:** French phrases for 7.2.9 and 7.2.10. By Brainc3ll.

## Fixed
- **Chat:** with the input box **Inside**, the scroll-to-bottom arrow no longer hides under the box.
- **Nameplates:** combo points no longer stay low under the plate after a cast ended while the plate was off screen.
- **Windows:** a window you scaled with Ctrl+scroll (Professions, spellbook) no longer slides onto its neighbour when it opens.

# FlareUI 7.2.10

Buff Reminders now keep watch in fights and dungeons, as far as the game allows. Please test it and tell us how it goes. Plus a big batch of fixes.

## Heads up
- **Bags:** a bag window you moved now keeps its bottom edge in place and grows up, like Blizzard's bags. It stays where you put it.
- **Bags & Looting:** **Delete Junk When Full** only deletes a grey item that sells for less than the item you loot.
- **Raid Frames:** **Threat Glow** on raid frames and main tanks now always uses the Raid Style look, whatever your party style:
  - The border stays lit while a member has aggro.
  - The health bar flashes: tanks about to lose aggro, everyone else about to pull it.

## New
- **Buff Reminders:** **In Combat** (None), in When and Where, shows missing buffs during fights:
  - **Your Buffs:** Inner Fire, armors, shields, Righteous Fury, paladin auras, aspects, Trueshot Aura, Shadowform, Moonkin Form, Soul Link and Battle Shout.
  - **Weapon Buffs** and **Pets**.
  - The game puts strict limits on addons in fights. In Combat has:
    - No click to cast.
    - No group buffs.
    - No sounds.
    - No timers: a buff shows only once it's gone, not while it runs out.
  - This is the most the game allows, and it's new: please try it and report any problems or Lua errors in **#bug-reports** on Discord.
- **Player Cast Bar:** **Show** > **Channel Ticks** (off) marks where each tick of a channelled spell lands. Separate Player Cast Bar only.
- **Loot Roll Window:** **Grow Down** and **Grow Up**, like the Loot Window.

## Changed
- **Buff Reminders:** in dungeons, raids and battlegrounds, your own missing buffs now show too, after the other icons. They can't be clicked.
- **Performance:** less work for Greater Blessings in big raids, for Proc Glow and Active Highlight while they're off, and for nameplates.

## Fixed
- **Chat:**
  - Pressing Shift while you hover an item link shows the comparison.
  - Closing a chat window during a fight no longer leaves its text over the main chat. It closes when the fight ends.
  - **New Window**, **Pop Out** and **Dock** are greyed out during a fight when they can't work.
- **Tooltips:** no empty space for the health bar after moving from a mob to an object.
- **Mail:** the alt button no longer covers the postage.
- **Quest Tracker:** with Kerzo's Quest Log open, clicking a quest shows that quest's details.
- **Party Frames:**
  - In Raid Style, a cast bar set Above moves the auras out of the way after you change style or profile.
  - After you leave Edit Mode during a fight, the frames go back to their normal layer when it ends.
  - With Total RP 3, pets and party targets show the right names.
- **Flag Carriers:** font, colour and class colour changes show without a reload.
- **Loot Feed:** **At the Cursor** opens at the pointer when Scale isn't 100%.
- **Buff Reminders:** after a reload during a fight, **In Combat** works straight away.
- **Minimap:** an error from another addon's map button no longer stops map buttons from staying above the border.

# FlareUI 7.2.9

Nameplates gain a plate type for pets and totems, quest icons and a Hot Streak glow, plus a batch of fixes.

## Heads up
- **Chat:** **Whisper Sound** has a new **Blizzard** choice, now the default, which plays the game's own sound.
  - Picking **Off** or another sound now mutes Blizzard's whisper sound.
  - If you had **Off** before, it is now **Blizzard**.
- **Nameplates:** the **Defensives** and **Crowd Control** switches are now one **Show** dropdown. Your settings are kept.
- **Nameplates:** **Quest Marks** > **Icon** is now called **Exclamation Mark**.
- **Dungeons:** **Pull Warning** sound **Boss Whisper** is now **Boss Emote**.

## New
- **Nameplates:** **Minion NPC** plate type for pets, totems and guardians. It sits above **Minor NPC** in the list.
  - Each profile's Minor NPC setup was copied to it, so your plates look the same.
- **Nameplates:** **Quest Marks** > **Objective Icon**: a sword for kill quests, a bag for item quests.
- **Nameplates:** **Show** > **Swap Sides** (off) swaps the Crowd Control and Defensives sides.
- **Proc Glow:** Hot Streak lights up Pyroblast.
- **Buff Reminders:** Blessings on **Automatic** pick for each member: Kings for tanks, Might or Wisdom by class and druid form. Another blessing from that list counts as covered.
- **Unit Frames:** **Max Buffs** and **Max Debuffs** go up to 16.

## Changed
- **Rumble:** **Procs** also covers Clearcasting, Omen of Clarity, Elemental Focus and Searing Light.
- **Proc Glow:** Overpower, Revenge, Riposte, Counterattack and Mongoose Bite stay lit when you are short of rage or mana.
- **Range Fading:**
  - Hunter frames fade below level 12.
  - Arcane Shot and Serpent Sting are now used for the range check.
  - Out of combat, the range check uses about 28 yards.
- **Bags:** the Bank works with Bagnon when Bagnon's own bag is off.
- **Tooltips:** item tooltips in loot rolls and the loot window open toward the centre of the screen.
- **Nameplates:** Name Only plates show the quest mark.
- **Compatibility:** works with Total RP 3.
- **Spellbook:** **Update Spell Ranks** places every move at once and runs faster.
- **Performance:** less work in nameplates, Proc Glow, the threat list, auras and unit tooltips.
- **Translations:** unused phrases removed from every language.
- **French:** translations for the 7.2.8 changes. By Brainc3ll.

## Fixed
- **Quest Log:** clicks in Kerzo's Quest Log work again.
- **Buff Reminders:**
  - The spot no longer moves as it grows from the centre.
  - The spot no longer jumps after fights.
  - Poisons and sharpening stones no longer set off a false weapon reminder.
- **Dungeons:** the **Pull Warning** Boss sound plays again.
- **Rumble:** works on the game's big proc art.
- **Faster Auto Loot:**
  - The loot window stays hidden while it loots, with Gamepad UI on or off.
  - The loot window comes back at full opacity.
- **Bags:** blocked item use from bags.
- **Mail:** the TSM mail window no longer sits in the top right corner.

# FlareUI 7.2.8

Name Only plates that show the whole plate outside cities, more sounds to pick from, and fixes for three things 7.2.7 broke.

## New
- **Nameplates, Show Whole Plate:** new choice **Outside Cities** (off) in Name Only Mode. The unit type shows its whole plate out in the world and only names in cities and inns.
- **Unit Frames and Party Frames, Class Colour Name Box** (off): now on the target, focus, target of target, target of focus and party frames too, in Forever Style. A player's name box takes their class colour even with Class Colours off, so Tint Health can start the bar from green.
- **Meters, Pull Warning Sound:** pick the sound Pull Warning plays: **Raid Warning** (default), Boss Whisper, Ready Check or Alarm.
- **Chat, Whisper Sound:** three new sounds between the quiet Whisper and the loud Raid Warning: **Map Ping**, **Toast** and **Invite**.

## Changed
- **Buff Reminders:** a reminder with no spell or item to show now names itself at the top of its tooltip, like "Low Durability" or "Pets".

## Fixed
- **Buff Reminders, Weapon Oil / Stone:** the reminder shows again when you carry no oil or stone. It only stays quiet then with **Only Items in Your Bags** on.
- **Buff Reminders, Growth:** **Down** and **Up** (Right and Left in a row) start at the frame's edge again, instead of from its middle.
- **Chat:** with IM style, the edit box no longer stays in sight over a faded chat. It shows faintly while the chat is up and fades out with it.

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
