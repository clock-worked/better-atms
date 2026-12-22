--!strict
-- Checks the steps of taking over the stock ATM against a pretend game.
-- Calls no natives. Results go to vise.log.
local Stay = require("atm_stay")
local Take = require("atm_take")

local state: number? = nil
local opened, exits, cleared, closed, dones = "", 0, 0, 0, 0
local open, can_open, exit_answer = false, true, true
local begins, arrivals, handovers = 0, 0, 0
local game = {
    begin = function(_id: string) begins += 1 end,
    arrived = function() arrivals += 1 end,
    handover = function() handovers += 1 end,
    state = function(_id: string): number? return state end,
    open = function(id: string): boolean
        opened = id
        open = can_open
        return can_open
    end,
    is_open = function() return open end,
    close = function() closed += 1; open = false end,
    exit = function(): boolean exits += 1; return exit_answer end,
    clear = function() cleared += 1 end,
    done = function() dones += 1 end,
    log = function(_text: string) end,
}

local checks, failures = 0, 0
local function check(name: string, got: any, wanted: any)
    checks += 1
    if got ~= wanted then
        failures += 1
        vise.log(string.format("ATM takeover test FAIL %s: %s, not %s", name, tostring(got), tostring(wanted)))
    end
end

local t: any
local function run(seconds: number, on: boolean?)
    for _ = 1, math.ceil(seconds / 0.05) do
        t:tick(0.05, on ~= false)
    end
end
local function fresh()
    t = Take.new(game)
    state, opened, exits, cleared, closed, dones = nil, "", 0, 0, 0, 0
    open, can_open, exit_answer = false, true, true
    begins, arrivals, handovers = 0, 0, 0
end

-- As recorded: message, walk-up (3), second message, ready
fresh()
t:message("A")
run(0.2)
check("not yet", opened, "")
state = 3
run(1.5)
check("still walking up", opened, "")
check("controls off while walking up", t:active(), true)
t:message("A")
run(0.05)
check("a second message is not enough", opened, "")
state = 1
run(0.05)
check("opens when ready", opened, "A")
run(5)
check("stays open", open, true)
check("begun once", begins, 1)
check("arrived once", arrivals, 1)
check("nobody asked to leave", exits, 0)
open = false -- the player pressed Exit
run(0.05)
check("asks the character to leave", exits, 1)
exit_answer = false
run(0.6)
check("leaving is done", t:active(), false)
check("the plugin is told once", dones, 1)
check("not forced", cleared, 0)

-- Ready without a second message: the game's state says so
fresh()
t:message("A"); state = 3; run(1); state = 1; run(0.05)
check("opens by state", opened, "A")
t:message("A"); t:message("A")
check("the later message: arrived, once", arrivals, 1)
state = nil
run(3)
check("ended by the game: the screen stays", open, true)
check("controls still off", t:active(), true)
check("not cleaned up yet", dones, 0)
open = false -- the player pressed Exit
run(0.1)
check("nothing to ask", exits, 0)
check("cleaned up", dones, 1)
check("free again", t:active(), false)

-- A long walk before the interaction starts
fresh()
t:message("A"); t:message("A"); run(4)
check("still waiting", dones, 0)
t:message("A"); state = 1; run(0.05)
check("the later message is enough when it is there", opened, "A")
check("which means arrived", arrivals, 1)
check("begun once for all of it", begins, 1)
fresh()
t:message("A"); run(6.2)
check("never started: cleaned up", dones, 1)
check("and free", t:active(), false)

-- The player walks off before arriving, then tries again
fresh()
t:message("A"); state = 3; run(0.5); state = nil; run(0.5)
t:message("A"); state = 3; run(0.1)
check("a new try starts over", opened, "")
state = 1; run(0.05)
check("and opens", opened, "A")
t:stock()
check("stock screen opened: ours closes", open, false)
check("and hands over", handovers, 1)
run(1)
check("and the character is left alone", exits, 0)

-- The game still remembers the last visit as "there"
fresh()
t:message("A"); state = 1; run(0.3)
check("an old step does not open it", opened, "")
state = 3; run(0.3); state = 1; run(0.05)
check("the new one does", opened, "A")

-- Problems
fresh()
can_open = false
t:message("A"); state = 3; run(0.1); state = 1; run(0.05)
check("cannot open: leave", exits, 1)
fresh()
t:message("A"); state = 3; run(12.2)
check("never ready: leave", exits > 0, true)
run(7)
check("will not leave: stop it once", cleared, 1)
check("then free", t:active(), false)
fresh()
t:message("A"); state = 3; run(0.2); run(0.1, false)
check("switched off on the way: leave", exits, 1)
check("switched off: no screen", opened, "")

-- What we tell the game must be taken back in full
local calls = ""
Stay.test(function(name: string, _sig: string, ...: any): any
    local args = { ... }
    local last = args[#args]
    if name == "ENTITY::_SET_ENTITY_INTERACTION_ENABLED" then
        calls ..= if args[3] then "+use " else "-use "
    elseif name == "MISC::_SET_SCRIPT_GLOBAL_FLAG" then
        calls ..= if last then "+flag " else "-flag "
    else
        calls ..= string.format("%s%X ", if name == "MISC::ACTIVATE_GOAL_CONTEXT" then "+" else "-", last)
    end
    return nil
end)
Stay.finish()
check("nothing begun, nothing undone", calls, "")
Stay.begin("atm"); Stay.begin("atm")
check("begin", calls, "+use -flag -78626ED2 +C89E461 ")
calls = ""; Stay.arrive(); Stay.arrive()
check("arrive", calls, "+537A6618 ")
calls = ""; Stay.finish(); Stay.finish()
check("finish", calls, "-537A6618 +flag +78626ED2 -C89E461 -use ")
Stay.begin("atm"); calls = ""; Stay.finish()
check("never arrived", calls, "+flag +78626ED2 -C89E461 -use ")
Stay.test(nil)

vise.log(string.format("ATM takeover test: %d checks, %d failed", checks, failures))
