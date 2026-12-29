--- Developed using LifeBoatAPI - Stormworks Lua plugin for VSCode - https://code.visualstudio.com/download (search "Stormworks Lua with LifeboatAPI" extension)
--- If you have any issues, please report them here: https://github.com/nameouschangey/STORMWORKS_VSCodeExtension/issues - by Nameous Changey


--[====[ HOTKEYS ]====]
-- Press F6 to simulate this file
-- Press F7 to build the project, copy the output from /_build/out/ into the game to use
-- Remember to set your Author name etc. in the settings: CTRL+COMMA


--[====[ EDITABLE SIMULATOR CONFIG - *automatically removed from the F7 build output ]====]
---@section __LB_SIMULATOR_ONLY__
do
    ---@type Simulator -- Set properties and screen sizes here - will run once when the script is loaded
    simulator = simulator
    simulator:setScreen(1, "3x3")
    simulator:setProperty("Units of Speed", "Kph")

    -- Runs every tick just before onTick; allows you to simulate the inputs changing
    ---@param simulator Simulator Use simulator:<function>() to set inputs etc.
    ---@param ticks     number Number of ticks since simulator started
    function onLBSimulatorTick(simulator, ticks)

        simulator:setInputNumber(1, simulator:getSlider(1) * 100)
        simulator:setInputNumber(2, simulator:getSlider(2) * 2000)
        simulator:setInputNumber(3, 0.15)
        simulator:setInputNumber(4, 0.02)
        simulator:setInputNumber(5, 20)
        simulator:setInputNumber(6, 0.03)
        simulator:setInputNumber(9, 0.1)
        simulator:setInputNumber(10, 0.05)
    end;
end
---@endsection


--[====[ IN-GAME CODE ]====]

-- try require("Folder.Filename") to include code from another file in this, so you can store code in libraries
-- the "LifeBoatAPI" is included by default in /_build/libs/ - you can use require("LifeBoatAPI") to get this, and use all the LifeBoatAPI.<functions>!

-- Number inputs:
-- 1: speed (m/s), 2: altitude (m), 3: compass (signed turns, east negative),
-- 4: pitch (turns), 5: engine RPS, 6: roll (turns),
-- 9: pilot-seat Look X, 10: Look Y (signed turns, down negative, up positive).
local speed, altitude, heading, pitch, engineRps, roll, lookX, lookY = 0, 0, 0, 0, 0, 0, 0, 0
local speedUnit = property.getText("Units of Speed")
local speedFactors = {
    Kph = 3.6,
    Knot = 1.943844,
    mph = 2.236936
}

function onTick()
    speed = input.getNumber(1)
    altitude = input.getNumber(2)
    heading = -input.getNumber(3) * 360
    pitch = input.getNumber(4) * 360
    engineRps = input.getNumber(5)
    roll = input.getNumber(6) * 360
    lookX = input.getNumber(9)
    lookY = input.getNumber(10)
end

local function drawTextRight(x, y, text)
    screen.drawText(x - #text * 5, y, text)
end

local function drawAttitude(cx, cy, width, height, pitchDegrees, rollDegrees, lookPitchDegrees)
    local scale = height / 61
    local angle = math.rad(rollDegrees)
    local directionX, directionY = math.cos(angle), math.sin(angle)
    local normalX, normalY = -directionY, directionX
    local viewShiftY = lookPitchDegrees * scale

    local function drawAttitudeLine(offset, halfLength)
        local displacement = (pitchDegrees - offset) * scale
        local lineCenterX = cx + normalX * displacement
        local lineCenterY = cy + viewShiftY + normalY * displacement
        local dx, dy = directionX * halfLength, directionY * halfLength
        screen.drawLine(lineCenterX - dx, lineCenterY - dy, lineCenterX + dx, lineCenterY + dy)
    end

    drawAttitudeLine(0, width * 0.28)
    for mark = -90, 90, 10 do
        if mark ~= 0 then
            drawAttitudeLine(mark, mark % 20 == 0 and 6 or 3.5)
        end
    end

    local crossX = cx + normalX * pitchDegrees * scale
    local crossY = cy + viewShiftY + normalY * pitchDegrees * scale
    screen.drawLine(crossX - directionX * 10, crossY - directionY * 10,
        crossX - directionX * 3, crossY - directionY * 3)
    screen.drawLine(crossX + directionX * 3, crossY + directionY * 3,
        crossX + directionX * 10, crossY + directionY * 10)
    screen.drawLine(crossX - normalX * 3, crossY - normalY * 3,
        crossX + normalX * 3, crossY + normalY * 3)
end

local function drawCompassTape(cx, y, width, centerHeading)
    local scale = width / 270
    local halfWidth = width / 2 - 4
    local margin = 4
    local labels = {
        [0] = "N", [45] = "NE", [90] = "E", [135] = "SE",
        [180] = "S", [225] = "SW", [270] = "W", [315] = "NW"
    }

    screen.drawLine(margin, y, width - margin, y)

    local firstHeading = math.floor((centerHeading - halfWidth / scale) / 5) * 5
    local lastHeading = math.ceil((centerHeading + halfWidth / scale) / 5) * 5
    for tickHeading = firstHeading, lastHeading, 5 do
        local relativeHeading = (tickHeading - centerHeading + 180) % 360 - 180
        local x = cx + relativeHeading * scale
        if x >= margin and x <= width - margin then
            local normalizedHeading = tickHeading % 360
            local label = labels[normalizedHeading]
            if normalizedHeading % 10 == 0 or label then
                local tickLength = normalizedHeading % 30 == 0 and 5 or 2.5
                screen.drawLine(x, y, x, y + tickLength)
            end

            if label and x >= margin + #label * 2.5 and x <= width - margin - #label * 2.5 then
                screen.drawText(x - #label * 2.5, y + 7, label)
            end
        end
    end

    screen.drawLine(cx - 3, y - 2, cx, y + 2)
    screen.drawLine(cx + 3, y - 2, cx, y + 2)
end

function onDraw()
    local width = screen.getWidth()
    local height = screen.getHeight()
    local margin = math.max(2, math.floor(width * 0.04))
    local centerX = width / 2
    local centerY = height / 2
    local dataY = 32
    local speedDisplay = speed * (speedFactors[speedUnit] or speedFactors.Kph)

    screen.setColor(0, 210, 35)
    screen.drawText(margin, dataY, "SPD")
    screen.drawText(margin, dataY + 7, string.format("%.1f %s", speedDisplay, speedUnit))
    drawTextRight(width - margin, dataY, "ALT")
    drawTextRight(width - margin, dataY + 7, string.format("%4.0f", altitude))

    local viewHeading = (heading + lookX * 360) % 360
    screen.drawText(centerX - 7, 8, string.format("%03d", math.floor(viewHeading + 0.5) % 360))
    drawCompassTape(centerX, 19, width, viewHeading)
    drawAttitude(centerX, centerY, width, height, pitch, roll, lookY * 360)

    drawTextRight(width - margin - 30, height - 14, "HDG")
    drawTextRight(width - margin - 30, height - 7, string.format("%03.0f", heading % 360))
    drawTextRight(width - margin, height - 14, "RPS")
    drawTextRight(width - margin, height - 7, string.format("%4.1f", engineRps))
end