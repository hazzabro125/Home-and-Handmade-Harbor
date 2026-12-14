
Hazbour.HookedItems = Hazbour.HookedItems or {}

-- XML files to load, relative to the mod folder
Hazbour.PatchFiles = { 
    "/XML/Swappable.xml",
    "/XML/CatalogPatches.xml"
 }

-- Register the types / unlock the private stuff we need, once before we start patching
function Hazbour.PrepareTypes()
    -- Tags
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableHashSet`1[[Barotrauma.Identifier,BarotraumaCore]]")
    LuaUserData.MakeFieldAccessible(Descriptors["Barotrauma.ItemPrefab"], "tags")

    -- SwappableItem
    LuaUserData.RegisterType("Barotrauma.SwappableItem")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SwappableItem")
    Hazbour.SwappableItemType = LuaUserData.CreateStatic("Barotrauma.SwappableItem")
end


-- Helpers!

-- Elements from the file already have a parent, so we always work with a copy
function Hazbour.CopyElement(element)
    return XElement.Parse(element.ToString())
end

-- Add or remove tags on the prefab
function Hazbour.EditTags(itemPrefab, text, adding)
    local tagSet = itemPrefab.tags

    -- Grab tags to add / remove between commas
    for Tag in string.gmatch(text, "[^,%s]+") do
        if adding then
            tagSet = tagSet.Add(Identifier(Tag))
        else
            tagSet = tagSet.Remove(Identifier(Tag))
        end
    end

    itemPrefab.tags = tagSet

    -- Change the tags
    local tagNames = {}

    for Tag in tagSet do
        table.insert(tagNames, tostring(Tag))
    end

    itemPrefab.ConfigElement.SetAttributeValue("tags", table.concat(tagNames, ","))
end

-- All CatalogItem elements on the item that belong to the given catalog
function Hazbour.FindCatalogItems(itemPrefab, catalog)
    local found = {}

    -- Go over all elements in the item (things like sprite, body, fabricator whatever) until we find CatalogItem
    for Child in itemPrefab.ConfigElement.Element.Elements() do
        if string.lower(Child.Name.LocalName) == "catalogitem" and Child.GetAttributeString("catalog") == catalog then
            table.insert(found, Child)
        end
    end

    return found
end


-- Make It Do Stuff
-- Each element gets a function with Add, Remove or Patch paths; some don't need them all.
-- The function name has to match the XML element name exactly (case sensitive!!)

Hazbour.Handlers = {}

-- === OnCreate ===
-- This one isn't real. This just tells the item.create hook what to do if we wanna add attributes
-- Add: Set the on-create settings for this item
-- Remove: Clear them
function Hazbour.Handlers.OnCreate(itemPrefab, element, action)
    local itemIdentifier = tostring(itemPrefab.Identifier)

    if action == "add" then
        Hazbour.HookedItems[itemIdentifier] = {
            AllowSwap = element.GetAttributeBool("AllowSwap", false),
            AllowDetach = element.GetAttributeBool("AllowDetach", false),
        }

    elseif action == "remove" then
        Hazbour.HookedItems[itemIdentifier] = nil
    end
end

-- === ItemCatalog ===
-- Used by the device / decoration catalog. We can add to this using CatalogItem (below) and removing it bricks the entire item so don't do that
-- Patch: Change attributes on the item's existing ItemCatalog component
function Hazbour.Handlers.ItemCatalog(itemPrefab, element, action)
    if action ~= "patch" then return end

    local target = itemPrefab.ConfigElement.GetChildElement("ItemCatalog")
    if target == nil then return end

    for Attribute in element.Attributes() do
        target.SetAttributeValue(Attribute.Name.LocalName, Attribute.Value)
    end
end

-- === CatalogItem ===
-- Add: Add a new CatalogItem, skipped if the item already has one for that catalog
-- Remove: Take a guess
-- Patch: Adjust an already existing CatalogItem
function Hazbour.Handlers.CatalogItem(itemPrefab, element, action)
    local catalog = element.GetAttributeString("catalog")
    local existingEntries = Hazbour.FindCatalogItems(itemPrefab, catalog)

    if action == "add" then
        if #existingEntries == 0 then
            itemPrefab.ConfigElement.Element.Add(Hazbour.CopyElement(element))
        end

    elseif action == "remove" then
        for _, Entry in ipairs(existingEntries) do
            Entry.Remove()
        end

    elseif action == "patch" then
        for _, Entry in ipairs(existingEntries) do
            for Attribute in element.Attributes() do
                Entry.SetAttributeValue(Attribute.Name.LocalName, Attribute.Value)
            end
        end
    end
end

-- === InheritCatalogCategories ===
-- Add: Copy every <Category> from another item's ItemCatalog into this item's ItemCatalog, so it can handle the same catalog items
function Hazbour.Handlers.InheritCatalogCategories(itemPrefab, element, action)
    if action ~= "add" then return end

    -- The item we're copying from
    local sourceIdentifier = element.GetAttributeString("from", "")
    if not ItemPrefab.Prefabs.ContainsKey(sourceIdentifier) then return end

    local source = ItemPrefab.Prefabs[sourceIdentifier].ConfigElement.GetChildElement("ItemCatalog")
    local target = itemPrefab.ConfigElement.GetChildElement("ItemCatalog")

    if source == nil or target == nil then return end

    -- Clear out any categories we already have so running this twice doesn't duplicate them
    local oldCategories = {}

    for Child in target.Element.Elements() do
        if string.lower(Child.Name.LocalName) == "category" then
            table.insert(oldCategories, Child)
        end
    end

    for _, Category in ipairs(oldCategories) do
        Category.Remove()
    end

    -- Copy the categories over
    for Child in source.Element.Elements() do
        if string.lower(Child.Name.LocalName) == "category" then
            target.Element.Add(Hazbour.CopyElement(Child))
        end
    end
end

-- === SwappableItem ===
-- Add: Make an item swappable for another via the submarine upgrading system, replaces an existing one
-- Remove: Once more take a guess
function Hazbour.Handlers.SwappableItem(itemPrefab, element, action)
    if action == "add" then
        local contentElement = ContentXElement(itemPrefab.ContentPackage, Hazbour.CopyElement(element))
        itemPrefab.set_SwappableItem(Hazbour.SwappableItemType.__new(contentElement))

    elseif action == "remove" then
        itemPrefab.set_SwappableItem(nil)
    end
end

-- === ConnectionPanel ===
-- Patch: Change attributes on the item's existing ConnectionPanel component (e.g. locked="true")
function Hazbour.Handlers.ConnectionPanel(itemPrefab, element, action)
    if action ~= "patch" then return end

    local target = itemPrefab.ConfigElement.GetChildElement("ConnectionPanel")
    if target == nil then return end

    for Attribute in element.Attributes() do
        target.SetAttributeValue(Attribute.Name.LocalName, Attribute.Value)
    end
end

-- === LinkToolComponent ===
-- Patch: Add ValidLink entries to the item's existing LinkToolComponent (existing ones are kept as they are)
function Hazbour.Handlers.LinkToolComponent(itemPrefab, element, action)
    if action ~= "patch" then return end

    local target = itemPrefab.ConfigElement.GetChildElement("LinkToolComponent")
    if target == nil then return end

    for PatchLink in element.Elements() do
        if string.lower(PatchLink.Name.LocalName) == "validlink" then
            target.Element.Add(Hazbour.CopyElement(PatchLink))
        end
    end
end

-- === Tags ===
-- Add: Add a new tag to the item
-- Remove: Remove a tag from the item
function Hazbour.Handlers.Tags(itemPrefab, element, action)
    if action == "add" then
        Hazbour.EditTags(itemPrefab, element.Value, true)

    elseif action == "remove" then
        Hazbour.EditTags(itemPrefab, element.Value, false)
    end
end


-- Actually Really Make It Do Stuff For Real This Time

-- Blocks run in this order, so we can remove something and add a replacement in the same item
Hazbour.BlockOrder = { "remove", "add", "patch" }

function Hazbour.ApplyPatchFile(relativePath)
    -- GET the file
    local xdoc = XDocument.Parse(File.Read(Hazbour.Path .. relativePath))

    -- Every child of the root is an item, named after its (case sensitive!!) identifier
    for ItemElement in xdoc.Root.Elements() do
        local itemIdentifier = ItemElement.Name.LocalName

        if ItemPrefab.Prefabs.ContainsKey(itemIdentifier) then
            local itemPrefab = ItemPrefab.Prefabs[itemIdentifier]

            for _, BlockName in ipairs(Hazbour.BlockOrder) do

                for Block in ItemElement.Elements() do

                    if string.lower(Block.Name.LocalName) == BlockName then

                        for Child in Block.Elements() do
                            -- No handler for this element = gtfo
                            local handler = Hazbour.Handlers[Child.Name.LocalName]

                            -- If we do have a case for this, act on it
                            if handler then handler(itemPrefab, Child, BlockName) end
                        end
                    end
                end
            end
        end
    end
end

function Hazbour.ApplyAllPatches()
    Hazbour.PrepareTypes()

    for _, Path in ipairs(Hazbour.PatchFiles) do
        Hazbour.ApplyPatchFile(Path)
    end
end

-- Filled in by the OnCreate element in the XML patch files, see the examples
-- AllowSwap: can the item be swapped out for something in the same category?
-- AllowDetach: can the item be detached with the item catalog thingy?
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