--!strict
-- Checks the ATM's buttons against a pretend bank. Calls no natives, so it can
-- run in the game without touching the player's money. Results go to vise.log.
local Flow = require("atm_flow")

local wallet, balance, room, busy = 0, 0, 0, false
local bank = {
    wallet = function() return wallet end,
    balance = function() return balance end,
    room = function() return room end,
    deposit = function(n: number): (number, string?)
        if busy then return 0, "busy" end
        wallet -= n
        balance += n
        room -= n
        return n, nil
    end,
    withdraw = function(n: number): (number, string?)
        wallet += n
        balance -= n
        room += n
        return n, nil
    end,
}

local checks, failures = 0, 0
local function check(name: string, got: any, wanted: any)
    checks += 1
    if got ~= wanted then
        failures += 1
        vise.log(string.format("ATM button test FAIL %s: %s, not %s", name, tostring(got), tostring(wanted)))
    end
end

local function new(w: number, b: number, r: number): any
    wallet, balance, room, busy = w, b, r, false
    return Flow.new(bank, {})
end

local function press(flow: any, keys: string)
    for _, key in string.split(keys, " ") do
        flow:press(key)
    end
end

-- What the player can choose on the settings page.
new(20000, 49913, 1950087)
local own = Flow.new(bank, {}, { place = 5, empty = true })
press(own, "accept")
check("a deposit from nothing", own.amount, 0)
press(own, "right")
check("starting at 10K", own.amount, 10000)
press(own, "back down accept right")
check("the digit stays for the next page", own.amount, 10000)
own = Flow.new(bank, {}, { place = 1, empty = false })
press(own, "accept left")
check("a deposit from everything by 1", own.amount, 19999)

