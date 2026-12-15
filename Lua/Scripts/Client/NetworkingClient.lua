Hook.Add("loaded", "Hazbour.RotateNetworking", function()
    Networking.Receive("HazbourRotateSync", function(msg, sender)
        Hazbour.ApplyRotation(msg.ReadUInt16(), msg.ReadInt16())
    end)
end)

Hook.Add("loaded", "Hazbour.FlipNetworking", function()
    Networking.Receive("HazbourFlipSync", function(msg, sender)
        Hazbour.ApplyFlip(msg.ReadUInt16())
    end)
end)


local frame = GUI.Frame(GUI.RectTransform(Vector2(1, 1)), nil)
frame.CanBeFocused = false

local rotationLayer = GUI.Frame(GUI.RectTransform(Vector2(1, 1), frame.RectTransform, GUI.Anchor.Center), nil)
rotationLayer.CanBeFocused = false
rotationLayer.Visible = false

local rotationContent = GUI.Frame(GUI.RectTransform(Vector2(0.1, 0.13), rotationLayer.RectTransform, GUI.Anchor.BottomCenter), "InnerFrame")
rotationContent.RectTransform.RelativeOffset = Vector2(0, 0.2)

local rotationLabel = GUI.TextBlock(GUI.RectTransform(Vector2(0.9, 0.22), rotationContent.RectTransform, GUI.Anchor.TopCenter), "Rotation", nil, nil, GUI.Alignment.Center)
rotationLabel.CanBeFocused = false

local rotationInput = GUI.NumberInput(GUI.RectTransform(Vector2(0.9, 0.3), rotationContent.RectTransform, GUI.Anchor.Center), NumberType.Int)
rotationInput.RectTransform.RelativeOffset = Vector2(0, 0.02)

rotationInput.MinValueInt = -3600
rotationInput.MaxValueInt = 3600
rotationInput.valueStep = 15

local rotationTarget = nil
local updatingInput = false

-- How far away we can be before the box closes
local rotateRange = 100

rotationInput.OnValueChanged = function()
    -- Don't send anything when we're only refreshing the box ourselves
    if updatingInput or rotationTarget == nil then return end
    if not rotationTarget.HasTag("detachable") then return end

    local degrees = rotationInput.IntValue % 360

    if degrees ~= rotationInput.IntValue then
        updatingInput = true
        rotationInput.IntValue = degrees
        updatingInput = false
    end

    Hazbour.SendRotation(rotationTarget.ID, degrees)
end

local flipButton = GUI.Button(GUI.RectTransform(Vector2(0.9, 0.25), rotationContent.RectTransform, GUI.Anchor.BottomCenter), "Flip", GUI.Alignment.Center, "GUIButtonSmall")
flipButton.RectTransform.RelativeOffset = Vector2(0, 0.05)

flipButton.OnClicked = function()
    if rotationTarget == nil or not rotationTarget.HasTag("detachable") then return end

    local target = rotationTarget
    Hazbour.SendFlip(target.ID)

    Timer.Wait(function()
        if target.Removed or rotationTarget ~= target then return end

        updatingInput = true
        rotationInput.IntValue = target.Rotation
        updatingInput = false
    end, 100)
    
    return true
end

Hook.Patch("Barotrauma.GameScreen", "AddToGUIUpdateList", function()
    frame.AddToGUIUpdateList()
end)

-- Show the box while the fubar is in hand and we've looked at a detachable item
Hook.Add("think", "Hazbour.RotateUI", function()
    local character = Character.Controlled

    -- Holding the fubar?
    local holdingFubar = false

    if character ~= nil then
        for HeldItem in character.HeldItems do
            if tostring(HeldItem.Prefab.Identifier) == "hazbour_fubar" then
                holdingFubar = true
                break
            end
        end
    end

    if not holdingFubar then
        rotationTarget = nil
        rotationLayer.Visible = false
        return
    end

    -- Only pick a new target while the mouse isn't on the box, otherwise moving to it would lose the target
    if GUI.MouseOn == nil and PlayerInput.PrimaryMouseButtonClicked() then
        local focused = character.FocusedItem

        if focused ~= nil and focused ~= rotationTarget and focused.HasTag("detachable") then
            rotationTarget = focused

            updatingInput = true
            rotationInput.IntValue = math.floor(rotationTarget.Rotation) % 360
            updatingInput = false
        end
    end

    -- Close if the target is gone or too far away
    if rotationTarget ~= nil then
        local distance = Vector2.Distance(character.WorldPosition, rotationTarget.WorldPosition)

        if rotationTarget.Removed or distance > rotateRange then
            rotationTarget = nil
        end
    end

    rotationLayer.Visible = rotationTarget ~= nil
end)