Hazbour = Hazbour or {}
Hazbour.Path = table.pack(...)[1]

dofile(Hazbour.Path.."/Lua/Scripts/Shared/XMLPatcher.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/ReactorSwapper.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/ReclaimPatch.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/PlacedItemEditing.lua")


if CLIENT then
    dofile(Hazbour.Path.."/Lua/Scripts/Client/NetworkingClient.lua")
end

if SERVER then
    dofile(Hazbour.Path.."/Lua/Scripts/Server/NetworkingServer.lua")  
end

-- Wait a bit so other functions can add their own paths
Timer.Wait(function()
    Hazbour.AddXMLOverrides(Hazbour.Path, "/XML/Swappable.xml")
    Hazbour.AddXMLOverrides(Hazbour.Path, "/XML/CatalogPatches.xml")
    Hazbour.AddXMLOverrides(Hazbour.Path, "/XML/Fubar.xml")
    Hazbour.ApplyOverrides()
end, 1)