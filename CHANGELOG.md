## 0.1.5

### Changed

- Saved kills and the comparison are now one screen: your bosses and mobs on the left, and "Kills" and "Compare" tabs on the right. You pick a mob once and switch tabs.
- Delete a single kill with the ✕ on its row.
- A "Kills" heading over the mob list's counts sorts your mobs by how many kills are saved, like "Mob" sorts them by name.
- On "Compare", you pick the earlier kill from a dropdown above its side, on the same row as the damage type.
- "Close" replaces the "Compare", "Saved kills" and "Delete kill" buttons.
- The meter's menu has one "Saved kills" entry, which opens the screen or closes it; "Compare kills" is gone.

## 0.1.4

### Added

- "Saved kills" and "Close" buttons in the comparison window. "Saved kills" takes you to that window, at the same mob.
- A "Bosses only" checkbox in the saved kills and comparison windows. World bosses killed with an earlier version are not known to be bosses, so it hides them until you kill them again.

### Changed

- The saved boss kills window is now "Saved kills", with a "Mob" column and a "Delete mob" button, as it lists mobs too.
- Saved kills and the kill comparison are now two views of one window, instead of two windows.
- The addon's description covers mobs as well as bosses.

## 0.1.3

### Added

- The version is shown in the minimap button's tooltip and at the bottom of the settings page.
- A "Delete all" button on the settings page that deletes every saved boss and mob kill of the character, after a warning.
- A "Current and best n kills" choice for "Display", with a "Kills shown (n)" slider from 1 to 10. While it is selected, "Always keep the best kills" saves your best n of each type, not just the best one.

## 0.1.1

### Changed

- Hiding the meter now lasts until you reload or log in again, per the "Visibility" setting.
- The "Show meter" checkbox is gone. Use `/pr hide` and `/pr show`; The "Visibility" setting now controls when the meter is shown.
- Per-second values are written with a decimal, instead of as whole numbers.

### Fixed

- Damage, damage taken and healing per second of new fights use the game's fight length, so they agree with its damage meter.

## 0.1.0

### Added

- Aliases `/personalreflection` or `/pr` (`/pr help` lists the commands).
- A minimap button: click for your saved kills, right-click for the settings.
- A settings page under Options > AddOns with "Display minimap button".
- Saves your last kills of each boss: fight time, damage done, damage taken and healing done. You choose how many (1 to 40, four by default) and whether bosses, trash and trivial enemies are saved.
- A "Display" setting for the meter: current fight only, or with the previous, the best or all past kills. The list scrolls.
- A "Visibility" setting for the meter: always, in combat only, out of combat only, or in dungeons and raids only.
- Settings to always keep your best kill, to ignore short fights, and to enable debugging (chat messages and diagnostic data).
- A meter that races your current fight against those kills, one type at a time (`/pr show`, `/pr hide`). It can be moved, resized, minimized and locked. Hiding it from its menu asks first, and a hidden meter stays hidden until you show it with `/pr show` or the "Show meter" setting.
- A saved boss kills window (`/pr kills` or `/pr list`) where you can delete a kill or every kill of a boss, after confirming.
- Damage per ability when you click a meter row, and a comparison with that kill when you right-click it.
- A menu on the enemy's name in the meter to look at any of your 20 most recent enemies.
- Your best kills are marked.
- Fights your settings do not save can still be viewed and compared until you log out or reload.
- A comparison of two kills ability by ability (`/pr compare`), with a dropdown to pick the boss. It starts with your latest kill against your best earlier one.
- Sortable column headings in the saved kills and comparison windows.
- Fight tracking can be turned off and on (`/pr disable`, `/pr enable`).
