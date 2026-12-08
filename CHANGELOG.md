# FlareUI 7.3

Your action bars are now FlareUI's own. They look like Blizzard's, sit in the same places and keep your keybinds, and they can do a lot more than before. Open Edit Mode and click each bar, the gryphons, and the stance, pet, possess and totem bars to see what's new.

This is a big change, so there will probably be some bugs with the new bars. Report anything odd on our Discord and we'll fix it as soon as we can.

## Heads up
- **Restart the game fully** after updating. There are new files and a new library.
- **Action Bars:** your positions, sizes and keybinds come over by themselves, for each Edit Mode layout.
- **Bartender4, Dominos, ElvUI and other action bar addons:** FlareUI keeps Blizzard's bars and stays out of their way, as before. Gamepad mode keeps Blizzard's bars too.
- **Unit Frames:** cast bars no longer turn the Kick Ready colour by themselves. Turn it back on with **Kick Ready** in Edit Mode (see New).

## Highlights
- **Action Bars:** bars 1 to 8, the stance, pet, possess and totem bars, and the gryphons are FlareUI's own, built to match Blizzard's.
- **Edit Mode:** bars snap to each other and line up their edges, with red guide lines while you drag.

## New
- **Action Bars, in each bar's Edit Mode:**
  - **Fill Direction**: the corner the first button starts from.
  - **Icon Scale** (111%): the size of that bar's buttons. The panel's **Button Scale** now only shows when Blizzard's bars are in use.
  - **Bar Frame Art**: Blizzard's bar frame, dividers and bronze button frames. On for bar 1, off for bars 2 to 8, as before.
  - **Icon Padding** goes down to -10, and **# of Icons** down to 1.
  - **Keep Page 1** moved here, on bar 1: None, In Stealth, In Stances, On Shapeshift. Your choices carry over.
- **Stance, Pet, Possess and Totem Bars, in Edit Mode:** **Orientation**, **Fill Direction**, **# of Rows**, **Icon Size** and **Icon Padding**. You can place the pet bar on a class without a pet.
- **Gryphons:** each gryphon is its own frame in Edit Mode. Move it, change its **Scale** and pick its **Art**: Default, Alliance Gryphons or Horde Wyverns.
- **Action Bars > Settings:**
  - **Button Text** (Keybind, Macro Name) replaces Show Keybind Text and Show Macro Text. New choice: **Spell Rank**, a spell below your best rank shows its rank in the corner.
  - **Button Effects** (Proc Glow, Active Highlight, Equipped Item Border) replaces those three switches. New choices: **Casting Animations** (on), Blizzard's animation while you cast, and **Flash When Ready** (off), a flash when a cooldown ends.
  - **Spells** (Stop Auto-Add Spells, Update Spell Ranks) replaces those two switches. New choice: **Right-Click Self-Cast** (off).
- **Action Bars > Fonts:** **Cooldown Numbers** sets the font of the countdown on cooldowns. Turn the numbers on in the game's Options > Action Bars.
- **Unit Frames:** **Kick Ready** (None) in the Cast Bar section of the target, focus and boss frames:
  - Colour: the cast bar turns the Kick Ready colour while your interrupt is ready.
  - Mark: while your interrupt cools down, a mark shows where on the cast it will be ready.
- **Raid Frames:** **Group Order** gains **Group, Tanks First**: each group's tanks on top.
- **Meters:** **Pin Your Bar** (on), in Tweaks. Turn it off to stop your own bar from sticking to the top or bottom of the meter.

## Changed
- **Action Bars > Settings:** three sections: Buttons, Behaviour and Hide Bars. **Show Button Art** is now **Button Backdrop Art**.
- **Action Bars:** the Other Bars tab is now **XP Bar**, in three sections: Look, Content and Text.
- **Action Bars:** **Bar Visible** is gone from bars 2 to 8. Fading does the same job: In Combat became Fading's In Combat, Hidden became Never.
- **Gryphons:** the Hidden switch is gone. Fading's Never hides a gryphon. A hidden gryphon stays hidden.
- **Action Bars:** the bar art and button frames take FlareUI's bronze shade.
- **Meters:** class, spec and spell icons on the rows get FlareUI's icon border and grow with **Bar Height**.
- **New players:** start with FlareUI's action bar layout, and with **Main Tank Frames** off. Your own setup doesn't change.
- **About:** the FlareUI Edit Mode layout code is updated.

## Fixed
- **Windows:** no gap opens beside a Legacy, Professions or spellbook window you scaled with Ctrl+scroll.
- **Meters:** in the breakdown window, Thin rows keep the bar clear of the spell name.
- **Buff Reminders:**
  - Pointing at a reminder no longer shows Total RP 3's character card.
  - Soul Link no longer shows in battlegrounds while it's up.
  - The weapon reminder follows a weapon swap: a stone that doesn't suit the new weapon is swapped for one that does.
- **Cooldown Manager:** stack and charge counts sit above FlareUI's icon border.
- **Resource Bars:** the shield on the health bar uses its own shield colour, not the player frame's.
- **Unit Frames and Resource Bars:** the mana cost preview no longer draws a dark block over bars that Smooth Animated Bars styles.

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

