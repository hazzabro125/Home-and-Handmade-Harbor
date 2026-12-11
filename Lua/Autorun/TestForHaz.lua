Hazbour = Hazbour or {}
Hazbour.Path = table.pack(...)[1]

dofile(Hazbour.Path.."/Lua/Scripts/Shared/FuckMyLife.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/Hooks.lua")

-- Wait a bit so other functions can add their own paths
Timer.Wait(function()
    Hazbour.ApplyAllPatches()
end, 100)