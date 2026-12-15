
-- Item IDs for the ones that cant be replaced so you dont softlock yourself
Hazbour.NeverDetachable = {
    ["unitloaddevice"] = true,
}


Hook.Add("item.use", "Hazbour.MarkDetachable", function(UsedItem, User)
    if not UsedItem or not User then return end
 
    local Target = User.FocusedItem
 
    if not Target then return end
    if Hazbour.NeverDetachable[tostring(Target.Prefab.Identifier)] then return end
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

-- Mark everything that's in a catalog as detachable when the round starts, so you don't have to use the fubar on it first
Hook.Add("roundStart", "Hazbour.MarkDetachableOnRoundStart", function()
    -- Which items are in a catalog? Catalogs we care about:
    local catalogs = { "devicecatalog", "decorationcatalog" }
    local catalogSet = {}
    local inCatalog = {}

    -- Items listed inside the catalogs themselves
    for _, CatalogIdentifier in ipairs(catalogs) do
        catalogSet[CatalogIdentifier] = true

        if ItemPrefab.Prefabs.ContainsKey(CatalogIdentifier) then
            local catalogComponent = ItemPrefab.Prefabs[CatalogIdentifier].ConfigElement.GetChildElement("ItemCatalog")

            if catalogComponent ~= nil then
                for Category in catalogComponent.Element.Elements() do
                    if string.lower(Category.Name.LocalName) == "category" then
                        for Entry in Category.Elements() do
                            if string.lower(Entry.Name.LocalName) == "catalogitem" then
                                inCatalog[Entry.GetAttributeString("identifier", "")] = true
                            end
                        end
                    end
                end
            end
        end
    end

    -- Items that define their own CatalogItem (the ones we add in the XML patches)
    for Prefab in ItemPrefab.Prefabs do
        for Child in Prefab.ConfigElement.Element.Elements() do
            if string.lower(Child.Name.LocalName) == "catalogitem" and catalogSet[Child.GetAttributeString("catalog")] then
                inCatalog[tostring(Prefab.Identifier)] = true
                break
            end
        end
    end

    -- Go over every item in the round and tag the ones on our sub that are in a catalog
    for Placed in Item.ItemList do
        if Placed.Submarine ~= nil
            and Placed.Submarine.TeamID == CharacterTeamType.Team1
            and Placed.CurrentHull ~= nil
            and not Placed.HasTag("detachable")
            and not Hazbour.NeverDetachable[tostring(Placed.Prefab.Identifier)]
            and inCatalog[tostring(Placed.Prefab.Identifier)] then

            Placed.AddTag(Identifier("detachable"))
        end
    end
end)