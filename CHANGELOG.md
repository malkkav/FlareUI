# FlareUI 7.3.11

This update is mostly under the hood. We went through the action bars, nameplates, unit frames, resource bars and Cooldown Manager piece by piece, measured what each one costs, and cut whatever wasn't needed. Loading and /reload are much faster, and FlareUI uses far less of your PC's time in fights and big pulls. Along the way we fixed several bugs that only showed up under heavy load. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Scrolling Combat Text:** **Only First Names** (Healing Received) is gone. The game hides who healed you from addons, so the option never had a name to shorten and did nothing.
- **Nameplates:** **Targeted Scale** now uses the game's own target zoom. Sizes stay the same, but moving from one target to another is smoother.

## Highlights
- **Faster loading:** the freeze when you log in or /reload is much shorter. Raid frames, boss frames and nameplates now set themselves up a little at a time in the seconds after the loading screen.
- **Smoother fights:** action bars, nameplates, unit frames and resource bars do far less work in combat.

## New
- **Action Bars:** stance bar **Growth** (Centre) in Edit Mode: Centre, Right/Down or Left/Up.
- **Action Bars:** SpellCoda's numbers show on FlareUI's own bars.
- **Cooldown Manager:** **Cooldown Flash** (Off) flashes an Essential or Utility icon when its cooldown ends. Pick which cooldowns flash: any length, or 10 s, 30 s, 1 min or 2 min and longer.
- **Damage Meter:** the separate Threat Meter has its own **Fade Delay** (0 s).
- **Loot Rolls:** **Growth** (Down) in Edit Mode. It's the same setting as Bags & Looting > Loot Roll Window.

## Changed
- **Buff Reminders:** Divine Spirit now reminds you for every group member, including warriors and rogues.
- **Tooltips:** herb and mining tooltips no longer show "Your skill" once you're at 300.
- **Action Bars:** less work when you change page, form or stance, and on cooldown, range and usable changes.
- **Nameplates:** new plates no longer stutter when a big pull comes into view. A plate switching between Name Only and the whole plate updates in place.
- **Unit Frames, Party and Raid:** health, power and icons are redrawn at most once a frame in fights.
- **Resource Bars:** swing timers and the GCD and Five-Second Rule sparks now run on the game's own timer.

## Fixed
- **Action Bars:** the mouseover-macro lag fix from 7.3.8 was switched off by mistake in 7.3.10. It works again.
- **Action Bars:** a stance or form change in a fight no longer causes a stutter when the fight ends.
- **Action Bars:** with **Clean Keybinds** off, a keybind addon's text now shows on FlareUI's own bars.
- **Edit Mode:** turning on **Bar Frame Art** for action bar 2 no longer causes an error.
- **Meters:** the class icon always matches the bar's height.
- **Minimap:** OpenMap - MiniMap works again when FlareUI's Minimap is off or round.
- **Minimap:** clicking the square minimap in a dungeon or raid no longer causes an error.
- **Minimap:** with **Addon Buttons Only on Mouseover**, a button that its addon shows again stays faded.
- **Nameplates:** faint Blizzard bars no longer show under names after PvP.
- **Raid Frames:** Group Order "Group, Tanks First" no longer causes an error.
- **Tooltips:** buff tooltips use FlareUI's colours and scale.
- **Tooltips:** herb and mining nodes show their required skill in every language.
- **Translations:** French updated for 7.3.10. By Brainc3ll.

# FlareUI 7.3.10

Smoother mouseover macros over a crowd, chat that keeps working in raids, and two more addon buttons that line up on the square minimap.

## Fixed
- **Performance:**
  - **Action Bars:** less lag again from mouseover macros when you sweep the mouse over a crowd.
- **Chat:** sending a message in a raid no longer causes an error that could stop chat from sending until a /reload.
- **Minimap:** Whisper Messenger's and Wardrobe Forever's buttons now line up with your other buttons on the square minimap, and keep their spots after a /reload.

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
