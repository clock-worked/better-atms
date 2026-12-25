--!strict
-- Checks that a press counts once, with the timings logged in the game.
local Echo = require("atm_echo")

local checks, failed = 0, 0
local function presses(what: string, wanted: number, direct: { { number } }, game: { { number } }, tick: number?)
    Echo.reset()
    local function on(spans: { { number } }, at: number): boolean
        for _, span in spans do
            if at >= span[1] and at < span[2] then
                return true
            end
        end
        return false
    end
    local dt, before, count = tick or 1 / 60, false, 0
    for i = 0, math.ceil(3 / dt) do
        local real = on(direct, i * dt)
        local now = Echo.real("left", real, real or on(game, i * dt), dt)
        if now and not before then
            count += 1
        end
        before = now
    end
    checks += 1
    if count ~= wanted then
        failed += 1
        vise.log(string.format("FAILED: %s: %d presses, not %d", what, count, wanted))
    end
end

for _, tick in { 1 / 120, 1 / 60, 1 / 30 } do
    presses("left, as logged", 2, { { 0.504, 0.651 }, { 1.340, 1.444 } }, { { 0.683, 0.823 }, { 1.476, 1.579 } }, tick)
    presses("right, as logged", 2, { { 0.810, 0.951 }, { 1.244, 1.349 } }, { { 0.846, 0.994 }, { 1.244, 1.383 } }, tick)
end
presses("quick real presses", 3, { { 0.5, 0.58 }, { 0.7, 0.78 }, { 0.9, 0.98 } }, { { 0.61, 0.69 }, { 0.81, 0.89 }, { 1.01, 1.09 } })
presses("a new press during the echo", 2, { { 0.5, 0.65 }, { 0.75, 0.9 } }, { { 0.68, 0.82 }, { 0.93, 1.07 } })
presses("a controller only the game sees", 3, {}, { { 0.5, 0.6 }, { 0.8, 0.9 }, { 1.0, 1.1 } })
presses("a long echo", 1, { { 0.5, 0.65 } }, { { 0.68, 1.5 } })
presses("only the game, later on", 2, { { 0.5, 0.65 } }, { { 1.2, 1.3 } })

Echo.reset()
vise.log(string.format("ATM echo test: %d checks, %d failed", checks, failed))
