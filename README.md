<p align="center"><img src="media/logo.png" width="128" alt="Old Angry Man logo"></p>

# Old Angry Man

A cleaner rage or energy bar for **WoW Forever**, with swing timers on top.

Old Angry Man restyles the power bar of **EllesmereUI Resource Bars** or of Blizzard's Personal
Resource Display for warriors, rogues and druids (bear and cat form): a flat bar with the number in the middle, colored by how full it is,
and thin swing timers above it. Mana bars are left as they are.

## Features

- **Rage / energy bar** - the number centered, the bar colored in three zones (low, mid, high)
  with your own colors and thresholds. Keeps working in combat, where the game hides the value
  from addons: the color is worked out by the game itself.
- **Swing timers** - main hand right above the bar, and the off hand above that while you dual
  wield (rogues, Fury warriors). Time left on the right. Uses Forever's own swing event, so parry
  haste, swing resets and haste are all in it.
- **Hide Blizzard's swing bars** if you only want these, and Blizzard's combo points too if
  you like.
- **Settings with a live preview** - colors, zones, swing bar height and colors, font, outline,
  text sizes.
- **EllesmereUI** - with Ellesmere's power bar turned on, Old Angry Man just colors it: one
  toggle, nothing else to set. Ellesmere keeps the spot, size and its own swing timer, and the
  Personal Resource Display isn't needed. Otherwise it uses the display.
- **Totems on you** - icons above the bar for the totem buffs you have, in combat too. Can be
  turned off.
- **Edit Mode** (on the display) - the bar sits on the display's power bar and takes its size from it. In Edit Mode it gets its own "Old Angry Man" box: drag it to put the bar anywhere,
  click it to set width and height or to put it back on the display. The display's health bar
  and combo points come along, and the health bar can be turned off. The swing timers can get a
  spot of their own, with their own box to drag.

## Commands

| Command | |
|---|---|
| `/angryman` | Open the settings |
| `/angryman status` | Print what the addon sees (for bug reports) |
| `/angryman reset` | Reset every setting |

Without EllesmereUI's power bar, the Personal Resource Display has to be turned on (Options >
Combat, or Edit Mode). That setting is per character; the addon tells you at login when it's off.

## License

MIT, see [LICENSE](LICENSE). The bundled DorisPP font is not covered by it.
