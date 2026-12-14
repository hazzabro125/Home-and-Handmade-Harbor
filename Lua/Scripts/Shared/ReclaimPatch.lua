Hook.Add("item.use", "Hazbour.MarkDetachable", function(UsedItem, User)
    if not UsedItem or not User then return end
 
    local Target = User.FocusedItem
 
    if not Target then return end
    if Target.HasTag("detachable") then return end
    if Target.CurrentHull == nil then return end
    if not Target.Submarine then return end
    if Target.Submarine.TeamID ~= CharacterTeamType.Team1 then return end
 
    -- Check whether the used item has an ItemCatalog component
    local HasCatalog = false
 
    for Component in UsedItem.Components do
        if string.lower(tostring(Component.Name)) == "itemcatalog" then
            HasCatalog = true
            break
        end
    end
 
    if not HasCatalog then return end
 
    -- Mark target as detachable
    Target.AddTag(Identifier("detachable"))
end)