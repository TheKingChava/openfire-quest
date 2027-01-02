# Quest 3 guide

Open Fire Quest is an unofficial fan adaptation. It is not affiliated with or endorsed by the Return Fire rights
holders or Open Fire's authors. Its source includes tables derived from Return Fire; the original game's maps, art,
sounds, music and films must come from your own copy.

## What you need

- A Quest 3, its two Touch controllers and a computer with a USB data cable.
- Your own **PC Return Fire** ZIP. A PC game ZIP was tested with this build. A 3DO BIN is not supported; other editions
  and archive layouts have not all been verified.
- The APK from this project's release. It does not contain your game files.

## Install

1. Enable developer mode for your Quest using Meta's current developer instructions. This step has not been verified
   as part of this build.
2. Connect the headset to the computer and accept the USB debugging prompt inside the headset.
3. Install the APK using SideQuest (not independently verified here), or install Android platform-tools and run:

   ```text
   adb install -r OpenFire-Quest-MR.apk
   ```

4. Copy your own PC game ZIP to the headset's **Download** folder. Start Open Fire from the headset's app library.
5. On first launch, choose **Select ZIP**, pick the ZIP, and wait for import to complete. The original ZIP is not
   modified. Leave enough free space for the copied ZIP, extraction and imported data. Later launches reuse the import.

## Controls

### Private War test

On Quest, choose **War** on the mission screen's bottom strip. On desktop, choose **New game → War**.
Solo and online support20v20/small,35v35/medium,40v40/large and50v50/War-sized maps.
The host starts online matches with up to four humans, freely choosing either team; bots fill both armies.
Point and trigger to select an available team spawn, then a vehicle. There are ten exclusive points per team,
each with a five-second cooldown. The shared finite fleet is three times the selected team size, evenly split
among jeep, tank, ASV and helicopter. Friendly bullets pass through teammates.

Win by destroying three enemy flag buildings, returning any enemy flag to your separate home base, or exhausting
the enemy fleet and destroying its last deployed unit. The private APK updates the existing installation without
clearing imported data or saves. It is not available through the public in-app updater.
All online participants need the same private build.

Run `godot --headless --path . --script res://tests/war_profile.gd` to profile all four presets; pass `-- 3 --detail`
for50v50 subsystem timings. The benchmark uses seed23, preplaces the full roster, simulates30 seconds at60Hz,
and measures full-count ticks after a two-second warmup. Fog is off and ceasefire keeps combatants alive;
it measures simulation and view updates, not rendering or total headset frame time.

On a Ryzen9 7950X, identical original0.3.4 versus optimized workloads measured the following milliseconds.
All four cumulative snapshot traces matched exactly; combatant counts, simulation rate and gameplay were unchanged.

| Preset | Original p50 / p95 / max | Optimized p50 / p95 / max |
| --- | --- | --- |
|20v20|4.87 /5.80 /15.02|3.86 /4.77 /14.16|
|35v35|13.68 /21.53 /27.49|7.40 /8.74 /10.37|
|40v40|10.00 /15.10 /20.21|7.00 /8.91 /10.29|
|50v50|10.49 /13.39 /16.40|7.60 /9.82 /16.40|

These are single-run desktop measurements, subject to scheduling noise, not Quest frame-rate results.
The40v40 run retained80 live units for755 measured ticks; the other presets retained their full rosters for1680.
The50v50 peak did not improve. Rendering, fog, longer battles and networking add cost, so headset performance
must be checked before treating this private test as ready for regular play.

The diagram and the tables below come from the same controller bindings used in the in-game Controls screen.

![Quest Touch controllers and bindings](../assets/quest_controls.png)

Controller models: [WebXR Input Profiles](../assets/quest_controls_license.txt), MIT license; rendered and labeled for this guide.

<!-- quest-controls:start -->

### Menus and vehicle selection

| Control | Action |
| --- | --- |
| Point + right trigger | Select the pointed menu item |
| Left stick | Move selection or choose a vehicle |
| Right stick | Scroll a pointed menu |
| A or X | Back |

### Tabletop

| Control | Action |
| --- | --- |
| Left stick | Drive relative to your view |
| Left stick opposite your vehicle's nose | Reverse (tank, jeep, ASV) |
| Either grip | Move the tabletop |
| Both grips | Resize (zoom in up to 12×) and rotate the tabletop |
| Right stick click | Switch to chase when driving |
| X | Pause |

