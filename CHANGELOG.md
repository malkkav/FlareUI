# FlareUI 7.1.5

Smoother nameplates. FlareUI's plates do much less work when they appear and disappear as you turn the camera, and when you pick a target. Also new: an Ammo count on the minimap, a borderless minimap, and the threat meter next to your damage meter.

**We need your help testing:**
- **Nameplates:** turn the camera around near a group of mobs out of combat, then pick and clear targets. Does it feel smoother than before?
- **Damage Meter, Threat Window: Beside the Meter:** does the threat column sit right next to the meter and resize with it?

## Heads up
Some things change even if you change nothing:
- **Nameplates, Target Scale:** only the plate you target, and the one you stop targeting, grow or shrink smoothly. The other plates change size in one step.
- **Game menu (ESC):** the FlareUI button shows in Gamepad mode again.

## New

### Minimap
- **Info Bar, Ammo:** your arrows, bullets or thrown weapons, with their icon. Orange under 200, red under 50.
- **Border, None:** no frame, only the map.

### Damage Meter
- **Threat Window, Beside the Meter:** threat as a second column on the meter's right. Damage on the left, threat on the right.
- **Opacity** (100%) under **Faded Opacity**: how see-through the meter is when it shows.

### Resource Bars
- **Visibility**, new choices in each bar's **Fading** section in Edit Mode:
  - Power bar: **Missing Power** (mana or energy below full) or **Not Empty** (rage above 0).
  - Mana bar: **Missing Mana**.

### Buffs & Debuffs
- **Totem bar, Growth** (Right): which way the totems go. Right, Left, Down or Up. In the totem bar's Edit Mode window.
- **Buff Reminders, Only Items in Your Bags** (off): Food and Flask remind you only while you carry one. Food counts the last buff food you ate.

## Changed
- **Nameplates:** less work each time a plate appears or disappears, and when you change target.
- **Loot Feed:** lines fade in and out smoothly instead of vanishing at the top. By liarbeast.

## Fixed
- **Edit Mode:** an error ("Cannot anchor to a region dependent on it") when some frames' windows opened.
- **Radial Menu:** an error from the world marker buttons.
- **Damage Meter:** Blizzard's own **Transparency** (50% in Blizzard's Modern layout) kept the meter see-through, with no way to change it. FlareUI now warns you, and the setting shows in the meter's Edit Mode window until it's back at 100%.

### Translations
- French updated for 7.1.4. By Brainc3ll.

# FlareUI 7.1.4

Your bags can now mark the gear in your equipment sets, and the Loot Feed shows how many of each item you already have. Auras above and below the unit frames go back to the corner.

**We need your help testing:**
- **Bags, Equipment Set Icon:** turn it on in **Item Icons**. Items in any of your equipment sets should show a small padlock in the top left corner, and nothing else should.
- **Loot Feed, Owned Count:** loot an item you already carry. Its icon should show your new total.

## Heads up
Some things change even if you change nothing:
- **Unit frames, auras Above the Frame and Below the Frame:** back in the corner, as before 7.1.3.
- **Loot Feed:** item icons now show how many you have in your bags. Turn it off under **Show**.
- **Bags & Looting, Item Slots:** six switches became one **Item Icons** dropdown, and **Plain Empty Slots** moved into **Skin Item Slots**. What you picked is kept.
- **New players only:** **Chat Style** starts on **Classic Style**. Your setup stays as it is.

## New

### Bags & Looting
- **Equipment Set Icon** (off): a small padlock on bag items in one of your equipment sets. It's only a marker: you can still sell the item.
- **Loot Feed, Owned Count** (on): how many you have in your bags, on each item's icon.

## Changed
- **Bags & Looting, Item Icons:** one dropdown in place of **Junk Coin**, **Item Level**, **Uncollected Appearances**, **Pet Food Marker** and **BoE Text**, with the new **Equipment Set Icon**.
- **Bags & Looting, Skin Item Slots:** **Plain Empty Slots** is now a choice here. It works with the skin **Off** too.
- **Loot Feed, Show:** one dropdown in place of **Show Money** and **Show Skill-Ups**, with the new **Owned Count**.
- **Chat Style:** **Reset** goes to **Classic Style**.

## Fixed
- **Proc glows:** Stormstrike and other spells with their own cooldown glowed as if their cooldown had reset.
- **Nameplates, hunters below level 12:** plates out of range didn't fade.

### Translations
- French updated for 7.1.3. By Brainc3ll.
- Simplified and Traditional Chinese updated for 7.1.3. By AreChen.

# FlareUI 7.1.3

Raid frames you can set up per raid size, nameplates that show the whole plate when the unit itself starts a fight, and borders on the meter's bars. New players now start with a ready-made setup, and yours stays as it is.

