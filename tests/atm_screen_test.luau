--!strict
-- Experiment, two parts:
-- 1. Page Up draws a test pattern on the screen of the ATM next to the player,
--    set up the way the game's own ATM does it (see the traces). Again: off.
-- 2. Asks the game which pictures exist under likely BuckMe / ATM names.
-- Results go to vise.log as "ATM screen test:".

local ATM_SCREEN_BONE = 0x207A08BB -- joaat("screen")
local SPRITE = "0x9F47B86CD5A28148" -- GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV
local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"

local function log(text: string)
    vise.log("ATM screen test: " .. text)
end

local function call(name: string, sig: string, ...: any): ...any
    local result = { pcall(vise.native.call, name, sig, ...) }
    if not result[1] then
        log(name .. " failed: " .. tostring(result[2]))
        return nil
    end
    return table.unpack(result, 2)
end

-- Part 1 ----------------------------------------------------------------------

type Atm = { id: string, x: number, y: number, z: number }
local atms: { Atm } = {}
local target: number? = nil
local entity: string? = nil
local pattern: any = nil
local status = "[Page Up] test pattern on the ATM screen: off"

vise.events.on("atm-mod:atms", function(list: any)
    if type(list) == "table" then
        atms = list
    end
end)

-- Four coloured corners, a white frame and a cross, so that flips, crops and
-- stretching can be seen.
local function make_pattern(): any
    local size = 256
    local pixels = buffer.create(size * size * 4)
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            local r, g, b = 0, 0, 0
            if x < 8 or y < 8 or x >= size - 8 or y >= size - 8 or math.abs(x - 128) < 2 or math.abs(y - 128) < 2 then
                r, g, b = 255, 255, 255
            elseif y < 128 then
                if x < 128 then r = 220 else g = 200 end -- top: red, green
            elseif x < 128 then
                b = 230 -- bottom: blue, yellow
            else
                r, g = 230, 210
            end
            local at = (y * size + x) * 4
            buffer.writeu8(pixels, at, r)
            buffer.writeu8(pixels, at + 1, g)
            buffer.writeu8(pixels, at + 2, b)
            buffer.writeu8(pixels, at + 3, 255)
        end
    end
    local key, why = (vise :: any).gameui.picture_rgba("atm_screen_test", size, size, pixels)
    if not key then
        log("no pattern: " .. tostring(why))
        return nil
    end
    return key
end

local function stop()
    if target ~= nil then
        call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", target)
        ;(vise :: any).gameui.texture_set_release(vise.mm3_64("atm_background"))
        log("off")
    end
    target, entity = nil, nil
    status = "[Page Up] test pattern on the ATM screen: off"
end

