# FlareUI 7.3.15

This update audits radial menus, Buff Reminders, chat and meters against the best addons for each, and adds a few of your ideas. It also includes a cleanup of the whole addon: less work in the background, and a set of small bug fixes. If anything looks or acts differently, let us know on Discord.

## Highlights
- **Radial Menus:** opening a radial while you steer with the right mouse button now stops steering so you can aim. If you still hold the button when the radial closes, steering carries on.
- **Buff Reminders:** Forever's flasks and elixirs now count, including Spirit, Cunning, Phalanx, Sages, Whale, Ferocity and Grizzly elixirs.

## New
- **XP Bar:** **XP Text** gains **Standing**, which shows the faction and your standing on the reputation bar, like "Stormwind (Friendly)".
- **Buff Reminders:** **Class Buffs**, **Weapon Buffs** and **Pets** gain **In Combat**: their reminders show only once a fight starts.

## Changed
- **Nameplates:** plates move into their stack faster.
- **Buff Reminders:** **Only Provider** counts only your own group for Battle Shout. Another warrior elsewhere in the raid no longer hides it.
- **Buff Reminders:** Arcane Intellect isn't counted as missing on someone who has a stronger Intellect elixir.
- **Buff Reminders:** a Firestone or Spellstone no longer counts as a weapon oil.
- **Buff Reminders:** reminders for an item, like Headmaster's Charge, also work in fights and battlegrounds.
- **Radial Menus:** a Hold radial closes only when you release its own key, so it can't swallow your next click.
- **Radial Menus:** self-cast and focus-cast modifiers work on spell and item slices.
- **Radial Menus:** toys you own are no longer greyed out.
- **Quest Tracker:** a long list fades out at the edge where it's cut off.
- **Chat:** every docked temporary window closes with a middle-click on its tab. The whisper menu's Close entry now tells you this.
- **Chat:** the Edit Mode entry is gone from the chat tab menu.
- **Meters:** the hidden-window message's Open Edit Mode button is gone; the message still tells you how to open it.
- **Settings:** the Unit Frames Fonts tab keeps the same sections open when you switch frames.
- **Settings:** the buttons that open Edit Mode from FlareUI are now safe to use, which should stop the "StanceButton blocked" error.
- **Move Any Window:** Shift+right-click on a bag puts the bags back in their stack at once. Ctrl+right-click uses Blizzard's bag size.
- **Bags:** **Combine Empty Slots** also combines the Crafting Bag's free slots.
- **Compatibility:** FlareUI's chat steps aside for EllesmereUI Chat and DaylightUI Chat. The Meters page points to EllesmereUI Damage Meters when it's on.
- **Compatibility:** the tooltip's gathering skill line steps aside for GatherLite and SkillUp Forever.
- **Performance:** less work in the background everywhere, most of all in raids: chat, buff reminders, group frames, nameplates, radials, the minimap and the settings window. Blizzard frames that FlareUI hides or replaces no longer keep updating behind ours.
- **Translations:** French for 7.3.14's new text. By Brainc3ll.

## Fixed
- **Meters:** threat numbers were 100 times too small.
- **Profiles:** **Duplicate** asked to reload twice, briefly ran on default settings, and offered an Edit Mode layout switch after the reload.
- **Auras:** the aura filter list showed only the first 60 auras. It now shows 200.
- **Raid Frames:** no more "Invalid reference frame" error during a new character's opening cinematic.
- **Chat:** the bottom line's g, y and p tails were cut off.
- **Chat:** fixed an error with the chat box's border in some fights.
- **Nameplates:** **Hide Friendly Players in Cities** now works when you hearth into a city.
- **Proc Glow:** Pyroblast lights up only while it's instant (Hot Streak).
- **Loot Rolls:** fixed an error with the roll timer.
- **Map Reveal:** fixed an error on maps with no artwork.
- **Minimap:** the vehicle and durability icons on the round map stay in place while a gathering addon scans.
- **Radial Menus:** turning controller support off in the Gamepad UI no longer leaves radials in controller mode until a reload.

# FlareUI 7.3.14

This update fixes the nameplate problems that 7.3.13 brought in, and goes through Tooltips, Quality of Life, Bags and Looting against the best addons for each. Buff tooltips finally take FlareUI's look and settings, quest automation is smarter, and the world map can show the areas you haven't explored yet. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There are new files.
- **World Map:** **Fade Map While Moving** did nothing, because the game already fades the map while you move. It's now **Stop Fading While Moving**, a choice in the new **World Map** list, and it starts off.
- **Quests:** **Auto Turn-In** no longer hands in quests that take crafting materials, account-bound items or currency. Hand those in yourself.

