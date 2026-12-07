# Findings

## Game
- Deconstruction Simulator (Hypnotic Ants / Games Incubator / PlayWay), UE 5.3.2 shipping build, single-player.
- Native module `/Script/DeconstructionSim` (~218 classes) plus Blueprints. EOS SDK present, no multiplayer classes of its own.
- UE4SS v4.0.0 (zDEV) injects fine. Lua API used: FindAllOf/FindFirstOf, RegisterHook (script and native),
  RegisterKeyBind, ExecuteInGameThread, ExecuteWithDelay, UObject methods.

## Proven
1. Player, money and inventory can be read. `BP_InventoryComponent_C` on the player holds money.
2. Game functions can be driven from Lua (`AddMoneyInstantly(1000)` works and fires the hook).
3. Destruction events are hookable and identifiable.
4. Component GUIDs of house parts are unique (3838 of 3838) and stable across reloads on one PC.
5. Record and replay works for: house-structure components, doors, windows and dismantle furniture
   (30/30, 24/24, 16/16 replayed, 0 missing, 0 failed, and the objects visibly disappear).

## Not yet proven
- IDs identical across two different PCs.
- Loose pickups (TV, armchair): hooks seen, no sync yet.
- Vehicles, trucks, warehouse, wrecking ball, avatars, jobs and orders.
- Networking (see Design).
- Whether replayed objects are freed by the game; replay currently hides them, disables collision
  and then destroys them. A save made after a replay probably lacks these removals.

## Identity scheme
| Thing | ID used |
|---|---|
| House part components | actor name + component GUID (`GetComponentIdentifier`) |
| Connectors (`BP_OuterWallConnector_C`, `BP_WallLogConnector_C`) | actor name + component name, fallback type@rounded location |
| Door, window, furniture actors | actor name (e.g. `BP_Window_B02_C_2`), fallback type@location. Sturdier option: save tags (`DoorTag`, `WindowTag`, `GetActualSaveTag`) |
| Door/window/furniture components | actor name + component name (e.g. `FrameUpper`, `Shelf_R`) |

Actor names have numeric suffixes from spawn order. They held across one reload on one PC; cross-PC unverified.

## Class and function map
House parts: `BP_InteractiveBrickWall`, `BP_InteractiveWall`, Floor, AtticFloor, HouseDecoration, DismantleRoof, RoofPanel, Railing, Stairs, Terrace.
Component chain: `BP_FullBrickComponent_C` -> `BP_BrickComponentBase_C` -> `BP_InteractiveComponentBase_C` -> `InteractiveComponentBase` -> `FractureMeshComponent` (native `FractureMesh`, `GetComponentIdentifier`) -> `StaticMeshComponent`.

Hooks that fire (script/BP level; native C++-to-C++ calls on `DismantleActor` do NOT trigger hooks):
- House: `BP_InteractiveHousePartBase_C:OnInteractiveComponentFractured`, native `InteractiveHousePartBase:DestroyHousePartComponent(comp)`, `DestroyEntireHousePart`.
- Doors (`BP_Door_Base_C`): `FrameHammered(comp, fragments)`, `MainFrameHammered`, `DestroyAllChildComponents(parent,...)`, `DoorframeLogDestroyed`, `ConvertDoorToPickup`.
- Windows (`BP_WindowBase_C`): `OnGlassMeshFractured`, `SetComponentAsDestroyForSave(comp)`, `ConnectorDestroyed`, `DestroyAllConnectors`, `DestroyGlassFragments`.
- Furniture (`BP_DismantleActor_C`, `BP_DismantleComponent_C`): `ComponentDestroyed(comp)`, `DestroyAttachedPartComponents`, `ConnectorDestroyed`, `DestroySelf`, `SpawnBox`.
- Pickups: `BP_InteractionComponent_C:PickupActor/ReleaseActor`, `BP_ToolManagerComponent_C:ActorPickedUp/PickupReleased`, items derive from `BP_DestructiblePickupBase_C`.
- Save: `SaveSubsystem` `SaveGame/LoadGame/SavePlayer/LoadPlayer`. On load the game itself calls `DestroyHousePartComponent` for connectors, `SetCurrentMoney`, and replays `FrameHammered`/`DestroyAllChildComponents` for saved doors. These are the right entry points for late-join state.

Replay primitives (see `replayNew` in `main.lua`): house parts via the game's own `DestroyHousePartComponent`;
others by hiding (`SetActorHiddenInGame`/`SetVisibility`), disabling collision, then `DestroySelf`/`DestroyAllConnectors`/`K2_DestroyComponent`.

## Gotchas learned
- Blueprint hooks fail with "no UFunction found" when the game has just started (classes not loaded). v11 retries every 5 s.
- Ctrl+K dump used F10 earlier and crashed (F10 is the console key from ConsoleEnablerMod).
- `componentLoc` returns 0,0,0 for window glass parts, harmless because matching is by name.
- Replay must set `replaying=true` so hooks do not re-record.
- Copy dump files out before replacing the mod folder.

## Design direction
Host-authoritative. Send small events (kind, actor, component), clients replay with the above primitives.
Late join: host snapshot using the game's own save structs (HouseSave, WarehouseSave, PlayerSave, QuestSave, TruckSave).
Debris stays local and cosmetic. Pickups and vehicles need host authority. UE4SS Lua has no sockets, so networking
goes through a small companion program (mod writes outbox file, reads inbox file; companion relays over TCP/Steam)
or a C++ UE4SS mod using Winsock.

Chosen (v12): the companion is `DSCoopRelay.exe` (C#, Facepunch.Steamworks, app id 2487150). Players meet in a
friends-only Steam lobby and lines go over Steam P2P (relayed, no ports). The mod appends events to
`net_outbox.txt` and polls `net_inbox.txt` every 250 ms. Both players send and apply (no host authority yet).
Sending pauses for 20 s after `LoadGame`/`LoadPlayer` so the game's own load-time destruction is not sent.
Untested in the real game so far.

## Roadmap
1. Live event streaming through a companion relay (v12 built, first real test pending).
2. Pickups and loose items.
3. Cross-PC ID check.
4. Money, warehouse, jobs sync, avatars, vehicles.
