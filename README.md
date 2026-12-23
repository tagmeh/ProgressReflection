Progress Reflection compares your boss fights in World of Warcraft Forever with your own earlier kills: damage done per second and damage taken per second.

## What it does

In development. Version 0.1.0 saves your damage done, damage taken and healing done for your last four kills of each boss. Outside dungeons and raids, ordinary fights you survive are saved too, under the enemy's name. During a fight a meter shows your numbers racing the "ghosts" of those kills, and after it where this kill ranks among them.

## How to use the addon

A chat message at login shows that it is loaded. Type `/reflection` or `/progressreflection` to see it again.

The meter opens when a fight starts. Drag it to move it, close it with its X, or show and hide it with `/reflection meter`. Pick damage done, damage taken or healing done from the arrow at the top left.

- Each ghost climbs in the same bursts and pauses as the fight it came from. A full bar is the highest total of those kills.
- During a fight the **Current** row stays on top and the ghosts below it are sorted by their total at that moment. The game hides your live numbers from addons, so the current fight cannot be sorted among them until it ends.
- After a kill all rows are sorted by their per-second value.
- If you pull again within seconds, your live number stays blank until the fight ends.

The minimap button opens the settings (also under Options > AddOns > Progress Reflection) and can be dragged around the minimap. Untick **Display minimap button** there to hide it.
