# FlareUI 7.2.1

A batch of your ideas and fixes: a third threat colour for healers and damage dealers, nameplates that follow Blizzard's action targeting, a minimap you can resize without shrinking its border, and more.

Please tell us on Discord whether these are fixed for you:
- Show Enemy Plates switching itself off from In Combat.
- A meter row with Blizzard's flat bar after someone joins the group.
- Weapon reminders missing on one hand, or in battlegrounds.
- Kerzo Classic Quest Log not opening from the tracker.

## Heads up
Some things change even if you change nothing:
- **Nameplates, Show Enemy Plates / Show Friendly Plates, In Combat:** now only changes when you change it in FlareUI. Plates turned on or off outside a fight, with Blizzard's keys or settings, stay that way until your next fight ends. Before, that quietly switched In Combat off.
- **Nameplates, Crowd Control & Defensives:** their timers and stacks have their own font now, starting at FlareUI's default. Before, they used the unit frames' aura font.

## New
- **Nameplates, Safe Colour** (off), in **Threat Effects** on the Extras tab, for each plate type:
  - As a damage dealer or healer, a mob fighting someone else turns green.
  - Its colour is **On Someone Else** in the nameplate colours.
  - Needs **Colour by Threat** on.
- **Nameplates, Action Target:** the plate Blizzard's action targeting has picked gets a lighter version of your target's border, as on Blizzard's plates.
  - Targeting tab, Scale & Opacity: **State** gets **Action Target**, with its own **Scale** and **Opacity** (both Off).
- **Nameplates, Crowd Control & Defensives** font, on the Fonts tab.
- **Minimap, Map Size** (100%), in the minimap's Edit Mode window under Scale:
  - The map gets bigger or smaller while its border and text keep their size.
  - Square styles only. Kept per Edit Mode layout, like Scale.
- **Damage Meter, Auto Reset:** new choice **Each Fight**. A new fight clears the meter.
- **Cooldowns, Growth** (Edit Mode, Essential and Utility): new choice **From the Middle, Rows Up**. The next row goes above the first. On a vertical layout it's **From the Middle, Columns Left**.
- **XP Bar:** snaps in Edit Mode, with Snap to Elements on, onto or under the bottom action bars and to the top and bottom of the screen.
- **World map, Zone Levels on the World Map:** a zone's own map shows its level range at the top.
- **Tooltips:** the MultiLanguage addon's translation tooltip takes FlareUI's look.

## Changed
- **Nameplates, Faction Icon** (Extras tab) is now a choice: **Off**, **All Players** or **Only Flagged for PvP**. Your setting carries over.

## Fixed
- **Nameplates:** Show Enemy Plates could switch itself from In Combat to Always or Off.
- **Damage Meter:** a player joining the group could get Blizzard's flat bar instead of your **Bar Texture**.
- **Buff Reminders:** weapon reminders (poisons, imbues, stones) didn't show in battlegrounds.
- **Buff Reminders:** when both weapon buffs wore off, often only one hand reminded you.
- **Quest Tracker:** with Kerzo Classic Quest Log, some quests opened Blizzard's details window instead of Kerzo's log.
- **Minimap, drawer:** an addon you left out of the drawer showed a second icon inside it.
- **Minimap, drawer:** a button faded at the map's edge left an empty cell in the drawer.
- **Minimap, Addons in the Drawer:** some addons were listed twice.
- **Wider Vendor Window:** the vendor window updating in a fight caused an "action blocked" error.
- **French:** the 7.2 phrases are translated. By Brainc3ll.

# FlareUI 7.2

This update is about stability. We are putting a lot of work into making FlareUI steadier, faster and cleaner. We checked the whole addon against the best addons out there, and wherever FlareUI did something its own way while a proven way existed, we switched to the proven way. FlareUI should feel smoother now, with fewer bugs.

We're sorry for the problems many of you ran into after the last updates. Thank you for your patience, and for your reports: most of the fixes below started with one.

Please tell us on Discord whether these are fixed for you:
- Nameplates behind walls showing in full while you have a target.
- Druid bar 1 not changing in Cat Form or Bear Form.
- Quest marks missing on mobs that only drop a quest item.
- A white health bar on tooltips, and tooltips jumping around.
- The totem timer showing "6s" in fights.
- Raid settings from Edit Mode not reaching 40-player raids.

