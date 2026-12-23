# FlareUI 7.4.2

Healers get a fixed place for their most important spells, vendors refill your bags, and dungeons finally have maps. Profiles now bring their Edit Mode layout along, and a wrong click on Reset no longer costs you your setup. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There are new files.
- **Profiles:** switching profiles can now switch your Edit Mode layout too, in the same reload. Choose **Keep My Layout** to stay on yours.
- **Meters:** with **Visibility** on **Never**, the meter is now fully hidden, even if **Faded Opacity** is above 0.

## Highlights
- **Party and Raid Frames:** **Heal Spots** (off) keep your own spells in fixed corners of each health bar.
- **Dungeon Maps:** open the world map inside a dungeon or raid to see its map.
- **Profiles:** FlareUI keeps a safety copy before you delete, reset or import into a profile.

## New
- **Party and Raid Frames:** **Heal Spots** (off) are in Edit Mode, in their own section.
  - Pick a spell for each corner, and set the **Spot Size** (14).
  - For priests, druids, paladins, shamans and mages.
  - They work in combat. A spell on a spot leaves the buffs row.
  - Party frames in Forever Style have two: **Left Spot** and **Right Spot**.
- **Dungeon Maps:** part of Quality of Life, with no option to set.
  - Use the menu or the mouse wheel to change floors.
  - Right-click to go back to the world map.
  - Your position isn't shown: the game doesn't share it inside dungeons.
  - Zul'Gurub and the dungeons new in Forever have no map yet: the game has no drawing that fits them.
- **World Map:** three new choices, all off:
  - **Dungeon Entrances**
  - **Flight Masters**
  - **Boats and Zeppelins**
- **Restock at Vendors** (None): buys back your **Reagents**, **Ammo** and **Water** when you open a vendor.
  - It's in Bags & Looting, under Bank & Vendor.
  - Set how many stacks to keep: Reagents (1), Ammo (5), Water (2).
  - It never spends more than half of your gold in one visit.
  - Hold Shift as you open the vendor to skip it.
- **Best Item Macros** (None): macros that always use the best item in your bags. Pick from **Food**, **Water**, **Health**, **Mana** and **Bandage** in Quality of Life.
- **Quest Tracker:** a coin marks the quest reward that sells for the most.
- **Quest Tracker:** two new ways to answer NPCs from the keyboard, outside combat:
  - **Space in NPC Dialogs** (off) accepts, continues or hands in a quest.
  - **Number Keys in NPC Dialogs** (off) pick a reply, quest or reward.
- **Buff Reminders:** a key for **Cast Next Missing Buff**. Set it in Options > Keybindings > FlareUI.
- **Buff Reminders:** two new **Upkeep** choices, both off:
  - **New Trainer Spells**
  - **Unspent Talent Points**
- **Volume:** right-click the volume button on the chat or the Data Bar for Master, Music, Effects, Ambience and Dialogue sliders.
- **Data Bar:** right-click Reputation to pick the faction you track.
- **Profiles:** **Safety Copies** on the Profiles page.
  - A copy is kept before a delete, a reset or an import into the profile in use.
  - **Restore a Profile** brings one back as a separate profile.
  - The newest 5 copies are kept.
- **Profiles:** the Profiles page shows which Edit Mode layout goes with your profile, and helps you switch to it.

## Changed
- **Profiles:** a new or copied profile gets its own Edit Mode layout, a copy of the one you're on. When Edit Mode is full, it shares yours.
- **Profiles:** a shared profile brings its Edit Mode layout. Older profile strings still work.
- **Data Bar:** the **Width** slider moves in steps of 1.
- **Data Bar:** with **Hide Minimap Top Bar** on, the tracking button takes the calendar's corner. The addon drawer's button sits below it.
- **Settings:** Data Bar now sits below Tooltips in the menu.

## Fixed
- **Nameplates:**
  - Name Only plates could vanish in a fight with Smooth Animated Bars on.
  - An NPC you could interact with grew when you had no target.
  - Targeting yourself, or someone too far away to have a plate, didn't count as having a target for the size and opacity of other plates.
  - A dead mob's plate could come back.
  - Buffs or debuffs could be missing on some plates.
- **Unit Frames:**
  - **Range Check** did nothing until a reload after you turned it on.
  - Portrait icons from other addons covered the level and PvP icons.
- **Party Frames:** weapon enchant icons didn't move with your buffs when your cast bar showed.
- **Action Bars:**
  - A bar turned on while another page was active could show the wrong spells.
  - A form learned while playing didn't change the bar's page until a loading screen.
  - The empty Pet Bar's border was out of place in Edit Mode.
- **Buff Reminders:** Low Supplies watched the wrong candles for some priests.
- **Chat:**
  - The chat could stay faded, or stay lit, with a popped-out window open.
  - **Better NPC Names** did nothing with Blizzard's timestamps on.
  - Unmuting could jump to full volume.
- **Quest Tracker:**
  - Failed quests, progress bars and the focused quest's next step could show old text.
  - Clicking a focused quest again in a fight didn't clear the focus.
- **Visibility:** some conditions, like your target dying, reacted late.
- **Profiles:**
  - Importing dropped the XP Bar's separators and older **Click-Through** settings.
  - Renaming an Edit Mode layout lost the frame sizes and Scales saved for it.

# FlareUI 7.4.1

The Data Bar is one day old and already learning new tricks: your cooking skill, your weapon skills and every teleport you know. Your cooldown icons can finally grow up, too. If anything looks or acts differently, let us know on Discord.

## Highlights
- **Data Bar:** right-click the Hearthstone for your class teleports and portals.
- **Nameplates:** **Click-Through** now lets you pick plate types. You can click through friendly names and still click your enemies.

## New
- **Data Bar:** right-click the Hearthstone to open a list of the teleports you've learned. It only opens outside combat.
  - Shaman: Astral Recall
  - Druid: Teleport: Moonglade
  - Mage: a Teleports and a Portals sub-menu
- **Data Bar:** two new items:
  - **Secondary Professions** (off): Cooking, Fishing and First Aid.
  - **Weapon Skills** (off): the skill of each weapon you have equipped. Point at one to see them all.
- **Cooldowns:** **Growth** for Essential and Utility Cooldowns can now be **Up** or **Down** when the icons are vertical, and **Left** or **Right** when they're horizontal.

## Changed
- **Nameplates:** **Click-Through** (None) is now a list of plate types. If you had it on, every type is ticked.
- **Data Bar and Minimap:** the Friends and Guild tooltips show each player's level. Friends also get their class colour.
- **Data Bar:** the centre moves aside when it would overlap the left or right side.
- **Buff Reminders:** warlocks with Demonic Sacrifice but no Demonic Pact see the Demonic Sacrifice icon when they have no demon and no buff. Clicking it summons a demon.

## Fixed
- **Action Bars:** the Stance Bar, Pet Bar, Possess Bar and Totem Bar checkboxes in Edit Mode did nothing. An unticked bar now only shows in Edit Mode if it would show in play.
- **Action Bars:** buttons on those bars had a double border in Edit Mode.
- **Buff Reminders:** Elixir of the Owl was missing from the elixirs.
- **Nameplates:** quest marks that come from Questie stayed on after the quest was complete.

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
