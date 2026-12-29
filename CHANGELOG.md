# FlareUI 7.4.10

Your bars can now tell a forest from a swamp, your wizard oil has learned to count, and landing early no longer confuses the flight bar. If anything looks or acts differently, let us know on Discord.

## Heads up
- Restart the game fully after this update. A `/reload` isn't enough.
- **Unit Frames:** if **Power Height** is under 10 and **Power Text** is on, you'll now see a number on that bar.

## New
- **Data Bar and Minimap:** **Biome** shows the biomes you're in, like Forest or Desert.
  - Pick it in any section of the Data Bar or the minimap's Info Bar.
  - Point at it for the full list.

## Changed
- **Resource Bars:** if you ask to land early, **Flight Timer** runs to your next stop.
- **Resource Bars:** the two times on **Flight Timer** now change at the same moment.
- **Nameplates:** the **Execute Range** tip now says that Shadow Word: Death hurts you if the target survives.

## Fixed
- **Unit Frames:** the power number was missing with **Power Height** under 10. It now shows in a smaller size. The pet frame stays as it was.
- **Unit, Party and Raid Frames:** Dead, Ghost and Offline were hidden with **Values on Mouseover** on.
- **Buff Reminders:** items with several uses, like Wizard Oil, showed how many you carry. They now show the uses left.
- **Quality of Life:** **Scrolling Combat Text** could show a combo point as "+1 Energy". When the game hides the type, it now shows just the number.

# FlareUI 7.4.9

Your flight bar now knows every stop on the way, your campfire comes with a seat, and your minimap is no longer afraid of caves. If anything looks or acts differently, let us know on Discord.

## New
- **Resource Bars:** **Flight Timer** shows the stops on your route.
  - The bar has a line at each stop.
  - The next stop and the time to it show under the bar.
  - A few routes don't show their stops yet.
- **Buff Reminders:** click the camp reminder to sit down. If you're mounted, you get off your mount first. Not in combat.
- **Buff Reminders:** all four ranks of Cleric's Elixir are in **Elixirs and More**.

## Changed
- **Buff Reminders:** less work in combat. By LouCryox.

## Fixed
- **Minimap:** the map was blank in caves and cities with **Opacity** below 100. The map itself now stays solid there.
- **Nameplates:** **Execute Range** on Automatic didn't work for Shadow Word: Death.
- **Bags & Looting:** Scrap2's marks were missing or on the wrong items in the combined backpack.
- **Chat:** an error that could repeat hundreds of times.
- **Quality of Life:** **Cast on Key Press** could cause a blocked action message after a login or `/reload` in combat.

# FlareUI 7.4.8

Your flight master finally admits how long the trip takes. Your spec is one right-click away, and your raid can now look at itself in the mirror. If anything looks or acts differently, let us know on Discord.

## Heads up
- Restart the game fully after this update. A `/reload` isn't enough.

## New
- **Resource Bars:** **Flight Timer** (off) has built-in flight times, so it counts down on your first flight. By tylxr59.
  - The flight map shows the time before you go.
  - A **~** marks an estimate.
  - A route without a built-in time is still timed the first time you fly it.
- **Data Bar:** with Dual Spec, right-click **Spec** to switch to your other spec. Not in combat.
- **Raid Frames:** **Mirror Frame** (off), in Edit Mode. It fills each row from right to left. Only with **Orientation** on Rows.
- **Damage Meter:** **Header Buttons** (all on). Pick which buttons the header shows: Ready Check, Countdown, Segments and Settings.
- **Buff Reminders:** mages can right-click the Arcane Intellect reminder and pick Arcane Brilliance under **Spell to Cast**. Players too low for it still get Arcane Intellect.

## Changed
- **Nameplates:** **Execute Range** on Automatic also works for priests who know Shadow Word: Death, below 20% health.
- **Bags & Looting:** **Delete Junk When Full** also makes room for quest items. It still only deletes grey items.
- **Buff Reminders:** a custom reminder for your own spell hides while your spec doesn't have that spell.

## Fixed
- **Tooltips:** the tooltip of the item you wear could flicker to the other side and back.
- **Resource Bars:** **Flight Timer** saved a time that was too short if you asked to land early and then reloaded during the flight.

# FlareUI 7.4.7

Your clams finally open themselves. Your battle shout reminder can take a break until there's a battle, and your buff reminders remember where the middle is, even in a battleground. If anything looks or acts differently, let us know on Discord.

## New
- **Buff Reminders:** **Snooze Until Next Combat**, in a reminder's right-click menu. It stays away until your next fight starts.
- **Resource Bars:** **Show Empty Bar** (off) for the paladin seal bar, in Edit Mode. An empty bar stays on screen while no seal is up.
- **Data Bar:** **Centre the Clock** (on). Turn it off to centre everything in the Centre section together, instead of keeping the clock in the exact middle.

## Changed
- **Bags & Looting:** **Auto Open Containers** tries again after a fight, a cast, or a loot or vendor window got in its way.
- **Data Bar:** the question before you save an equipment set shows the set's name in gold.
- **Languages:** two French wording fixes. By Brainc3ll.

## Fixed
- **Buff Reminders:**
  - With **Growth** set to From the Middle, reminders sat too far right in battlegrounds.
  - **Low Supplies** asked for reagents you don't need with the Legacy talent Reagent Economy.
- **Bags & Looting:** **Auto Open Containers** didn't open clams.
- **Action Bars:** some key names on the stance and pet bars still ended in "...".
- **Data Bar:** the Equipment Set menu stayed open after you picked a set, with the old one still ticked.
- **Tooltips:** another fix for the item you wear covering the tooltip near the edge of the screen, with **Tooltip Scale** above 100%.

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
