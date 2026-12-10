
-- Each entry has the Item Identifier (case sensitive!!) + the XML snippit we want to give that item.
Hazbour.SwappableEntries = {
    op_researchterminal =
    [[
        <SwappableItem price="2000" replacementonuninstall="devicehardpoint" origin="247,297" swapidentifier="swapdevice">
            <SchematicSprite texture="Content/Items/Reactor/device_schematics.png" sourcerect="576,576,392,245" />
        </SwappableItem>
    ]],
}

function Hazbour.AddSwappableItems()
    LuaUserData.RegisterType("Barotrauma.SwappableItem")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SwappableItem")
    local SwappableItem = LuaUserData.CreateStatic("Barotrauma.SwappableItem")

    for ItemIdentifier, XMLSnippit in pairs(Hazbour.SwappableEntries) do
        if ItemPrefab.Prefabs.ContainsKey(ItemIdentifier) then
            local itemPrefab = ItemPrefab.Prefabs[ItemIdentifier]

            -- Add largeswappabledevice tag? wont work..
            if ItemIdentifier == "op_researchterminal" then
                itemPrefab.ConfigElement.SetAttributeValue(
                    "tags",
                    "largeswappabledevice"
                )
            end

            -- We replace the entry!
            local xdoc = XDocument.Parse(XMLSnippit)
            local contentElement = ContentXElement(itemPrefab.ContentPackage, xdoc.Root)
            itemPrefab.set_SwappableItem(SwappableItem.__new(contentElement))
        end
    end
end