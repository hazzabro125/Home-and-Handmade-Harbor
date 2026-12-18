Hazbour.OverrideXMLPaths = {}
Hazbour.AppliedXMLPaths = {}
Hazbour.HookedItems = Hazbour.HookedItems or {}

-- Add a new path to an XML file containing overrides.
function Hazbour.AddXMLOverrides(ModDir, RelPath)
	if not ModDir or not RelPath then return end

	local Path = (ModDir .. "/" .. RelPath:gsub("^[/\\]+", "")):gsub("\\", "/")
	for _, Old in ipairs(Hazbour.OverrideXMLPaths) do
		if Old == Path then return end
	end

	table.insert(Hazbour.OverrideXMLPaths, Path)
end

-- Check if an element matches a selector like "Item[@identifier='a' or @identifier='b']".
local function MatchesSelector(Element, Selector)
	local Tag, Filter = Selector:match("^%s*([^%[%s]+)%s*%[(.-)%]%s*$")
	Tag = Tag or Selector:match("^%s*(.-)%s*$")
	if Tag ~= "*" and Element.Name.LocalName ~= Tag then return false end
	if not Filter then return true end

	for Group in (Filter .. " or "):gmatch("(.-)%s+or%s+") do
		local AllMatch = true

		for Check in (Group .. " and "):gmatch("(.-)%s+and%s+") do
			local Attr, Op, Wanted = Check:match("^%s*@([%w_]+)%s*(!?=)%s*['\"](.-)['\"]%s*$")
			local Value = Attr and (Element.GetAttributeString(Attr) or "") or nil
			if not Attr or (Op == "=" and Value ~= Wanted) or (Op == "!=" and Value == Wanted) then
				AllMatch = false
				break
			end
		end

		if AllMatch then return true end
	end

	return false
end

-- Split target path into item selector + inner path, then return all matching (Prefab, Element) pairs.
local function GetTargetElements(TargetPath)
	local Found = {}
	local Path = TargetPath:match("^%s*/?(.-)%s*$")
	local Root, Inner = Path:match("^([^/]+)/?(.*)$")
	if not Root or not Root:match("^Item") then return Found end

	for Prefab in ItemPrefab.Prefabs do
		local Base = Prefab.ConfigElement and Prefab.ConfigElement.Element

		if Base and MatchesSelector(Base, Root) then
			local Current = { Base }

			for Segment in Inner:gmatch("[^/]+") do
				local Next = {}

				for _, Parent in ipairs(Current) do
					for Child in Parent.Elements() do
						if MatchesSelector(Child, Segment) then table.insert(Next, Child) end
					end
				end

				Current = Next
			end

			for _, Element in ipairs(Current) do
				table.insert(Found, { Prefab = Prefab, Element = Element })
			end
		end
	end

	return Found
end

-- Copy or merge <Category> entries from source items into this item's ItemCatalog.
local function InheritCatalogCategories(Prefab, Sources)
	local Catalog = Prefab.ConfigElement and Prefab.ConfigElement.GetChildElement("ItemCatalog")
	if Catalog == nil or not Sources then return end

	-- Clear existing categories so running twice doesn't duplicate them.
	local Old = {}
	for Child in Catalog.Element.Elements() do
		if string.lower(Child.Name.LocalName) == "category" then table.insert(Old, Child) end
	end

	for _, Category in ipairs(Old) do Category.Remove() end

	for SourceId in string.gmatch(Sources, "[^,%s]+") do
		if ItemPrefab.Prefabs.ContainsKey(SourceId) then
			local SourceCatalog = ItemPrefab.Prefabs[SourceId].ConfigElement.GetChildElement("ItemCatalog")
			if SourceCatalog ~= nil then
				for Category in SourceCatalog.Element.Elements() do
					if string.lower(Category.Name.LocalName) == "category" then
						local CatId = Category.GetAttributeString("identifier", "")
						local Match = nil

						for Other in Catalog.Element.Elements() do
							if string.lower(Other.Name.LocalName) == "category" and Other.GetAttributeString("identifier", "") == CatId then
								Match = Other
								break
							end
						end

						if Match == nil then
							Catalog.Element.Add(XElement.Parse(Category.ToString()))
						else
							-- Only add CatalogItems that Match doesn't already have.
							local Known = {}
							for Entry in Match.Elements() do
								if string.lower(Entry.Name.LocalName) == "catalogitem" then
									Known[Entry.GetAttributeString("identifier", "")] = true
								end
							end
							local ToAdd = {}
							for Entry in Category.Elements() do
								if string.lower(Entry.Name.LocalName) == "catalogitem" and not Known[Entry.GetAttributeString("identifier", "")] then
									table.insert(ToAdd, Entry)
								end
							end
							for _, Entry in ipairs(ToAdd) do Match.Add(XElement.Parse(Entry.ToString())) end
						end
					end
				end
			end
		end
	end
end

-- Add / Remove tags on an existing element.
local function EditTags(Element, Text, Adding)
	local Name = "tags"
	local Current = ""

	for Attr in Element.Attributes() do
		if string.lower(Attr.Name.LocalName) == "tags" then
			Name = Attr.Name.LocalName
			Current = Attr.Value
			break
		end
	end

	local Tags, Seen = {}, {}
	for Tag in string.gmatch(Current, "[^,%s]+") do
		local Lower = string.lower(Tag)
		if not Seen[Lower] then
			Seen[Lower] = true
			table.insert(Tags, Tag)
		end
	end

	for Tag in string.gmatch(Text, "[^,%s]+") do
		local Lower = string.lower(Tag)

		if Adding and not Seen[Lower] then
			Seen[Lower] = true
			table.insert(Tags, Tag)

		elseif not Adding and Seen[Lower] then
			Seen[Lower] = nil
			for Index, Existing in ipairs(Tags) do
				if string.lower(Existing) == Lower then
					table.remove(Tags, Index)
					break
				end
			end
		end
	end

	Element.SetAttributeValue(Name, table.concat(Tags, ","))