**We need your help testing:**
- **Raid frames:** in Edit Mode, pick a **Raid Size** and change something. Join a raid of that size and check your change is there, and only there.
- **Nameplates, Show Whole Plate > When It Fights:** a Name Only plate should show in full while that unit is fighting, even when you aren't.
- **Meters:** each bar has a FlareUI Thin border. Try every bar style, with class icons on and off.

## Heads up
Some things change even if you change nothing:
- **New players only:** FlareUI's defaults changed for new installs. Your setup stays exactly as it is, with one exception:
  - **FlareUI Style, frames you never moved:** focus, pet, target of target, target of focus, totems and flag carriers sit up to 20 pixels from where they were. Move them back in Edit Mode if you like.
- **Nameplates, Show Plates in Combat:** moved. It's now **Name Only Mode > Show Whole Plate > When You Fight**, set for each plate type. What you picked before is kept.
- **Delete Junk When Full:** moved from Quality of Life to **Bags & Looting > Bags > Tweaks**. Your setting is kept.
- **Meters:** each bar now has a FlareUI Thin border in place of Blizzard's bright edge.
- **Totem bar:** its timers read like the unit frames': bare seconds, then "m" and "h".
- **Gryphons on Always:** they now dim with the main action bar when something dims it, like OLEDGuard.
- **Party and raid frames, Tooltips module off:** aura icons now show their tooltips, as on Blizzard's frames.

## Highlights
- **Raid frames, every setting per Raid Size:** up to 10, 25 and 40 players each keep their own Edit Mode settings. A size you never change uses your shared settings.
- **Nameplates, Show Whole Plate:** in Name Only Mode, show the whole plate **When You Fight**, **When It Fights**, or both.

## New

### Nameplates
- **Show Whole Plate** (None): in the Name Only Mode section, for each plate type. **When It Fights** shows the whole plate while that unit is in a fight.
- **Crowd Control, Aura Icon Shape, Aura Swipe and Aura Timer:** back, for the Crowd Control and Defensives icons. Until you pick one, each follows the Auras section.
- **Test in Game:** plates also show sample buffs, debuffs, crowd control and defensives, and the elite and rare dragons.

### Unit Frames
- **Raid frames:** every Edit Mode setting is saved per **Raid Size**, except positions, main tank frames, icons and Fading.

### Meters
- **Bar borders:** each bar in a FlareUI Thin border over a dark fill.

## Changed
- **Unit frames, auras Above the Frame and Below the Frame:** centred on the frame.
- **Auras on two rows:** the icons line up in columns on every frame. Before, the ones after purgeable buffs or weapon enchants sat 2 pixels over.
- **Chat, Modern edit box:** shorter, to fit one line of text.
- **Edit Mode:**
  - A dropdown with several picks reads **None** when nothing is ticked.
  - The Fading box under Blizzard's frames, like the chat, puts its switches two to a line.
  - **Centred Spell Name** is the last choice in the cast bar's **Show** list.
  - **PvP Flag** and **PvP Timer** are the last choices in the unit frames' **Icons** list.
- **Nameplates, Crowd Control and Defensives:** a little further from the plate.
- **Minimap, Info Bar:** **Below the Map** is now a **Position** dropdown (On the Map, Below the Map).
- **Minimap, Addon Buttons:** **Open on Mouseover** is now **Open Drawer on Mouseover**, and **Only on Mouseover** is **Addon Buttons Only on Mouseover**.
- **Meters, Threat Window:** **Off** is now **Meters Tab**, and **In the Meter in Combat** is **Auto-Switch in Combat**.
- **Settings:** many pages reordered so related options sit together, among them Action Bars, XP Bar, Minimap, Quest Tracker, Tooltips, Quality of Life, Meters and Nameplates' Cast Bars.
- **Tooltips:** **Show PvP** shows its line in the preview. **Healing and Damage** takes a full row.

## Fixed
- **Pet frame, Range Check:** stayed faded with your pet right next to you when you weren't in a group.
- **Chat:** a new size in **Settings > Chat > Fonts** didn't reach a window whose size you had picked from its tab.
- **Meters, Bar Texture:** going back to **Blizzard** kept the texture you had picked.
- **Nameplates:** Blizzard's sample auras showed on real plates in Edit Mode.

### Translations
- French updated for 7.1.2. By Brainc3ll.

# FlareUI 7.1.2

One cast bar for a whole batch of crafts, aura timers that read like Blizzard's, and a safer way to reset your settings. Plus fixes for the bugs 7.1.1 brought to the Cooldown Manager and the chat.

