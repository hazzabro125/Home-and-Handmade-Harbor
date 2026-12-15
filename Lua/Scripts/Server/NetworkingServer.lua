Hook.Add("loaded", "Hazbour.RotateNetworking", function()
    Networking.Receive("HazbourRotate", function(msg, sender)
        local entityID = msg.ReadUInt16()
        local degrees = msg.ReadInt16()

        local character = sender.Character
        if character == nil or not Hazbour.IsHoldingFubar(character) then return end

        local target = Entity.FindEntityByID(entityID)
        if target == nil or not target.HasTag("detachable") then return end

        Hazbour.ApplyRotation(entityID, degrees)

        -- Send instructions to the clients
        local netMsg = Networking.Start("HazbourRotateSync")
        netMsg.WriteUInt16(entityID)
        netMsg.WriteInt16(degrees)
        Networking.Send(netMsg)
    end)
end)

Hook.Add("loaded", "Hazbour.FlipNetworking", function()
    Networking.Receive("HazbourFlip", function(msg, sender)
        local entityID = msg.ReadUInt16()

        local character = sender.Character
        if character == nil or not Hazbour.IsHoldingFubar(character) then return end

        local target = Entity.FindEntityByID(entityID)
        if target == nil or not target.HasTag("detachable") then return end

        Hazbour.ApplyFlip(entityID)

        -- Send instructions to the clients
        local netMsg = Networking.Start("HazbourFlipSync")
        netMsg.WriteUInt16(entityID)
        Networking.Send(netMsg)
    end)
end)