### Chase

| Control | Action |
| --- | --- |
| Left stick up/down | Forward / reverse |
| Left stick left/right | Steer |
| Right stick click | Return to tabletop |
| X | Pause |

### Jeep

| Control | Action |
| --- | --- |
| Right trigger | Throw grenade |
| Left trigger | Toggle floats where permitted |
| B or Y | Drop a carried flag |

### Tank

| Control | Action |
| --- | --- |
| Right stick | Turn turret |
| Right / left trigger | Ground / anti-air shell |
| B or Y | Centre turret |

### ASV

| Control | Action |
| --- | --- |
| Right / left trigger | Ground / anti-air missile |
| B or Y | Lay a mine on land; release both triggers first |

### Helicopter

| Control | Action |
| --- | --- |
| Right stick | Strafe |
| B or Y | Switch shells / missiles at cruising altitude; release both triggers first |
| Right / left trigger | Fire selected weapon at ground / air |

<!-- quest-controls:end -->

## Play

1. Start a Training game and select a map and vehicle. The playable island appears in front of you; your real table is
   visible through passthrough. It starts halfway through the zoom range. Hold a grip to move it, or both grips to
   resize and rotate it.
   Rotating the map by hand leaves the in-game menu in its existing room position and orientation; moving and resizing
   the tabletop still carries the menu.
2. Explore the island (with fog of war on, explore to reveal it). Find the enemy flag by destroying its flag building,
   collect the flag with the jeep, and drive the jeep back to your base.
3. Click the right stick while driving for chase view. Click again to return to the tabletop. Your head can look around.
   In chase view the dashboard (radar, fuel and ammo) rides on your left wrist.
   Chase stays behind your vehicle through driving, reversing and turns. Returning to tabletop places it close
   to your current vehicle without changing the map's rotation or saved zoom.
   Restoring chase after respawn recenters it to your current front, even if you turned during vehicle selection;
   subsequent head movement remains free.
4. In an ASV, release both triggers and press B or Y to lay a mine on land. Mines have a cooldown and arm after a delay.
   In an airborne helicopter, B or Y switches shells and missiles; release the button before firing.
5. Press X to pause and choose **Configure** for settings. Original uses the original's sprites; Open Fire uses its 3D
   graphics. The player's chosen team colour applies to their units. In **Configure → Screen**, turn on
   **Keep vehicle centered** to have the tabletop slide so your vehicle stays in the middle (it never turns or resizes
   the map). It follows only in tabletop view. With either follow setting, death smoothly pans the table to your own
   spawn and holds it there until the next vehicle comes up. Death in chase first returns to tabletop at the death
   location, then pans to spawn; chase resumes on the next deployment unless you change the view preference.
   Headset resolution is fixed at **110% on Quest 3** and **80% on Quest 2**. Both graphics modes use the same
   pre-option Quest default baseline (1.30× the runtime recommendation), so switching graphics never changes the eye
   resolution. Experimental resolution choices are removed and their saved values are ignored; other settings stay intact.
   The live mono/stereo buffer-reset path is removed. Other headsets retain the common 100% baseline.
   Headset frame timing is synchronized by the OpenXR compositor, so Quest settings have no VSync option.
   Startup shader warm-up now renders in an isolated offscreen world, never in front of your eyes;
   stereo-specific pipelines may still compile when first used on the headset.

**Fog of war** is a choice on the mission screen. Online hosts choose it, **On** by default, and every guest uses that
choice. Local Training, Tournament and computer settings remain separate and **Off** by default.
With it off, everyone sees the whole map, including the
computer. When on, each player always sees their full base and game objects in their own colour.
Ground and roads between your base's coloured structures are revealed too; enemy structures remain concealed.
Open Fire water and the sea floor obey the same exploration mask as its ground and objects.
Its fine ground/water grain is mip-filtered to avoid flickering when many texture samples fall inside a headset pixel.
Configure → Sound has saved **Master Volume**, **Music**, and **Sound Effects** sliders, applied immediately.
Effects are heard from your vehicle (your spawn while choosing another), independent of tabletop placement, zoom
or chase view. Your own engines and weapons stay consistent at the map's edges; distant sources still fade.
Master scales both categories without overwriting their levels. Music includes flag discovery/retrieval and
intro/victory/end-screen film soundtracks; effects include engines, weapons and explosions. Their On/Off controls
are independent. Flag cues play near their source level with effects temporarily reduced, while loud victory
soundtracks are attenuated to a common RMS target. A master peak limiter provides headroom; perceived balance
still needs listening in the headset.
The death skull follows the selected graphics: the imported PC skull animation in Original, and the 3D skull in Open Fire,
including after switching modes. The original artwork is read from your imported game files, not included in the APK.
**Configure → Info** explains the implemented vehicles, items and enemies in a scrollable guide.

