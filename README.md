# blaze_radio

A handheld radio for **Qbox** servers, built on **pma-voice**. Players carry the CellTowa **TX-9**, a black touch handheld with an APX-style screen, with a live member HUD, job-locked encrypted channels, and signal coverage from repeater towers across San Andreas.

Requires: `qbx_core`, `ox_lib`, `ox_inventory`, `ox_target`, `oxmysql`, `pma-voice`. Notifications go through `lib.notify`.

## Features
- One handheld for everyone: the TX-9. Black touch case with a big black-glass screen in the APX style: zone, a big channel number and the channel name on top, the talk banner, who is on the channel (talkers lit green), four touch tiles (Scan, Presets, Channel, Signal) and LIST / MENU soft keys, the oval button under the screen as Back, the channel name always shows whole (it shrinks, then wraps onto two lines), two working knobs on top with the orange emergency button between them, and a status LED in the window on the right of the top bezel (red: you transmit; green: someone talks; blinking green: talk on a scanned channel; red/orange flash: emergency; amber breathing: charging; green: charged; amber blink: low battery; fast red blink: critical battery; slow green blink: on and idle). MENU > Settings switches the screen between dark and light mode, sets the brightness (5 steps, saved per player) and has Power off (the volume knob also clicks the radio off and on). Menu pages fill the screen (bigger rows on short pages) and the Channel page has an on-screen number pad. The Blaze Scriptworks flame mark is pressed into the round emblem in the case colour. The case image comes from mm_radio (GPL-3.0). When the radio powers on, the LED sweeps once through the rainbow.
- Power-on boot screen with a short chirp when the radio joins a channel from off.
- Talking animation while push-to-talk is held. With [Pazeee_NewRadioEmotes](https://forum.cfx.re/t/hand-held-radio-emote/5206970) running, players pick one of its styles (handheld with the radio prop, shoulder mic, chest mic, earpiece, watch). Without it, the character holds the GTA radio prop. Replaces pma-voice's own radio animation.
- Screen style and case colour (MENU > Settings): **Style** switches between Cards (the default, `Config.ScreenStyle`) and Classic (stacked cards: My unit, the channel card with zone, name, star, lock and the talk line, the tiles, who is on the channel, and a Night / Brightness / Settings row; the status bar shows the time). **Case** switches the frame between black and lime; until a player picks, they get their job's colour from `Config.CaseColor` (fire and EMS: lime). Saved per player.
- Radio list editor (MENU > Radio list): opens right on the member list outside the radio. Drag it to move it, scroll on it or use the slider to resize it (50-150%), pick how many rows (3-30), show or hide it, Reset, Done. Saved per player.
- Power button: the round key on the left of the top bezel. Tap to turn the radio on, hold to turn it off. Its LED ring follows the status LED (colour and blink) and the lit part of the ring is the battery left.
- Channel list (CH tile or MENU > Channels): every channel you can join, with how many people are on each. Tap one to join it. Tap ☆ to favourite it (★ FAV tab), or tap the star next to the channel number on the home screen. Favourites are saved per character; the first time, your job's channels start starred. "Enter a number" at the bottom still lets you type any channel.
- Signal finder (`/radiosignal` or MENU > Signal finder): works like a metal detector. The radio beeps faster and higher the stronger the signal, a meter at the top of the screen shows strength, your best reading and which way the tower is, the map shows every tower's coverage as a circle (yours in green), and your character holds the radio out and sweeps it side to side. Started from the radio (SIGNAL tile or MENU > Signal finder) it is a mini-game on the radio screen: the radio stays up and lets go of the mouse, a radar arrow points at the nearest tower relative to where you look, the blip shows how far, WARMER / COLDER / HOT tells you if you are getting closer, and facing the tower with 4 bars fills a lock ring. Lock on to get your time and best time (saved), then the radio puts itself away. Backspace goes back to the radio screen, Esc stops it and puts the radio away (Esc does not open the pause menu while the game runs); the radio key also stops it.
- Holding the radio: while the handheld is open, your character holds the radio prop and looks at it, so others can see you using it. It pauses while you talk.
- Channels 1 to 500, with decimals allowed (for example 3.5).
- Job-locked channels, enforced on the server with pma-voice's `addChannelCheck`. Players are dropped from a locked channel when they go off duty or lose the job.
- A live HUD (top right) that lists who's on the channel. Each member's dot lights up while they talk, and the radio screen shows `RX: <call sign>`.
- Channel presets on keypad keys 1–9, saved per character.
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
- Placed towers: admins put GTA masts and dishes on any building with `/radiotowers`. They're saved in the database and work like the built-in towers.
- Channel builder (`/radiochannels`): add, edit, renumber and remove channels, pick which jobs can join or only listen with scan, encryption, unit blips and tower-free channels. Set default keypad presets per job (and send them to everyone on duty now). Saved in the database and applied live, including the pma-voice channel locks. config.lua stays as it is; anything can be reset to it.
- Base stations: desk radios admins place in stations (`/radiochannels` > Base stations) with any GTA prop. Use one with ox_target (Use base station): no handheld or battery needed, always full signal, works when towers are down. A console menu switches between the station's channels and shows who is on. Walk away and you go back to your handheld's channel. Room speaker: people near the desk hear its channel quietly without a radio. Antenna: each base station is a small tower (500 m by default). Standing near one charges your handheld.
- In-game tower editing (`/radiotowers`): change any tower's range, turn built-in towers off, set where people reach them, and tune signal strength (bar levels, building penalty, vehicle boosts). Saved in the database; config.lua stays as it is and "Reset to config.lua" undoes it.
- Tower info: open a tower in `/radiotowers` or target one (ox_target) to see its status, your signal from it where you stand, distance and range, whether you're linked to it, and how many radios are linked right now.
- Tower sabotage: civilians with a `tower_toolkit` target a tower, pass a skill check and take it offline for 10 minutes. Police get an alarm and a blip, police and mechanics can repair it early on the spot, and there's a cooldown per tower and per player.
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

The `blaze_radio_profiles`, `blaze_radio_towers` and `blaze_radio_settings` tables are created automatically on first start. `/radiotowers` is for `group.admin` (change `Config.TowerPlacement.Admin`).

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
| **Hold 1–9** (keypad or number keys) | Save the current channel as a preset in that slot (a green dot marks saved keys) |
| **Tap 1–9** | Jump to that preset. On an empty key, it starts typing a channel instead |
| **Keypad** (or number keys) | Type a channel and press **#** / **OK** / Enter. Start with **#** to type a channel that begins with a saved key. **✱** is the decimal point (# 3 ✱ 5 # = CH 3.5) |
| **MENU** | Presets (jump or clear), scan, channel, nickname, talk style, move / resize, or power off. ▲ / ▼ and **OK** move through it |
| Left softkey (•) | Show or hide the member list on the HUD |
| Middle softkey (••) | Scan on or off |
| Right softkey (•••) | MENU |
| Side keys by the 4-way (○ / ● …) | Home (closes the menu or clears typing), scan, list, menu, depending on the model |
| `/radioanim` (or MENU > Talk style) | Pick your talking animation (saved on your PC) |
| Orange top button | Emergency: alerts your channel with your call sign and location (30 s cooldown) |
| `/radiobattery` | Your battery level (also on the screen) |
| `/radioscan` (or MENU > Scan) | Turn scan on or off (saved). Scans your presets |
| `/radiohud` | Show or hide the HUD (saved) |
| `/radiolayout` | Move and resize the radio and the member list: drag to move, scroll to resize (50 to 150%), **Reset** puts them back. Saved on your PC |
| `/radiosignal` | Signal finder on or off (beeps, meter, sweep) |
| `/radiosignal info` | Text report: your bars, linked tower, nearest tower and coordinates |
| `/repeater` | Raise or lower the mobile repeater (driver seat of a command vehicle) |
| `/radiochannels` | Admin: channel builder (channels, who can join or scan, default presets per job) |
| `/radiotowers` | Admin: place, edit, teleport to and delete towers, change built-in tower ranges, on/off and access spots, change signal strength, bring sabotaged towers back. Placing: aim at a roof, mouse wheel rotates (Shift = fine), Page Up/Down raises or lowers, Enter places, Backspace cancels |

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
- `Config.Tones`: talk-permit, busy and end-of-transmission tones, and their volume.
- `Config.Stations`: base stations (use and stay distance, room speaker range and volume, antenna range, charging, desk props).
- `Config.Builder`: who can use `/radiochannels`. `Config.JobPresets`: default presets per job (easier in game).
- `Config.Sabotage`: on or off, the item, who can't sabotage, how long a tower stays down, cooldowns, the skill check, who gets the alarm and who can repair.
- `Config.SignalFinder`: on or off, beeps, the sweep (angle and speed), timeout, and the animation (Pazeee "bad signal" style or the GTA fallback). Off = `/radiosignal` shows a text report instead.
- `Config.HoldAnim`: on or off, and the animation and prop shown while the radio is open.
- `Config.ManDown`: on or off, which jobs, the countdown and the cancel key.
- `Config.Talkaround`: on or off, and the direct range.
- `Config.UnitBlips`: on or off, update rate and blip look. Turn it on per channel with `blips = true` in `Config.Channels`.
- `Config.Boot`: the power-on screen and its chirp, each on or off.
- `Config.TalkAnim`: the talking animation on or off, whether to use Pazeee_NewRadioEmotes, the default style, the GTA-prop fallback, and `WeakSignal` (the Pazeee "bad signal" style played automatically at 1 bar). `Config.PazeeeStyles` lists the Pazeee styles and their prop placement.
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
- **Optional:** [Pazeee_NewRadioEmotes](https://forum.cfx.re/t/hand-held-radio-emote/5206970) for the talking animations.

## License
GPL-3.0. See [LICENSE](LICENSE).