local function start()
    local ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if type(ped) ~= "string" then
        return
    end
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local best, best_distance = nil :: Atm?, 5
    for _, atm in atms do
        local distance = math.sqrt((atm.x - x) ^ 2 + (atm.y - y) ^ 2 + (atm.z - z) ^ 2)
        if distance < best_distance then
            best, best_distance = atm, distance
        end
    end
    if best == nil then
        status = "[Page Up] no known ATM within 5 m"
        log("no ATM near, " .. #atms .. " known")
        return
    end
    -- A handle is two 64-bit halves; the first is the same for every entity.
    local id = best.id
    local high = string.pack("<I4I4", tonumber(string.sub(id, 11, 18), 16) :: number,
        tonumber(string.sub(id, 3, 10), 16) :: number)
    local atm = string.sub(ped, 1, 8) .. high
    if call("ENTITY::DOES_ENTITY_EXIST", "h->b", atm) ~= true then
        log("the ATM handle is wrong for " .. id)
        return
    end
    pattern = pattern or make_pattern()
    if pattern == nil then
        return
    end
    local made = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,i32->i32", 1024, 1024, 0x1C, 0)
    if type(made) ~= "number" then
        return
    end
    target, entity = made, atm
    log(string.format("ATM %s, surface %d, attach %s", id, made,
        tostring(call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", atm, 0, made))))
    log("default surface " .. tostring(call("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")))
    local bone = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", atm, ATM_SCREEN_BONE)
    if type(bone) == "number" then
        local bx, by, bz = call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", atm, bone)
        local fx, fy, fz = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", atm)
        if type(bx) == "number" and type(fx) == "number" then
            log(string.format("screen bone %d at %.3f %.3f %.3f; ATM at %.3f %.3f %.3f facing %.3f %.3f %.3f; player at %.3f %.3f %.3f",
                bone, bx, by, bz, best.x, best.y, best.z, fx, fy, fz, x, y, z))
        end
    end
    status = "[Page Up] test pattern on the ATM screen: ON"
end

-- The original background, a single picture: another draw call than ours.
local BACKGROUND = vise.mm3_64("atm_background")
local BACKGROUND_SIG = "u64,u64,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local shown = 0
local told = ""

local function draw(dt: number)
    if target == nil then
        return
    end
    if call("ENTITY::DOES_ENTITY_EXIST", "h->b", entity) ~= true then
        stop()
        return
    end
    call("HUD::SET_TEXT_RENDER_ID", "i32->", target)
    shown += dt
    local loaded = (vise :: any).gameui.texture_set(BACKGROUND)
    local original = loaded == true and shown % 8 >= 4
    local now = if loaded == true then "loaded" else "not loaded yet"
    if now ~= told then
        told = now
        log("atm_background " .. now)
    end
    if original then
        call("GRAPHICS::_DRAW_SPRITE_WITH_UV", BACKGROUND_SIG, BACKGROUND, BACKGROUND, 0.5, 0.5, 1, 1, 0, 255, 255, 255, 255, 0, 0, 1, 1)
    else
        call(SPRITE, SPRITE_SIG, pattern, vise.joaat("atm_screen_test"), 0.5, 0.5, 1, 1, 0, 255, 255, 255, 255, 0, 0, 1, 1)
    end
    call("HUD::SET_TEXT_RENDER_ID", "i32->", 0)
end

-- Part 2 ----------------------------------------------------------------------

local first = string.split("atm buckme buck bank banking bluecourt fleeca shark limit maze lombank liberty bol money cash account "
    .. "transaction transactions deposit withdraw payment wallet finance app icon logo ui phone", " ")
local words = string.split("logo icon background bg pattern tile symbol mark header footer button small large white purple black "
    .. "dark light color colour mono main home screen arrow left right up down chevron frame focus selected app splash welcome "
    .. "attract idle card banner b glyph watermark overlay gradient buckme buck bank banking bluecourt fleeca shark limit cash "
    .. "money dollar deposit withdraw transaction transactions account amount balance receipt keypad pin insert error success "
    .. "tick check cross close back exit confirm next previous plus minus panel box border line divider shadow glow noise "
    .. "scanline scanlines crt glass dirt reflection emissive mask alpha texture image picture photo square circle round "
    .. "rounded stroke outline fill solid default active inactive hover pressed disabled top bottom center middle side full "
    .. "short long wide tall new old alt 01 02 03 1 2 3 a c d sm lg xl", " ")
local MAIN = { "atm", "buckme", "bluecourt" }
local F, W, M = #first, #words, #MAIN
local TOTAL = F + F * W + M * W * W + M * W

-- The nth name: made one at a time, a script may not run long in one go.
local function name_at(n: number): string?
    n -= 1
    if n < F then
        return first[n + 1]
    end
    n -= F
    if n < F * W then
        return first[n // W + 1] .. "_" .. words[n % W + 1]
    end
    n -= F * W
    if n < M * W * W then
        return MAIN[n // (W * W) + 1] .. "_" .. words[n // W % W + 1] .. "_" .. words[n % W + 1]
    end
    n -= M * W * W
    if n < M * W then
        return words[n % W + 1] .. "_" .. MAIN[n // W + 1]
    end
    return nil
end

local gameui = (vise :: any).gameui
local next_name = 1
local found = 0
local answers: { [string]: number } = {}
local control_done = false

local function search()
    if not control_done then
        -- A name known to exist, and one that cannot: shows whether answers mean anything.
        control_done = true
        for _, name in { "phone_home_background_01", "atm_no_such_picture_zz" } do
            local ok, why = gameui.texture_set(vise.mm3_64(name))
            log(string.format("control %s: %s %s", name, tostring(ok), tostring(why)))
            gameui.texture_set_release(vise.mm3_64(name))
        end
    end
    for _ = 1, 60 do
        local name = name_at(next_name)
        if name == nil then
            return
        end
        next_name += 1
        local key = vise.mm3_64(name)
        local ok, why = gameui.texture_set(key)
        if ok ~= nil then
            found += 1
            log("FOUND " .. name .. " " .. tostring(key))
            gameui.texture_set_release(key)
        else
            answers[tostring(why)] = (answers[tostring(why)] or 0) + 1
        end
        if next_name > TOTAL then
            log(string.format("searched %d names, %d found", TOTAL, found))
            for reason, count in answers do
                log(string.format("answer %s: %d", reason, count))
            end
        end
    end
end

vise.on_tick(function(dt: number)
    if not vise.native.available() then
        return
    end
    if vise.input.just_pressed("PAGEUP") then
        if target == nil then start() else stop() end
    end
    draw(dt)
    search()
end)

vise.on_unload(function(_reason: string)
    if vise.native.available() then
        stop()
    end
end)

vise.ui.on_hud(function()
    vise.ui.draw_text(34, 60, status, 1, 1, 1, 1)
end)

log("loaded, " .. TOTAL .. " names to look up")