To play against the computer, choose **Switch to vs computer** on the mission screen, select its skill and a two-player
map, choose your colour in the map options, then choose **Start**.
Training and VS Computer default to brown for you and green for enemies;
your chosen colour is saved for both modes, and green is unavailable because it belongs to the enemies.
This does not change your online colour selections.
For four-player online games, choose **Free-for-all** or **2v2** after selecting the lobby size.
In 2v2 everyone chooses Team A or Team B, two players per team. Each team has one shared colour, distinct from
the opposing team's; either teammate can choose it, and the opposing colour is greyed out.
The generator makes two shared home bases rather than four, with two distinct lifts per team in the same row,
four tiles (16 world units) apart so both teammates can deploy safely.
Each player returns to their own pad to choose another vehicle; their teammate's pad cannot return it, and there is no
transfer of an active vehicle. They draw from one shared fleet using the map's normal allowance per team, not separate
or doubled player allowances; each still drives their own deployed vehicle. Teammates share exploration with
fog enabled, can move their shared flag, and win together
by bringing the enemy flag to their shared base. Friendly fire is **on**; allied automated defences do not target teammates.
Teams are shown beside player names. Two- and three-player games and four-player free-for-all retain their existing rules.
**Configure → Controls → Left-hand mode** switches menu pointing to the left controller and the chase dashboard
to the right wrist. Driving, weapons, sticks and grips are unchanged; the default remains right-hand pointing.
The mode label shows the current mode; **Switch to training** returns to solo maps. With fog of war on, your units reveal the map as you
explore and the computer has its own persistent exploration, with 50% wider sight: 12 tiles around its home and ground
vehicles, 16.5 around its helicopter. It scouts unexplored ground and searches discovered flag buildings; it cannot
target your vehicle or flag on ground it has not explored. Your sight range is unchanged.
Its ground vehicles keep to the centre of narrow water crossings and avoid reversing into deep water during stuck recovery.
Flying a helicopter over surrounding **deep** sea continuously for more than **10 seconds** summons the existing
submarine and its homing missile, even inside the map boundary. Land, shallow water and inland lakes reset the timer.
The sea is identified from the game's deep-water subsquares connected to the outer map edge; shallow inland rivers
do not count. Other vehicles retain the existing four-second out-of-bounds submarine rule. Online, the host controls
the submarine and synchronizes it to guests.
Choose a ceasefire of **Off**, **1**, **3**, **5**, or **10 minutes**; a headset countdown shows when you can damage
the enemy.
Capture the enemy flag to mark a campaign map complete and unlock later levels. Winning by eliminating the enemy
fleet ends the match but does not count toward map completion.

## Internet multiplayer

On **Online → Host a game**, choose **2**, **3**, or **4** players. Three- and four-player matches have their own
generated-map setup rather than campaign maps, with selectable island, isthmus, bend and atoll shapes.
Guests use the same **Join game** code/address or network list, then
pick a free colour (or choose their team and its shared colour in 2v2); the first match starts when the lobby is filled
and the required choices are made.
The first to bring any enemy flag home wins.

After results choose **Return to lobby** to keep the connections, colours and teams.
The host chooses the next map, fog and ceasefire settings; every player chooses **Ready**, then the host chooses **Start**.
Changing the setup clears readiness. Each new round resets vehicles, fleet reservations, results and exploration;
late messages from the previous round are ignored. Three- and four-player lobbies remain generated-map-only.
**Hall of Fame** returns to this same lobby. **Leave lobby** disconnects only that player; the host leaving closes
the lobby for everyone, without host migration. Once the first match starts, membership is permanently locked:
new players are denied over code, address and LAN, including between rematches, and the code is no longer shown.
Leaving explicitly revokes that player's recovery; their seat cannot be filled by someone else. If a player leaves,
create a new lobby to change the participants.

