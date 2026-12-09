# FlareUI 7.3.4

Revert Changes in Edit Mode, clearer settings, smoother play in battlegrounds, and fixes from your reports.

## Heads up
- **Restart the game fully after updating.** Chat history is now saved for each character separately.
- **Quality of Life:** Move Any Window now only moves windows. Loot rolls, toasts and battleground objectives have their own switches. If you had Move Any Window off, **Move Battleground Objectives** starts off for you.

## New
- **Edit Mode:** **Revert Changes** on every FlareUI frame. It puts the frame's settings and position back to how they were when you opened Edit Mode. Blizzard's **Revert All Changes** button now puts back FlareUI's frames too.
- **Visibility:** a new choice, **Out of Combat**, on every Visibility list (bars, chat, meter, Fake Cooldown Manager and faded frames).
- **Quality of Life > Convenience:** **Hide Level Box** (off). Hides the level box on Blizzard's nameplates and shows the level before the name. Only while FlareUI's Nameplates are off.
- **Quality of Life > Convenience:** **Move Loot Rolls and Toasts** and **Move Battleground Objectives** (both on).
- **Nameplates:** a new font, **Buffs & Debuffs**, for the timers and stacks above the plate.
- **Action Bars:** **Cooldown Flash** (Off, Any Length, 10 Seconds, 30 Seconds, 1 Minute or 2 Minutes). It replaces Flash When Ready in Button Effects, and your setting carries over.
- **Party:** **Pets** and **Party Targets** can sit **Left of the Frame**.
- **Buff Reminders:** custom reminders with a spell now show in fights with **In Combat > Your Buffs**. They also show in dungeons and raids outside fights.
- **Party and raid frames:** with **Only Dispellable Debuffs** on, priests still see their own **Weakened Soul**.

## Changed
- **Edit Mode:** the buttons are reworked. Revert Changes, Reset Settings and **Default Position** sit side by side. The frame's own buttons (FlareUI Settings, Copy Look) come after a line at the bottom.
- **Edit Mode:** Reset Settings asks first, and your frame stays where it is.
- **Edit Mode:** a bar snapped above or below another one now grows on both sides when you change its size. Drag and snap it again to update an old snap.
- **Reload prompts:** they now ask "Reload now to apply your changes?", and you get one prompt per profile switch, copy, reset or import.
- **Chat messages:** all FlareUI chat messages start with one blue "FlareUI:" tag. Errors show in red.
- **Settings:** tab names are clearer: Bars, Cooldown Manager, Frames, Auras and Look. Many descriptions are rewritten.
- **Settings:** the About card lists the slash commands. Chat, Meters and Minimap have Edit buttons.
- **Settings search:** finds Edit Mode options in closed sections, opens that section, and shows the option's own description.
- **What's New:** opens by itself only when there is something New or a Heads up.
- **Nameplates** (your settings carry over):
  - Show Target's Plate became **Show Whole Plate > On Your Target**.
  - Arrow and Arrow Position are now one **Arrow** dropdown.
  - Colour Where became **Everywhere** in **Colour Mob Types**.
  - The cast bar switches are now one **Show** dropdown.
  - The Extras tab is now **Threat & Icons**.
  - Plate types are called Friendly Minion, Enemy Minion and Minor Enemy.
- **Nameplates:** the target arrow on **Top** now sits above the name and the aura row.
- **Action Bars:** **Icon Scale** is back on bars with **Bar Frame Art**. There it grows the whole bar, frame and dividers too.
- **Action Bars:** Hide Bar Scrolling is now **Page Arrows** (on Action Bar 1). Your setting carries over.
- **Action Bars:** with Visibility set to **Always**, the Opacity row stays.
- **Action Bars:** **Status Colours > Disabled** keeps icons in their normal colours. Out of range turns only the keybind red, as on Blizzard's buttons.
- **Character Sheet Enchants:** a small icon beside each slot instead of the text: the enchant icon when enchanted, a red X when missing. Hover it for the name.
- **Tooltips:** Healing & Damage is now part of **Simplified Item Stats**.
- **Meters:**
  - Threat Text is now **Threat Numbers**.
  - The threat choices are now **Threat Tab Only** and **Switch in Combat**.
  - **Pull Warning** is one dropdown, and **Pull Warning Sound** has more sounds and an Off choice.
