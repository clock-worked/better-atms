--!strict
-- What the mod says, in the game's language or else in English. The words are in atm_words.

local Words = require("atm_words")

local Text = {}

local BY_HASH: { [number]: Words.Language } = {}
for _, language in Words :: any do
    for _, tag in language.tags do
        BY_HASH[vise.joaat(tag)] = language
    end
end

local current: Words.Language? = nil -- nil is English
local hash: number? = nil

-- Whether this VISE can draw letters that are not in its own font. Older ones cannot.
local function draws_all(): boolean
    local ok, found = pcall(function()
        return (vise :: any).gameui.need_text ~= nil
    end)
    return ok and found
end

-- Asks the game for its language. Call inside vise.on_tick, before showing something.
-- True when it has changed.
function Text.refresh(): boolean
    local ok, answer = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->i32")
    if not ok or type(answer) ~= "number" or answer % 0x100000000 == hash then
        return false
    end
    hash = answer % 0x100000000
    local language = BY_HASH[hash :: number]
    if language ~= nil and not language.basic and not draws_all() then
        vise.log("ATM: this VISE cannot draw the letters of the game's language: texts in English")
        language = nil
    elseif language == nil and hash ~= vise.joaat("en") then
        vise.log(string.format("ATM: no texts for the game's language 0x%08X: texts in English", hash :: number))
    end
    current = language
    return true
end

function Text.get(english: string): string
    return if current then current.words[english] or english else english
end

function Text.hint(english: string): string
    return if current then current.hints[english] or english else english
end

-- All the language's words in one text, to have its letters ready before the screen opens.
function Text.letters(): string
    local all = {}
    if current ~= nil and not current.basic then
        for _, from in { current.words, current.hints } do
            for _, words in from do
                table.insert(all, words)
            end
        end
    end
    return table.concat(all)
end

-- For the test
function Text.use(language: Words.Language?)
    current = language
end

return Text
