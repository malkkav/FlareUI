# FlareUI 7.4.11

You can now tell your frames exactly where to stand, your crafts are counted from the first one, and party members in another zone keep their buffs to themselves. If anything looks or acts differently, let us know on Discord.

## Heads up
- **Party and Raid Frames:** with **Only My Buffs** (on) or **Filter Buffs** on, a member's buffs now hide while they are out of sight. To see them all, turn both off.

## New
- **Edit Mode:** every FlareUI frame's window has **X** and **Y** boxes, so you can type its exact position.
  - 0 and 0 is the middle of the screen.
  - Press Enter to move the frame. Tab also jumps to the other box.
  - Not for Blizzard's own frames.

## Changed
- **Quest Tracker:** no quest links in chat where the game blocks addons from it, like battlegrounds. A short red message tells you why.
- **Quality of Life:** in **Scrolling Combat Text**, a power gain with no name is now white. The blue looked like mana.
- **Minimap:** **Biome** has more room on both sides in the Info Bar.

## Fixed
- **Party and Raid Frames:** members out of sight showed all their buffs, even with a filter on.
- **Unit Frames:** **Show Craft Batch** could miss the count on the first craft, like (0/5).
- **Quality of Life:** **Scrolling Combat Text** could show "+0" when you gained no power.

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
