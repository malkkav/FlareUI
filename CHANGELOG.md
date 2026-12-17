# FlareUI 7.3.13

This update fixes the party frame error that 7.3.12 brought in, and goes through the action bars and nameplates once more against the leanest addons out there. Big pulls and crowds should feel smoother. It also adds a right-click menu on the health bar, quest levels in NPC dialogs, and sizes saved per Edit Mode layout. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Quests:** the quest level on the quest offer page is now a switch, **Quest Levels in Quest Window**, and it starts off. Turn it on in Quest Tracker > Quests to get it back.
- **Nameplates:** pulsing glows (important casts, Flash When Targeted, threat) no longer pulse in step with each other.

## Highlights
- **Smoother fights:** action bars and nameplates do much less work, above all when a big pull comes into view.
- **Edit Mode:** Width and Height are saved per Edit Mode layout, as Blizzard does for its own frames.

## New
- **Resource Bars:** right-click the health bar to open your menu, as on the player frame. Left-click targets you.
- **Quests:** **Quest Levels in NPC Dialogs** (Off) shows each quest's level before its name in an NPC's quest list.
- **Quests:** **Quest Levels in Quest Window** (Off) shows the quest's level on the quest offer page.

## Changed
- **Edit Mode:** Width, Height and Cast Bar Height are saved per Edit Mode layout for unit frames, cast bars, Resource Bars, party, raid, main tank, boss and flag carrier frames. Raid frames keep them per Raid Size too. Your sizes stay as they are until you resize a frame in a layout.
- **Action Bars:** bars you can't see no longer update, and a bar set to **Never** in Visibility is really hidden. It catches up as soon as it shows again.
- **Action Bars:** cooldowns update at most ten times a second. Casting a spell still starts the cooldown swipe at once.
- **Action Bars:** after a fight, only what changed during it is updated, so there's no hitch as the fight ends.
- **Action Bars:** cooldowns, charges and loss of control are only checked on buttons that can have them, and not at all while nothing is cooling down.
- **Action Bars:** mounting, loading screens, pet bar range and the totem bar take much less work.
- **Nameplates:** plates build their aura icons before a fight starts, so a big pull no longer stutters.
- **Nameplates:** plates take less work to draw and to keep apart in a crowd.
- **Nameplates:** switching between Name Only and the whole plate, as at the start of a group fight, updates the plate in place.
- **Nameplates:** threat colours, aura rows, range and mouseover checks do less work in big pulls.
- **Auras:** aura timers update ten times a second.

## Fixed
- **Party Frames:** your weapon enchants on your own party tile no longer cause an "Anchoring disallowed" error.
- **Party Frames:** someone joining your group during a fight no longer causes a "blocked action" error. By GregDuhamel.
- **Buff Reminders:** a warlock's Firestone or Spellstone no longer counts as a weapon oil, so the oil reminder stays until you apply one.
- **Settings:** the Chat Sounds lists scroll when sound pack addons make them long.
- **Translations:** French updated for 7.3.12. By Brainc3ll.

# FlareUI 7.3.12

This update fixes two problems that 7.3.11 brought in: raid frames could fail to load in big raids, and the action bars caused an error in vehicles. It also brings a few small additions: your weapon enchants on your own party tile, sounds from sound pack addons, and quest levels on the quest offer page.

## Highlights
- **Raid Frames:** in big raids such as Alterac Valley, FlareUI's raid frames load properly again.
- **Nameplates:** much better FPS in crowds with **Stacking Nameplates**.

## New
- **Party Frames:** your own weapon enchants (shaman imbues, poisons, oils, stones) show at the start of the buffs row on your own party tile.
- **Sounds:** sounds from sound pack addons (LibSharedMedia) show under a line in every sound list: Chat Sounds, Pull Warning Sound, Quest Complete Sound and the Buff Reminders sound.
- **Quests:** the quest offer page shows the quest's level before its title, like "[11] Wanted: Hogger".
- **Buff Reminders:** **Low Supplies Below** (Automatic) in Consumables & Upkeep sets one count for every reagent. Automatic keeps each reagent's usual amount, like 3 Soul Shards or 10 Arcane Powder.
- **Nameplates:** **Quest Marks** has Left and Right, to choose the side the quest mark shows on.

## Changed
- **Tooltips:** the guild line shows as `<Guild>` in guild chat green. With **Show Guild Ranks** on, the rank follows in grey.
- **Buff Reminders:** the mage armor reminder casts the armor you used last: Mage, Ice or Frost Armor.
- **Minimap:** less work when addons load, when you press Shift or Ctrl, and for the clock and Info Bar.
- **Quest Tracker:** less work when you change zone, when the quest log updates with nothing new, and while the tracker is hidden. Distance sorting pauses during fights.
- **Quest Tracker:** clicking a recipe from a profession you haven't learned opens its preview.

## Fixed
- **Raid Frames:** in big raids, tiles no longer cause "Font not set" errors. Blizzard's raid frames no longer stay up instead of FlareUI's.
- **Action Bars:** with FlareUI's own bars on, the "blocked action" error in vehicles is gone.
- **Action Bars:** when the bar changes page while you hold a key, releasing the key now goes to the same button you pressed.
- **Buff Reminders:** a warlock's Firestone or Spellstone reminder no longer mistakes an oil or sharpening stone for the stone. Its menu lists stones only.
- **Loot Rolls:** ConsolePort's cursor can reach FlareUI's loot roll window.
- **Minimap:** the day/night icon no longer fights another addon that moves the map.
- **Quest Tracker:** after the list redraws, clicking the quest under your mouse works as normal again.
- **Quest Tracker:** in a fight, a quest's title stays next to its item button when the list moves.
- **Translations:** French updated for 7.3.11. By Brainc3ll.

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
