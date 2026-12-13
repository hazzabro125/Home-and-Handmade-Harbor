LuaUserData.RegisterType("HomeAndHarbor.ItemCatalog")

-- Since we cannot patch the Reclaimable code directly, scuff it!
-- If we're holding the Device Catalog looking at something in the catalog, add the detachable tag. Remove it when we're not using the item.
-- We only do this on our own submarine so we can't just rip apart other subs.
Hook.Add("item.use", "Hazbour.MarkDetachable", function(UsedItem, User)
    local Target = User and User.FocusedItem
    if not Target or Target.HasTag("detachable") or Target.CurrentHull == nil then return end
    if not Target.Submarine or Target.Submarine.TeamID ~= CharacterTeamType.Team1 then return end

    for Component in UsedItem.Components do
        if tostring(Component.Name) == "ItemCatalog" then
            Target.AddTag(Identifier("detachable"))
            if not Component.CanBeReclaimed(Target) then Target.RemoveTag(Identifier("detachable")) end
            return
        end
    end
end)