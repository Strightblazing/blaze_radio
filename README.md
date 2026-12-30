# blaze_radio

A handheld radio for **Qbox** servers, built on **pma-voice**. Players carry the CellTowa **TX-9**, a touch handheld with a card-style screen, a live member list, job-locked encrypted channels, and signal coverage from repeater towers across San Andreas.

Requires: `qbx_core`, `ox_lib`, `ox_inventory`, `ox_target`, `oxmysql`, `pma-voice`. Notifications go through `lib.notify`.

## Features
- One handheld for everyone: the TX-9, a touch case with two working knobs on top (channel and volume / on-off), the orange emergency button between them, a round power button with an LED ring, a status LED, and the oval key under the screen as Back. Black by default, lime for fire and EMS. The Blaze Scriptworks flame mark is pressed into the round emblem. The case image comes from mm_radio (GPL-3.0).
- Cards screen (the default): a status bar with the time, a My unit card, the channel card (channel number, zone, the full channel name, a favourite star, a lock when encrypted, and the talk line with a coloured edge: green when someone talks, red when you talk, orange for an emergency), the Scan / Preset / CH / Signal tiles, who is on the channel (talkers lit green, the list scrolls), and a Night / Brightness / Settings row above the LIST / MENU keys. The Classic screen (a big channel number and name, black glass) is one tap away in Settings.
- Status LED (the window on the right of the top bezel) and the power ring show the same state: red when you transmit, green when someone talks, blinking green for talk on a scanned channel, red/orange flash for an emergency, amber breathing while charging, amber / fast red blinks for low / critical battery, a slow green blink when idle, and a rainbow sweep when the radio powers on. The lit part of the power ring is the battery left.
- Three radios to pick from (MENU > Settings > Case), each with its own screen: the TX-9 touch radio (black or lime), the RG-4 Rugged (wide colour screen with Menu / Preset / List soft keys, call keys, d-pad and P1 / P2 presets) and the LC-2 County (green two-line LCD with soft keys and arrows). Every key on the case works.
- MENU > Settings: Style (Cards / Classic), Case (TX-9 Black / TX-9 Lime / RG-4 Rugged / LC-2 County), dark or light mode, brightness (5 steps) and Power off. Saved per player. Menu pages fill the screen and the Channel page has an on-screen number pad.
- Power-on boot screen with a short chirp when the radio joins a channel from off.
- Talking animation while push-to-talk is held. With Pazeee's [New Radio Emote Pack](https://forum.cfx.re/t/new-radio-emote-pack/5343290) (`Pazeee_NewRadioEmotes`) running, players pick one of its styles (handheld with the radio prop, shoulder mic, chest mic, earpiece, watch). Without it, players get the free walkie-talkie animation (`ultra@walkie_talkie`, streamed by scully_emotemenu and rpemotes) if a resource streams it, plus GTA's own styles that need nothing installed (handheld to mouth, handheld to ear, shoulder radio). The best one available is the default (`Config.TalkAnim.Default` / `FreeDefault`), and a style whose pack isn't running is hidden. Replaces pma-voice's own radio animation.
- Defaults for players who have not picked yet: `Config.ScreenStyle` (Cards) and `Config.CaseColor` (per job: fire and EMS get lime).
- Radio list on / off (MENU > Settings > Radio list, or `/radiohud`): hides or shows the whole member list outside the radio. Saved per player. The LIST key brings it back too.
- Radio list editor (MENU > Radio list): opens right on the member list outside the radio. Drag it to move it, scroll on it or use the slider to resize it (50-150%), pick how many rows (3-30), show or hide it, Reset, Done. Saved per player.
- Power button: the round key on the left of the top bezel. Tap to turn the radio on, hold to turn it off. Its LED ring follows the status LED (colour and blink) and the lit part of the ring is the battery left.
- Channel list (CH tile or MENU > Channels): every channel you can join, with how many people are on each. Tap one to join it. Tap ☆ to favourite it (★ FAV tab), or tap the star next to the channel number on the home screen. Favourites are saved per character; the first time, your job's channels start starred. "Enter a number" at the bottom still lets you type any channel.
- Signal finder (`/radiosignal` or MENU > Signal finder): works like a metal detector. The radio beeps faster and higher the stronger the signal, a meter at the top of the screen shows strength, your best reading and which way the tower is, the map shows every tower's coverage as a circle (yours in green), and your character holds the radio out and sweeps it side to side. Started from the radio (SIGNAL tile or MENU > Signal finder) it is a mini-game on the radio screen: the radio stays up and lets go of the mouse, a radar arrow points at the nearest tower relative to where you look, the blip shows how far, WARMER / COLDER / HOT tells you if you are getting closer, and facing the tower with 4 bars fills a lock ring. Lock on to get your time and best time (saved), then the radio puts itself away. Backspace goes back to the radio screen, Esc stops it and puts the radio away (Esc does not open the pause menu while the game runs); the radio key also stops it.
- Holding the radio: while the handheld is open, your character holds the radio prop and looks at it, so others can see you using it. It pauses while you talk.
- Channels 1 to 999 (`Config.MaxChannel`), with decimals allowed (for example 3.5).
- Job-locked channels, enforced on the server with pma-voice's `addChannelCheck`. Players are dropped from a locked channel when they go off duty or lose the job.
- A live HUD (top right) that lists who's on the channel. Each member's dot lights up while they talk, and the radio screen shows `RX: <call sign>`.
- Channel presets in slots 1–9 (number keys or the PRESET tile), saved per character.
- Scan mode: listen to your preset channels while you stay on your own. When someone talks on a scanned channel you hear them (radio effect) and the screen shows who and where. Push-to-talk always goes to your own channel. Locked channels can only be scanned by jobs allowed on them, or by jobs in that channel's `scan` list (by default EMS/fire can listen to Police Ops 1, and police can listen to EMS Ops 1).
- Radio nicknames, saved in the database. Call signs come from the Qbox `callsign` metadata.
- Tower coverage: the radio links to the nearest of 8 lore repeater sites. A weak signal brings static and choppy audio. With no signal you can't transmit or hear the channel. Buildings, tunnels and water cut the signal too.
- Mobile repeaters: on-duty units park a command vehicle and raise its mast (ox_target or `/repeater`). It works as a tower (about 1500 m) until the vehicle moves, the engine stops or the unit goes off duty. Radios linked to it show `RPT · <call sign>`.
- Jammers: a `radio_jammer` item anyone can place. Radios within 75 m get no signal (`JAMMED`) and radios just outside it get heavy static. The battery lasts 10 minutes. The owner can pick it up, and police can disable it.
- Battery: drains while you're on a channel (faster while you talk) and shows on the screen. Warnings and a beep at low and critical. At 0 the radio shuts off until you use a spare `radio_battery` or charge it in an emergency vehicle with the engine running. `Config.Battery.Enabled = false` turns it all off.
- Emergency button: the orange key on top alerts everyone on your channel with your call sign, a tone, a red banner and a flashing map blip at your location.
- Man down: when someone on a channel goes down (Blaze Medical, qbx_medical or plain GTA death), the radio counts down 15 seconds (press E to cancel) and then sends a MAN DOWN alert to the channel, with a map blip.
- Radio tones: a talk-permit beep when you key up, a busy tone if someone else is already talking, and an end-of-transmission chirp when someone else lets go.
- Talkaround: with no tower signal (and no jammer), radios still reach each other directly within 400 m on the same channel, with static. The screen shows `TALKAROUND`.
- Unit locations: on channels with `blips = true` (the LEO, fire and EMS channels by default), members see each other on the map with call signs and heading.
- Placed towers: admins put GTA masts and dishes on any building with `/radiotowers`. They're saved in the database and work like the built-in towers. Each prop has its own range (big lattice masts and dishes 3 km down to rooftop aerials 600 m, set in `Config.TowerPlacement.Props`), and placed towers can be turned off and on.
- Map tower locator (`/radiolocate`, admin debug): marks the masts and dishes already on the GTA map around you with blips and 3D labels and lists them with their range. Masts that are part of a map building can't be found by a scan: use **Aim at a mast** in its menu, point at one and press E. Click one to teleport to it, then make it a radio tower with its prop's range (no new prop: it uses the map's own mast), show its range on the map, or turn its signal off and on. Run the command again to turn it off.
- Channel builder (`/radiochannels`): add, edit, renumber and remove channels, pick which jobs can join or only listen with scan, encryption, unit blips and tower-free channels. Set default presets per job (and send them to everyone on duty now). Saved in the database and applied live, including the pma-voice channel locks. config.lua stays as it is; anything can be reset to it.
- Base stations: desk radios admins place in stations (`/radiochannels` > Base stations) with any GTA prop. Use one with ox_target (Use base station): no handheld or battery needed, always full signal, works when towers are down. A console menu switches between the station's channels and shows who is on. Walk away and you go back to your handheld's channel. Room speaker: people near the desk hear its channel quietly without a radio. Antenna: each base station is a small tower (500 m by default). Standing near one charges your handheld.
- In-game tower editing (`/radiotowers`): change any tower's range, turn built-in towers off, set where people reach them, and tune signal strength (bar levels, building penalty, vehicle boosts). Saved in the database; config.lua stays as it is and "Reset to config.lua" undoes it.
- Tower info: open a tower in `/radiotowers` or target one (ox_target) to see its status, your signal from it where you stand, distance and range, whether you're linked to it, and how many radios are linked right now.
- Tower sabotage: civilians with a `tower_toolkit` target a tower and beat the panel bypass mini-game to take it offline for 10 minutes. Stage 1: crack the access code (every digit different; ● right digit right spot, ○ right digit wrong spot; 7 tries, 90 s). Stage 2: turn the wire pieces so the tower feed reaches the dummy load (45 s). The server makes the puzzle and checks every answer. Failing trips a tamper alarm for police and locks you out for 5 minutes; Esc twice backs off (lockout, no alarm). `Config.Sabotage.Puzzle` tunes it, or turns it off for the old skill check. Police get an alarm and a blip, police and mechanics can repair it early on the spot, and there's a cooldown per tower and per player.
- The radio is an `ox_inventory` item. Players who drop, store or lose it are disconnected from the channel.

## Install
1. Put `blaze_radio` in your resources folder.
2. Add this to `ox_inventory/data/items.lua`. If you already have a `radio` item, replace it:
   ```lua
   ['radio'] = {
       label = 'Radio',
       weight = 1000,
       stack = false,
       close = true,
       description = 'Handheld radio',
       client = { export = 'blaze_radio.useRadio' },
       allowArmed = true,
   },
   ```
3. Add the jammer and spare battery items too:
   ```lua
   ['radio_jammer'] = {
       label = 'Radio Jammer',
       weight = 2500,
       stack = true,
       close = true,
       description = 'Blocks radio signals nearby',
       client = { export = 'blaze_radio.useJammer' },
   },
   ['tower_toolkit'] = {
       label = 'Tower Toolkit',
       weight = 1500,
       stack = true,
       close = true,
       description = 'Bolt cutters and a panel key. Not for honest work.',
   },
   ['radio_battery'] = {
       label = 'Radio Battery',
       weight = 150,
       stack = true,
       close = true,
       description = 'Spare battery for a handheld radio',
       client = { export = 'blaze_radio.useBattery' },
   },
   ```
4. In `server.cfg`, start it after pma-voice and ox_inventory:
   ```
   ensure blaze_radio
   ```
5. Stop any other radio resource (for example qbx_radio or mm_radio).

The `blaze_radio_profiles`, `blaze_radio_towers`, `blaze_radio_stations` and `blaze_radio_settings` tables are created automatically on first start (no SQL to run). `/radiotowers` is for `group.admin` (change `Config.TowerPlacement.Admin`).

## Default channels
| Channel | Name | Who can join |
|---|---|---|
| 911 | Dispatch | Police + EMS/fire |
| 912 | Police Ops 1 | Police (EMS/fire can scan it) |
| 913 | Police Ops 2 | Police |
| 914 | EMS Ops 1 | EMS/fire (police can scan it) |
| 915 | EMS Ops 2 | EMS/fire |
| 916 | Joint Operations | Police + EMS/fire |
| 917 | TAC 1 | Police |
| 918 | TAC 2 | Police |
| 919 | Command | Police + EMS/fire |
| 920 | Police Training | Police |
| 921 | EMS Training | EMS/fire |
| 10 | Tow / Mech | mechanic, tow |
| 20 | Public Simplex | everyone |

Police = Qbox job type `leo` (police, bcso, sasp); EMS/fire = type `ems` (ambulance, firefighter). Every other channel from 1 to 500 is open. Change them in `Config.Channels` or in game with `/radiochannels`.

## Controls
| Key / command | What it does |
|---|---|
| Use the item, or **F10** | Open or close the handheld (ESC also closes it) |
| pma-voice radio key | Push to talk (unchanged) |
| **Channel knob** (scroll, drag or click a side; or arrow keys) | Step through channels you're allowed on. While the radio is off it only sets the channel it turns on to |
| **On / off / volume knob** (scroll, drag or click a side) | Volume 1 to 10 (saved), with a volume bar on the screen. Down past 1 clicks the radio off; up while off turns it on |
| **Power button** (round key, left of the top bezel) | Tap to turn the radio on; hold it to turn it off |
| **Hold 1–9** (number keys) | Save the current channel as a preset in that slot |
| **Tap 1–9** | Jump to that preset. On an empty slot, it starts typing a channel instead |
| **Number keys** | Type a channel and press Enter (**.** for decimals: 3.5). The Channel page also has an on-screen number pad |
| **Tiles** | SCAN (on / off), PRESET (preset list), CH (channel list with favourites), SIGNAL (signal finder game) |
| **LIST** | Show or hide the member list outside the radio |
| **MENU** | Presets, Scan, Channels, Nickname, Signal finder, Talk style, Settings, Radio list, Move / resize. ▲ / ▼ and Enter move through it |
| **Back** (oval key under the screen) | One step back: menu page, menu, then clears a typed channel |
| Signal finder game | **Backspace** back to the radio, **Esc** stop and put the radio away |
| `/radioanim` (or MENU > Talk style) | Pick your talking animation (saved on your PC) |
| Orange top button | Emergency: alerts your channel with your call sign and location (30 s cooldown) |
| `/radiobattery` | Your battery level (also on the screen) |
| `/radioscan` (or MENU > Scan) | Turn scan on or off (saved). Scans your presets |
| `/radiohud` | Show or hide the radio list (saved). Off when `Config.RadioList = false` |
| `/radiolayout` | Move and resize the radio and the member list: drag to move, scroll to resize (50 to 150%), **Reset** puts them back. Saved on your PC |
| `/radiosignal` | Signal finder on or off (beeps, meter, sweep) |
| `/radiosignal info` | Text report: your bars, linked tower, nearest tower and coordinates |
| `/repeater` | Raise or lower the mobile repeater (driver seat of a command vehicle) |
| `/radiochannels` | Admin: channel builder (channels, who can join or scan, default presets per job) |
| `/radiotowers` | Admin: place, edit, teleport to and delete towers, change built-in tower ranges, on/off and access spots, change signal strength, bring sabotaged towers back. Placing: aim at a roof, mouse wheel rotates (Shift = fine), Page Up/Down raises or lowers, Enter places, Backspace cancels |
| `/radiolocate` | Admin debug: find masts and dishes on the map near you (blips and labels), see their range, click one to teleport, make it a tower, turn it off or on. Run again to stop. |

## Configuration (`config.lua`)
- `Config.Channels`: labels, allowed jobs (job names or Qbox job types such as `leo` and `ems`), `encrypted`, `ignoreTowers` for channels that work anywhere, and `scan` for extra jobs that may listen in with scan mode.
- `Config.Scan`: turn scan on or off, and the scanned audio volume.
- `Config.Towers`: tower locations and ranges. The coordinates are approximate. Use `/radiosignal info` in game to fine-tune them.
- `Config.Signal`: turn coverage on or off, and tune the vehicle boosts, the indoor penalty and the static.
- `Config.Repeaters`: command vehicle spawn codes, jobs, range, deploy time, how far the vehicle can move.
- `Config.Jammers`: radius, static fringe, battery time, prop, which jobs can disable them, and whether DIRECT channels get jammed.
- `Config.TowerPlacement`: admin ace, default range, prop draw distance and the prop list in the picker (any GTA model name also works).
- `Config.AgencyTags`: the agency shown on the radio's screen (zone line), by job.
- `Config.Battery`: on or off, drain rates, warning levels, the spare item, swap time, and which vehicles charge (classes, spawn codes or any vehicle).
- `Config.Emergency`: on or off, cooldown, how long the alert and blip last, the alert tone and the blip look.
- `Config.Tones`: talk-permit, busy and end-of-transmission tones, and their volume. `PmaVoiceClicks = false` (default) mutes pma-voice's own mic clicks so push-to-talk doesn't play two sounds; `true` leaves them alone. Restart the server after changing it.
- `Config.Stations`: base stations (use and stay distance, room speaker range and volume, antenna range, charging, desk props).
- `Config.Builder`: who can use `/radiochannels`. `Config.JobPresets`: default presets per job (easier in game).
- `Config.Sabotage`: on or off, the item, who can't sabotage, how long a tower stays down, cooldowns, the panel bypass mini-game (`Puzzle`: code length and tries, grid size, time limits, fail lockout, tamper alarm) or the old skill check, who gets the alarm and who can repair.
- `Config.SignalFinder`: on or off, beeps, the sweep (angle and speed), timeout, and the animation (Pazeee "bad signal" style or the GTA fallback). Off = `/radiosignal` shows a text report instead.
- `Config.HoldAnim`: on or off, and the animation and prop shown while the radio is open.
- `Config.ManDown`: on or off, which jobs, the countdown and the cancel key.
- `Config.Talkaround`: on or off, and the direct range.
- `Config.UnitBlips`: on or off, update rate and blip look. Turn it on per channel with `blips = true` in `Config.Channels`.
- `Config.Boot`: the power-on screen and its chirp, each on or off.
- `Config.TalkAnim`: the talking animation on or off, whether to use Pazeee_NewRadioEmotes, the default style, the GTA-prop fallback, and `WeakSignal` (the Pazeee "bad signal" style played automatically at 1 bar). `Config.PazeeeStyles` lists the Pazeee styles and their prop placement.
- `Config.ScreenStyle`: the screen style players start with (`cards` or `classic`). They can switch in MENU > Settings.
- `Config.CaseColor`: the case players start with, per job name or Qbox type: `black` or `lime` (TX-9), `rugged` (RG-4) or `county` (LC-2). Fire and EMS get lime.
- `Config.RadioList`: `false` turns off the radio list (the member box outside the radio) for everyone, along with its menu entries and `/radiohud`.
- `Config.MaxHudRows`: how many rows the member list outside the radio shows. Players can change theirs in MENU > Radio list.
- `Config.RadioScale`: the handheld's starting size on screen. Players can change their own with `/radiolayout`.

## Logs

Channel joins, emergencies and man-down alerts, nickname changes, mobile repeaters, jammers (placed, picked up, disabled, battery dead), placed towers,
emergencies and batteries go to the ox_lib logger (Datadog, Fivemanage, Grafana Loki through the `ox:logger` convar),
Discord and/or the console (`Config.Logs`). Discord needs the webhook in **server.cfg**, never in config.lua:

```
set blaze_radio_webhook "https://discord.com/api/webhooks/..."
```

Discord logging turns on by itself once that's set (`Config.Logs.discord.enabled = 'auto'`). Every embed is titled
`Blaze Radio · <event>`. Turn single events off in `Config.Logs.events` (`channel` is the busiest). Admins can send a
test log with `/radiolog`.

On start the console shows the Blaze Scriptworks banner and checks GitHub for a newer release (`Config.VersionCheck`).

## Credits
- **Made by S. Blaze ([Blaze Scriptworks](https://github.com/Strightblazing)).** Code, the screen, the TX-9 design and the flame logo. (CellTowa is the in-game phone carrier from GTA V.)
- **Radio case image:** from [mm_radio](https://github.com/SOH69/mm_radio) by Master Mind, GPL-3.0 (`html/housings/case.webp`). Thank you!
- **Built on:** [pma-voice](https://github.com/AvarianKnight/pma-voice) (voice and radio audio), [ox_lib](https://github.com/overextended/ox_lib) (notifications, menus, callbacks), [Qbox](https://github.com/Qbox-project/qbx_core) and [ox_inventory](https://github.com/overextended/ox_inventory).
- **Optional:** Pazeee's [New Radio Emote Pack](https://forum.cfx.re/t/new-radio-emote-pack/5343290) (paid, [pazeee.tebex.io](https://pazeee.tebex.io/), resource `Pazeee_NewRadioEmotes`) for the talking animations. All 16 of its animations are used: 14 talk styles in the picker, plus the "bad signal" and "broken" ones played automatically.

## License
GPL-3.0. See [LICENSE](LICENSE).
