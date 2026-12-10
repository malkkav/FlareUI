# FlareUI 7.3.6

Combat text you can move, every phrase translated in all 12 languages, and fixes for freezes and lag from your reports.

## Heads up
- **Restart the game fully after updating.** There is a new file.
- **Auto Accept Quests** and **Auto Turn-In Quests** moved to **Quest Tracker > Behaviour > Quests**. Your settings carry over, but they now need FlareUI's Quest Tracker on. With the tracker off, they stop.

## New
- **Quality of Life > Gameplay:** **Scrolling Combat Text** (off). Splits Blizzard's combat text about you into three boxes you can move in Edit Mode:
  - **Damage Taken**
  - **Healing Received**
  - **Other Messages**
- **Scrolling Combat Text:** each box has its own options in Edit Mode:
  - **Alignment** (Centre) and **Font Size** (20)
  - **Line Gap** (0) and **Max Lines** (9)
  - **Direction** (Up)
  - **Line Time** (1.9 seconds) and **Fade Time** (0.6 seconds)
  - **Drifting Lines** (off)
- **Quality of Life > Fonts:** a font for **Scrolling Combat Text** (Default, Blizzard's font).
- **Unit frames:** **Mirror Portrait** (on) in Edit Mode, for frames with the portrait on the right. Turn it off to see the portrait the way the game draws it.
- **Bags & Looting > Fonts:** **Loot Window** has its own font. It starts as a copy of your Loot Rolls font.

## Changed
- **Action Bars:** in Status Colours, Disabled is now called **Range Check Off**. Out of range, only the keybind turns red. Icons still turn blue without enough mana and grey when you can't use the spell.
- **Unit frames and nameplates:** unfriendly units are now orange, as in Blizzard's UI. Hostile units stay red.
- **Quality of Life > Gameplay:** new order: Convenience, Map & Mail, Combat. **Skip Gossip** and **Train All Skills** are now in Convenience.
- **Translations:** every phrase is now translated in all 12 languages. French by Brainc3ll (#305).

## Fixed
- **Party and raid frames:** the game no longer freezes at the first pull after a reload (#302).
- **Action Bars:** no more lag when you sweep the mouse over a crowd with mouseover macros on your bars.
- **Nameplates:** quest marks no longer go missing on enemies that only drop a quest item.
- **Chat:** your tab order stays the same after you log in again.
- **Setup tour:** it now names the right Nameplates heading, **Plate Types**.
- **German and Korean:** corrected a few wrong option names.

# FlareUI 7.3.5

Dispel colours on the health bar, a totem bar you can turn, chat sounds for guild and raid leader, and fixes from your reports.

## Heads up
- **Restart the game fully after updating.** The set item lock in your bags is a new picture.
- **Status Colours > Disabled:** works as it did before 7.3.4. Icons turn blue without enough mana, grey when you can't use the spell and red out of range.
- **Dispel Highlight:** new, stronger colours, on the border too:
  - Magic: blue
  - Curse: purple
  - Disease: brown
  - Poison: bright green

## New
- **Unit, party and raid frames:** **Dispel Highlight** can now colour the **Health Bar**, the **Border** or both. Your current setting carries over.
- **Totem bar:** two new options in Edit Mode:
  - **Orientation** (Horizontal)
  - **Growth** (Right): Right or Left, or Down or Up when the bar is vertical
- **Chat:** Whisper Sound is now **Chat Sounds**, with a sound for each. Your whisper sound carries over.
  - **Whispers** (Whisper)
  - **Guild** (Off)
  - **Raid Leader** (Off)

## Changed
- **Cast bar:** FlareUI's player cast bar always shows above the action bars.
- **Bags:** the lock on equipment set items is now white with a black outline.

## Fixed
- **Loot Rolls:** a roll you could still answer no longer disappears when another item's roll ends.
- **Loot Rolls:** the buttons no longer stay up when a WeakAura rolls for you the moment the roll starts.
- **Buffs:** weapon enchant icons show again with **Growth** on **Centre**, in fights too.
- **Buff Reminders:** your own Total RP 3 card no longer pops up when you move the mouse off a reminder.
- **Party and raid frames:** **Weakened Soul** no longer lands in the buff row when buffs and debuffs share a place.
- **Resource Bars:** the off-hand bar no longer shows "Waiting" when you have no off-hand weapon.
- **Chat:** **Close Whisper Window** no longer gives an error when the game hides the other player's name. Middle-click the tab to close those windows (#304).
- **Sounds:** **Pull Warning Sound** and the Buff Reminders **Sound** now play when set to Whisper, even if your whisper sound is different or off.
- **Hungarian:** new phrases translated, by Xentinus (#303).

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
