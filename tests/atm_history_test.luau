--!strict
-- Checks that atm_history picks the player's own transactions. The game keeps
-- two lists that look the same: the family fund of Chapter 1, first in memory,
-- and the player's account. Unused places in both are all zeros.
local History = require("atm_history")

local IMAGE, HEAP = 0x140000000, 0x200000000
local FUND, OWN = 0x421620, 0x490130 -- as seen in game
local memory = buffer.create(0x500000)
local pointer = buffer.create(8)

local function put64(b: buffer, at: number, value: number)
    buffer.writeu32(b, at, value % 0x100000000)
    buffer.writeu32(b, at + 4, value // 0x100000000)
end
put64(pointer, 0, HEAP)

local function list(at: number, entries: { { number } })
    buffer.fill(memory, at, 0, 40 + 100 * 40)
    put64(memory, at, IMAGE + 0xABC4750)
    for i, value in { 100, 100, 40, 0, 0x141 } do -- the count is always 100
        buffer.writeu32(memory, at + 4 + i * 4, value)
    end
    for i, entry in entries do
        local record = at + i * 40
        buffer.writeu32(memory, record, entry[1])
        buffer.writeu32(memory, record + 4, 0xC0000002)
        buffer.writeu32(memory, record + 8, entry[4] or 0)
        buffer.writei32(memory, record + 32, entry[2])
        buffer.writei32(memory, record + 36, entry[3])
    end
end

local function read(at: number, size: number): buffer?
    if at == IMAGE + 0xABCE178 then
        return pointer
    elseif at < HEAP or at + size > HEAP + buffer.len(memory) then
        return nil
    end
    local b = buffer.create(size)
    buffer.copy(b, 0, memory, at - HEAP, size)
    return b
end

local checks, failed = 0, 0
local function check(good: boolean, what: string)
    checks += 1
    if not good then
        failed += 1
        vise.log("FAILED: " .. what)
    end
end

-- What is shown after a whole search.
local function shown(balance: number): string
    History.wake(balance)
    for _ = 1, 1000 do
        History.tick()
    end
    local rows = History.rows()
    if rows == nil then
        return "none"
    end
    local amounts = {}
    for _, row in rows do
        table.insert(amounts, tostring(row.amount))
    end
    return table.concat(amounts, " ")
end
local function fresh(balance: number): string
    History.test(read, IMAGE)
    return shown(balance)
end

local fund = { { 0x0D, 2000, 2000, 0x72B3FF4 }, { 0x97F, 100000, 102000, 0x72B3FF4 } }
list(FUND, fund)
list(OWN, { { 0x971, 26180, 63135 }, { 0x9F2, 10000, 72142 }, { 0x9F6, -360, 71772 } })

check(fresh(71772) == "-360 10000 26180", "the player's account, without its empty places")
check(fresh(5) == "-360 10000 26180", "the newest list when no balance fits")
check(fresh(-1) == "-360 10000 26180", "the newest list when the balance is unknown")
check(fresh(102000) == "100000 2000", "the family fund while that is the account")

-- The account changes hands while the list is known.
check(shown(71772) == "-360 10000 26180", "looks again when the known list no longer fits")

-- Loading an earlier save may move the lists.
list(0x470130, { { 0xA00, -72, 71700 } })
buffer.fill(memory, OWN, 0, 4040)
check(shown(71700) == "-72", "the list has moved")

list(0x470130, {})
check(fresh(0) == "", "an unused account beside the fund is empty")
buffer.fill(memory, 0x470130, 0, 4040)
buffer.fill(memory, FUND, 0, 4040)
check(fresh(0) == "none", "no list at all")

History.test(nil)
vise.log(string.format("ATM history test: %d checks, %d failed", checks, failed))
