--!strict
-- What the mod says, in the game's language: French, or else English. The English
-- words are the keys. Only these letters with accents can be drawn with VISE's own
-- font: é è à ç ä ö ü ñ. The button hints are put in capitals letter by letter,
-- which skips accents, so those have none at all.

local Text = {}

Text.FRENCH = {
    -- Pages and buttons
    ["Your Account"] = "Votre compte",
    ["Deposit"] = "Déposer",
    ["Withdraw"] = "Retirer",
    ["Transactions"] = "Opérations",
    ["Exit"] = "Quitter",
    ["Back"] = "Retour",
    ["Confirm"] = "Confirmer",
    ["Select one of the following options"] = "Choisissez une option",
    ["Choose how much you would like to deposit"] = "Montant à déposer",
    ["Choose how much you would like to withdraw"] = "Montant à retirer",
    ["Account Limit "] = "Plafond ",
    ["Cash "] = "En liquide ",
    ["Cash left "] = "Reste en liquide ",
    ["Balance left "] = "Reste sur le compte ",
    ["Change the amount by"] = "Changer le montant de",
    ["No transactions yet"] = "Aucune opération",
    ["Unknown"] = "Inconnu",
    ["Deposit "] = "Versement", -- the transaction; without the space, the button
    ["Withdrawal"] = "Retrait",
    ["Thank you for bucking with us"] = "Merci d'avoir choisi BuckMe",
    -- Messages
    ["Can't read your account right now"] = "Compte illisible pour le moment",
    ["Your bank account is full"] = "Votre compte est plein",
    ["You have no cash to deposit"] = "Vous n'avez pas de liquide à déposer",
    ["Choose an amount first"] = "Choisissez d'abord un montant",
    ["Deposited "] = "Vous avez déposé ",
    ["Withdrew "] = "Vous avez retiré ",
    ["The bank is busy. Try again in a moment."] = "La banque est occupée. Réessayez dans un instant.",
    ["Nothing to withdraw."] = "Rien à retirer.",
    ["Nothing to deposit."] = "Rien à déposer.",
    ["Not enough money in the bank."] = "Pas assez d'argent sur le compte.",
    ["Not enough cash."] = "Pas assez de liquide.",
    ["Your bank account is full."] = "Votre compte est plein.",
    ["Something went wrong. Reload your last save."] = "Un problème est survenu. Rechargez votre dernière sauvegarde.",
    -- Outside the ATM's screen
    ["USE ATM"] = "UTILISER LE DISTRIBUTEUR",
    ["Custom ATM on."] = "Better ATMs est actif.",
    ["Custom ATM off. The stock screen is back in 3 seconds."] = "Better ATMs est coupé. L'écran d'origine revient dans 3 secondes.",
    ["This ATM keeps the original screen. Use it again."] = "Ce distributeur garde son écran d'origine. Utilisez-le de nouveau.",
} :: { [string]: string }

-- The button hints
Text.FRENCH_HINTS = {
    ["Select"] = "Choisir",
    ["Exit"] = "Quitter",
    ["Back"] = "Retour",
    ["Scroll"] = "Parcourir",
} :: { [string]: string }

local FR = 0xAA176149 -- joaat("fr"), as the game names its language

local french = false

-- Asks the game for its language. Call inside vise.on_tick, before showing something.
function Text.refresh()
    local ok, language = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->i32")
    if ok and type(language) == "number" then
        french = language % 0x100000000 == FR
    end
end

function Text.get(english: string): string
    return if french then Text.FRENCH[english] or english else english
end

function Text.hint(english: string): string
    return if french then Text.FRENCH_HINTS[english] or english else english
end

-- For the test
function Text.use(is_french: boolean)
    french = is_french
end

return Text
