function Hazbour.IsHoldingFubar(character)

    for HeldItem in character.HeldItems do
        if tostring(HeldItem.Prefab.Identifier) == "hazbour_fubar" then
            holdingFubar = true
            return true
        end
    end

    return false
end

function Hazbour.ApplyRotation(entityID, degrees)
    local target = Entity.FindEntityByID(entityID)
    if target == nil or not target.HasTag("detachable") then return end
        
    target.Rotation = degrees 
end

function Hazbour.ApplyFlip(entityID)
    local target = Entity.FindEntityByID(entityID)
    if target == nil or not target.HasTag("detachable") then return end

    target.FlipX(false)
end

function Hazbour.SendRotation(entityID, degrees)
    if Game.IsSingleplayer then
        Hazbour.ApplyRotation(entityID, degrees)
        return
    end

    local netMsg = Networking.Start("HazbourRotate")
    netMsg.WriteUInt16(entityID)
    netMsg.WriteInt16(degrees)
    Networking.Send(netMsg)
end

function Hazbour.SendFlip(entityID)
    if Game.IsSingleplayer then
        Hazbour.ApplyFlip(entityID)
        return
    end

    local netMsg = Networking.Start("HazbourFlip")
    netMsg.WriteUInt16(entityID)
    Networking.Send(netMsg)
end