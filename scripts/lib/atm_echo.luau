--!strict
-- Tells a real press from its echo. A button can reach us twice: from the
-- controller itself, and through the game's own controls. The game's can come only
-- after the button was let go (seen with left, not with right; why is not known),
-- and it would count again. Calls nothing, so it can be tested.

local Echo = {}

local WINDOW = 0.3 -- seconds after the real button is let go in which the game's is its echo

local since: { [string]: number } = {} -- seconds since the real button was down
local echo: { [string]: boolean } = {}

-- Once per tick and action. direct: the key or controller button itself is down;
-- held: it is down by any way, the game's controls too. True when the press counts.
function Echo.real(action: string, direct: boolean, held: boolean, dt: number): boolean
    if direct then
        since[action], echo[action] = 0, false
        return true
    end
    local past = (since[action] or math.huge) + dt
    since[action] = past
    echo[action] = held and (echo[action] == true or past < WINDOW)
    return held and not echo[action]
end

function Echo.reset()
    table.clear(since)
    table.clear(echo)
end

return Echo
