Progress Reflection compares your boss fights in World of Warcraft Forever with your own earlier kills: damage done per second and damage taken per second.

## What it does

In development. Version 0.1.0 is a personal damage meter: it shows only your own numbers, never your group's.

- Saves your damage done, damage taken and healing done for your last four kills of each boss. Outside dungeons and raids, ordinary fights you survive are saved too, under the enemy's name.
- Races your current fight against the "ghosts" of those kills, then shows where the kill ranks among them.
- Breaks your numbers down by ability.
- Compares two kills of the same boss, ability by ability.

## How to use the addon

A chat message at login shows that it is loaded. Type `/pr help` (or `/personalreflection help`) for the commands:

- `/pr show`, `/pr hide`: show or hide the meter. A hidden meter stays hidden until you show it.
- `/pr enable`, `/pr disable`: turn fight tracking on or off. While off, no fight is measured or saved and the meter is closed. Saved kills stay.
- `/pr settings`: open the settings.
- `/pr kills` or `/pr list`: your saved kills.
- `/pr compare`: the comparison window.

The meter opens when a fight starts. Pick damage done, damage taken or healing done from the arrow at the top left. Drag it to move it, and drag its bottom right corner to resize it. The button at the top right minimizes it; the gear next to it opens your saved kills and the settings, locks the window or deletes it (after asking; `/pr show` brings it back). Row size, spacing and transparency follow your Edit Mode settings for the game's damage meter.

Click a row in the meter to see its damage per ability, with how often you cast each one. During a fight, clicking **Current** shows the live list from the game's damage meter.

To compare abilities between kills, type `/pr compare`, pick **Compare kills** from the gear, or use **Compare** in the saved kills window. Pick the boss or enemy from the dropdown in the middle of the top, and damage done, damage taken or healing done from the arrow at the top left. It shows your latest kill against an earlier one, the same ability on the same line: by default the best of the earlier ones (for damage taken, the one where you took the least per second). Click another kill on the left to compare against it. Click either column heading to sort the abilities by that side.

To see your saved kills, type `/pr kills`, use the gear, or right-click the minimap button. Pick a boss on the left to see its kills, and delete a single kill or a whole boss with the buttons below. Click a column heading to sort by it: once for one direction, again for the other, and a third time to go back to most recent first. Damage and healing sort by the per second value.

- Each ghost climbs in the same bursts and pauses as the fight it came from. A full bar is the highest total of those kills.
- During a fight the **Current** row stays on top and the ghosts below it are sorted by their total at that moment. The game hides your live numbers from addons, so the current fight cannot be sorted among them until it ends.
- After a kill all rows are sorted by their per-second value.
- If you pull again within seconds, your live number stays blank until the fight ends.

The minimap button opens the settings (also under Options > AddOns > Progress Reflection) and can be dragged around the minimap. Untick **Display minimap button** there to hide it. The settings cannot be opened in combat.

## Questions

**Does it show my group's damage?** No. It only shows yours. For your group, use the game's damage meter.

**Is trash counted?** Not in dungeons and raids, where only boss encounters are saved. A wipe is not saved.

**How many kills are kept?** Four per boss, for each character. A new kill replaces the oldest.

**Why is there no "ahead by" number during a fight?** The game keeps your live numbers secret from addons: they can be shown, but not compared or added up.

**Which languages?** English only for now.
