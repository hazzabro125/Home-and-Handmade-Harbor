Hazbour = Hazbour or {}
Hazbour.HookedItems = Hazbour.HookedItems or {}

-- XML files to load, relative to the mod folder
Hazbour.PatchFiles = { "/XML/Patches.xml" }

local DictionaryType = "System.Collections.Immutable.ImmutableDictionary`2[[Barotrauma.Identifier,BarotraumaCore],[System.Single,mscorlib]]"
local DictionaryBuilderType = "System.Collections.Immutable.ImmutableDictionary`2+Builder[[Barotrauma.Identifier,BarotraumaCore],[System.Single,mscorlib]]"

-- Fabrication recipes are a dictionary of recipe hash -> recipe (the assembly name differs between client and server)
local RecipeDictionaryType = "System.Collections.Immutable.ImmutableDictionary`2[[System.UInt32,mscorlib],[Barotrauma.FabricationRecipe," .. (CLIENT and "Barotrauma" or "DedicatedServer") .. "]]"
local RecipeDictionaryBuilderType = "System.Collections.Immutable.ImmutableDictionary`2+Builder[[System.UInt32,mscorlib],[Barotrauma.FabricationRecipe," .. (CLIENT and "Barotrauma" or "DedicatedServer") .. "]]"

-- Register the types / unlock the private stuff we need, once before we start patching
function Hazbour.PrepareTypes()
    -- Tags
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableHashSet`1[[Barotrauma.Identifier,BarotraumaCore]]")
    LuaUserData.MakeFieldAccessible(Descriptors["Barotrauma.ItemPrefab"], "tags")

    -- SwappableItem
    LuaUserData.RegisterType("Barotrauma.SwappableItem")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SwappableItem")
    Hazbour.SwappableItemType = LuaUserData.CreateStatic("Barotrauma.SwappableItem")

    -- Treatment suitability
    LuaUserData.MakeFieldAccessible(Descriptors["Barotrauma.ItemPrefab"], "treatmentSuitability")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_UseInHealthInterface")

    -- Skill requirement hints (the assembly name differs between client and server)
    -- Nebual thank god you did this shit before me
    local assembly = CLIENT and "Barotrauma" or "DedicatedServer"
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableArray`1[[Barotrauma.SkillRequirementHint," .. assembly .. "]]")
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableArray`1+Builder[[Barotrauma.SkillRequirementHint," .. assembly .. "]]")
    LuaUserData.RegisterType("Barotrauma.SkillRequirementHint")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SkillRequirementHints")
    Hazbour.SkillRequirementHintType = LuaUserData.CreateStatic("Barotrauma.SkillRequirementHint")

    -- Deconstruct
    LuaUserData.RegisterType("Barotrauma.DeconstructItem")
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableArray`1[[Barotrauma.DeconstructItem," .. assembly .. "]]")
    LuaUserData.RegisterType("System.Collections.Immutable.ImmutableArray`1+Builder[[Barotrauma.DeconstructItem," .. assembly .. "]]")
    Hazbour.DeconstructItemType = LuaUserData.CreateStatic("Barotrauma.DeconstructItem")
    for _, Setter in ipairs({ "set_DeconstructTime", "set_DeconstructTimeInOutposts", "set_AllowDeconstruct", "set_RandomDeconstructionOutput", "set_RandomDeconstructionOutputAmount", "set_DeconstructItems" }) do
        LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], Setter)
    end

    -- Fabricate
    LuaUserData.RegisterType("Barotrauma.FabricationRecipe")
    LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_FabricationRecipes")
    Hazbour.FabricationRecipeType = LuaUserData.CreateStatic("Barotrauma.FabricationRecipe")

    -- If something else already registered the dictionary we leave it registered afterwards
    Hazbour.DictionaryWasRegistered = LuaUserData.IsRegistered(DictionaryType)
    if not Hazbour.DictionaryWasRegistered then
        LuaUserData.RegisterType(DictionaryType)
        LuaUserData.RegisterType(DictionaryBuilderType)
    end

    -- Same for the recipe dictionary
    Hazbour.RecipeDictionaryWasRegistered = LuaUserData.IsRegistered(RecipeDictionaryType)
    if not Hazbour.RecipeDictionaryWasRegistered then
        LuaUserData.RegisterType(RecipeDictionaryType)
        LuaUserData.RegisterType(RecipeDictionaryBuilderType)
    end
end