## Heads up
Some things change even if you change nothing:
- **Raid frames, Raid Size** (Edit Mode): new first choice **All Sizes**, now the default. Changes made with it reach every raid size. Pick a size to change only that size.
- **Party and raid frames, Only My Buffs:** now shows every buff you cast, totem buffs included. Your own frame also shows the buffs you cast on yourself.
- **Chat, Alt+Up:** now uses Blizzard's own message history. A half-typed line is no longer kept, and /cast lines aren't saved between sessions.
- **Menus:** in a fight, FlareUI's right-click menus show no divider lines or headings. This stops the "Interface action failed" message.
- **Quest Tracker:** clicking a quest with no row in the tracker opens its details window instead of the map.
- **Action Bars, Hide Bars:** hiding Blizzard's pet bar can leave an empty gap where it sat.

## Changed
- **Error log** (`/fui errors`): catches every FlareUI error, including errors while loading. Keeps the last 50 (was 20).
- **Updates:** FlareUI tells you to restart the game when an update needs it and you only reloaded.
- **Login popups:** FlareUI's popups wait their turn instead of replacing each other.
- **UI Scale:** set at login only after the game has loaded its own settings.
- **Performance:**
  - Action Bars: **Active Highlight** no longer checks every button twice on each cast.
  - Nameplates: plate size is set only when it changes, and never in a fight.
  - Nameplates: quest marks remember NPCs with no quest for you until your quest log changes.

## Fixed
- **Nameplates:** plates behind walls showed in full while you had a target. They now fade like Blizzard's.
- **Nameplates:** mobs that only drop a quest item had no quest mark. The target frame's quest icon had the same problem.
- **Nameplates:** the game could put back its own click area, so **Click-Through** and hidden plates took clicks again.
- **Action Bars:** druid bar 1 could stay on the caster page after shifting into Cat Form or Bear Form.
- **Action Bars, Hide Bars:** hidden bars were also hidden a second way that could block actions in a fight.
- **Tooltips:** the health bar was white instead of green.
- **Tooltips:** tooltips at the mouse jumped around, and recipe tooltips glitched.
- **Tooltips:** item and spell tooltips could flicker.
- **Totem bar:** the timer showed "6s" again in fights. It now follows the game's own timer.
- **Raid frames:** since 7.1.3, Edit Mode changes went to one raid size only, so settings such as Buffs Off didn't reach big raids.
- **Party and raid frames, Only My Buffs:** totem buffs were missing.
- **Damage Meter, Threat:** a healer targeting the tank saw a frozen threat list until they joined the fight.
- **Damage Meter, Threat:** one group member the game hides blanked the whole threat list.
- **Loot rolls:** a roll running during a /reload or loading screen never showed who won.
- **Chat:** Alt+Up stopped working in some fights and instances.
- **Bags:** closing the backpack after opening all bags could cause errors later.
- **Profiles:** after a profile switch, FlareUI could offer a keyboard Edit Mode layout while you used the Gamepad UI, or the reverse.
- **Gamepad UI:** the target frame could stay on screen with no target.
- **French:** the 7.1.10 phrases are translated. By Brainc3ll.

# FlareUI 7.1.10

Name colours and faction crests for nameplates, equipment sets in the radial, a chat font size that stays put, and a long list of fixes.

## Heads up
Some things change even if you change nothing:
- **Restart the game fully** after updating, not just /reload: this update adds a file.
- **Nameplates, Colour Names by Class:** replaced by **Name Colour**. If you had it on, you start on **Class & Reaction**: players keep their class colour, and NPC names on full plates now show their reaction colour instead of white.
- **Chat, Font Size:** each chat window's size is now saved per character. Your current sizes carry over.
- **Bags, Junk Coin:** junk items worth money now also turn grey in your bags. The coin keeps its colour.
- **Action Bars, Equipped Item Border:** the button of the equipment set you're wearing now lights up too.

## New
- **Nameplates, Name Colour** (Off), on the Plate tab, for each plate type:
  - **Reaction:** red for enemies, yellow for neutral, green for friends.
  - **Class & Reaction:** players by class, everyone else by reaction.
  - **Same as Bar:** the health bar's colour.
  - On a bar of the same colour, the name is drawn lighter so you can still read it.
