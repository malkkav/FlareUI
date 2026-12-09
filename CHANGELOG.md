# FlareUI 7.3.2

Paging for FlareUI's own action bars, smaller Edit Mode windows, and fixes from your reports.

## Heads up
- **Restart the game fully** after updating. There are new files.
- **Meters:** **Pin Your Bar** is gone. Your own bar now stays in its place in the list, because the pinned bar could cover a row you could still see, or show twice while scrolling.
- **Unit Frames, party and boss frames:** if you changed **Max Buffs** but never **Max Debuffs**, your debuff count goes back to its default. Max Debuffs had been using the Max Buffs number by mistake.
- **DruidActionBarPager and ActionBarPaging:** FlareUI's new **Paging** replaces them on FlareUI's own bars. It brings over your pages from both addons once, for each class.

## New
- **Action Bars, in each bar's Edit Mode:** a **Paging** section that switches a bar to another page:
  - **Held Keys**: while you hold Shift, Ctrl, Alt or a mix of them.
  - **Target**: when your target is friendly or hostile.
  - **Stances and Forms**: in a stance, form, Stealth or Shadowform.
- **Unit Frames, in the Auras section of Edit Mode:** **Buffs per Row** and **Debuffs per Row** for the player, target, focus, pet, party and boss frames. They start at as many as fit, so nothing changes until you move them.
- **Quality of Life > Convenience:** **Character Sheet Enchants** (Off). Tick **Show Enchants** for each item's enchant beside its slot on the Character sheet, and **Show Missing** to mark gear that could take an enchant but has none.
- **Action Bars:** FlareUI's own bars work with ManaRise.

## Changed
- **Collapsible Micro Menu:** the arrow now folds the menu into the Game Menu button, the way the bags fold into the backpack.
- **Collapsible Micro Menu:** the arrow's side follows the menu's **Order** in Edit Mode, as the bag arrow follows **Direction**. On the left edge of the screen, set Order to Reverse.
- **Unit Frames:** **Max Buffs** and **Max Debuffs** on the player, target and focus frames now go up to three full rows.
- **Edit Mode, Auras section:**
  - **Sort By** now holds Reverse Order and Your Auras First.
  - **Filter Buffs** holds Only My Buffs and Weapon Enchants.
  - **Filter Debuffs** holds Only My Debuffs and Only Dispellable Debuffs.
- **Edit Mode:** size sliders now sit two to a row: Width and Height, the buff and debuff sizes, the Max and per-row sliders.
- **Edit Mode, Look section:** Class Colours, Class Colour Name Box, Threat Glow and Combat Glow are now one **Colours & Glows** dropdown.
- **Player Cast Bar:** **Show Icon**, **Show Latency** and **Show Channel Ticks** moved from Behaviour to the Look section's Show dropdown.
- **Action Bars:** **Icon Padding** now works with **Bar Frame Art** on, from 2 to 10, as on Blizzard's bars.
- **Edit Mode:** the "Tooltips show here" box drops its title while Blizzard's blue boxes are showing, so the name isn't written twice.
- **Action Bars and Nameplates pages:** when another addon runs that part, the page names it.

## Fixed
- **Action Bars:** dragging food or another item off a button no longer uses it.
- **Collapsible Micro Menu:** the arrow no longer hides under FlareUI's action bar 1 when the menu sits beside it.
- **Compatibility:** FlareUI no longer steps aside for EnhanceQoL, ClassicUIForever or ElvUI unless their own bags or bars are turned on. It now also steps aside for ElvUI's bags and chat, and for EUIStandaloneNameplates.
- **Nameplates:** Does It Die Advanced's marker now shows on FlareUI's plates. Does It Die Plus finds the plates' health bars straight away.
- **French:** new phrases translated, by Brainc3ll (#294).

# FlareUI 7.3.1

A quick fix for a crash in 7.3.

## Fixed
- **Windows:** opening the Character panel with Professions or the spellbook no longer crashes the game.

## Changed
- **Windows:** a window you scaled with Ctrl+scroll is placed as it was before 7.2.11.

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
