# Open Fire Quest

Play Return Fire on **Meta Quest 3** as a mixed-reality tabletop battlefield, or switch to a vehicle-follow chase view.
This standalone Quest adaptation works on Quest 3; it does not need a PC running the game.
Choose the original game's imported graphics or Open Fire's 3D models.

An unofficial fan adaptation of [Open Fire](https://github.com/second-voyage/openfire), the Godot remake of
Return Fire. Not affiliated with or endorsed by the Return Fire rights holders or Open Fire's authors.

## Install and import

1. Download **OpenFire-Quest-MR.apk** from the [latest Quest release](https://github.com/TheKingChava/openfire-quest/releases/latest).
2. Enable Quest developer mode, connect a USB data cable and accept USB debugging in the headset.
   Sideload with your usual Quest tool, or Android platform-tools:

   ```text
   adb install -r OpenFire-Quest-MR.apk
   ```

3. Copy **your own PC Return Fire ZIP** to the headset's **Download** folder.
4. Start Open Fire from the headset's app library, choose **Select ZIP**, and select that archive.
   Wait for import to finish; later launches reuse the imported files.

**Original game data is required and is not included.** A PC game ZIP has been tested; the 3DO BIN is unsupported.
Leave room for the ZIP, extraction and imported data. Import leaves your original archive unchanged.

To update, use the in-game **Update** option when offered, or **Configure → Startup → Check now**, then confirm
Android's installer. You can also sideload the new APK with `adb install -r`.
**Do not uninstall or clear app data** if you want to keep imported files, progress and settings.

## Play with Touch controllers

Start with **Training** or **VS Computer**. Destroy enemy flag buildings, collect their flag in a jeep and bring it
back to your own base. Return to your own lift to swap vehicles.

| Control | Action |
| --- | --- |
| Point + right trigger | Select a menu item |
| Left stick | Drive; in tabletop view, movement is relative to your view |
| Right stick | Tank turret / helicopter strafe; scroll pointed menus |
| Right / left trigger | Primary / secondary weapon |
| B or Y | Vehicle-specific action; release both triggers first for ASV mines or helicopter weapon switching |
| Either grip | Move the tabletop onto your real table |
| Both grips | Resize and rotate the tabletop |
| Right stick click | Switch between tabletop and chase while driving |
| X | Pause; open Configure |
| A or X | Back in menus |

Place the battlefield with the grips; it is not automatically anchored to a physical table.
Chase uses opaque VR, with your dashboard on your wrist, and your head remains free to look around.
**Configure → Controls → Left-hand mode** swaps menu pointing and the dashboard wrist, not driving or weapon bindings.
Configure also has graphics, vehicle-centering and independent Master/Music/Sound Effects settings.

See the [Quest guide](docs/QUEST.md) for controller diagrams, vehicle actions, setup and troubleshooting.

## Online matches

- Host a fixed-size **2-, 3- or 4-player** lobby. Guests join with the host's code, LAN list or address.
  Everyone must join and choose their colour before the first match. Three- and four-player games use generated maps.
- Four players can choose **free-for-all** or **2v2**. Teammates share a base, colour, flag, exploration and vehicle fleet,
  with two separate adjacent lifts and independently driven vehicles. Friendly fire is on.
- The host chooses fog of war, **On** by default. Guests use the host's setting.
- After results, return to the same lobby. The host chooses the next map/settings, everyone readies, and the host starts.
- Membership locks permanently after the first match and the code is hidden, including between rematches.
  No late joiners or replacement players. Leaving explicitly gives up your seat; the host leaving closes the lobby.

Everyone needs **0.3.0-compatible Quest builds** and their own matching imported PC data; older Quest protocols cannot join.
Each player has their own tabletop and can independently switch views.

Removing the headset neutralizes controls. Original members can recover dropped connections while their apps and the
original host room survive; vehicles remain vulnerable while players are away. There is no host migration.
Quitting or Android killing the app requires a new lobby. Internet recovery also needs the external signalling room,
which expires after six hours or host signalling loss. Real internet signalling and same-machine WebRTC recovery
are tested; separate-headset/network and TURN relay recovery remain unverified.

## War (private test)

Choose **New game → War**, then solo or host an online match with up to four humans.
Army/map presets are20v20/small,35v35/medium,40v40/large and50v50/War-sized. Humans choose either team;
bots fill the selected roster. Each team has a finite pool of three times its field size, split evenly
across jeep, tank, ASV and helicopter.

Choose one of ten team respawn points, then a vehicle. Points are exclusive and have a five-second cooldown.
Friendly fire is off. Win by destroying all three enemy flag buildings, returning any enemy flag to the
separate home base, or exhausting the enemy's reserve and field units. War is not a published release;
Quest performance and headset testing are still required.

## Devices and limitations

**Quest 3 is the tested headset.** Quest 2 has a lower fixed rendering-resolution setting, but its gameplay and
performance have not been verified on hardware. Passthrough falls back to opaque VR when unavailable.
Internet joining depends on the external rendezvous/relay service and network conditions.

## Source and credits

The Quest Android export preset is **Meta Quest**, using Godot 4.8.
See [development documentation](docs/DEVELOPMENT.md) for source setup and tests.

Open Fire is free software under [GNU GPL version 3](LICENSE). This adaptation preserves upstream attribution;
see [CREDITS.md](CREDITS.md) for authors and third-party notices. Fonts retain their SIL Open Font License,
and vendor/controller assets retain their own notices.
The source includes tables derived from Return Fire; its original maps, art, sounds, music and films come only
from the player's own copy, not from the APK.
