# Deconstruction Simulator co-op (research)

Feasibility work for a co-op mod for the Steam game **Deconstruction Simulator** (Unreal Engine 5.3.2,
single-player, no official mod support). Goal: one player hosts, friends join the host's save and
share the warehouse, jobs, money and the destruction of the house.

Status: **feasibility proven for the game side** (read state, drive game functions, record and replay
destruction). The network side is not built yet.

## What is here

- `mod/DSCoopProbe/` : UE4SS Lua probe mod (record and replay, hooks, spy mode)
- `docs/FINDINGS.md` : everything learned about the game's internals and what was proven
- `docs/examples/rec_example.txt` : example recording (format of `rec_latest.txt`)
- `CLAUDE.md` : context and working rules for Claude Code

## Install the probe

1. Install UE4SS v4.0.0 (zDEV) into `DeconstructionSim\Binaries\Win64\` (next to `DeconstructionSim-Win64-Shipping.exe`).
2. Copy `mod/DSCoopProbe` to `...\Win64\ue4ss\Mods\DSCoopProbe` (keep the empty `enabled.txt`).
3. Start the game, load a save.

Keys (avoid F10, ConsoleEnablerMod uses it): F6 player and money, F7 toggle logging, F8 census,
F9 +1000 money (throwaway save only), Ctrl+K dump component ids, Ctrl+R record, Ctrl+P replay,
Ctrl+T spy mode.

## Test loop

Ctrl+R, destroy things (wall parts, door, window, furniture), Ctrl+R, reload the save without saving,
Ctrl+P. Watch the replay lines in the UE4SS console.

Unofficial fan research. Not affiliated with the game's developers or publisher. Do not commit game data
or dumps.
