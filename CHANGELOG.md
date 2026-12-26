# FlareUI 7.4.6

We gave the whole addon its year-end cleaning and looked under every rug. There was a lot under the rugs. Blizzard's pop-ups now sit where you want them, and the Edit Mode window finally gets out of your way. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Chat:** **Customize Blizzard Toasts** is on by default. If you use FlareUI's chat, the layer change notice and Battle.net pop-ups get a new look and their own box above the chat. Untick it under Chat > Notifications to get Blizzard's back.
- **Edit Mode:** **Reset Settings** now gives a frame the look new players start with. If you've used FlareUI for a while, that can differ from what you had.
- **Bags & Looting:** its vendor and looting options now work with Quality of Life off.
  - If you play with Quality of Life off, five of them were switched off once so nothing starts by itself: Auto Repair, Sell Junk, Skip Loot Confirmations, Auto Type Delete and Delete Junk When Full.
  - **Faster Auto Loot** does start working. Untick it if you don't want it.

## Highlights
- **Chat:** move and restyle Blizzard's pop-ups.
- **Edit Mode:** shrink the HUD Edit Mode window to a small box.
- **Everywhere:** a long list of fixes.

## New
- **Chat:** **Customize Blizzard Toasts** (on), under **Notifications**.
  - One Edit Mode box holds the layer change notice, Battle.net pop-ups and voice chat prompts. They stack instead of covering each other.
  - In Edit Mode, set its **Scale**, **Growth**, **Border**, **Background** and **Minimize Button**.
  - With **Minimize Button** on Off, the layer notice fades after a few seconds and comes back for the last 30.
- **Edit Mode:** a new button on the HUD Edit Mode window shrinks it to a small box you can move. It stays that way until you expand it.
- **Edit Mode:** **Revert Changes** also works for FlareUI's options on the chat, meters, minimap and bags.
- **Setup tour:** it can switch you to the FlareUI Edit Mode layout for you.
- **Buff Reminders:** **Group Size** has a None choice.

## Changed
- **Edit Mode:** the boxes of the party, boss and flag carrier frames go around the portraits too.
- **Nameplates:** with **Crowd Control** off, stuns, roots and fears show with the other debuffs. Before, they didn't show at all.
- **Buff Reminders:** battlegrounds keep the reminders for pets, healthstones, mana gems, ammo, durability, supplies and stances.
- **Radial Menu:** Quest Items leaves out finished quests.
- **Bags:** the filter buttons fit in narrower bags.
- **Settings:** in the colour windows, your own colours come back when you pick Custom again.
- **Settings:** greyed-out options say what they need.
- **Data Bar:** Game Menu and Teleports say why they don't open in a fight.
- **Renamed:** Confirm Set Gear Sales is now **Warn on Set Gear Sales**, and Copy Chat Button is now **Copy Icon in Each Window**. Your settings carry over.
- **Languages:** many labels are shorter so they fit, in German, French, Russian and Hungarian.

## Fixed
- **Tooltips:** with **Tooltip Scale** above 100%, the item you wear could still cover the tooltip near the edge of the screen.
- **Action Bars:**
  - Key names too wide for the small stance and pet buttons shrink to fit instead of showing "...".
  - The stance bar could jump with **Growth** set.
- **Edit Mode:**
  - Raid and boss boxes showed after you had hidden them.
  - **Revert Changes** missed some options, like health and power text, sorting and raid sizes.
  - A new account-wide layout didn't switch FlareUI's frames.
- **Unit Frames:**
  - Names were missing for new players who picked Modern Style.
  - The power text could stay blank after a dead target was raised.
- **Raid Frames:** **Groups per Line** didn't follow a growing raid.
- **Chat:**
  - Chat setup could fail with the edit box's **Position** on **Above**.
  - **Copy Chat** didn't work with the Meter tab open.
- **Meters:** **Whisper Target** could go to the wrong name.
- **Bags & Looting:**
  - **Auto Open Containers** stopped after one slow open.
  - **Unusable Items in Red** didn't update when you levelled up.
- **Minimap:** addon buttons could vanish when you opened the drawer's settings with the drawer off.
- **Map Pins:** pins could show at the last zone's spot when you changed zones in a fight.
- **Quest Tracker:** **Auto Minimize** stopped after you opened the tracker by hand in a dungeon.
- **Buff Reminders:** **Snooze Until Recast** didn't work for elixirs set to Any One of Them.
- **Nameplates:** level colours didn't update when you levelled up.
- **Flight Timer:** it could save a wrong time after you logged out in the air.
- **Settings:**
  - New players and new profiles got nameplate settings marked Custom instead of a preset.
  - **Reset FlareUI** and the section resets now give the real defaults.
  - Search didn't work from What's New.
  - Pop-up questions no longer take Enter while you type in chat.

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
