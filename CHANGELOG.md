# FlareUI 7.3.9

Less lag and lighter reloads, gathering skills on herb and vein tooltips, and a pile of fixes from your reports.

## New
- **Tooltips:** herbs and mining veins show the skill they need. If you have the profession, your own skill shows below it, coloured by how hard the node is for you.
- **Quest Tracker > Behaviour > Quests:** **Quest Complete Sound** (Off). Plays once when a quest is ready to turn in.
- **Action Bars > Button Text:** **Clean Keybinds** (on). Turn it off to keep the game's key names, or another keybind addon's.
- **Scrolling Combat Text:** **Only First Names** (off) in the Healing Received box's Edit Mode options. Shows only a healer's first name.
- **XP Bar > Content:** **Rested XP Style** (Original Fill). **Stripes + Highlight** draws the rested bonus in stripes, with a bright line at your current XP. By AreChen (#307).
- **Chat:** arrows show at the ends of the tab bar when a tab out of view has new messages. Click one to scroll to that tab.
- **/fui perf:** times FlareUI's own work in the game, so you can send us the numbers when you report lag.

## Changed
- **Chat:** repair and junk sale lines show gold with coin icons.
- **Edit Mode:** FlareUI's frame names are translated. By AreChen (#306).
- **Buff Reminders:** Low Supplies asks for Wild Berries for Gift of the Wild rank 1, and Wild Thornroot only for rank 2. By z0n (#309).
- **XP Bar:** the separator lines stay sharp at every UI scale. By z0n (#310).

## Fixed
- **Performance:**
  - **Action Bars:** much less lag from mouseover macros when you sweep the mouse over a crowd.
  - **Raid frames:** no more freeze or leftover health bars when you leave a battleground or a loading screen.
  - **Nameplates:** less stutter when a fight starts.
  - **Login and /reload:** much less work for FlareUI as you log in or reload.
- **Chat:**
  - Closing the chat box no longer causes an error.
  - Battle.net whispers now play the whisper sound when **Chat Sounds** is set to **Whisper**.
  - Item link tooltips no longer flicker with PandaQuest.
- **Unit frames:**
  - **Highlight Purgeable Buffs** now only shows for characters who can remove an enemy's buffs (Purge, Dispel Magic, Tranquilizing Shot, a Felhunter's Devour Magic).
  - **Dispel Highlight** no longer lights up the target or focus frame for an enemy.
- **Action Bars:** **Flash When Ready** no longer flashes after several global cooldowns in a row.
- **Loot Roll Window:** items no longer go missing when a boss drops a lot of loot at once (#311).
- **Loot Window and Loot Rolls:** their titles follow **Damage Meter > Fonts > Header** right away, with no /reload.
- **Tooltips:** **Simplified Item Stats** no longer changes the hidden tooltips other addons read, so Pawn scores items correctly again (#308).
- **Quest Tracker:** clicking a quest no longer reorders the list or hides quests with **Current Zone Only** on.
- **Nameplates:** Blizzard's health bars no longer show faintly behind **Name Only** plates after a battleground.
- **Minimap:** buttons from addons that place themselves at login, like LFGForever's, follow the square minimap.

# FlareUI 7.3.8

A new Casting choice for Visibility, and two action bar fixes from your reports.

## New
- **Visibility:** a new choice, **Casting**, on every Visibility list except the chat's. Tick it to show a frame while you cast or channel a spell.

## Fixed
- **Action Bars:** much less lag from mouseover macros when you move the mouse over a crowd. 7.3.7 fixed only part of it.
- **Action Bars:** **Cooldown Flash** on **Any Length** no longer flashes an item at the end of every global cooldown, as it did in bear form.

# FlareUI 7.3.7

Party pets move closer to their owners, and two fixes from your reports.

## Changed
- **Party frames:** pets and party targets set to **Below the Frame** now sit right under their owner.
  - When that member's cast bar shows below the frame, they move down to make room, in fights too.
  - A click on that cast bar now targets the pet or party target in that spot.

## Fixed
- **Buff Reminders:** with **In Combat** on, a weapon or pet reminder no longer comes back in later fights once you've put the buff on or have your pet back.
- **Action Bars:** less lag when you move the mouse over a crowd with mouseover macros on your bars.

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