**We need your help testing:**
- **Crafting:** turn on **Show Craft Batch** and make 5 of something. One cast bar should run over the whole batch, with the count beside the timer.
- **Nameplate timers:** an aura longer than a minute should show no timer on a nameplate. Under 10 seconds, the timer turns yellow, then red.
- **Shamans:** with Improved Stormstrike, Stormstrike should glow on your bars when it resets.

## Heads up
Some things change even if you change nothing:
- **Aura timers** now read like Blizzard's:
  - The buff and debuff icons by the minimap keep "s", "m" and "h".
  - Unit frames show seconds as a bare number, with "m" and "h" above a minute.
  - Nameplates show seconds as a bare number, and no timer on an aura longer than a minute.
- **Quality of Life, Craft Batch Time:** removed. **Show Craft Batch** on the Player Cast Bar replaces it, and starts off.
- **Chat:** every chat window follows **Settings > Chat > Fonts** again. A font size you picked for a single window on 7.1.1 is cleared once. Pick it again from the tab's right-click menu.
- **Cooldown Manager, Growth From the Middle:** the icons centre on the box where you placed the bar in Edit Mode. This replaces 7.1.1's change, which could push them off the box.
- **Nameplates, Show Enemy Plates / Show Friendly Plates:** if one is set to **In Combat** and you turn plates on in Blizzard's settings outside a fight, FlareUI now takes that as your choice and switches to **Always**.

## Highlights
- **Show Craft Batch:** crafting several of one item runs one Player Cast Bar over the whole batch. The timer shows the time left for all of them, then how many are made, like (2/5).
- **Reset Profile:** resets only the profile in use, so a setup that went wrong no longer means losing every character's settings.

## New

### Unit Frames
- **Player Cast Bar, Show Craft Batch** (off): in Edit Mode, under the cast bar's **Show** list as **Craft Batch**. Works on the Player Cast Bar and on the player frame's cast bar.
- **Settings, Fonts, Player Cast Bar:** shows the cast bar itself, casting, while you change its fonts.

### Action Bars
- **Proc Glow:** lights Stormstrike when Improved Stormstrike resets it. The glow goes out when you use it, or after 8 seconds. Works on macros that cast it.

### Chat
- **Font Size** in the chat tab's right-click menu. A size picked there is that window's own.

### Profiles
- **Reset Profile:** puts the profile in use back to FlareUI's defaults. Your other profiles stay as they are.

## Changed
- **Reset FlareUI:** its warning now says it resets every profile on all your characters.
- **Nameplates, Click-Through:** the description now says it's one setting for every plate type.

## Fixed
- **Raid frames, Raid Size:** picking a size now updates Width, Height and Power Height in the Edit Mode dialog. Your values were always saved per size.
- **Cooldown Manager:** Tracked Buffs with 6 or more auras sat off-centre.
- **Cooldown Manager:** Essential and Utility icons could sit far to one side of their box.
- **Chat:** new and whisper windows stopped following your Fonts size.
- **Nameplates:** plates turned on in Blizzard's settings were turned off again at every login while In Combat was picked.
- **Loot Window:** Blizzard's empty Loot Window box showed beside FlareUI's in Edit Mode.
- **Settings:** opening General with **Sync Blizzard UI** off could cause an error. By AreChen.
- **Bags and Loot Window:** the German and Korean "BoE" marks were too long to fit on the icon.

### Translations
- French updated for 7.1.1. By Brainc3ll.
- Hungarian updated for 7.1.1. By Xentinus.

# FlareUI 7.1.1

Your requests, built: raid frames that size themselves to the raid, a Battleground choice in every Visibility list, and fading for party, raid and boss frames. Plus a pile of fixes from Discord.

**Restart the game fully after updating.** This version adds new files, and a /reload doesn't load them.

**We need your help testing:**
- **Raid frames:** pick a **Raid Size** in Edit Mode, change its Width, then join raids of different sizes. The frames should switch size.
- **Sync Blizzard UI:** log in on an alt. It should ask you once whether to copy, and never again.
- **Gryphons:** with Action Bar 1's Icon Size below 100%, drag them and nudge them with the arrow keys. They should move smoothly.
- **Fake Cooldown Manager:** turn on **Show Only When Ready** and use a spell with a long cooldown.

## Heads up
Some things change even if you change nothing:
- **Visibility, In an Instance:** now means dungeons and raids only. Battlegrounds and arenas have their own choice, **In a Battleground**. Every list that had In an Instance ticked gets In a Battleground ticked too, so nothing hides or shows differently.
- **Sync Blizzard UI:** no longer copies on its own.
  - Each of your other characters asks once, at its next login. After that, copy with **Copy Now**.
  - Characters that already synced aren't asked. They get one chat line instead.
  - **Hide Pop-up Alerts** is gone.