end

local function ApplyOperation(Op, BaseTarget, Modified)
	local OpName = Op.Name.LocalName
	local OwnTarget = Op.GetAttributeString("target")
	local Path = (BaseTarget and OwnTarget) and (BaseTarget .. "/" .. OwnTarget) or OwnTarget or BaseTarget
	if not Path or Path == "" then return end

	if OpName == "Patch" then
		for Child in Op.Elements() do ApplyOperation(Child, Path, Modified) end
		return
	end

	local Matches = GetTargetElements(Path)
	if #Matches == 0 then return end

	if OpName == "Add" then
		local Key = Op.GetAttributeString("key")
		for _, Match in ipairs(Matches) do
			for NewChild in Op.Elements() do
				local KeyVal = Key and NewChild.GetAttributeString(Key) or nil
				local Xml = NewChild.ToString()
				local Exists = false
				for Old in Match.Element.Elements(NewChild.Name) do
					if (KeyVal and Old.GetAttributeString(Key) == KeyVal) or (not KeyVal and Old.ToString() == Xml) then
						Exists = true
						break
					end
				end
				if not Exists then
					Match.Element.Add(XElement.Parse(Xml))
					Modified[Match.Prefab] = true
				end
			end
		end

	elseif OpName == "Replace" then
		for _, Match in ipairs(Matches) do
			if Match.Element.Parent ~= nil then
				for NewChild in Op.Elements() do Match.Element.AddBeforeSelf(XElement.Parse(NewChild.ToString())) end
				Match.Element.Remove()
				Modified[Match.Prefab] = true
			end
		end

	elseif OpName == "Remove" then
		for _, Match in ipairs(Matches) do
			if Match.Element.Parent ~= nil then
				Match.Element.Remove()
				Modified[Match.Prefab] = true
			end
		end

	elseif OpName == "SetAttribute" then
		local Name, Value = Op.GetAttributeString("name"), Op.GetAttributeString("value")
		if Name and Value then
			for _, Match in ipairs(Matches) do
				Match.Element.SetAttributeValue(Name, Value)
				Modified[Match.Prefab] = true
			end
		end

	elseif OpName == "AddTags" or OpName == "RemoveTags" then
		local Text = Op.GetAttributeString("value") or Op.Value
		if Text and Text ~= "" then
			local Adding = (OpName == "AddTags")
			for _, Match in ipairs(Matches) do
				EditTags(Match.Element, Text, Adding)
				Modified[Match.Prefab] = true
			end
		end

	elseif OpName == "InheritCatalogCategories" then
		local From = Op.GetAttributeString("from", "")
		for _, Match in ipairs(Matches) do
			InheritCatalogCategories(Match.Prefab, From)
			Modified[Match.Prefab] = true
		end

	elseif OpName == "OnCreate" then
		local Remove = Op.GetAttributeBool("remove", false)
		for _, Match in ipairs(Matches) do
			local Id = tostring(Match.Prefab.Identifier)
			Hazbour.HookedItems[Id] = not Remove and {
				AllowSwap = Op.GetAttributeBool("AllowSwap", false),
				AllowDetach = Op.GetAttributeBool("AllowDetach", false),
			} or nil
		end
	end
end

-- Load each XML file ONCE + apply edits + re-parse modified ItemPrefabs.
function Hazbour.ApplyOverrides()
	local Assembly = CLIENT and "Barotrauma" or "DedicatedServer"
	LuaUserData.RegisterType("System.Collections.Immutable.ImmutableArray`1[[Barotrauma.SkillRequirementHint," .. Assembly .. "]]")
	LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "ParseConfigElement")
	LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SkillRequirementHints")
	LuaUserData.MakeMethodAccessible(Descriptors["Barotrauma.ItemPrefab"], "set_SwappableItem")

	local Modified = {}
	for _, Path in ipairs(Hazbour.OverrideXMLPaths) do
		if not Hazbour.AppliedXMLPaths[Path] and File.Exists(Path) then
			local Doc = XDocument.Parse(File.Read(Path))
			if Doc.Root then
				for Op in Doc.Root.Elements() do ApplyOperation(Op, nil, Modified) end
				Hazbour.AppliedXMLPaths[Path] = true
			end
		end
	end

	for Prefab, _ in pairs(Modified) do
		if Prefab.ConfigElement then
			local Hints = Prefab.get_SkillRequirementHints()
			if not Hints.IsDefaultOrEmpty then
				Prefab.set_SkillRequirementHints(Hints.Empty)
			end
			Prefab.set_SwappableItem(nil)
			Prefab.ParseConfigElement(Prefab.ParentPrefab)
		end
	end
end

Hook.Add("item.created", "PatchCreatedItems", function(Item)
	if Item == nil or Item.Prefab == nil then return end

	local Settings = Hazbour.HookedItems[tostring(Item.Prefab.Identifier)]
	if Settings == nil then return end

	Timer.Wait(function()
		if Item.Removed then return end

		if Settings.AllowSwap then Item.AllowSwapping = true end
		if Settings.AllowDetach and not Item.HasTag("detachable") then Item.AddTag(Identifier("detachable")) end
	end, 1)
end)