- **Nameplates, Faction Icon** (off), on the Extras tab: the Alliance or Horde crest on Friendly Player and Enemy Player plates, where the elite dragon sits on NPC plates. It replaces Elite & Rare on those two types.
- **Nameplates, Combo Point Scale** (100%), on the Extras tab, for each plate type. Shown when **Combo Points** is on. At 100% the points still follow the plate's Width.
- **Radial menus:**
  - **Equipment Sets** in the editor's Items list: one click swaps to that set.
  - **My Professions**, first in the editor's Professions list: one button that fills itself with every profession the character knows, at its current rank. Scroll the mouse wheel, or LB / RB, to pick one.

## Changed
- **Chat, Font Size:** right-click a chat tab > **Font Size** for FlareUI's own list: **Same as Chat Text** first, then 8 to 24. Whisper windows keep their size until you log out.
- **Performance:**
  - Faded frames no longer check for changes every frame when nothing on them reacts to the mouse.
  - Party and raid frames do less work after group changes and after fights.
  - Swing timer range, proc glows and the totem timer do less work while you play.

## Fixed
- **Bags:** with **Keyring in Backpack** on, items in your bags could be blocked from use after you visited the bank.
- **Raid frames:** **Health Text** and **Power Text** choices didn't save. This started in 7.1.3.
- **Raid frames:** **Copy Look to All Frames** skipped raid sizes that have their own settings.
- **Chat:** window font sizes went back to 12 or 14 at login.
- **Chat:** opening the chat box could cause an error.
- **Chat:** a font size picked with a controller wasn't kept, and **Mute** didn't work on whisper windows.
- **Buffs & Debuffs:** party and raid buff icons blinked after group changes and after fights.
- **Buffs & Debuffs:** getting a second weapon enchant replayed the **Arrival Animation** on every buff.
- **Party and raid frames:** in a fight, members the game can't measure (another zone, your own frame) faded as if out of range.
- **Party, boss and flag carrier frames:** the name ran under health numbers placed in the centre.
- **Party frames:** someone who joined during a ready check showed the last player's answer.
- **Boss frames:** **High Level Skull** was ignored.
- **Totem bar:** the timer showed "6s" again in fights. It now stays "6".
- **Minimap:** some addon buttons lost their icons in the drawer or above the minimap.
- **Radial menus:** profession buttons disappeared after you trained a new rank.
- **Tooltips:** tooltips that follow the mouse could lose lines, such as money.
- **Tooltips:** some units' health in instances could cause an error.
- **Action Bars:** with another addon moving your bar buttons (such as ClassicUI), fading brought back buttons hidden by **Show Only When Ready**.
- **French:** the 7.1.9 phrases are translated. By Brainc3ll.

# FlareUI 7.1.9

Total RP 3 names on your frames and nameplates, mail contacts for your friends' alts, and a fix for blinking buffs.

## Heads up
Some things change even if you change nothing:
- **Total RP 3:** with Total RP 3 installed, unit frames and nameplates show roleplay names instead of game names. To get game names back, set Total RP 3's nameplate **Customize Names** to the original name.
- **Party frames, Raid Style, aggro:** the border no longer pulses while a member has aggro. It stays lit in the threat colour.

## New
- **Total RP 3 support:**
  - **Unit frames** (player, target, focus, party, raid): the roleplay name. Each frame's First, Full or Last Name choice picks that part of it.
  - **Nameplates:** what Total RP 3's own nameplate settings ask for: the name, icon, OOC marker, colour, and the full title under a Name Only name.
- **Party frames, Raid Style:** the health bar flashes before aggro changes, by role:
  - Tanks: when they're about to lose aggro.
  - Everyone else: when they're about to pull it.
  - With no roles set, nobody counts as a tank.
- **Mail Address Book** (Settings > Quality of Life):
  - **Contacts:** type a name in "To:", open the list beside it and pick Add. Shared by all your characters on that realm and faction.
  - **Recently Sent To:** your last 5 recipients, not only the last one.
  - **Remove from the List** covers contacts and recent names too.
