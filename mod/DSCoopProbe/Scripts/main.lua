-- DSCoopProbe v11 (v10.1 plus: replay hits every same-named object and hides it first, hooks retry after game start; v9 plus recording/replay of doors, windows and furniture, pickup logging)
-- Feasibility probes for a Deconstruction Simulator co-op mod.
--
-- F6: print player position, rotation and money
-- F7: toggle event logging (hooks stay registered, they just stop printing)
-- F8: count live house parts, pickups and fragments in the world
-- Ctrl+K: write every house component (owner actor, name, id) to ids_HHMMSS.txt next to this mod,
--      so two sessions can be compared to see whether the ids are stable across loads
-- F9: give +1000 money through the game's own AddMoneyInstantly
--     (tests that we can drive game functions from Lua; use a throwaway save)

local TAG = "[DSCoopProbe] "
local logging = true

local function log(msg)
    print(TAG .. tostring(msg) .. "\n")
end

local function fullName(obj)
    local ok, name = pcall(function() return obj:GetFullName() end)
    if ok and name then return name end
    return "?"
end

-- True for real instances, false for nil, invalid objects and class default objects.
local function isLive(obj)
    if not obj or not obj:IsValid() then return false end
    return not fullName(obj):find("Default__", 1, true)
end

local function findAllLive(className)
    local result = {}
    local list = FindAllOf(className)
    if list then
        for _, obj in ipairs(list) do
            if isLive(obj) then result[#result + 1] = obj end
        end
    end
    return result
end

local function findFirstLive(className)
    return findAllLive(className)[1]
end

local function runSafely(label, fn)
    ExecuteInGameThread(function()
        local ok, err = pcall(fn)
        if not ok then log(label .. " error: " .. tostring(err)) end
    end)
end

------------------------------------------------------------------------
-- F6: player + money
------------------------------------------------------------------------
RegisterKeyBind(Key.F6, function()
    runSafely("F6", function()
        local player = findFirstLive("BP_DeconstructionSimCharacter_C")
        if not player then
            log("no player character found (are you inside a game?)")
            return
        end
        log("player: " .. fullName(player))
        local loc = player:K2_GetActorLocation()
        log(string.format("position: X=%.1f Y=%.1f Z=%.1f", loc.X, loc.Y, loc.Z))
        local rot = player:K2_GetActorRotation()
        log(string.format("rotation: Pitch=%.1f Yaw=%.1f Roll=%.1f", rot.Pitch, rot.Yaw, rot.Roll))
        local inv = findFirstLive("BP_InventoryComponent_C")
        if inv then
            log("inventory component: " .. fullName(inv))
            log("money: " .. tostring(inv.Money))
        else
            log("no BP_InventoryComponent_C found")
        end
    end)
end)

------------------------------------------------------------------------
-- F7: toggle logging
------------------------------------------------------------------------
RegisterKeyBind(Key.F7, function()
    logging = not logging
    log("event logging " .. (logging and "ON" or "OFF"))
end)

------------------------------------------------------------------------
-- F8: world census
------------------------------------------------------------------------
local censusClasses = {
    "BP_InteractiveBrickWall_C", "BP_InteractiveFloor_C", "BP_InteractiveAtticFloor_C",
    "BP_InteractiveHouseDecoration_C", "BP_InteractiveDismantleRoof_C", "BP_InteractiveRoofPanel_C",
    "BP_InteractiveRailing_C", "BP_InteractiveStairs_C", "BP_InteractiveTerrace_C",
    "BP_InteractiveWoodenWall_C", "BP_Room_C",
    "PickupActor", "BP_BrickPickup_C", "BP_PlasterboardPickup_C",
    "BP_FractureMeshFragment_C", "FractureMeshFragment", "Brick",
}

RegisterKeyBind(Key.F8, function()
    runSafely("F8", function()
        log("world census (exact class name lookups, so subclasses may be counted separately):")
        for _, className in ipairs(censusClasses) do
            log(string.format("  %-34s %d", className, #findAllLive(className)))
        end
    end)
end)

------------------------------------------------------------------------
-- F9: drive a game function from Lua
------------------------------------------------------------------------
RegisterKeyBind(Key.F9, function()
    runSafely("F9", function()
        local inv = findFirstLive("BP_InventoryComponent_C")
        if not inv then
            log("no BP_InventoryComponent_C found")
            return
        end
        local before = inv.Money
        inv:AddMoneyInstantly(1000)
        log(string.format("AddMoneyInstantly(1000): money %s -> %s", tostring(before), tostring(inv.Money)))
    end)
end)

------------------------------------------------------------------------
-- Event hooks: which game functions fire, and when
------------------------------------------------------------------------
local INV   = "/Game/DeconstructionSim/Core/PlayerCharacter/BP_InventoryComponent.BP_InventoryComponent_C:"
local PART  = "/Game/DeconstructionSim/Core/Walls/InteractiveWalls/BP_InteractiveHousePartBase.BP_InteractiveHousePartBase_C:"
local BRICK = "/Game/DeconstructionSim/Core/Walls/InteractiveWalls/BP_InteractiveBrickWall.BP_InteractiveBrickWall_C:"
local NPART = "/Script/DeconstructionSim.InteractiveHousePartBase:"
local SAVE  = "/Script/DeconstructionSim.SaveSubsystem:"
local INTER = "/Script/DeconstructionSim.InteractionComponent:"
local DISM  = "/Script/DeconstructionSim.DismantleActor:"
local DCOMP = "/Script/DeconstructionSim.DismantleComponent:"
local SLOT  = "/Script/DeconstructionSim.PickupSlotActor:"
local DOOR  = "/Game/DeconstructionSim/Core/Dismantle/Doors/BP_Door_Base.BP_Door_Base_C:"
local WIN   = "/Game/DeconstructionSim/Core/Windows/BP_WindowBase.BP_WindowBase_C:"

local hookTargets = {
    { "money",   INV .. "AddMoney" },
    { "money",   INV .. "AddMoneyInstantly" },
    { "money",   INV .. "SubtractMoney" },
    { "money",   INV .. "SetCurrentMoney" },

    { "save",    SAVE .. "SaveGame" },
    { "save",    SAVE .. "SavePlayer" },
    { "save",    SAVE .. "LoadGame" },
    { "save",    SAVE .. "LoadPlayer" },

    { "part",    PART .. "ToolInteract" },
    { "part",    PART .. "OnInteractiveComponentFractured" },
    { "part",    PART .. "OnInteractiveComponentPickedUp" },
    { "part",    PART .. "HousePartCompletelyDestroyed" },
    { "part",    PART .. "TryPerformPartialDemolish" },
    { "part",    PART .. "ReportHousePartDestruction" },
    { "part",    PART .. "SaveActorAsDestroyed" },
    { "part",    NPART .. "DestroyEntireHousePart" },
    { "part",    NPART .. "DestroyHousePartComponent" },
    { "part",    NPART .. "HousePartCompletelyDestroyed" },


    { "pickup",  INTER .. "PickupActor" },
    { "pickup",  INTER .. "ReleaseActor" },
    { "pickup",  INTER .. "DropAllPickups" },

    { "dismantle", DISM .. "ActorDestroyed" },
    { "dismantle", DISM .. "ActorMoved" },
    { "dismantle", DISM .. "DestroyWholeActor" },
    { "dismantle", DISM .. "HammerDismantleComponent" },
    { "dismantle", DISM .. "HandleHammerInteraction" },
    { "dismantle", DISM .. "HandleToolInteraction" },
    { "dismantle", DCOMP .. "TryToPickup" },
    { "slot",      SLOT .. "PickupInsertedIntoSlot" },
    { "slot",      SLOT .. "PickupRemovedFromSlot" },

    -- v9: real Blueprint function names found in the object dump
    { "door",    DOOR .. "ConvertDoorToPickup" },
    { "door",    DOOR .. "DestroyAllConnectors" },
    { "door",    DOOR .. "DestroyAllChildComponents" },
    { "door",    DOOR .. "ConnectorDestroyed" },
    { "door",    DOOR .. "DoorframeLogDestroyed" },
    { "door",    DOOR .. "FrameHammered" },
    { "door",    DOOR .. "MainFrameHammered" },
    { "door",    DOOR .. "ToolInteract" },
    { "door",    DOOR .. "SetSaveTag" },
    { "window",  WIN .. "ConnectorDestroyed" },
    { "window",  WIN .. "DestroyAllConnectors" },
    { "window",  WIN .. "OnLastConnectorDestroyed" },
    { "window",  WIN .. "DestroyGlassFragments" },
    { "window",  WIN .. "OnGlassMeshFractured" },
    { "window",  WIN .. "SetComponentAsDestroyForSave" },
    { "window",  WIN .. "ToolInteract" },
    { "window",  WIN .. "SetSaveTag" },
    { "pickup", "/Game/DeconstructionSim/Core/PlayerCharacter/BP_InteractionComponent.BP_InteractionComponent_C:PickupActor" },
    { "pickup", "/Game/DeconstructionSim/Core/PlayerCharacter/BP_InteractionComponent.BP_InteractionComponent_C:ReleaseActor" },
    { "pickup", "/Game/DeconstructionSim/Core/PlayerCharacter/BP_ToolManagerComponent.BP_ToolManagerComponent_C:ActorPickedUp" },
    { "pickup", "/Game/DeconstructionSim/Core/PlayerCharacter/BP_ToolManagerComponent.BP_ToolManagerComponent_C:PickupReleased" },
    { "pickupbp", "/Game/DeconstructionSim/Blueprints/Pickups/BP_PickupDoor.BP_PickupDoor_C:OnInsertPickup" },
    { "pickupbp", "/Game/DeconstructionSim/Blueprints/Pickups/BP_PickupDoor.BP_PickupDoor_C:OnRemovePickup" },
    { "pickupbp", "/Game/DeconstructionSim/Blueprints/Pickups/BP_WindowPickupBase.BP_WindowPickupBase_C:OnInsertPickup" },
    { "pickupbp", "/Game/DeconstructionSim/Blueprints/Pickups/BP_WindowPickupBase.BP_WindowPickupBase_C:OnRemovePickup" },
}

local function lastSegment(name)
    return name:match("([^%.:]+)$") or name
end

-- Describes the first hook parameter. For house-part components it also reads the
-- component identifier, which is the stable ID we would use to refer to it across machines.
local function describeFirstParam(...)
    local p = select(1, ...)
    if p == nil then return "" end
    local ok, v = pcall(function() return p:get() end)
    if not ok or v == nil then return "" end
    if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
        return "  arg1=" .. tostring(v)
    end
    local okValid, valid = pcall(function() return v:IsValid() end)
    if not okValid or not valid then return "  arg1=<invalid>" end
    local out = "  comp=" .. lastSegment(fullName(v))
    local okId, id = pcall(function()
        local raw = v:GetComponentIdentifier()
        if raw == nil then return nil end
        local okStr, str = pcall(function() return raw:ToString() end)
        if okStr and str then return str end
        return tostring(raw)
    end)
    if okId and id then out = out .. "  id=" .. id end
    return out
end

------------------------------------------------------------------------
-- Ctrl+K: dump all component ids to a file (stability test across sessions)
-- Each line is flushed to disk before the next component is touched, so if the game
-- ever crashes, the LAST line of the file shows which component was being processed.
------------------------------------------------------------------------
local function scriptDir()
    local src = (debug.getinfo(1, "S").source or ""):gsub("^@", "")
    return src:match("^(.*)[/\\][^/\\]*$") or "."
end

RegisterKeyBind(Key.K, { ModifierKey.CONTROL }, function()
    runSafely("Ctrl+K", function()
        if not findFirstLive("BP_DeconstructionSimCharacter_C") then
            log("no player character found, load into a house or the warehouse first")
            return
        end
        local comps = findAllLive("BP_InteractiveComponentBase_C")
        local path = scriptDir() .. "/../ids_" .. os.date("%H%M%S") .. ".txt"
        local f, err = io.open(path, "w")
        if not f then
            log("cannot open " .. path .. ": " .. tostring(err))
            return
        end
        log(string.format("dumping %d components to %s", #comps, path))
        local written, skipped = 0, 0
        for i, c in ipairs(comps) do
            f:write(string.format("#%d BEFORE %s\n", i, lastSegment(fullName(c))))
            f:flush()
            local owner = nil
            local okValid = c:IsValid()
            if okValid then
                local okOwner, o = pcall(function() return c:GetOwner() end)
                if okOwner and o and o:IsValid() then owner = o end
            end
            if owner then
                local okId, id = pcall(function() return c:GetComponentIdentifier():ToString() end)
                f:write(string.format("%s\t%s\t%s\n", lastSegment(fullName(owner)), lastSegment(fullName(c)), okId and id or "?"))
                written = written + 1
            else
                f:write("SKIPPED (no valid owner)\n")
                skipped = skipped + 1
            end
            f:flush()
        end
        f:close()
        log(string.format("done: %d written, %d skipped, file: %s", written, skipped, path))
    end)
end)

------------------------------------------------------------------------
-- Ctrl+R: start/stop recording destruction events
-- Ctrl+P: replay the last recording (rec_latest.txt) by calling the game's own
--         DestroyHousePartComponent on each recorded component
------------------------------------------------------------------------
local recording = false
local replaying = false
local recorded = {}
local recordedKeys = {}

local function componentId(c)
    local ok, id = pcall(function() return c:GetComponentIdentifier():ToString() end)
    if ok and id and id ~= "" and id ~= "None" then return id end
    return "-"
end

local function componentLoc(c)
    local ok, loc = pcall(function()
        local v = c:K2_GetComponentLocation()
        return string.format("%d,%d,%d", math.floor(v.X + 0.5), math.floor(v.Y + 0.5), math.floor(v.Z + 0.5))
    end)
    if ok and loc then return loc end
    return "-"
end

local function typeOf(name)
    return (name:gsub("_C_%d+$", ""))
end

local function recFilePath()
    return scriptDir() .. "/../rec_latest.txt"
end

local function registerRecorder(path, kind)
    local ok, err = pcall(function()
        RegisterHook(path, function(self, comp)
            if not recording or replaying then return end
            local okA, actor = pcall(function() return self:get() end)
            local okC, c = pcall(function() return comp:get() end)
            if not (okA and okC and actor and c) then return end
            local actorName = lastSegment(fullName(actor))
            local compName = lastSegment(fullName(c))
            local key = actorName .. "|" .. compName
            if recordedKeys[key] then return end
            recordedKeys[key] = true
            recorded[#recorded + 1] = {
                kind = kind,
                actor = actorName,
                name = compName,
                id = componentId(c),
                loc = componentLoc(c),
            }
            log(string.format("rec #%d  %s  %s / %s", #recorded, kind, actorName, compName))
        end)
    end)
    if not ok then log("recorder hook FAILED: " .. path .. " (" .. tostring(err) .. ")") end
end

registerRecorder(PART .. "OnInteractiveComponentFractured", "fracture")
registerRecorder(NPART .. "DestroyHousePartComponent", "destroy")

-- v10: doors, windows and dismantle furniture (Blueprint functions seen in the spy log)
local function actorLoc(a)
    local ok, loc = pcall(function()
        local v = a:K2_GetActorLocation()
        return string.format("%d,%d,%d", math.floor(v.X + 0.5), math.floor(v.Y + 0.5), math.floor(v.Z + 0.5))
    end)
    if ok and loc then return loc end
    return "-"
end

local retry = { q = {} }
local DISMBP  = "/Game/DeconstructionSim/Core/Dismantle/BP_DismantleActor.BP_DismantleActor_C:"
local DOORBP  = "/Game/DeconstructionSim/Core/Dismantle/Doors/BP_Door_Base.BP_Door_Base_C:"
local WINBP   = "/Game/DeconstructionSim/Core/Windows/BP_WindowBase.BP_WindowBase_C:"
local recorders2, recorders2Failed = 0, 0

local function registerRecorder2(path, kind, hasComp)
    local function cb(self, p1)
            if not recording or replaying then return end
            local okA, actor = pcall(function() return self:get() end)
            if not (okA and actor and actor:IsValid()) then return end
            local actorName = lastSegment(fullName(actor))
            local name, loc = "-", "-"
            if hasComp then
                local okC, c = pcall(function() return p1:get() end)
                if not (okC and c and c:IsValid()) then return end
                name = lastSegment(fullName(c))
                loc = componentLoc(c)
            else
                loc = actorLoc(actor)
            end
            local key = kind .. "|" .. actorName .. "|" .. name
            if recordedKeys[key] then return end
            recordedKeys[key] = true
            recorded[#recorded + 1] = { kind = kind, actor = actorName, name = name, id = "-", loc = loc }
            log(string.format("rec #%d  %s  %s / %s", #recorded, kind, actorName, name))
    end
    local ok, err = pcall(RegisterHook, path, cb)
    if ok then recorders2 = recorders2 + 1 else
        recorders2Failed = recorders2Failed + 1
        log("recorder hook FAILED (will retry): " .. path)
        retry.q[#retry.q + 1] = function()
            local ok2 = pcall(RegisterHook, path, cb)
            if ok2 then recorders2 = recorders2 + 1 end
            return ok2
        end
    end
end

registerRecorder2(DISMBP .. "ComponentDestroyed", "dcomp", true)
registerRecorder2(DISMBP .. "DestroySelf", "dactor", false)
registerRecorder2(DOORBP .. "FrameHammered", "doorcomp", true)
registerRecorder2(DOORBP .. "MainFrameHammered", "doorcomp", true)
registerRecorder2(DOORBP .. "DestroyAllChildComponents", "doorcomp", true)
registerRecorder2(WINBP .. "SetComponentAsDestroyForSave", "wcomp", true)
registerRecorder2(WINBP .. "DestroyAllConnectors", "window", false)

RegisterKeyBind(Key.R, { ModifierKey.CONTROL }, function()
    runSafely("Ctrl+R", function()
        if not recording then
            recorded = {}
            recordedKeys = {}
            recording = true
            log("RECORDING started. Destroy things now, press Ctrl+R again to stop.")
            return
        end
        recording = false
        local f, err = io.open(recFilePath(), "w")
        if not f then
            log("cannot write " .. recFilePath() .. ": " .. tostring(err))
            return
        end
        for _, e in ipairs(recorded) do
            f:write(string.format("%s\t%s\t%s\t%s\t%s\n", e.kind, e.actor, e.name, e.id, e.loc))
        end
        f:close()
        log(string.format("RECORDING stopped: %d events saved to %s", #recorded, recFilePath()))
    end)
end)

local function loadRecording()
    local f = io.open(recFilePath(), "r")
    if not f then return nil end
    local events = {}
    for line in f:lines() do
        local kind, actor, name, id, loc = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
        if kind then events[#events + 1] = { kind = kind, actor = actor, name = name, id = id, loc = loc } end
    end
    f:close()
    return events
end

local function buildIndex()
    local byId, byKey, byLoc = {}, {}, {}
    for _, c in ipairs(findAllLive("BP_InteractiveComponentBase_C")) do
        local id = componentId(c)
        if id ~= "-" then byId[id] = c end
    end
    for _, c in ipairs(findAllLive("BP_Connector_C")) do
        local name = lastSegment(fullName(c))
        local okO, owner = pcall(function() return c:GetOwner() end)
        if okO and owner and owner:IsValid() then
            byKey[lastSegment(fullName(owner)) .. "|" .. name] = c
        end
        byLoc[typeOf(name) .. "@" .. componentLoc(c)] = c
    end
    return byId, byKey, byLoc
end

local function addTo(t, k, v)
    local l = t[k]
    if not l then l = {}; t[k] = l end
    l[#l + 1] = v
end

local function addrOf(o)
    local ok, v = pcall(function() return o:GetAddress() end)
    if ok and v then return string.format("%X", v) end
    return "?"
end

-- every name can match several live objects (e.g. leftovers of the previous load), so keep lists
local function buildExtraIndex()
    local ex = { actorByName = {}, actorByLoc = {}, compByKey = {} }
    for _, cls in ipairs({ "BP_DismantleActor_C", "BP_Door_Base_C", "BP_WindowBase_C" }) do
        for _, a in ipairs(findAllLive(cls)) do
            local n = lastSegment(fullName(a))
            addTo(ex.actorByName, n, a)
            addTo(ex.actorByLoc, typeOf(n) .. "@" .. actorLoc(a), a)
        end
    end
    for _, c in ipairs(findAllLive("StaticMeshComponent")) do
        local okO, owner = pcall(function() return c:GetOwner() end)
        if okO and owner and owner:IsValid() then
            addTo(ex.compByKey, lastSegment(fullName(owner)) .. "|" .. lastSegment(fullName(c)), c)
        end
    end
    return ex
end

-- returns "done", "missing" or "failed", err
-- Acts on EVERY live object with the recorded name, hides it first (so we can tell visually that
-- the right object was hit), then destroys it with the game's own function where possible.
local function replayNew(e, ex)
    if e.kind == "dactor" or e.kind == "window" then
        local list = ex.actorByName[e.actor] or ex.actorByLoc[typeOf(e.actor) .. "@" .. e.loc]
        if not list then return "missing" end
        local acted, lastErr = 0, nil
        for _, a in ipairs(list) do
            if a:IsValid() then
                log(string.format("   target %s addr=%s loc=%s (of %d)", lastSegment(fullName(a)), addrOf(a), actorLoc(a), #list))
                pcall(function() a:SetActorHiddenInGame(true) end)
                pcall(function() a:SetActorEnableCollision(false) end)
                local ok, err = pcall(function()
                    if e.kind == "dactor" then a:DestroySelf() else a:DestroyAllConnectors() end
                end)
                if not ok then
                    lastErr = err
                    ok = pcall(function() a:K2_DestroyActor() end)
                end
                if ok then acted = acted + 1 end
            end
        end
        if acted > 0 then return "done" end
        return "failed", lastErr
    end
    local list = ex.compByKey[e.actor .. "|" .. e.name]
    if not list then return "missing" end
    local acted, lastErr = 0, nil
    for _, c in ipairs(list) do
        if c:IsValid() then
            pcall(function() c:SetVisibility(false, true) end)
            pcall(function() c:SetCollisionEnabled(0) end)
            local ok, err = pcall(function() c:K2_DestroyComponent(c) end)
            if ok then acted = acted + 1 else lastErr = err end
        end
    end
    if #list > 1 then log(string.format("   %s|%s matched %d objects", e.actor, e.name, #list)) end
    if acted > 0 then return "done" end
    return "failed", lastErr
end

RegisterKeyBind(Key.P, { ModifierKey.CONTROL }, function()
    runSafely("Ctrl+P", function()
        if recording then
            log("stop recording first (Ctrl+R)")
            return
        end
        local events = loadRecording()
        if not events or #events == 0 then
            log("nothing to replay (rec_latest.txt missing or empty)")
            return
        end
        local byId, byKey, byLoc = buildIndex()
        local ex = buildExtraIndex()
        log(string.format("replaying %d events ...", #events))
        local stats = { done = 0, missing = 0, failed = 0 }
        local function step(startIdx)
            ExecuteInGameThread(function()
                local last = math.min(startIdx + 14, #events)
                replaying = true
                for i = startIdx, last do
                    local e = events[i]
                    if e.kind ~= "fracture" and e.kind ~= "destroy" then
                        local res, err = replayNew(e, ex)
                        log(string.format("replay %s %s/%s -> %s %s", e.kind, e.actor, e.name, res, err and tostring(err) or ""))
                        if res == "done" then stats.done = stats.done + 1
                        elseif res == "missing" then stats.missing = stats.missing + 1
                        else stats.failed = stats.failed + 1 end
                    else
                    local comp = (e.id ~= "-" and byId[e.id]) or byKey[e.actor .. "|" .. e.name]
                        or byLoc[typeOf(e.name) .. "@" .. e.loc]
                    if comp and comp:IsValid() then
                        local ok, err = pcall(function()
                            comp:GetOwner():DestroyHousePartComponent(comp)
                        end)
                        if ok then
                            stats.done = stats.done + 1
                        else
                            stats.failed = stats.failed + 1
                            log("replay error on " .. e.name .. ": " .. tostring(err))
                        end
                    else
                        stats.missing = stats.missing + 1
                    end
                    end
                end
                replaying = false
                if last < #events then
                    ExecuteWithDelay(100, function() step(last + 1) end)
                else
                    log(string.format("replay finished: %d replayed, %d missing, %d failed", stats.done, stats.missing, stats.failed))
                end
            end)
        end
        step(1)
    end)
end)

------------------------------------------------------------------------
-- Ctrl+T: spy mode. Hooks (almost) every function of the classes involved in
-- doors, windows, furniture, pickups and interaction, and logs the first calls.
-- Press it once per session BEFORE doing the actions you want to observe.
-- "Restart All Mods" removes all spy hooks again.
------------------------------------------------------------------------
local spyBases = { "Door", "Window", "DismantleActor", "DismantleComponent", "PickupActor",
                   "PickupSlotActor", "InteractionComponent", "ToolManagerComponent" }
local spySkip = { "Tick", "Hover", "Focus", "Highlight", "Timeline", "ExecuteUbergraph",
                  "__DelegateSignature", "^Get", "^Is", "^Can", "^Has", "^Should", "^Check", "^Update" }
local spyDone, spyCounts, spyHooked = {}, {}, 0

local function skippedName(name)
    for _, pat in ipairs(spySkip) do
        if name:find(pat) then return true end
    end
    return false
end

local function spyFunction(path, label)
    if spyDone[path] then return end
    spyDone[path] = true
    local ok = pcall(function()
        RegisterHook(path, function(self)
            if not logging then return end
            local n = (spyCounts[path] or 0) + 1
            spyCounts[path] = n
            if n > 3 then return end
            local who = "?"
            local okS, o = pcall(function() return self:get() end)
            if okS and o then who = lastSegment(fullName(o)) end
            log(string.format("[spy] %s  on %s%s", label, who, n == 3 and "  (further calls hidden)" or ""))
        end)
    end)
    if ok then spyHooked = spyHooked + 1 end
end

local function spyClassChain(obj)
    local cls = obj:GetClass()
    local guard = 0
    while cls and cls:IsValid() and guard < 12 do
        guard = guard + 1
        local clsName = fullName(cls)
        if clsName:find("/Script/Engine", 1, true) or clsName:find("/Script/CoreUObject", 1, true) then break end
        local clsShort = lastSegment(clsName)
        pcall(function()
            cls:ForEachFunction(function(fn)
                local full = fn:GetFullName()
                local path = (full:gsub("^%S+%s+", ""))
                local name = path:match(":([^:]+)$") or path
                if not skippedName(name) then
                    spyFunction(path, clsShort .. ":" .. name)
                end
            end)
        end)
        local okS, super = pcall(function() return cls:GetSuperStruct() end)
        if not okS then break end
        cls = super
    end
end

RegisterKeyBind(Key.T, { ModifierKey.CONTROL }, function()
    runSafely("Ctrl+T", function()
        for _, base in ipairs(spyBases) do
            local obj = findFirstLive(base)
            if obj then
                local before = spyHooked
                spyClassChain(obj)
                log(string.format("spy: %-22s instance %s, +%d hooks", base, lastSegment(fullName(obj)), spyHooked - before))
            else
                log("spy: no live instance of " .. base)
            end
        end
        log("spy ready, total spy hooks: " .. spyHooked .. ". Now do your actions.")
    end)
end)

local registered, failed = 0, 0
local failedNames = {}
for _, target in ipairs(hookTargets) do
    local category, path = target[1], target[2]
    local fnName = path:match(":([^:]+)$")
    local function cb(self, ...)
        if not logging then return end
        local who = "?"
        local okSelf, objSelf = pcall(function() return self:get() end)
        if okSelf and objSelf then who = lastSegment(fullName(objSelf)) end
        log(string.format("[%s] %s  actor=%s%s", category, fnName, who, describeFirstParam(...)))
    end
    local ok, err = pcall(RegisterHook, path, cb)
    if ok then
        registered = registered + 1
    else
        failed = failed + 1
        failedNames[#failedNames + 1] = path
        retry.q[#retry.q + 1] = function()
            local ok2 = pcall(RegisterHook, path, cb)
            if ok2 then registered = registered + 1 end
            return ok2
        end
    end
end

-- Blueprint classes are not loaded yet when the game just started (main menu): hooks on them fail
-- with "no UFunction found". Keep retrying in the background until they exist.
local function retryLoop(attempt)
    if #retry.q == 0 or attempt > 120 then return end
    ExecuteWithDelay(5000, function()
        ExecuteInGameThread(function()
            local still = {}
            for _, fn in ipairs(retry.q) do
                if not fn() then still[#still + 1] = fn end
            end
            local got = #retry.q - #still
            retry.q = still
            if got > 0 then log(string.format("late hook registration: +%d registered, %d still pending", got, #still)) end
            retryLoop(attempt + 1)
        end)
    end)
end
retryLoop(1)

log(string.format("v10 recorders for doors/windows/furniture: %d registered, %d failed", recorders2, recorders2Failed))
log(string.format("loaded. %d hooks registered, %d failed. Keys: F6 player, F7 toggle log, F8 census, F9 +1000 money, Ctrl+K dump ids, Ctrl+R record, Ctrl+P replay (house+doors+windows+furniture), Ctrl+T spy", registered, failed))
if #failedNames > 0 then
    log("FAILED HOOKS: " .. table.concat(failedNames, " | "))
    local f = io.open(scriptDir() .. "/../hooks_failed.txt", "w")
    if f then
        for _, n in ipairs(failedNames) do f:write(n .. "\n") end
        f:close()
    end
end
