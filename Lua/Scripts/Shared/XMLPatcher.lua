
Hazbour.HookedItems = Hazbour.HookedItems or {}

-- XML files to load, relative to the mod folder
Hazbour.PatchFiles = { 
    "/XML/Swappable.xml",
    "/XML/CatalogPatches.xml",
    "/XML/Fubar.xml"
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


-- Add a category to the target ItemCatalog, or merge it into one with the same identifier, merging only adds the CatalogItems the existing category doesn't have yet
function Hazbour.MergeCategory(target, category)
    local categoryIdentifier = category.GetAttributeString("identifier", "")
    local existingCategory = nil

    -- Look for a category with the same identifier
    for Child in target.Element.Elements() do
        if string.lower(Child.Name.LocalName) == "category" and Child.GetAttributeString("identifier", "") == categoryIdentifier then
            existingCategory = Child
            break
        end
    end

    -- Don't have it yet, just copy the whole thing
    if existingCategory == nil then
        target.Element.Add(Hazbour.CopyElement(category))
        return
    end

    -- What does the existing category already have?
    local knownEntries = {}

    for Entry in existingCategory.Elements() do
        if string.lower(Entry.Name.LocalName) == "catalogitem" then
            knownEntries[Entry.GetAttributeString("identifier", "")] = true
        end
    end

    -- Get the items first then add after so we don't change the element while looping over it
    local newEntries = {}

    for Entry in category.Elements() do
        if string.lower(Entry.Name.LocalName) == "catalogitem" and not knownEntries[Entry.GetAttributeString("identifier", "")] then
            table.insert(newEntries, Entry)
        end
    end

    for _, Entry in ipairs(newEntries) do
        existingCategory.Add(Hazbour.CopyElement(Entry))
    end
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
        
        local itemidentifier = tostring(itemPrefab.Identifier)
        local ActualCatalogEntries = {}

        if ItemPrefab.Prefabs.ContainsKey(catalog) then
            local ActualCatalogComponent = itemPrefab.Prefabs[catalog].ConfigElement.GetChildElement("ItemCatalog")
            local ActualCatalogComponent = ItemPrefab.Prefabs[catalog].ConfigElement.GetChildElement("ItemCatalog")

            if ActualCatalogComponent ~= nil then
                for SubCategory in ActualCatalogComponent.Element.Elements() do
                    if string.lower(SubCategory.Name.LocalName) == "category" then
                        for Entry in SubCategory.Elements() do
                            if string.lower(Entry.Name.LocalName) == "catalogitem" and Entry.GetAttributeString("identifier", "") == itemidentifier then
                                table.insert(ActualCatalogEntries, Entry)
                            end
                        end
                    end
                end
            end
        end

        for _, Entry in ipairs(ActualCatalogEntries) do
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
-- Add: Copy every <Category> from the ItemCatalog of each item in "from" (comma-separated) into this item's ItemCatalog. Categories with the same identifier are merged.
function Hazbour.Handlers.InheritCatalogCategories(itemPrefab, element, action)
    if action ~= "add" then return end

    local target = itemPrefab.ConfigElement.GetChildElement("ItemCatalog")
    if target == nil then return end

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

    -- Copy / merge from every source
    for SourceIdentifier in string.gmatch(element.GetAttributeString("from", ""), "[^,%s]+") do
        if ItemPrefab.Prefabs.ContainsKey(SourceIdentifier) then
            local source = ItemPrefab.Prefabs[SourceIdentifier].ConfigElement.GetChildElement("ItemCatalog")

            if source ~= nil then
                for Child in source.Element.Elements() do
                    if string.lower(Child.Name.LocalName) == "category" then
                        Hazbour.MergeCategory(target, Child)
                    end
                end
            end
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
    -- prevent double dip
    if Hazbour.Patched then return end
    Hazbour.Patched = true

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