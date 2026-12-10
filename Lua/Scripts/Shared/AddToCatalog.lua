
-- Each entry has the Item Identifier (case sensitive!!) + the XML snippit we want to add to that item
Hazbour.CatalogEntries = {
    devicehardpoint = 
    [[
        <CatalogItem catalog="devicecatalog" category="devicesmaintenance" cost="1000" maxperoutpost="10" attachestofloor="true">
            <ResourceCost item="steel" amount="2"/>
            <ResourceCost item="rubber" amount="1"/>
        </CatalogItem>
    ]],

    powerdistributor = 
    [[
        <CatalogItem catalog="devicecatalog" category="electricity" cost="300" maxpermodule="20">
          <RequiredResearch identifier="powergrid" />
          <ResourceCost item="iron" amount="2"/>
          <ResourceCost item="electricalwire" amount="1"/>
        </CatalogItem>
    ]],

    shuttlenavterminal = 
    [[
        <CatalogItem catalog="devicecatalog" category="devicesmaintenance" cost="500" maxperoutpost="2">
          <RequiredResearch identifier="militia" />
          <ResourceCost item="fpgacircuit" amount="1"/>
          <ResourceCost item="iron" amount="2"/>
        </CatalogItem>
    ]],
}

function Hazbour.AddItemToCatalog()
    for ItemIdentifier, XMLSnippit in pairs(Hazbour.CatalogEntries) do
        if ItemPrefab.Prefabs.ContainsKey(ItemIdentifier) then
            local itemPrefab = ItemPrefab.Prefabs[ItemIdentifier]
            local element = XElement.Parse(XMLSnippit)
            local catalog = element.GetAttributeString("catalog")

            -- If the item we're checking already has a catalog entry (by another mod for example) we don't add our own to prevent fuckery
            local AlreadyInCatalog = false
            
            for CatalogItemElement in itemPrefab.ConfigElement.GetChildElements("CatalogItem") do
                if CatalogItemElement.GetAttributeString("catalog") == catalog then 
                    AlreadyInCatalog = true 
                    break 
                end
            end

            -- Slap the XML defined in the table above into the item
            if not AlreadyInCatalog then
                itemPrefab.ConfigElement.Element.Add(element)
            end
        end
    end
end