-- Other mods (BetterFabricatorUI for example) expect the dictionary as a Lua table, so we undo our registration
function Hazbour.CleanupTypes()
    if not Hazbour.DictionaryWasRegistered then
        LuaUserData.UnregisterType(DictionaryBuilderType)
        LuaUserData.UnregisterType(DictionaryType)
    end

    if not Hazbour.RecipeDictionaryWasRegistered then
        LuaUserData.UnregisterType(RecipeDictionaryBuilderType)
        LuaUserData.UnregisterType(RecipeDictionaryType)
    end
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
    -- Fuck regex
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

-- Add / overwrite a treatment on the prefab, or remove it when suitability is nil
function Hazbour.EditTreatmentSuitability(itemPrefab, treatment, suitability)
    -- Get existing treatment suitability's (which is a dictionary) and make them mutable
    local dictBuilder = itemPrefab.treatmentSuitability.ToBuilder()
    local treatmentId = Identifier(treatment)

    -- If we're adding something that already exists, nuke it then add the new one
    if dictBuilder.ContainsKey(treatmentId) then
        dictBuilder.Remove(treatmentId)
    end

    if suitability ~= nil then
        dictBuilder.Add(treatmentId, Single(suitability).Value)
        itemPrefab.set_UseInHealthInterface(true)
    end

    -- Make it a dictionary again
    itemPrefab.treatmentSuitability = dictBuilder.ToImmutable()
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

-- Add / overwrite a skill hint on the prefab, or remove it when no element is given
function Hazbour.EditSkillHint(itemPrefab, skill, element)
    local hints = itemPrefab.get_SkillRequirementHints()
    local hintBuilder

    -- An item with no hints has a default (uninitialised) array, so we start from Empty instead
    if hints.IsDefaultOrEmpty then
        hintBuilder = hints.Empty.ToBuilder()
    else
        hintBuilder = hints.ToBuilder()
    end

    -- Clear any existing hint for this skill first (walking backwards so the indexes stay valid)
    for Index = hintBuilder.Count - 1, 0, -1 do
        if tostring(hintBuilder[Index].Skill) == skill then
            hintBuilder.RemoveAt(Index)
        end
    end

    if element ~= nil then
        local contentElement = ContentXElement(itemPrefab.ContentPackage, Hazbour.CopyElement(element))
        hintBuilder.Add(Hazbour.SkillRequirementHintType.__new(contentElement))
    end

    itemPrefab.set_SkillRequirementHints(hintBuilder.ToImmutable())
end

-- Change the deconstruct settings on the prefab (the attributes on the <Deconstruct> element itself)
function Hazbour.EditDeconstructSettings(itemPrefab, element)
    if element.GetAttribute("time") ~= nil then
        local time = element.GetAttributeFloat("time", 1)
        itemPrefab.set_DeconstructTime(time)

        -- Vanilla copies "time" into the outpost time unless timeinoutposts is also written, so we do the same, otherwise the outpost time would stay at the old value
        if element.GetAttribute("timeinoutposts") == nil then
            itemPrefab.set_DeconstructTimeInOutposts(time)
        end
    end

    if element.GetAttribute("timeinoutposts") ~= nil then
        itemPrefab.set_DeconstructTimeInOutposts(element.GetAttributeFloat("timeinoutposts", 1))
    end

    if element.GetAttribute("chooserandom") ~= nil then
        itemPrefab.set_RandomDeconstructionOutput(element.GetAttributeBool("chooserandom", false))
    end

    if element.GetAttribute("amount") ~= nil then
        itemPrefab.set_RandomDeconstructionOutputAmount(element.GetAttributeInt("amount", 1))
    end
end

-- Change the output items for deconstruction
function Hazbour.EditDeconstructItems(itemPrefab, outputElements, removeIdentifiers)
    -- DeconstructItems is immutable, so we edit a mutable copy and write it back at the end
    local builder = itemPrefab.DeconstructItems.ToBuilder()

    -- Remove first starting at the end because removing an entry changes the ones after it
    for Index = builder.Count - 1, 0, -1 do
        local outputIdentifier = tostring(builder[Index].ItemIdentifier)

        if removeIdentifiers == nil or removeIdentifiers[outputIdentifier] then
            builder.RemoveAt(Index)
        end
    end

    -- Add the new outputs
    for _, Output in ipairs(outputElements) do
        builder.Add(Hazbour.DeconstructItemType.__new(Output, itemPrefab.Identifier))
    end

    -- Write the edited list back onto the prefab like before
    itemPrefab.set_DeconstructItems(builder.ToImmutable())
