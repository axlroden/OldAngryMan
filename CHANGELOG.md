# Old Angry Man

## 4.4.1

- **Lighter on the frame rate**, nothing looks different: the bar is redrawn once per frame however
  many power events arrive in it (it was two or three times per rage change or energy tick, plus on
  every spell cast), the swing timers rewrite their time left only when the tenth of a second it
  shows changes, and haste changes no longer re-lay the swing timers and totem row.
- The settings page's preview no longer runs in the background from login until you first open
  the settings.

## 4.4.0

- **Totems on you:** a row of icons above the bar (above the swing timers while they sit on it)
  shows which totem buffs you have right now, in combat too: Windfury, Strength of Earth, Grace of
  Air and the rest. An icon that goes away means you're out of range or the totem is gone. On / off,
  icon size and space to the bar in the settings under "Totems". Works on EllesmereUI's bar too.
- The settings page scrolls.

## 4.3.1

- **EllesmereUI is one toggle now:** with Ellesmere's power bar on, Old Angry Man only colors it.
  Ellesmere places and sizes the bar (in its own unlock mode), and Old Angry Man's swing timers,
  Edit Mode box, hiding of Blizzard's swing bars and Personal Resource Display options stay out of
  the way (greyed out in the settings). For swing timers, turn on EllesmereUI > Resource Bars >
  Swing Timer. Turn the toggle off, or turn off Ellesmere's power bar, and everything comes back
  as you had it.
- Blizzard's swing bars and health bar are only put back when Old Angry Man was the one hiding them.

## 4.3.0

- **EllesmereUI:** with EllesmereUI Resource Bars loaded and its power bar turned on, Old Angry
  Man sits on that bar instead of the Personal Resource Display. It takes the bar's spot and size,
  draws its own colors and number over it, and shows, hides and fades with it. Mana and other
  power types show Ellesmere's own bar. If you turn Ellesmere's power bar off, Old Angry Man goes
  back to the display. You can turn this off in the settings under "Placement".
- **Swing timers on their own:** tick "On their own spot" in the settings, or "Swing timers on
  their own" in the Edit Mode panel. In Edit Mode they then get a "Swing timers" box to drag, and
  the panel has their width. Untick it to put them back on top of the bar.

## 4.2.1

- When the bar has its own spot (moved in Edit Mode), the display's health bar and combo points
  come along: health right under the bar, combo points under that, both as wide as the bar.
  "Follow the Personal Resource Display" puts them back where they were.
- **Show Blizzard's health bar** on / off, in the settings and in the Edit Mode panel.

## 4.2.0

- **Edit Mode:** the bar gets its own "Old Angry Man" box in Blizzard's Edit Mode. Drag it to
  place the bar anywhere on screen instead of on the Personal Resource Display. Click the box for
  width, height and "Follow the Personal Resource Display" (puts it back). It still shows and
  hides with the display. `/angryman status` shows where it is.
- **Folder renamed** from OldAngryManRageBar to OldAngryMan (the zip is OldAngryMan-vX.Y.Z.zip).
  If the old folder is still installed next to it, Old Angry Man keeps its settings, switches
  the old copy off and asks you to delete it. Updating through the CurseForge app, settings
  start from defaults.
- **One slash command:** `/angryman` (with `status` and `reset`). `/ragebar` and `/energybar`
  are gone.

## 4.1.2

- Settings: the left-hand sliders (zone thresholds, swing height) are narrower, so their values
  no longer run into the right column.

## 4.1.1

- **Combo points toggle:** "Show Blizzard's combo points" in the settings hides the combo points
  on the Personal Resource Display (rogue, cat form). Other classes' resources are left alone.
- If the Personal Resource Display is turned off on a rage or energy character, a chat message
  now says so at login (the setting is per character, so new characters can start with it off).
  `/ragebar status` shows it too.

## 4.1.0

- **Rogues:** the energy bar gets the same look as rage (number, zone colors). Cat form druids too.
- **Off-hand swing timer** above the main-hand one while you dual wield, with its own color and
  an on/off switch. Hidden with a shield or a two-hander.
- "Hide Blizzard's swing bars" now covers the off hand too.
- Renamed to Old Angry Man; `/energybar` opens the settings as well.
- `/ragebar status` also says whether an off-hand weapon is seen.