- **Quality of Life, Nameplate Combo Points:** back, and off by default. 7.1 always showed combo points on Blizzard's nameplates. Turn it on to keep them.
- **Gryphons:** if Action Bar 1's Icon Size is below 100% and you moved your gryphons, they shift once. Place them again.
- **Cooldown Manager, Growth From the Middle:** a bar with fewer spells than its Columns now stays centred. A bar pinned by its side in Edit Mode moves a little.
- **Auras:** square aura borders are thinner and use the action bars' bronze. Round aura rims use that colour too.
- **Loot Window:** in Edit Mode, Blizzard's **Loot Window** checkbox now shows and hides FlareUI's. Its default spot moved to the right side of the screen (only if you never moved it).
- **Minimap, Shared Media borders:** now as thick as on the chat and meters, and flush with the map's edge, its corners cut to fit. The Info Bar uses the same border.
- **Raid frames:** **Sample Raid** is now **Raid Size**.

## Highlights
- **Raid frames, Raid Size:** Width, Height and Power Height for raids of up to 10, 25 or 40 players. Pick the size in Edit Mode, then set them. A size you never change keeps your current values.
- **In a Battleground:** a new choice in every Visibility list: action bars, unit frames, chat, meters, the Fake Cooldown Manager and Resource Bars.
- **Fading** for Party, Raid, Boss and Flag Carrier frames, as on the other unit frames.

## New

### Unit Frames
- Party, Raid, Boss and Flag Carrier frames: a **Fading** section in Edit Mode:
  - **Visibility**, **Show Speed**, **Hide Speed**, **Faded Opacity**, **Opacity**
- Raid frames: **Raid Size** (Up to 10, 25 or 40 Players). Width, Height and Power Height are set per size. In a raid, the frames use the size that matches your group, and switch after a fight if it grows.

### Action Bars
- Fake Cooldown Manager: **Show Only When Ready** (off). A spell on cooldown hides until it's ready. Its spot stays empty meanwhile.

### Chat
- Edit Box: **Chat Style** (IM Style or Classic Style), Blizzard's own setting. Takes effect at the next reload.
- Each chat window keeps its own **Font Size**: right-click its tab.

### Buff Reminders
- Mages: a **Mana Gem** reminder. Click it to conjure the best gem you know.
- Soulstone: **Keep It On** (right-click the icon) gets **Tanks**.

### Minimap
- Addon Buttons: **Only on Mouseover** (off). The addon buttons on the minimap's edge hide until you point at the minimap or at one of them. Buttons in the drawer aren't affected.

### Loot
- Loot Rolls: a **Close** button. It clears the rolls you answered or that ended. Rolls still waiting for your choice stay.
- Loot Window: shows sample loot in Edit Mode, so you can see where it goes.

### Commands
- `/fui profile <name>` switches to that profile, for a macro on a key or a radial. Type it alone to list your profiles.

### Translations
- French, Simplified Chinese and Traditional Chinese updated for 7.1.

## Changed
- Swing bars: **Waiting State**, **Queued Attack Colour** and **Stand-Still Zone** are switches again, on by default. If you turned one off before 7.1, it's off again.
- Cast bars: a divider between the icon and the bar, in the bar's own border. On every cast bar with its icon and border on, nameplates included.
- Loot Window: a bronze close button, further right, like the chat's and quest tracker's header buttons.
- Loot Rolls: hold Shift anywhere on a roll's row to compare the item. Pressing Shift while pointing works too.
- Unit frames: the Edit Mode box now covers the portrait and the level disc.
- Border and bar texture lists never show Blizzard's own art. The Minimap's Border list included.
- Nameplates: with Platynator or MFNameplates on, FlareUI's Nameplates step aside, as with Plater.
- About and setup tour: the FlareUI Edit Mode layout code is updated.

## Fixed
- Damage Meter: Russian names showed as boxes in groups.
- Chat: Russian names showed as boxes in the whisper line ("Tell ...").
- Nameplates: combo points showed twice with another combo point addon, and on plates another addon had taken over.
- Loot Feed: the settings preview now shows Round Icons.
- Cooldown Manager: Growth From the Middle didn't stay centred with fewer spells.
- Radial Menu: Sub-Radials on **Remember** forgot the last pick.
- Loot Window: Blizzard's own loot box showed in Edit Mode next to FlareUI's.
- Loot Rolls and Loot Feed drew over Blizzard's Edit Mode window.
- Gryphons jumped around in Edit Mode with Action Bar 1 below 100% Icon Size.
- Fonts: an error after some loading screens ("calling 'GetFont' on bad self").
- Nameplates: a zoom setting could be put back on the wrong character.
