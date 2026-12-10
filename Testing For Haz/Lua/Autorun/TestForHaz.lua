Hazbour = Hazbour or {}
Hazbour.Path = table.pack(...)[1]

dofile(Hazbour.Path.."/Lua/Scripts/Shared/AddSwappability.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/AddToCatalog.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/AdjustItemParameters.lua")
dofile(Hazbour.Path.."/Lua/Scripts/Shared/PatchDeviceCatalog.lua")

Timer.Wait(function()
    Hazbour.AddItemToCatalog()
    Hazbour.AddSwappableItems()
    Hazbour.PatchDeviceCatalog()
end, 1)