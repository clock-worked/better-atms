--!strict
-- Checks atm_bank against a pretend bank. Calls no natives, so it can run in
-- the game without touching the player's money. Results go to vise.log.
local Bank = require("atm_bank")

local wallet, bank, room = 0, 0, 0
local fail: { [string]: number } = {} -- native -> what it answers instead of working
local wallet_adds = 0
local fail_add = 0 -- the wallet change (1st, 2nd...) that fails

Bank.call = function(name: string, _signature: string, a: any, b: any): any
    if fail[name] ~= nil then
        return fail[name]
    end
    if name == "VISE::_ADD_CASH" then
        if a == 0x545AA73A then
            assert(b == 0, "the bank must never be written directly")
            return bank
        end
        if b ~= 0 then
            wallet_adds += 1
            if wallet_adds == fail_add then
                return -1
            end
        end
        wallet += b
        return wallet
    elseif name == "VISE::_BANK_ROOM" then
        return room
    elseif name == "VISE::_BANK_DEBIT" then
        if a > bank then
            return 0
        end
        bank -= a
        return a
    elseif name == "VISE::_BANK_CREDIT" then
        local fits = math.min(a, room)
        bank += fits
        room -= fits
        return fits
    end
    error("unexpected native " .. name)
end

local failures, checks = 0, 0

local function case(name: string, action: string, amount: number, start: { number }, expected: { number },
    broken: { [string]: number }?, broken_add: number?)
    wallet, bank, room = start[1], start[2], start[3]
    fail, fail_add, wallet_adds = broken or {}, broken_add or 0, 0
    checks += 1
    local run = if action == "withdraw" then Bank.withdraw else Bank.deposit
    local ok, moved, problem = pcall(run, amount)
    local good = ok and moved == expected[1] and wallet == expected[2] and bank == expected[3]
        and (moved ~= 0 or problem ~= nil)
    if not good then
        failures += 1
        vise.log(string.format("ATM bank test FAIL %s: moved %s, wallet %d, bank %d", name, tostring(moved), wallet, bank))
    end
end

-- start = wallet, bank, room; expected = moved, wallet, bank
case("withdraw", "withdraw", 100, { 50, 500, 1000 }, { 100, 150, 400 })
case("withdraw too much", "withdraw", 600, { 50, 500, 1000 }, { 0, 50, 500 })
case("withdraw zero", "withdraw", 0, { 50, 0, 1000 }, { 0, 50, 0 })
case("withdraw unreadable", "withdraw", -1, { 50, 500, 1000 }, { 0, 50, 500 })
case("withdraw full wallet", "withdraw", 100, { 999999999, 500, 1000 }, { 0, 999999999, 500 })
case("withdraw nearly full wallet", "withdraw", 100, { 999999959, 500, 1000 }, { 40, 999999999, 460 })
case("withdraw bank busy", "withdraw", 100, { 50, 500, 1000 }, { 0, 50, 500 }, { ["VISE::_BANK_DEBIT"] = -1 })
case("withdraw wallet fails", "withdraw", 100, { 50, 500, 1000 }, { 0, 50, 500 }, nil, 1)
case("withdraw no inventory", "withdraw", 100, { 50, 500, 1000 }, { 0, 50, 500 }, { ["VISE::_ADD_CASH"] = -1 })
case("deposit", "deposit", 40, { 50, 500, 1000 }, { 40, 10, 540 })
case("deposit too much", "deposit", 60, { 50, 500, 1000 }, { 0, 50, 500 })
case("deposit nearly full", "deposit", 40, { 50, 500, 25 }, { 25, 25, 525 })
case("deposit full", "deposit", 40, { 50, 500, 0 }, { 0, 50, 500 })
case("deposit zero", "deposit", 0, { 0, 500, 1000 }, { 0, 0, 500 })
case("deposit room unknown", "deposit", 40, { 50, 500, 1000 }, { 0, 50, 500 }, { ["VISE::_BANK_ROOM"] = -1 })
case("deposit bank fails", "deposit", 40, { 50, 500, 1000 }, { 0, 50, 500 }, { ["VISE::_BANK_CREDIT"] = -1 })
case("deposit bank takes part", "deposit", 40, { 50, 500, 1000 }, { 0, 50, 500 }, { ["VISE::_BANK_CREDIT"] = 0 })
case("deposit wallet fails", "deposit", 40, { 50, 500, 1000 }, { 0, 50, 500 }, nil, 1)

vise.log(string.format("ATM bank test: %d checks, %d failed", checks, failures))