- **Chat:** **Ready Check** and **Boss Emote** added to the whisper sounds.
- **Buff Reminders:** Playstyle is gone. Reminders follow your role, then your class. Group Size and Hide moved from Edit Mode to the settings panel.
- **Unit frames:** boss frames have **Threat Text**. Tank Targets can sit Left of the Frame. Raid frames can grow from the Centre.
- **Performance:** less work in the background and in fights: own action bars, raid frames, nameplates, chat, Buff Reminders and tooltips. Nameplates no longer hitch when a plate changes unit type.

## Fixed
- **Party and raid frames:** big FPS drop in battlegrounds and a freeze when a fight started (#302).
- **Loot Rolls:** a roll made by another addon or a macro now counts as your choice. Before, it closed as a pass.
- **Action Bars:** Masque skins FlareUI's own bars again.
- **Edit Mode:** "Cannot anchor to a region dependent on it" error when a dropdown change moved paired switches (#301).
- **Buffs:** weapon enchant icons no longer cause "Interface action failed" in fights.
- **Buff Reminders:** a Total RP 3 profile card no longer covers a reminder's tooltip.
- **Bags:** Junk Coin no longer turns junk back to full colour after you clear a category filter.
- **Welcome tour:** dragging the window on its last page no longer leaves the Reload button behind.
- **Settings:** wrong descriptions and tips on several rows. Loot Window, Loot Feed and Minimap Icons showed the wrong default, and Minimap Icons' Reset turned 3 icons off.
- **French:** new phrases translated, by Brainc3ll (#300).

# FlareUI 7.3.3

Nameplate class icons, a Friendly Minions plate type, and steadier controller play.

## New
- **Nameplates:** **Class Icon** (Off). Shows a round class icon beside a player's plate, on the **Left** or **Right**.
- **Nameplates:** a new plate type, **Friendly Minions**, for friendly pets, totems and guardians. It starts with your current minion settings.
- **Quality of Life > Controller:** **Rumble** has two new choices, both off:
  - **Loss of Control**: when you are stunned, feared, silenced or rooted.
  - **Whispers**: when a player or Battle.net friend whispers you.

## Changed
- **Nameplates:** **Level** is now one dropdown. Pick **Box**, **Disc** or **Follow Name**, then **Left** or **Right**. Follow Name with Right puts the level after the name. Your setting carries over.
- **Nameplates:** Minion NPC is now called **Enemy Minions**, and Minor NPC is now **Minor**. Your settings stay the same.
- **Nameplates, Icons section:**
  - **Elite & Rare** shows only on NPC plates.
  - **Quest Marks** no longer shows on minions.
  - Friendly NPCs show quest marks as **Exclamation Mark** or **Progress**.
- **Controller, LB + D-pad group targeting:**
  - Party pets are included.
  - The first press in a fight starts at the top-left frame.
- **Controller:** **Pick Your Colours** opens a list of class colours instead of Blizzard's colour picker.
- **Controller:** rumble stays off while another controller addon is loaded, so the two don't cut each other off.
- **Action Bars page:** in Gamepad Mode it says that the game's controller bars replace FlareUI's.

## Fixed
- **Action Bars:** empty slots on FlareUI's bars no longer catch clicks (#298).
- **Collapsible Micro Menu:** folding no longer moves the Game Menu button.
- **Edit Mode:** FlareUI's action bar windows have the **Quick Keybind Mode** button again.
- **Nameplates:** the Live Preview in Name Only Mode no longer shows sample auras. Name Only plates no longer play **Aggro Flash**.
- **Controller:** fewer "Interface action failed" errors and stuck buttons. FlareUI no longer changes Blizzard's quest tracker, chat windows or loot window in a way that blocks the controller.
- **Controller:** the FlareUI button in the Escape menu now works during a fight.
- **Controller:** less stutter when you press LT or RT with a radial menu on a stick.
- **French:** new phrases translated, by Brainc3ll (#299).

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
