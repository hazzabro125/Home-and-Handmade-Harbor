Hazbour = Hazbour or {}
Hazbour.Path = table.pack(...)[1]

dofile(Hazbour.Path.."/Lua/Scripts/Shared/XMLPatcher.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/ReactorSwapper.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/ReclaimPatch.lua")

-- Wait a bit so other functions can add their own paths
Timer.Wait(function()
    Hazbour.ApplyAllPatches()
end, 100)