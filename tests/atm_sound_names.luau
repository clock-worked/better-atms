--!strict
-- Temporary: finds the names of the ATM's sounds. Asks the game whether likely
-- names are in the ATM's sound bank; plays nothing. Results go to vise.log.
local ATM_BANK = 0x4DD56674 -- as the stock ATM script asks for it
local PHONE_BANK = 0x028C8633 -- Phone_SoundSet_Default: has "notification", to check the question itself

local WORDS = string.split("atm button press click select accept confirm back cancel exit enter open close error fail "
    .. "success deposit withdraw withdrawal cash money amount change increase decrease up down left right nav navigate "
    .. "navigation highlight focus scroll toggle tab beep key keypad screen menu page ui start stop loop idle card "
    .. "insert eject receipt print dispense count counter complete transaction transactions welcome thank you thanks "
    .. "goodbye intro outro on off in out next previous prev hover tap touch input number digit value adjust hold slider "
    .. "increment decrement plus minus buckme bank balance process processing loading ok yes no invalid denied approved nav pin keypress digital default soft hard positive negative main sub list item option value", " ")
-- Longer ones, as in the older games' menus
for _, name in string.split("nav_up_down nav_left_right navigate_up_down navigate_left_right menu_nav_up_down "
    .. "menu_nav_left_right atm_nav_up_down atm_nav_left_right pin_button atm_pin_button atm_window money_count_loop "
    .. "count_up_loop amount_change_loop amount_scroll_loop button_press_accept button_press_back button_press_select "
    .. "transaction_success transaction_fail not_enough_cash insufficient_funds thank_you welcome_screen", " ") do
    table.insert(WORDS, name)
end

local phone = -1
local wait, bank, at, found, asked, finished = 3, nil :: number?, 0, 0, 0, false

local function call(name: string, sig: string, ...: any): any
    local ok, result = pcall(vise.native.call, name, sig, ...)
    if not ok then
        vise.log("ATM sounds: " .. name .. ": " .. tostring(result))
        finished = true
        return nil
    end
    return result
end

local function has(id: number, name: string): boolean
    asked += 1
    return call("AUDIO::_AUDIO_SOUNDBANK_CHECK_SOUND_EXISTS", "i32,u32->b", id, vise.joaat(name)) == true
end

local function try(name: string)
    if finished or bank == nil then
        return
    end
    if has(bank, name) then
        found += 1
        vise.log(string.format("ATM sounds: found %s (0x%08X)", name, vise.joaat(name)))
    end
    if has(phone, name) then
        vise.log("ATM sounds: the phone has " .. name)
    end
end

vise.on_tick(function(dt: number)
    wait -= dt
    if finished or wait > 0 or not vise.native.available() then
        return
    end
    if bank == nil then
        phone = call("AUDIO::_AUDIO_SOUNDBANK_CREATE", "u32,i32->i32", PHONE_BANK, 0)
        bank = call("AUDIO::_AUDIO_SOUNDBANK_CREATE", "u32,i32->i32", ATM_BANK, 0)
        if type(phone) ~= "number" or type(bank) ~= "number" then
            finished = true
            return
        end
        vise.log(string.format("ATM sounds: bank %d; check: phone has notification %s, has nonsense %s", bank :: number,
            tostring(has(phone, "notification")), tostring(has(phone, "zz_no_such_sound"))))
        return
    end
    -- One first word a tick, with every second word
    at += 1
    local first = WORDS[at]
    if first == nil then
        finished = true
        call("AUDIO::_AUDIO_SOUNDBANK_CLEANUP", "i32->", bank)
        call("AUDIO::_AUDIO_SOUNDBANK_CLEANUP", "i32->", phone)
        vise.log(string.format("ATM sounds: finished, %d names asked, %d found", asked, found))
        return
    end
    try(first)
    for _, second in WORDS do
        try(first .. "_" .. second)
        if first ~= "atm" then
            try("atm_" .. first .. "_" .. second)
        end
    end
end)