Taking off the headset neutralizes your input without eliminating your player. Original members can automatically
recover a dropped connection using a private per-member key and fresh challenge, not their name or the public code.
Recovery keeps the assigned seat, team and colour, restores the current match or lobby, and keeps exploration
when returning to the same match. Your vehicle remains in the simulation and can still take damage while you are away.
The host's simulation depends on its application continuing to run; there is no host migration.
Recovery credentials stay only in the running app: quitting, force-stopping or Android killing it requires a new lobby.
Internet recovery also requires the original signalling room to survive. The service ends it after six hours or
loss of the host's signalling socket; established links may continue, but a new lobby is required if they then drop.
Real internet signalling and same-machine WebRTC recovery are tested; separate-headset/relay recovery remains unverified.

On the mission screen choose **Online**, then Host or Join and use the six-letter code. Each player needs a compatible
Quest build and their own matching imported PC game maps. Internet rendezvous and relay depend on an external service;
two physical headsets on separate networks have not yet been verified. LAN is also supported.
Each player who joins picks their colour (or team colour in 2v2); taken colours are greyed out.
All headsets must use the same compatible build. The 0.3.0 recovery protocol cannot join older Quest builds.

Select a text field to open the on-screen keyboard. Point at keys and press the right trigger; use **abc** to switch
from capitals to lowercase. Choose **Done** to close it, then choose **Connect**. The keyboard also works for player
names and other text fields.

Each headset has its own tabletop: with fog of war on, only your own base and vehicles reveal your map. Unexplored
units and map markers are hidden, and sounds from unexplored positions are suppressed. Exploration is local
presentation, not a network security boundary; it does not change the shared simulation. There is no split screen:
each player can independently switch between tabletop and chase with the right-stick click, keeping their own reveal.

## Updating and troubleshooting

- From 0.2.1 the headset can update itself: when a newer release is out, the mission screen shows **Update**
  (or use **Configure → Startup → Check now**). It downloads the APK from this project's GitHub releases, checks it
  against GitHub's SHA-256 and opens Android's installer for you to confirm; if Android says this app may not install
  unknown apps, allow it and try again. Your import and settings stay.
- To update by computer, install an update signed with the same key using `adb install -r` (or your sideloading tool's update option). Do not
  uninstall or clear app data if you want to keep your import and settings. Updating with `adb install -r` has been
  tested; the SideQuest update path has not. This build is signed with an Android debug key; a build signed with a
  different key cannot update it in place.
- If import fails, check that the ZIP is your PC release, is readable in the Android file picker, and that enough free
  space remains. The 3DO BIN cannot be used.
- If passthrough is unavailable, the game falls back to opaque VR. Recenter or move the table with the grips.
- If a mine or helicopter toggle does not respond, release both triggers first; the helicopter must have reached flight
  altitude and mines cannot be placed in deep water.
- If internet joining fails, verify both headsets have internet and compatible builds; the external rendezvous/relay
  service or restrictive networks may prevent a connection.

## Release checks

The **Meta Quest** export preset's `version/name` and `version/code` are authoritative. The enabled Quest release
plugin exports them as `quest_version.json`; both the in-game version label and updater read that metadata.
There is no separate Quest version to edit in `project.godot`. The desktop/network version remains independent.

Before publishing, run `tests/quest_updater_test.gd`, export the signed APK, and create the ZIP containing only
`OpenFire-Quest-MR.apk`. Run the gate below with Android build-tools on your PATH (or pass `-Aapt` and `-Apksigner`):

```powershell
.\tools\verify-quest-release.ps1 -Apk .\OpenFire-Quest-MR.apk -PreviousApk <previous-release.apk> -Zip .\OpenFire-Quest-APK.zip -Tag quest-v<version>
```

It rejects missing or mismatched exported version metadata, Android version/tag mismatches, non-increasing versions,
unexpected versionCode increments, changed package/signing key, wrong updater asset names and ZIP/APK differences.
Upload to a draft release, save its GitHub release JSON, and rerun with `-PublishedJson <file> -AllowDraft` to verify
the tag, uploaded asset sizes and SHA-256 digests **before** publishing. After publication, rerun against GitHub's
latest-release JSON without `-AllowDraft`. Do not publish if either pre-publication check fails.
