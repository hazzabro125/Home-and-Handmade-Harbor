-- Filled in by the OnCreate element in the XML patch files, see the examples
-- AllowSwap: can the item be swapped out for something in the same category?
-- AllowDetach: can the item be detached with the item catalog thingy?
Hazbour.HookedItems = Hazbour.HookedItems or {}

Hook.Add("item.created", "PatchCreatedItems", function(item)
    -- Skip if not our item
    if item == nil or item.Prefab == nil then return end
    -- Skip if no item specific settings
    local settings = Hazbour.HookedItems[tostring(item.Prefab.Identifier)]
    if settings == nil then return end

    -- Wait a moment so we don't explode if game broke
    Timer.Wait(function()
        if item.Removed then return end

        -- Swapping
        if settings.AllowSwap then
            item.AllowSwapping = true
        end

        -- Detaching
        if settings.AllowDetach and not item.HasTag("detachable") then
            item.AddTag(Identifier("detachable"))
        end
    end, 1)
end)