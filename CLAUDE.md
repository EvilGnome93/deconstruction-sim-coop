# Context for Claude Code

Project: co-op mod research for Deconstruction Simulator. Read `docs/FINDINGS.md` first, it has the proven facts,
identity scheme, class and function map and roadmap. The only code is `mod/DSCoopProbe/Scripts/main.lua` (UE4SS Lua).

Working rules
- The owner (Geoffrey) tests in the real game and pastes the UE4SS console log back. You cannot run the game, so
  keep changes small, log what you do, and syntax-check Lua before handing over (`python3 -c "import lupa"` works:
  `load(src)` in a LuaRuntime).
- Bump the version in the first line of `main.lua` on every change and keep the "loaded" line accurate.
- Avoid F10 as a key. Game function params are read with `param:get()` inside pcall.
- Do not commit game data, dumps or user save files.
- Ask clarifying questions before big design decisions (transport, protocol, host/client model).
- Never use em dashes as bullets in docs.

Next step on the roadmap: live event streaming through a companion relay.
