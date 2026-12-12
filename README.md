# blaze_radio

A handheld radio for **Qbox** servers, built on **pma-voice**. Players carry the **CellTowa PX-7**, a lore-style handheld with a live member HUD, job-locked encrypted channels, and signal coverage from repeater towers across San Andreas.

Requires: `qbx_core`, `ox_lib`, `ox_inventory`, `oxmysql`, `pma-voice`. Notifications go through `lib.notify`.

## Features
- Channels 1 to 500, with decimals allowed (for example 3.5).
- Job-locked channels, enforced on the server with pma-voice's `addChannelCheck`. Players are dropped from a locked channel when they go off duty or lose the job.
- A live HUD (top right) that lists who's on the channel. Each member's dot lights up while they talk, and the radio screen shows `RX: <call sign>`.
- Radio nicknames, saved in the database. Call signs come from the Qbox `callsign` metadata.
- Tower coverage: the radio links to the nearest of 8 lore repeater sites. A weak signal brings static and choppy audio. With no signal you can't transmit or hear the channel. Buildings, tunnels and water cut the signal too.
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
3. In `server.cfg`, start it after pma-voice and ox_inventory:
   ```
   ensure blaze_radio
   ```
4. Stop any other radio resource (for example qbx_radio or mm_radio).

The `blaze_radio_profiles` table is created automatically on first start.

## Controls
| Key / command | What it does |
|---|---|
| Use the item, or **F10** | Open or close the handheld (ESC also closes it) |
| pma-voice radio key | Push to talk (unchanged) |
| **▲ / ▼** (or the channel knob, or arrow keys) | Step through channels you're allowed on |
| **◀ / ▶** (or the volume knob) | Radio volume, 0 to 10 (saved) |
| **Keypad** (or number keys) | Type a channel and press **#** / **OK** / Enter. **✱** is the decimal point (3 ✱ 5 # = CH 3.5) |
| **MENU** | Channel, nickname or power off. ▲ / ▼ and **OK** move through it |
| **LIST** | Show or hide the member list on the HUD |
| Orange top button | Emergency button (coming in a later version) |
| `/radiohud` | Show or hide the HUD (saved) |
| `/radiosignal` | Your bars, linked tower, nearest tower and coordinates |

## Configuration (`config.lua`)
- `Config.Channels`: labels, allowed jobs (job names or Qbox job types such as `leo` and `ems`), `encrypted`, and `ignoreTowers` for channels that work anywhere.
- `Config.Towers`: tower locations and ranges. The coordinates are approximate. Use `/radiosignal` in game to fine-tune them.
- `Config.Signal`: turn coverage on or off, and tune the vehicle boosts, the indoor penalty and the static.
- `Config.AgencyTags`: the agency printed on the radio's asset tag, by job.
- `Config.RadioScale`: the handheld's size on screen.

## License
GPL-3.0. See [LICENSE](LICENSE).