-- An example: 15,420 out of 20,000, each press exact.
local f = new(20000, 49913, 1950087)
check("starts at home", f.page, "home")
press(f, "accept")
check("deposit page", f.page, "deposit")
check("limit", f:limit(), 2000000)
check("starts at all the cash", f.amount, 20000)
check("no cash left then", f:remaining(), 0)
press(f, "right")
check("nothing above it", f.amount, 20000)
press(f, "tab_right left left left left left") -- 100 -> 1K
check("5 x 1K down", f.amount, 15000)
press(f, "tab_left right right right right tab_left right right")
check("15,420", f.amount, 15420)
check("cash left", f:remaining(), 4580)
press(f, "accept")
check("accept goes to Confirm", f.row == Flow.FOOTER and f.footer == Flow.CONFIRM, true)
check("nothing moved yet", wallet, 20000)
press(f, "accept")
check("wallet after", wallet, 4580)
check("bank after", balance, 65333)
check("home again", f.page, "home")
check("message", f.message, "Deposited $15,420")
check("history", #f.history == 1 and f.history[1].amount, 15420)
press(f, "back")
check("thanks after a transaction", f.page, "bye")
check("which stays a moment", f.done, false)
press(f, "left up accept")
check("or until a press", f.done, true)

-- Picking the place with its buttons
f = new(500, 1000, 1000)
press(f, "accept down right right right right")
check("last place", f.place, 6)
press(f, "accept")
check("picked: back on the amount", f.row, Flow.AMOUNT)
press(f, "right")
check("stops at the cash", f.amount, 500)
press(f, "left")
check("stops at zero", f.amount, 0)
press(f, "accept accept")
check("zero is refused", f.message, "Choose an amount first")
check("still on the page", f.page, "deposit")

f = new(500, 1000, 30)
press(f, "accept")
check("starts at the account limit", f.amount, 30)
press(f, "right")
check("stops at the account limit", f.amount, 30)

f = new(0, 250, 1000)
press(f, "down accept")
check("withdraw starts at 0", f.amount, 0)
press(f, "right right right")
check("withdraw stops at the balance", f.amount, 250)
check("nothing left in the bank then", f:remaining(), 0)
press(f, "left")
check("exact step down", f.amount, 150)
check("left in the bank", f:remaining(), 100)
balance = 100
f:refresh()
check("amount follows the balance", f.amount, 100)
press(f, "down down left accept")
check("Back button", f.page, "home")
check("Back moves nothing", balance, 100)

f = new(500, 0, 1000)
press(f, "accept left left left left accept")
busy = true
press(f, "accept")
check("a refusal is shown", f.message, "busy")
check("and keeps the amount", f.amount, 100)
busy = false
press(f, "back")
check("back leaves the page", f.page, "home")
press(f, "down down accept")
check("transactions", f.page, "history")
press(f, "back down down down accept")
check("exit, no thanks without a transaction", f.done, true)
f = new(500, 0, 1000)
f.count = 20
press(f, "down down accept up")
check("the newest is on top", f.top, 1)
press(f, "down down")
check("scrolls by one", f.top, 3)
press(f, "tab_right tab_right tab_right down")
check("stops at the last page", f.top, 14)
press(f, "accept down down accept")
check("starts at the top again", f.top, 1)
f.count = 3
press(f, "down")
check("nothing to scroll", f.top, 1)

f = new(-1, -1, -1)
press(f, "accept right")
check("unreadable money: nothing left to tell", f:remaining(), -1)
press(f, "accept accept")
check("unreadable money: nothing to move", f.amount, 0)
check("money text", Flow.money(1234567) .. Flow.money(0) .. Flow.money(100) .. Flow.money(1000), "$1,234,567$0$100$1,000")

-- Typing the amount
f = new(20000, 50000, 100000)
press(f, "accept 1")
check("the first digit replaces the amount", f.amount, 1)
press(f, "5 4 2 0")
check("the next ones go behind it", f.amount, 15420)
press(f, "erase erase")
check("erase takes the last digits", f.amount, 154)
press(f, "9 9 9 9")
check("typing stops at the most", f.amount, 20000)
press(f, "erase")
check("and erase works from there", f.amount, 2000)
press(f, "right 7")
check("after counting, a digit starts anew", f.amount, 7)
press(f, "accept")
check("typed, then Confirm", f.row, Flow.FOOTER)
press(f, "5")
check("a digit on Confirm goes on typing", f.amount, 75)
check("and Confirm takes a new press", f.row, Flow.AMOUNT)
check("nothing moved while typing", wallet, 20000)
press(f, "erase erase")
check("all erased", f.amount == 0 and not f.typing, true)
press(f, "0")
check("a zero alone is nothing", f.amount == 0 and not f.typing, true)
press(f, "2 5 0 accept accept")
check("the typed amount is moved", wallet, 19750)
check("home after typing", f.page == "home" and not f.typing, true)
press(f, "5 erase keypad")
check("no typing on the first page", f.page == "home" and f.amount == 0 and not f.keypad, true)

-- The keypad
f = new(20000, 50000, 100000)
press(f, "down accept keypad")
check("keypad opens on 1", f.keypad and f.row == Flow.PLACE and Flow.KEYS[f.key_row][f.key_col], "1")
press(f, "up left accept right accept down right accept")
check("1, 2, 6", f.amount, 126)
press(f, "tab_right")
check("the hidden place stays", f.place, 3)
press(f, "down down accept")
check("Erase", f.amount, 12)
press(f, "left accept")
check("0", f.amount, 120)
press(f, "left accept")
check("Max", f.amount, 50000)
press(f, "3")
check("a digit after Max starts anew", f.amount, 3)
press(f, "right right accept accept")
check("Erase at nothing stays at nothing", f.amount, 0)
press(f, "4 0 down")
check("down from the last keys is Confirm", f.row == Flow.FOOTER and f.footer == Flow.CONFIRM, true)
press(f, "up")
check("and up goes back to them", f.row == Flow.PLACE and f.key_row, #Flow.KEYS)
press(f, "back")
check("back only closes the keypad", f.page == "withdraw" and not f.keypad and f.row == Flow.AMOUNT, true)
check("and keeps the amount", f.amount, 40)
press(f, "keypad down down down down accept")
check("confirmed from the keypad", wallet, 20040)
press(f, "down accept")
check("closed on the next visit", f.keypad, false)
f = new(0, 100, 1000)
press(f, "accept 5")
check("nothing to type without cash", f.amount, 0)
check("and the reason stays", f.message or f:problem(), "You have no cash to deposit")

-- Languages
local Text = require("atm_text")
local Words = require("atm_words")
Text.use(Words.french)
f = new(500, 0, 1000)
press(f, "accept accept accept")
check("a message in French", f.message, "Vous avez déposé $500")
check("words without a translation stay", Text.get("ATM"), "ATM")
check("letters every VISE has are not asked for", Text.letters(), "")
Text.use(nil)
check("English again", Text.get("Deposit"), "Deposit")
for english, words in Words.french.words do
    local rest = words
    for _, letter in { "é", "è", "à", "ç", "ä", "ö", "ü", "ñ" } do
        rest = string.gsub(rest, letter, "")
    end
    check("can be drawn: " .. english, string.find(rest, "[\128-\255]"), nil)
end
for english, words in Words.french.hints do
    check("no accents: " .. english, string.find(words, "[\128-\255]"), nil)
end
local language_of: { [string]: string } = {}
for name, language in Words :: any do
    local bad = {}
    for _, part in { "words", "hints" } do
        for english, words in (Words.french :: any)[part] do
            local translated = language[part][english]
            -- a space at the end is there for the amount that follows
            local space = string.sub(words, -1) == " "
            if translated == nil or not utf8.len(translated) or (string.sub(translated, -1) == " ") ~= space then
                table.insert(bad, english)
            end
        end
        for english in language[part] do
            if (Words.french :: any)[part][english] == nil then
                table.insert(bad, english)
            end
        end
    end
    check("complete: " .. name, table.concat(bad, ", "), "")
    for _, tag in language.tags do
        check("one language for " .. tag, language_of[tag], nil)
        language_of[tag] = name
    end
end
-- The game answers with a hash
local native = vise.native.call
local answer = 0xAA176149 - 0x100000000 -- as an i32
vise.native.call = function() return answer end
Text.refresh()
check("fr by its hash, on any VISE", Text.get("Withdraw"), "Retirer")
answer = 0xCF079985
Text.refresh()
check("ru, on a VISE that cannot draw it", Text.get("Withdraw"), "Withdraw");
(vise :: any).gameui = { need_text = function() end }
answer = 0xAA176149
check("a change is seen", Text.refresh(), true)
check("the same again is none", Text.refresh(), false)
answer = 0xCF079985
Text.refresh()
check("ru", Text.get("Withdraw"), "Снять")
check("and its letters are asked for", string.find(Text.letters(), "Снять", 1, true) ~= nil, true)
answer = 0x08659ED8
Text.refresh()
check("en", Text.get("Withdraw"), "Withdraw")
vise.native.call = native

-- Why nothing can be deposited
local function problem(w: number, b: number, r: number): string?
    f = new(w, b, r)
    press(f, "accept accept accept") -- Confirm at $0 must not hide the reason
    return f.message or f:problem()
end
check("full account", problem(500, 1000, 0), "Your bank account is full")
check("no cash", problem(0, 1000, 500), "You have no cash to deposit")
check("unreadable room", problem(500, 1000, -1), "Can't read your account right now")
check("unreadable wallet", problem(-1, 1000, 500), "Can't read your account right now")
f = new(500, 1000, 0)
check("none on the first page", f:problem(), nil)
press(f, "accept")
room = 100
f:refresh()
check("gone once there is room", f:problem(), nil)
f = new(0, 0, 0)
press(f, "down accept")
check("none on Withdraw", f:problem(), nil)

-- The camera: there and back again, at an ATM turned 45 degrees
local View = require("atm_view")
local r = math.sqrt(0.5)
local place = { x = 1581.182, y = 634.654, z = 4.633, fx = r, fy = r, heading = math.atan2(-r, r), model = "none" }
local spot = { back = 0.31, up = 0.12, side = 0.02, pitch = -0.3, turn = 0.01, fov = 50 }
local x, y, z, pitch, heading, fov = View.to_world(place, spot)
local again = View.to_spot(place, x, y, z, pitch, heading + 2 * math.pi, fov)
for key, value in spot do
    check("camera " .. key, math.abs((again :: any)[key] - value) < 1e-6, true)
end
-- The player stood at 1580.440, 634.343: the camera must be on that side
check("camera on the player's side", (x - 1581.182) * (1580.440 - 1581.182) + (y - 634.654) * (634.343 - 634.654) > 0, true)
check("starting camera is sane", View.sane(View.spot("none")) and View.sane(View.spot("0xFE7B62C0C593BF6A")), true) -- vise-validate: model-hash
check("a far camera is refused", View.sane({ back = 3, up = 0, side = 0, pitch = 0, turn = 0, fov = 50 }), false)

-- The transactions, from a pretend game memory
local History = require("atm_history")
local BASE, HEAP = 0x140000000, 0x200000000
local AT = HEAP + 0x5230 -- before the place where the search begins: it must go round
local memory: { [number]: string } = {}
local function record(who: number, title: number, amount: number, left: number): string
    return string.pack("<I4I4I4I4I4I4I4I4i4i4", 1, 0xC0000001, who, 0, title, 0, 0x22891E19, 0xE2A10D35, amount, left)
end
local head = string.pack("<I4I4I4I4I4I4I4I4", (BASE + 0xABC4750) % 2 ^ 32, (BASE + 0xABC4750) // 2 ^ 32, 100, 100, 40, 0x141, 0, 0)
memory[BASE + 0xABCE178] = string.pack("<I4I4", HEAP % 2 ^ 32, HEAP // 2 ^ 32)
memory[AT] = head .. string.rep("\0", 8) .. record(0xD058819F, 0x26361B31, -100, 900) .. record(0, 0, 600, 1500)
    .. record(5, 6, -10, 1490) .. record(0, 0, -40, 1450)
History.test(function(at: number, size: number): buffer?
    for from, text in memory do
        if at < from + #text and at + size > from then
            local b = buffer.create(size)
            local first, last = math.max(at, from), math.min(at + size, from + #text)
            buffer.writestring(b, first - at, string.sub(text, first - from + 1, last - from))
            return b
        end
    end
    return if at >= HEAP and at < HEAP + 0x890000 then buffer.create(size) else nil
end, BASE)
check("no list before it is looked for", History.rows(), nil)
History.wake(1450)
for _ = 1, 400 do
    History.tick()
end
local rows = History.rows() :: any
check("the list is found", rows ~= nil and #rows, 4)
if rows ~= nil then
    check("newest first", rows[1].amount, -40)
    check("oldest last", rows[4].amount, -100)
    check("balance", rows[1].balance, 1450)
    check("picture key", rows[2].icon, "0xE2A10D35" .. "22891E19")
    History.claim(rows, { { kind = "deposit", amount = 600 } })
    check("our own gets the player's name", rows[3].who, 0xD058819F)
    check("others stay unknown", rows[1].who, 0)
end
memory[AT] = string.rep("\0", 80)
check("a list that is gone is not read", History.rows(), nil)
History.test(nil)

-- Sounds
local Sound = require("atm_sound")
local log: { [string]: number } = {}
local playing = true
Sound.test(function(name: string, _sig: string, ...: any): any
    local short = string.gsub(name, "^.*BANK_", "")
    log[short] = (log[short] or 0) + 1
    if short == "CHECK_SOUND_EXISTS" then
        return select(2, ...) == vise.joaat("select")
    elseif short == "SOUND_IS_PLAYING" then
        return playing
    end
    return 4
end)
local function heard(flow: any, action: string): string?
    local before = table.clone(flow)
    flow:press(action)
    local event = Sound.event(action, before, flow)
    flow.changed = false
    return event
end
f = new(500, 100, 1000)
check("sound: nothing above", heard(f, "up"), nil)
check("sound: down", heard(f, "down"), "move")
heard(f, "up")
check("sound: open a page", heard(f, "accept"), "accept")
check("sound: amount", heard(f, "left"), "decrease")
check("sound: amount up", heard(f, "right"), "increase")
check("sound: at the most", heard(f, "right"), nil)
check("sound: place", heard(f, "tab_right"), "move")
check("sound: typed", heard(f, "5"), "decrease")
check("sound: typed on", heard(f, "0"), "increase")
check("sound: keypad", heard(f, "keypad"), "move")
check("sound: a key", heard(f, "right"), "move")
check("sound: keypad closed", heard(f, "keypad"), "move")
check("sound: to Confirm", heard(f, "accept"), "accept")
check("sound: deposited", heard(f, "accept"), "deposit")
check("sound: leaving", heard(f, "back"), "back")
f = new(0, 100, 1000)
press(f, "down accept accept")
check("sound: refused", heard(f, "accept"), "refused")
Sound.reopen()
Sound.play("deposit") -- borrows accept's
Sound.play("move") -- none
check("sound: one played", log.SOUND_PLAY, 1)
Sound.close()
Sound.tick(0.3)
check("sound: the bank waits for the last sound", log.CLEANUP, nil)
playing = false
Sound.tick(0.3)
check("sound: then all is let go", log.SOUND_CLEANUP == 1 and log.CLEANUP == 1, true)
Sound.test(nil)

vise.log(string.format("ATM button test: %d checks, %d failed", checks, failures))
