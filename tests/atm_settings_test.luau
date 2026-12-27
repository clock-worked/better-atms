--!strict
-- The settings page's choices, as Mod Settings sends them.
local heard: { [string]: (any) -> () }, sent: { [string]: any } = {}, {}
local real = vise.events
local fake = vise :: any
fake.events = {
    on = function(name: string, fn: (any) -> ()) heard[name] = fn end,
    emit = function(name: string, what: any) sent[name] = what end,
}
fake.timer = { after = function() end }
fake.on_unload = function() end
local Flow = require("atm_flow")
local Settings = require("atm_settings")
fake.events = real

local checks, failures = 0, 0
local function check(name: string, got: any, wanted: any)
    checks += 1
    if got ~= wanted then
        failures += 1
        vise.log(string.format("ATM settings test FAIL %s: %s, not %s", name, tostring(got), tostring(wanted)))
    end
end
local function choose(key: string, value: any)
    heard["mod-settings:changed"]({ mod = "atm_mod", key = key, value = value })
end

local page = sent["mod-settings:declare"]
check("declared", page and page.id, "atm_mod")
check("on at first", Settings.on(), true)
check("digit at first", Settings.flow().place, 3)
check("deposit at first", Settings.flow().empty, false)
check("a digit for each place", table.concat(page.rows[2].options, " "), table.concat(Flow.PLACE_NAMES, " "))

local told = 0
Settings.switched = function() told += 1 end
choose("on", false)
check("off from the page", Settings.on(), false)
check("the mod hears it", told, 1)
fake.events = { emit = function(name: string, what: any) sent[name] = what end }
Settings.set_on(true)
fake.events = real
check("on by Page Down", Settings.on(), true)
check("the mod knows that already", told, 1)
check("the page hears it", sent["mod-settings:set"] and sent["mod-settings:set"].value, true)
choose("digit", 6)
choose("deposit", 2)
check("digit", Settings.flow().place, 6)
check("deposit", Settings.flow().empty, true)

vise.log(string.format("ATM settings test: %d checks, %d failed", checks, failures))
