-- The item used to store reactor data between levels.
Hazbour.SyncItem = "fpgacircuit"

Hazbour.MaxOutputBonus = {
    singularityreactor = { Max = 3500, Reference = 6000 },
}

-- We'll add a set of tags to the defined SyncItem to the submarine when a swap is triggered; this way we can save data between levels.
local SyncTagPrefix = "hazbour_"

-- Code runs on the Server / In Singleplayer
local function IsServer()
    return not (Game.IsMultiplayer and CLIENT)
end

-- Find the first item with a reactor component
local function GetReactor(Target)
    if not Target or not Target.HasTag("reactor") then return nil end

    for Component in Target.Components do
        local Name = tostring(Component.Name)
        if Name == "Reactor" or Name == "SingularityReactor" then
            return Component
        end
    end
end

-- f(x) = a / (1 + (x / g)^2.5)
local function GetBonus(PrefabId, Base)
    local Config = Hazbour.MaxOutputBonus[PrefabId]
    if not Config then return 0 end
    return Config.Max / (1 + (math.max(Base, 0) / Config.Reference) ^ 2.5)
end

-- Remove the SyncItem when it's no longer needed
local function ClearSyncItem(Id)
    for ListedItem in Item.ItemList do
        if ListedItem.HasTag(SyncTagPrefix .. "id_" .. Id) then
            Entity.Spawner.AddEntityToRemoveQueue(ListedItem)
        end
    end
end

-- Patch the PurchaseItemSwap method, this will run every time we're swapping devices
Hook.Patch("Hazbour.OnSwapPurchased", "Barotrauma.UpgradeManager", "PurchaseItemSwap", function(_, ptable)
        if not IsServer() then return end

        -- Is the swap that the hook fired for actually a reactor being swapped to one with a bonus?
        local ItemToSwap = ptable["itemToRemove"]
        local Reactor = GetReactor(ItemToSwap)
        local PendingSwap = Reactor and ItemToSwap.PendingItemSwap
        local SyncItemPrefab = ItemPrefab.GetItemPrefab(Hazbour.SyncItem)
        if not PendingSwap or not SyncItemPrefab then return end

        local Id = tostring(ItemToSwap.ID)
        local Target = tostring(PendingSwap.Identifier)
        if not Hazbour.MaxOutputBonus[Target] then return end

        -- The old reactor has no bonus, so its output is the base
        local Base = Reactor.MaxPowerOutput

        -- Just to be sure
        ClearSyncItem(Id)

        -- Spawn the SyncItem invisible and uninteractable on the reactor and add the tags to save the data
        Entity.Spawner.AddItemToSpawnQueue(SyncItemPrefab, ItemToSwap.WorldPosition, nil, nil, function(SyncItem)
            SyncItem.HiddenInGame = true
            SyncItem.NonInteractable = true
            SyncItem.AddTag(Identifier(SyncTagPrefix .. "id_" .. Id))
            SyncItem.AddTag(Identifier(SyncTagPrefix .. "target_" .. Target))
            SyncItem.AddTag(Identifier(SyncTagPrefix .. "base_" .. tostring(Base)))
        end)
    end,

    Hook.HookMethodType.After
)

Hook.Patch("Hazbour.OnSwapCancelled", "Barotrauma.UpgradeManager", "CancelItemSwap", function(_, ptable)
        if not IsServer() then return end

        -- If the reactor swap was cancelled remove the SyncItem.
        local ItemToSwap = ptable["itemToRemove"]
        if GetReactor(ItemToSwap) then
            ClearSyncItem(tostring(ItemToSwap.ID))
        end
    end,

    Hook.HookMethodType.After
)

Hook.Add("roundStart", "Hazbour.ApplyReactorState", function()
    if not IsServer() then return end

    local Submarine = Submarine.MainSub

        -- If the sub no longer has a singularity reactor (swapped back to a normal one), remove the singularity item so you dont DIE
        local HasSingularity = false
        for ListedItem in Item.ItemList do
            if ListedItem.Submarine == Submarine and tostring(ListedItem.Prefab.Identifier) == "singularityreactor" then
                HasSingularity = true
                break
            end
        end

        if not HasSingularity then
            for ListedItem in Item.ItemList do
                if ListedItem.Submarine == Submarine and tostring(ListedItem.Prefab.Identifier) == "singularity" then
                    Entity.Spawner.AddEntityToRemoveQueue(ListedItem)
                end
            end
        end

        
    Timer.Wait(function()
        
        -- Find the SyncItem (if it exists)
        local SyncItem
        for ListedItem in Item.ItemList do
            if ListedItem.Submarine == Submarine and string.find(tostring(ListedItem.Tags), SyncTagPrefix, 1, true) then
                SyncItem = ListedItem
                break
            end
        end

        if not SyncItem then return end

        local State = {}

        -- Pull the reactor data from the SyncItem
        for Key, Value in string.gmatch(tostring(SyncItem.Tags), SyncTagPrefix .. "(%w+)_([^,%s]+)") do
            State[Key] = tonumber(Value) or Value
        end

        if not State.target or not State.base then return end

        -- Find the new reactor
        for ListedItem in Item.ItemList do
            local Reactor = ListedItem.Submarine == Submarine and tostring(ListedItem.Prefab.Identifier) == State.target and GetReactor(ListedItem)

            -- Adjust the MaxPowerOutput according to the defined bonus
            if Reactor then
                Reactor.MaxPowerOutput = math.max(State.base + GetBonus(State.target, State.base), 0)

                -- Sync it to clients or the UI starts tweaking
                local Property = Reactor.SerializableProperties[Identifier("MaxPowerOutput")]

                if Property then
                    Networking.CreateEntityEvent(ListedItem, Item.ChangePropertyEventData(Property, Reactor))
                end

                -- Remove the SyncItem
                Entity.Spawner.AddEntityToRemoveQueue(SyncItem)
                return
            end
        end

        -- Wait a bit so the reactor has time to properly load in
    end, 5000)
end)