- **Chat, Icons** (Settings > Chat > Tweaks): **Recent Ally Icon** (on). Untick it, or pick None, to remove the yellow figure after the name of someone you grouped with lately.
- **Buff Reminders, Tooltips** (Always): **Never**, **Always** or **Hide in Combat**, on the When and Where tab. Hold Shift to see a hidden tooltip.
- **Target and Focus, Show Combat Text** (off): hits and heals taken show on the portrait, as on the player frame. In Edit Mode, in Text.
- **About:** a **Supporters** section to thank our Patreon supporters.
- **For addon authors:**
  - `FlareUI_UnitFramesAPI` can now tell you when a portrait changes size or shape, or shows or hides.
  - `FlareUI_NameplatesAPI` says whether FlareUI's nameplates are on.
  - See API.md.

## Changed
- **Settings window:** a little taller, so every page in the list fits without a scroll bar. It still shows at full size at 1080p with 125% UI scale and up.

## Fixed
- **Buffs & Debuffs:** buff and debuff icons blinked when you got hit, or when one buff replaced another. This started in 7.1.7.
- **Chat, Visibility:** with **Fade Delay** at 0s, Mouseover and the other conditions never brought the chat back.
- **Totem bar:** the timer showed "6s" again after your first totem. It now stays "6".
- **French:** the 7.1.8 phrases are translated. By Brainc3ll.

# FlareUI 7.1.8

A clearer Nameplates page: pick the plate type in a list, and see which one you're editing above the settings. Each type gets its own Scale, Minor plates start smaller, and Name Only plates show only the name.

## Heads up
Some things change even if you change nothing:
- **Nameplates, Minor:** Minor plates are now 80% of their size. Set **Scale** on the Plate tab back to 100% for the old size.
- **Nameplates, Always Show Plates:** removed. **Always** in **Show Enemy Plates** or **Show Friendly Plates** now shows plates out of combat too.
- **Nameplates, Name Only:** a Name Only plate shows only its name, the line under it, its level and the raid marker. No cast bar, auras or quest marks until the whole plate shows.
- **Gryphons:** FlareUI no longer touches them. Their Scale, **Behind Bars** and FlareUI's **Hidden** are gone: hide them in Edit Mode with Blizzard's own option. Only their **Fading** stays. If you hid them with FlareUI, they show again until you hide them there.
- **Gryphons and Action Bar 1's Icon Size:** if bar 1 isn't at 100%, the gryphons may move around in Edit Mode. That's a Blizzard bug, and we won't be working around it any more. Also gone: FlareUI bringing them back after Alt+Z with Blizzard's **Hide Bar Art** on.
- **Buff Reminders, Blessing:** **Automatic** now gives hunters Wisdom instead of Might, which doesn't raise ranged attacks.

## New
- **Nameplates, Scale** (100%): the size of the whole plate, text and auras included, for each plate type. On the Plate tab, first in Frame. Your target's Scale applies on top.
- **For addon authors:** FlareUI's player, target and focus portraits can be found through `FlareUI_UnitFramesAPI`, so portrait icon addons such as MiniAuras can draw on them. See API.md.

## Changed
- **Nameplates page:**
  - **Plate Types**, top right: the five types in a list, each with its preset. Click one to edit it.
  - Under the tabs: the type you're editing, with its **Preset** and **Copy From**. The shared tabs (Targeting, Visibility, Fonts) say they change every type.
  - Friendly types show **RESTRICTED BY BLIZZARD IN INSTANCES** there, in place of the warning rows.
- **FlareUI Edit Mode layout:** Action Bar 1 is now at 100%, so the gryphons stay in place. Import it again from Settings > About to get it.

## Fixed
- **Edit Mode, Chat:** the chat could fade away while Edit Mode was open. It now stays shown until you close Edit Mode, whatever its Visibility.
- **Edit Mode, Action Bars:** bars could jump to a corner of the screen after **Save**.
- **Player Cast Bar:** with **Craft Batch** off, the whole batch's time left shows after the timer again, like "6.1 (0:38)".
- **Nameplates, Name Only:** a cast bar, auras or quest marks could show under the name.
- **Unit Frames, Leader icon:** the crown only showed for the leader of your own group. Your target now shows it when they lead any group.
- **Reload:** pressing Reload in a fight did nothing. It now waits until the fight ends.
- **Move Any Frame, barber shop:** its buttons and body types could vanish after a drag or Ctrl + mouse wheel there. Full-screen windows are no longer moved, and a broken barber window is put back.
- **French:** the 7.1.7 phrases are translated. By Brainc3ll.

---

Older versions (7.1.7 and before): [CHANGELOG-history.md](CHANGELOG-history.md).
