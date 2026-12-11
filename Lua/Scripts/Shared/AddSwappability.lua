-- Each entry has the Item Identifier (case sensitive!!) + the XML snippit we want to give that item.
Hazbour.SwappableEntries = {
    op_researchterminal =
    [[
        <SwappableItem price="4000" replacementonuninstall="devicehardpoint" origin="247,297" swapidentifier="swapdevice">
            <SchematicSprite texture="Content/Items/Reactor/device_schematics.png" sourcerect="576,576,392,245" />
        </SwappableItem>
    ]],
}

-- extra tags to append to an item's existing tags
Hazbour.ExtraTags = {
    op_researchterminal = { "largeswappabledevice" },
}

-- adds tags to the prefab's parsed tag set AND to any items already spawned
function Hazbour.AddTagsToPrefab(itemPrefab, tagNames)
    for _, tagName in ipairs(tagNames) do
        local tag = Identifier(tagName)

        if not itemPrefab.Tags.Contains(tag) then
            itemPrefab.tags = itemPrefab.Tags.Add(tag)
        end
        print("[Hazbour] " .. tostring(itemPrefab.Identifier) .. " has tag '" .. tagName .. "': "
            .. tostring(itemPrefab.Tags.Contains(tag)))

        -- items that already exist may need the tag assigned
        for item in Item.ItemList do
            if item.Prefab == itemPrefab and not item.HasTag(tag) then
                item.AddTag(tag)
            end
        end
    end
end

function Hazbour.AddSwappableItems()
    LuaUserData.RegisterType("Barotrauma.SwappableItem")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SwappableItem")
    LuaUserData.MakeFieldAccessible(Descriptors["Barotrauma.ItemPrefab"], "tags")
    local SwappableItem = LuaUserData.CreateStatic("Barotrauma.SwappableItem")

    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableHashSet`1[[Barotrauma.Identifier, BarotraumaCore]]")


    for ItemIdentifier, XMLSnippit in pairs(Hazbour.SwappableEntries) do
        if ItemPrefab.Prefabs.ContainsKey(ItemIdentifier) then
            local itemPrefab = ItemPrefab.Prefabs[ItemIdentifier]

            -- append any extra tags 
            local extraTags = Hazbour.ExtraTags[ItemIdentifier]
            if extraTags then
                local ok, err = pcall(Hazbour.AddTagsToPrefab, itemPrefab, extraTags)
                if not ok then
                    print("[Hazbour] Tag step failed for " .. ItemIdentifier .. ": " .. tostring(err))
                end
            end

            -- We replace the entry!
            local xdoc = XDocument.Parse(XMLSnippit)
            local contentElement = ContentXElement(itemPrefab.ContentPackage, xdoc.Root)
            itemPrefab.set_SwappableItem(SwappableItem.__new(contentElement))
            print("[Hazbour] Swappable entry applied to " .. ItemIdentifier)
        end
    end
end
-- items created after this script runs won't have the tag
Hook.Add("item.created", "Hazbour.ApplyExtraTags", function(item)
    local tags = Hazbour.ExtraTags[tostring(item.Prefab.Identifier)]
    if tags then
        for _, tagName in ipairs(tags) do
            pcall(function() item.AddTag(Identifier(tagName)) end)
        end
    end
end)