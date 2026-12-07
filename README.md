# Deconstruction Simulator co-op (research)

Feasibility work for a co-op mod for the Steam game **Deconstruction Simulator** (Unreal Engine 5.3.2,
single-player, no official mod support). Goal: one player hosts, friends join the host's save and
share the warehouse, jobs, money and the destruction of the house.

Status: **feasibility proven for the game side** (read state, drive game functions, record and replay
destruction). v12 adds a first live co-op test over Steam: what one player breaks, breaks for the other.

## What is here

- `mod/DSCoopProbe/` : UE4SS Lua probe mod (record and replay, hooks, spy mode, live co-op)
- `relay/DSCoopRelay/` : Steam helper (C#, .NET Framework 4.8) that carries the events between players
- `scripts/package.ps1` : builds the helper and makes `dist/DSCoopProbe-vNN.zip` to send to a friend
- `tools/compare_ids.py` : compares two Ctrl+K dumps from two PCs
- `docs/FINDINGS.md` : everything learned about the game's internals and what was proven
- `docs/examples/rec_example.txt` : example recording (format of `rec_latest.txt`)
- `CLAUDE.md` : context and working rules for Claude Code

## Install the probe

1. Install UE4SS v4.0.0 (zDEV) into `DeconstructionSim\Binaries\Win64\` (next to `DeconstructionSim-Win64-Shipping.exe`).
2. Copy `mod/DSCoopProbe` to `...\Win64\ue4ss\Mods\DSCoopProbe` (keep the empty `enabled.txt`).
3. Start the game, load a save.

Keys (avoid F10, ConsoleEnablerMod uses it): F6 player and money, F7 toggle logging, F8 census,
F9 +1000 money (throwaway save only), Ctrl+K dump component ids, Ctrl+R record, Ctrl+P replay,
Ctrl+N co-op counters, Ctrl+T spy mode.

## Play co-op (test)

Both players need UE4SS and the mod. `scripts\package.ps1 -WithUE4SS` makes `dist\DSCoop-friend-vNN.zip`
with both; the friend unzips it into `DeconstructionSim\Binaries\Win64\`.

1. Both start the same house in the same state. Easiest: both start a new game and go to the same first house.
   (Copying a save also works, but do not overwrite the friend's `Profiles.sav`.)
2. Host: start `DSCoopRelay.exe`, pick 1 (Host).
3. Friend: start `DSCoopRelay.exe`, pick 2 (Join). It finds the host through Steam, or asks for the join code.
4. Break things. Keep the helper window open; it shows every event sent and received.

Start the game before the helper: the helper logs in to Steam as the game, and Steam may refuse to start
the game if the helper is already running. Problems: send `relay\relay_log.txt` and the UE4SS console log.

## Test loop

Ctrl+R, destroy things (wall parts, door, window, furniture), Ctrl+R, reload the save without saving,
Ctrl+P. Watch the replay lines in the UE4SS console.

Unofficial fan research. Not affiliated with the game's developers or publisher. Do not commit game data
or dumps.
