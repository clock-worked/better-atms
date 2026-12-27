--!strict
-- What the player can choose, on a page in the pause menu when Mod Settings is installed. Without it, the defaults;
-- Page Down then still turns the mod on and off. The texts are in English only: the released Mod Settings draws no
-- other letters.
local ModSettings = require("mod_settings")

local Settings = {}

-- Called when the player turned the mod on or off on the page, not by Page Down.
Settings.switched = nil :: ((boolean) -> ())?

local settings = ModSettings.register({
    id = "atm_mod",
    name = "Better ATMs",
    rows = {
        {
            kind = "switch", key = "on", label = "Use Better ATMs", default = true,
            help = "Off brings the game's own ATM screen back. Page Down does the same.",
        },
        {
            kind = "list", key = "digit", label = "Starting digit", default = 3, -- the places of Flow.PLACES
            options = { "1", "10", "100", "1K", "10K", "100K" },
            help = "How much left and right change the amount by when you open an ATM.",
        },
        {
            kind = "list", key = "deposit", label = "Deposits start at", default = 1,
            options = { "Everything", "$0" },
            help = "The amount already filled in on the Deposit page.",
        },
    },
    on_change = function(key: string, value: any)
        if key == "on" and Settings.switched ~= nil then
            Settings.switched(value)
        end
    end,
})

function Settings.on(): boolean
    return settings.get("on")
end

function Settings.set_on(on: boolean)
    settings.set("on", on)
end

-- For Flow.new
function Settings.flow(): { place: number, empty: boolean }
    return { place = settings.get("digit"), empty = settings.get("deposit") == 2 }
end

return Settings