## Highlights
- **Tooltips:** buff and debuff tooltips have FlareUI's look, and **Visibility** and **At the Cursor** now work on FlareUI's buff icons.
- **World Map:** **Unexplored Areas** shows the parts of a zone you haven't explored, a little darker. By tylxr59.

## New
- **Quality of Life:** **World Map** (None) in Map & Mail holds **Stop Fading While Moving**, **Zone Levels** and **Unexplored Areas**. Zone Levels is the old Zone Levels on the World Map switch.
- **Minimap:** **Drawer Opens** (Automatic) picks the side the addon button drawer opens to: Left, Right or Centre.
- **XP Bar:** **Watch Gained Reputation** (Off) watches the faction you just gained reputation with.
- **Scrolling Combat Text:** each box (Damage Taken, Healing Received, Other Messages) has its own Fading section in Edit Mode.

## Changed
- **Tooltips:** level colours follow the original game's bands.
- **Tooltips:** the **Show Target** line updates while you hover a unit.
- **Tooltips:** an open tooltip closes when a fight starts if its type is set to **Hide in Combat**.
- **Tooltips:** **Tooltip Scale** also sizes the Settings, battle pet, queue status and keybind tooltips.
- **Quests:** **Auto Turn-In** also hands in "speak to" quests, and quests that complete in the field.
- **Quests:** **Auto Accept** waits for a quest's details to load before it decides.
- **Quests:** quest automation leaves NPCs alone when they have a coloured or <...> option, so you don't skip a story choice.
- **Quality of Life:** **Open Flight Map at Once** works once per talk and never in a fight.
- **Quality of Life:** **Repair with Guild Funds** asks the guild first and pays the rest from your gold.
- **Quality of Life:** **Accept Summons** picks up a summon that's still waiting after a /reload.
- **Quality of Life:** **Auto-type Delete** leaves items you can still refund to you, with a line in chat saying why.
- **Quality of Life:** **Hide Error Messages** shows why a vote to remove someone from a dungeon group failed.
- **Quality of Life:** /way also finds a zone from part of its name, and leaves another addon's /way alone.
- **Quality of Life:** **Zone Levels** shows Shen'dralas (35-45), works with the gamepad cursor and costs far less on the map.
- **Fishing:** **Fishing Sounds** turns sound effects on while you fish, then puts your sound settings back.
- **Fishing:** double-click fishing doesn't cast while you loot, ride, move, swim or cast, or right after you gather a herb or open a chest.
- **Bags:** **Auto Open Containers** works next to other bag addons.
- **Loot Feed:** **Minimum Quality** also works on items the game hasn't loaded yet.
- **Compatibility:** FlareUI steps aside for DaylightUI's bags, for XLoot's and EnhanceQoL's loot window, and for the loot roll lists of XLoot, EnhanceQoL and EllesmereUI.
- **Compatibility:** **Unexplored Areas** and **Stop Fading While Moving** step aside for Leatrix Maps.
- **Performance:** options that are off no longer do any work, and Scrolling Combat Text, Character Enchants, Unexplored Areas and the bags do less.

## Fixed
- **Nameplates:** Blizzard's nameplates no longer show instead of FlareUI's on some units.
- **Nameplates:** other addons' marks on nameplates, like kill counters, show again.
- **Tooltips:** **Name Colour = Class** works in instances.
- **Tooltips:** a world tooltip no longer disappears while an enemy is still under your mouse.
- **Tooltips:** the health bar keeps its colour in instances.
- **Tooltips:** comparison tooltips keep FlareUI's colours.
- **Tooltips:** objects no longer show two health bars.
- **Tooltips:** level lines are coloured in every language.
- **Hide Clutter:** **Contextual Tips** also hides help tips that open after you log in.
- **Hide Clutter:** **Error Messages** stays on after `/uierrorson`.
- **Resource Bars:** an "attempt to compare local 'alpha'" error no longer fills your log after 7.3.13.
- **Buff Reminders:** a warlock's Firestone or Spellstone is found by its icon too.
- **Buff Reminders:** **In Instances** includes battlegrounds and arenas.
- **Minimap:** buttons an addon hides itself stay out of the drawer.
- **Move Any Window:** stays fully off in Gamepad Mode.
- **Translations:** French updated for 7.3.13. By Brainc3ll.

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
