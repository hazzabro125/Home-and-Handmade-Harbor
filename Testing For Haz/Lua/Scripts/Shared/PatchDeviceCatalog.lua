
-- Keep the Device Catalog outside of outposts + allow placing over other items
Hazbour.CatalogComponentOverrides = {
    DisallowPlacingOverAnyCatalogItemByDefault = "false",
    RemoveIfNotInPlayerInventoryOrOutpostLevel = "false",
    RemoveIfLevelChanged = "false",
    DisallowAttachingOverTags = "",
}

function Hazbour.PatchDeviceCatalog()
    local itemPrefab = ItemPrefab.Prefabs["devicecatalog"]
    if itemPrefab == nil then return end

    local catalogElement = itemPrefab.ConfigElement.GetChildElement("ItemCatalog")
    if catalogElement == nil then return end

    for attribute, value in pairs(Hazbour.CatalogComponentOverrides) do
        catalogElement.SetAttributeValue(attribute, value)
    end
end