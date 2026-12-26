Progress Reflection compares your fights in World of Warcraft Forever with your own earlier kills of the same boss or mob: damage done per second and damage taken per second.

## What it does

In development. Version 0.1.2 is a personal damage meter: it shows only your own numbers, never your group's.

- Saves your damage done, damage taken and healing done for your last kills of each boss (four unless you change it). It can also save trash and trivial enemies, under the enemy's name.
- Shows your current fight, raced against the "ghosts" of past kills, then where it ranks among them.
- Breaks your numbers down by ability.
- Compares two kills of the same boss or mob, ability by ability.

## How to use the addon

Type `/pr help` (or `/personalreflection help`) for the commands and the addon's version:

- `/pr show`, `/pr hide`: show or hide the meter. A hidden meter comes back with `/pr show`, or at your next reload or login. If your **Visibility** setting would hide it right now, `/pr show` overrides it without changing it, until `/pr hide`, a change of that setting or a reload. That `/pr hide` only ends the override: the meter goes back to following the setting.
- `/pr enable`, `/pr disable`: turn fight tracking on or off. While off, no fight is measured or saved and the meter is closed. Saved kills stay.
- `/pr settings`: open the settings.
- `/pr kills` or `/pr list`: your saved kills.
- `/pr compare`: open or close the Compare tab.

The meter is on screen from login (see **Visibility** below). Pick damage done, damage taken or healing done from the arrow at the top left. Drag it to move it, and drag its bottom right corner to resize it. The button at the top right minimizes it; the gear next to it opens your saved kills and the settings, locks the window or hides the meter (after asking; `/pr show` or a reload brings it back). Row size, spacing and transparency follow your Edit Mode settings for the game's damage meter.

Click a row in the meter to see its damage per ability, with how often you cast each one. Right-click a row to compare your latest kill of that mob with it. During a fight, clicking **Current** shows the live list from the game's damage meter.

Click the mob's name at the top of the meter to pick one of the 20 you fought most recently. The meter then shows its latest kill among its earlier ones. Kills are only ever compared with kills of the same mob.

On the meter and in the Compare tab, **Best** marks your best earlier kill. The one before the latest is marked **Last** on the meter and **Previous** in the Compare tab's dropdown. After a wipe or a death the meter goes back to your earlier kills of that mob.

To see your saved kills, type `/pr kills`, use the gear, or click the minimap button. They open at the mob the meter is showing, with your bosses and mobs on the left and two tabs on the right: **Kills** and **Compare**. Tick **Bosses only** above the list to show just encounter and world bosses; a world boss killed before version 0.1.4 shows again once you kill it anew. Your best values per mob are green. Delete a single kill with the ✕ on its row, or all kills of a mob with **Delete mob**. Click a column heading to sort by it (above the mob list, **Mob** sorts by name and **Kills** by the number of saved kills): once for one direction, again for the other, and a third time to go back to most recent first. Damage and healing sort by the per second value.

To compare abilities between kills, type `/pr compare`, or open your saved kills and pick the **Compare** tab. Pick the boss or mob in the list on the left, and damage done, damage taken or healing done from the arrow at the right of the same row. It shows your latest kill against an earlier one, the same ability on the same line: by default the best of the earlier ones (for damage taken, the one where you took the least per second). Pick another kill from the dropdown at the top left of the tab to compare against it, or choose it on the **Kills** tab first. Click either column heading to sort the abilities by that side.

- Each ghost climbs in the same bursts and pauses as the fight it came from. A full bar is the highest total of those kills.
- During a fight the **Current** row stays on top and the ghosts below it are sorted by their total at that moment. The game hides your live numbers from addons, so the current fight cannot be sorted among them until it ends.
- After a kill all rows are sorted by their per-second value. For damage taken, the least comes first.
- Per-second values match the game's damage meter.
- If you pull again within seconds, your live number stays blank until the fight ends.

## Settings

Open them with `/pr settings`, the gear, or a right-click on the minimap button.

- **Display:** what the meter shows: the current fight only, with the previous kill, with your best kill, with your n best kills (set n with **Kills shown**, 1 to 10, four by default), or with all kills (up to 40; scroll the list with the mouse wheel). The best kill is the highest per second, or the lowest for damage taken.
- **Record:** which fights are saved. **Bosses** (on by default) are dungeon and raid encounters and world bosses. **Trash** (off) is any other mob. **Trivial** (off) is mobs too low in level to give experience. A pull counts as trash if you targeted any mob in it that is not trivial. Fights that are not saved still show up everywhere like the others, until you log out or reload.
- **Visibility:** when the meter is on screen: always (the default), in combat only (after a fight it fades out over 6 seconds; with the mouse on it, its menus or the ability list it stays, and the fade starts again when the mouse leaves), out of combat only (it closes when a fight starts and comes back with the result when you leave combat), or in dungeons and raids only. `/pr show` overrides this setting until `/pr hide`. Changing it also brings back a meter you hid.
- **Ignore fights shorter than (seconds):** shorter fights are shown but not saved. 0, the default, saves fights of any length.
- **Kills kept per boss or mob:** 1 to 40, four by default. If you lower it, a boss keeps its older kills until you next save a kill of it.
- **Always keep the best kills** (on by default): keeps your best damage done, damage taken and healing done kills even when they are older than the kills kept, so a boss can have up to three more. While **Display** is set to the n best kills, it keeps your best n of each, up to 3 × n more. A kill already dropped does not come back.
- **Delete all:** deletes every saved boss and mob kill of the character you are on, after a warning. It cannot be undone. Your settings and your other characters' kills stay.
- **Enable debugging** (off by default): shows chat messages at login and when a kill is saved, and records diagnostic data about boss fights in the addon's saved variables.
- **Display minimap button:** hides or shows the button.

Click the minimap button for your saved kills, or right-click it for the settings (also under Options > AddOns > Progress Reflection). Drag it to move it around the minimap. Untick **Display minimap button** there to hide it. The settings cannot be opened in combat.

## Questions

**Does it show my group's damage?** No. It only shows yours. For your group, use the game's damage meter.

**Is trash counted?** It shows on the meter, but it is only saved if you tick **Trash** in the settings. A wipe or a death is never saved.

**Why are my open world kills not saved?** Only bosses are saved unless you tick **Trash** or **Trivial**.

**How many kills are kept?** Four per boss or mob unless you change it, for each character, plus your best ones. A new kill replaces the oldest of the others.

**Why is there no "ahead by" number during a fight?** The game keeps your live numbers secret from addons: they can be shown, but not compared or added up.

**Which languages?** English only for now.
