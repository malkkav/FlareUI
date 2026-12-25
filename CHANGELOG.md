# FlareUI 7.4.5

Your health and rage no longer hide behind your own portrait. Your bags can now point out the gear you were never going to wear, and your raid frames can sit in a different spot for each raid size. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There is a new icon file.

## Highlights
- **Unit Frames:** in FlareUI Style, low health and power are no longer hidden behind the portrait.
- **Raid Frames:** each raid size can have its own position.
- **Bags:** items you can't use can show in red.

## New
- **Raid Frames:** each **Raid Size** can have its own position.
  - In Edit Mode, pick a size under **Raid Size**, then drag the raid frames.
  - Moving them with **All Sizes** picked puts every size back in one spot.
- **Bags:** **Unusable Items in Red** (off), under **Item Icons**.
  - It marks gear, recipes and other items your character can't use, and recipes you already know.
  - With **Junk Coin** on, junk stays grey.
- **Bags:** **Category Filters** has a new button for your equipment sets. It shows once you have saved a set.
- **Chat:** **Copy Chat** (off), under **Header Buttons**, puts a copy button on the chat's header.

## Changed
- **Unit Frames:** in FlareUI Style, health and power now start at the edge of the portrait.
  - 10 rage shows right away, and so does an enemy's last bit of health.
  - This covers the player, target, focus, pet, target of target, target of focus, party, boss and flag carrier frames.
  - Forever and Modern Style stay the same.
- **Chat:** **Copy Chat Button** moved to the **Frame** section of the chat settings.
- **Minimap:** **Drawer Button Scale** now goes down to 50%.
- **Data Bar:** **Weapon Skills** shows Feral Combat while you're in Cat or Bear Form.
- **Buff Reminders:** the sample reminders disappear as soon as you close Edit Mode.
- **Settings:** some dropdowns showed "Off, Right" while they were off. Now they just say "Off".

## Fixed
- **Edit Mode:** a copied layout now keeps the sizes, scales and positions of your FlareUI frames.
- **Meters:** the threat list showed first names only. It now shows full names.
- **Chat:** with the edit box's **Position** on **Above**, the layer change notice, Battle.net pop-ups and voice alerts covered the edit box.
- **Tooltips:** the border could look blurry.
- **Settings:** the text in some dropdowns could slip off centre.
- **Nameplates:** the note about friendly plates in dungeons and raids was cut off on the settings page.

# FlareUI 7.4.4

Quest tracker clicks now do what you want them to, the chat has an off switch, and the Data Bar knows your spec. The fourth loot roll is also back on your screen, where you can lose it fair and square. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Show/Hide Chat:** if you can't find the new key in the game's Keybindings, restart the game fully.

## Highlights
- **Quest Tracker:** pick what each mouse click on a quest does.
- **Chat:** a key to hide and show the whole chat.
- **Data Bar:** a new item for your spec.

## New
- **Quest Tracker:** **Binds**, under Behaviour. The defaults are the same clicks as before:
  - **Left-Click** (Open Quest)
  - **Right-Click** (Quest Menu)
  - **Middle-Click** (Collapse / Expand)
  - **Shift-Click** (Track / Untrack)
  - **Ctrl-Click** (Focus / Unfocus)
  - Each one can also be **Link in Chat**, **Wowhead Link** or **None**.
  - **Shift-Click** can't open a quest. While you're typing in chat, it always links the quest.
- **Chat:** a **Show/Hide Chat** key (not bound), in the game's Keybindings under FlareUI.
  - It hides every chat window, and new messages don't bring them back.
  - The chat shows while you type, then hides again.
- **Data Bar:** a new **Spec** item (off).
  - It shows the talent tree with the most points and its icon.
  - Point at it to see the points in each tree, for both specs if you have dual spec.
  - Click it to open your talents.
- **Data Bar:** **Secondary Professions** also shows Lockpicking and the mage's Comprehension, if you have them.
- **Nameplates:** **Bar Text Only on Target** (off), under Text, shows the numbers and the name on the bar only on your target. Each plate type has its own.

