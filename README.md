# WilderSea

A live sea and wilderness map for Achaea in Mudlet, with auto-walk. **Map by Khaseem** ([nexWorld](https://nexusunleashed.github.io/nexWorld4/)).

**Install:** download `WilderSea.mpackage`, then Mudlet > Toolbox > Package Manager > Install.

Repo layout: `WilderSea.mpackage` (the package), `src/WilderSea.lua` (the script), `src/config.lua`, `src/nexworld_convert.py` (turns nexWorld's map image + tiles into `grid.txt` / `tiles.lua`), `data/` (the map data).

```
WilderSea for Mudlet (Achaea)  -  version 1.3
=============================================

A live sea and wilderness map in Mudlet, with auto-walk to any area entrance in the wilderness.

MAP BY KHASEEM
--------------
The world map, terrain and harbour data are Khaseem's, from his nexWorld
(https://nexusunleashed.github.io/nexWorld4/), converted for Mudlet. Go and look at the real thing -
it plots sailing courses too. WilderSea is the Mudlet side: tracking you on his map, and walking you around it.

SETUP
-----
1. Mudlet 4.10 or newer.
2. Mudlet: Toolbox > Package Manager > Install... > pick WilderSea.mpackage.
   (If you had the older "nexWorldSeaMap" package, uninstall that first.)
3. Nothing to set in the game: on every login (and right away if you install it while logged in) WilderSea
   sends CONFIG MAPSHOW WILDERNESS so the game shows the wilderness map. (seamap autoconfig turns that off.)
4. Go to sea, or step into the wilderness. The WilderSea window opens by itself. Drag it, or dock it
   to a side of the screen; Mudlet remembers where.
That's it. It doesn't need any other system and doesn't change anything else in your profile.
Type  wildersea  in Mudlet any time to see this help.

AT SEA
------
Each time the game draws the overhead map, WilderSea finds that piece on the world map. The window shows
the sea around you in nexWorld's colours, you as @, the region you're in, the prevailing wind band,
your ship's status line and the three nearest harbours (distance, direction, fee, food).
The game's own map lines are hidden from the main window (seamap gag shows them again).

IN THE WILDERNESS (on foot or flying)
-------------------------------------
Your room number there is your exact position, so the map follows every step.
  walkto            opens a "walk to" window: every way in from the wilderness (the '?' cells), nearest first,
                    with distance and direction. Click one to walk there.
  walkto <name>     walk to a place by any part of its name, e.g.  walkto rheodad
  walkto <x> <y>    walk to those map coordinates (seamap where shows yours)
  walkstop          stop walking
  walkspeed <sec>   pause between steps (default 1 second; saved)
  walkfly on|off    on (default): the fewest rooms - for when you fly.
                    off: goes round mountains, swamp, jungle, dunes and rivers - for walking on foot.

How the walk works: it plans a route on the map's terrain avoiding water and impassable ground (shown on the
map as yellow *), sends one direction, and waits for the game to move you before the next step, printing
"N/M rooms left". If the game won't take a step, it marks that cell blocked and plans again. It stops on
arrival, on walkstop, after 6 refused steps in a row, if your health drops under 70%, or if you leave the
wilderness.
Place names: 26 entrances are named from nexWorld (using your Mudlet map's area names). The rest show
"near <closest map name>" in grey until you've walked in or out through them once - then the real area
name is learned and kept (WilderSea_walk_names.lua in your profile folder).

Please check the game's rules on automation (HELP AUTOMATION) before leaving it walking unattended.

COMMANDS
--------
wildersea (this help) - seamap (on/off) - seamap show - seamap where (with a link to nexWorld)
seamap gag - seamap reload - seamap autoconfig
walkto - walkto <name> - walkto <x> <y> - walkstop - walkspeed <sec> - walkfly on|off
```
