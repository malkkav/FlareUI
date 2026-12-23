# FlareUI 7.4

Meet the Data Bar: your micro menu, clock, professions, gold and hearthstone on one thin strip. Healers can now see how much of a heal goes to waste. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There are new files.

## Highlights
- **Data Bar:** a new module, off by default. Turn it on in the settings, under **Data Bar**.
- **Party and Raid Frames:** **Show Overheal** (off) shows the part of incoming heals that goes to waste.

## New
- **Data Bar:** a thin bar with a left, centre and right section. You pick what each one shows:
  - Micro Menu, Zone, Clock, Professions and Hearthstone
  - Gold, Bags, Durability, Ammo and Soul Shards
  - Experience, Reputation, Friends and Guild
  - FPS, Latency, Coords and Volume
- **Data Bar:** most items can be clicked. Clock opens the calendar, Zone the map, and Hearthstone takes you home.
- **Data Bar:** point at an item for more:
  - Gold: this session, today and your characters on this realm
  - Durability: each item and the repair cost
  - Clock: your saved raids and dungeons
- **Data Bar:** its options:
  - **Reorder Items** lets you drag the items along the bar.
  - **Show Progress Bars** (on) adds a thin line under Professions, Experience and Reputation.
  - **Hide Minimap Top Bar** (off) takes the zone and clock off the square minimap. It needs both on the Data Bar.
  - **Border**, **Background Opacity** and fonts are in the settings.
  - **Full Width** (on), **Width**, **Height** and fading are in Edit Mode.
- **Party and Raid Frames:** **Show Overheal** is in Edit Mode, under Look. Main tanks follow the raid's switch.
  - **Overheal Texture** (FlareUI Striped) changes its look.

## Changed
- **Translations:** all text is translated again in every language.

## Fixed
- **Quest Tracker:** the last quest could be almost invisible when the list was slightly taller than **Max Height**.
- **Chat:** the volume button's tooltip could be 1% too low.

# FlareUI 7.3.16

This one is mostly your bug reports: missing minimap icons, a loot roll that never showed up and a Pyroblast glow that never glowed. You also get to choose how many buffs and debuffs your raid frames show. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There are new files.

## Highlights
- **Raid Frames:** **Max Buffs** and **Max Debuffs** set how many show on each raid frame, from 1 to 10. Your frames stay as they are until you change them.
- **RestedXP Guides:** a FlareUI theme with a dark background and bronze borders. Pick it in RestedXP's own options: **Choose Theme** > **FlareUI by Malkkav**.

## New
- **Raid Frames:** **Max Buffs** and **Max Debuffs** are in Edit Mode, under Auras.
  - Set them for all raid sizes or for each one.
  - Main tanks follow the raid's numbers until you give them their own.
- **Minimap:** right-click Friends or Guild on the Info Bar to whisper or invite someone who's online.
- **Flight Timer:** a route you haven't flown yet uses the time of the flight back, if you've flown that one. It shows as a guess, like "~1:23".

## Changed
- **Buff Reminders:** in battlegrounds, dungeons and raids, reminders for group buffs, food, flasks and elixirs now show between fights. They only check you, and you can't click them there.
- **Nameplates:** with Questie on and its nameplate icons off, **Quest Marks** also marks enemies that only Questie knows you need.
- **Minimap:** a long zone name shrinks to fit its bar.
- **Bags:** **Combine Empty Slots** hides the keyring's empty slots. The Crafting Bag's free slot now sits at the same end as the backpack's.
- **Translations:** French for 7.3.15's new text. By Brainc3ll.

## Fixed
- **Minimap:** the player arrow and other icons disappeared when the minimap's **Opacity** was under 100.
- **Loot Rolls:** when several items dropped at once, one roll could be missing its card. The card now comes back by itself.
- **Faster Auto Loot:** full bags showed the same error several times. You now get one error, and money is still looted. By tylxr59.
- **Proc Glow:** Pyroblast didn't light up with a full Hot Streak.
- **Nameplates:** with no target, the action target's nameplate was bigger than the size you set.
- **Action Bars:** copying a profile or switching Edit Mode layouts could move your bars and hide Action Bar 5.
- **Chat:** a language picked in the chat menu, like Darnassian, now works in every chat window.
- **/way:** French map names work with a straight apostrophe. By GregDuhamel.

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