## Changed
- **Data Bar:** it sits behind the rest of the UI, so you can place your buffs or the XP bar on top of it.
- **Buff Reminders:** **Camping and Rest** also reminds you when your 3 Well-Rested stacks are about to run out. **Remind Before It Ends** sets how early.
- **Minimap:** the mail icon moves up into the corner when **Hide Minimap Top Bar** is on.
- **Bags:** **Equipment Set Name** has a dark strip behind it, so it's easier to read on bright icons.
- **Health, Resource and Cast Bars:** the edge glow is fainter, on nameplates too.

## Fixed
- **Loot Rolls:** with Blizzard's roll windows, the fourth roll was above the top of the screen.
- **Nameplates:** the bar could shake inside its border on plates far away.
- **Tooltips:** with **Tooltip Scale** above 100%, the comparison with your worn gear could cover the item's tooltip near the right edge of the screen.
- **Unit Frames:** incoming heals were too bright on the target, focus, boss and flag carrier frames.
- **Edit Mode:** with the party frames on top of the raid frames, you could only select the raid frames.

# FlareUI 7.4.3

This one is for everyone who has sold their tank shield by accident. Equipment sets can now follow your talents, show up on the Data Bar and put up a fight at the vendor. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Restart the game fully after updating.** There are new files.
- **Best Item Macros:** **Food** and **Water** are gone. **Health** and **Mana** now do their job too.
  - Your setting changes by itself: Food becomes Health, and Water becomes Mana.
  - Your Best Food and Best Water macros become Best Health and Best Mana.
  - If you had both, or edited the old one, the old macro stays but no longer updates. You can delete it.

## Highlights
- **Equipment Sets:** switch gear with your talents, see the set you wear, and get a second chance when you sell a piece.
- **Party and Raid Frames:** overheal now fills the full height of the health bar.

## New
- **Equipment Sets:** wear a set when you switch talents. In Quality of Life, under Combat:
  - **Primary Gear Set** (None)
  - **Secondary Gear Set** (None)
  - Each character has its own.
- **Equipment Sets:** two ways to protect set pieces at a vendor. In Bags & Looting, under Bank & Vendor:
  - **Buy Back Set Gear** (off) asks if you want a piece back right after you sell it.
  - **Confirm Set Gear Sales** (off) makes the first right-click a warning. Right-click again within 3 seconds to sell. It works with the mouse, out of combat. Dragging a piece to the vendor still sells it.
- **Data Bar:** a new **Equipment Set** item (off).
  - It shows the set you wear, or a count like "Tank 15/16" when a piece is different.
  - Click to change set.
  - Right-click to save the gear you're wearing to a set.
- **Bags:** **Equipment Set Name** (off), a new choice in **Item Icons**, shows the set's name on its items.
- **Volume:** right-click the volume button on the chat or the Data Bar to pick your sound output device.

## Changed
- **Party and Raid Frames:** overheal has the same colour as incoming heals, with your **Overheal Texture** on top. A shield starts where the overheal ends.
- **Best Item Macros:** one key for eating and healing, one for drinking and mana.
  - **Health** eats out of combat, and uses your healthstone or a healing potion in combat.
  - **Mana** drinks out of combat, and uses your mana gem or a mana potion in combat.
  - Out of combat, they only use stones, gems and potions when you have no food or water.
- **Radial Menus:** with **Activation** on **Hold**, a left-click uses what you point at. Letting go of the key still works, and a right-click still cancels.
- **Data Bar:** the Reputation right-click menu shows your progress with every faction.
- **RestedXP:** the FlareUI theme has its own bronze arrow, which is easier to see.

## Fixed
- **Bags:** the **Category Rows + Sets** view used a game function that can crash the game with some equipment sets.
- **Radial Menus:** spells that only work on you, such as Inner Fire, were offered for party members.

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