end

-- Build a recipe from a <Fabricate> element the same way the game does when it loads an item
function Hazbour.BuildFabricationRecipe(itemPrefab, element)
    local contentElement = ContentXElement(itemPrefab.ContentPackage, Hazbour.CopyElement(element))
    return Hazbour.FabricationRecipeType.__new(contentElement, itemPrefab.Identifier)
end

function Hazbour.EditFabricationRecipes(itemPrefab, element, action)
    -- FabricationRecipes is immutable (hash -> recipe), so we edit a mutable copy and write it back at the end
    local builder = itemPrefab.FabricationRecipes.ToBuilder()

    if action == "clear" then
        builder.Clear()

    else
        local recipe = Hazbour.BuildFabricationRecipe(itemPrefab, element)

        if builder.ContainsKey(recipe.RecipeHash) then
            builder.Remove(recipe.RecipeHash)
        end

        if action == "add" then
            builder.Add(recipe.RecipeHash, recipe)
        end
    end

    itemPrefab.set_FabricationRecipes(builder.ToImmutable())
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

-- === TreatmentSuitability ===
-- Add: Add a treatment to the item, overwrites the value if it already has it
-- Remove: Take a guess, only needs the identifier
function Hazbour.Handlers.TreatmentSuitability(itemPrefab, element, action)
    local treatment = element.GetAttributeString("identifier")

    if action == "add" then
        Hazbour.EditTreatmentSuitability(itemPrefab, treatment, element.GetAttributeString("suitability"))

    elseif action == "remove" then
        Hazbour.EditTreatmentSuitability(itemPrefab, treatment, nil)
    end
end

-- === SkillRequirementHint ===
-- Add: Add a skill hint to the item, overwrites the level if it already has one for that skill
-- Remove: Take a guess, only needs the identifier
function Hazbour.Handlers.SkillRequirementHint(itemPrefab, element, action)
    local skill = element.GetAttributeString("identifier")

    if action == "add" then
        Hazbour.EditSkillHint(itemPrefab, skill, element)

    elseif action == "remove" then
        Hazbour.EditSkillHint(itemPrefab, skill, nil)
    end
end

-- === Deconstruct ===
-- Add: Make the item deconstructable, change the settings written on the element and add / overwrite its output items
-- Remove: With no children the item is no longer deconstructable. With <Item identifier="x"/> children only those outputs are removed
-- Patch: Change the settings written on the element, leaves the output items alone
function Hazbour.Handlers.Deconstruct(itemPrefab, element, action)
    -- The copy keeps the Deconstruct element as the parent of the <Item>s, DeconstructItem reads its parent
    local copy = Hazbour.CopyElement(element)
    local outputs = {}
    local outputIdentifiers = {}

    for Child in copy.Elements() do
        table.insert(outputs, Child)
        outputIdentifiers[Child.GetAttributeString("identifier")] = true
    end

    if action == "add" then
        itemPrefab.set_AllowDeconstruct(true)
        Hazbour.EditDeconstructSettings(itemPrefab, element)

        -- Overwrites outputs with the same identifier, keeps the rest
        Hazbour.EditDeconstructItems(itemPrefab, outputs, outputIdentifiers)

    elseif action == "remove" then
        if #outputs == 0 then
            itemPrefab.set_AllowDeconstruct(false)
            Hazbour.EditDeconstructItems(itemPrefab, {}, nil)
        else
            Hazbour.EditDeconstructItems(itemPrefab, {}, outputIdentifiers)
        end

    elseif action == "patch" then
        Hazbour.EditDeconstructSettings(itemPrefab, element)
    end
end

-- === Fabricate ===
-- Add: Add a recipe to the item, replaces an identical one
-- Remove: With no attributes and no children, removes EVERY recipe. Otherwise removes the recipe that exactly matches the element
function Hazbour.Handlers.Fabricate(itemPrefab, element, action)
    if action == "add" then
        Hazbour.EditFabricationRecipes(itemPrefab, element, "add")

    elseif action == "remove" then
        local isEmpty = not element.HasAttributes and not element.HasElements

        if isEmpty then
            Hazbour.EditFabricationRecipes(itemPrefab, element, "clear")
        else
            Hazbour.EditFabricationRecipes(itemPrefab, element, "remove")
        end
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

    Hazbour.CleanupTypes()
end