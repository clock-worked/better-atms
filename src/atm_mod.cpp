// Better ATMs: the game's own ATM interaction, with our screen in it.
//
// When the player uses an ATM the game walks the character up and animates it,
// and tells its scripts so with an event. The stock ATM script opens its screen
// on that event. While scripts/atm_mod.luau runs, on_list takes it off the list
// a script gets of its events when it is about an ATM (so no stock screen, camera
// or money), and "atm-mod:use" tells our script. on_event blanks any that a
// script reads all the same. "atm-mod:stock": the stock screen opened anyway.
// Our script sends "atm-mod:done" when the player has left the ATM.
//
// If that hook does not fit, stage 3 is used: the stock prompt is kept away and
// the script offers its own. An ATM marked "in use" (ENTITY::_SET_ENTITY_INTERACTION_ENABLED) shows no
// prompt and cannot be opened. ATMs of the models below are found as the game's own
// scripts check them, and when one is used. Another kind is learned the first time
// it is used: the game marks an object in use, then takes player control with the
// reason joaat("atmcontrol").
//
// Events: the script sends "atm-mod:hold" about once a second; without it the
// stock ATMs come back after 3 s. "atm-mod:atms" carries [{id, x, y, z, stock}]
// (stock: the stock prompt is there to use), "atm-mod:use" {id}. The script answers
// "atm-mod:refuse" {id} when it cannot draw on that kind: it stays stock from then on.
#include <vise.hpp>
#include <vise_natives.hpp>

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <vector>

namespace {
namespace EN = vise::natives::ENTITY;
namespace PL = vise::natives::PLAYER;
using Entity = vise::NativeHandle;

struct GameCall { // what every native handler receives
    uint64_t* args;
    uint64_t* result;
    int32_t arg_count;
    int32_t reserved;
};
using NativeHandler = void(GameCall*);

// Handlers in game 1.0.2.1.
constexpr uint64_t in_use_rva = 0x03C13DF0;  // ENTITY::_SET_ENTITY_INTERACTION_ENABLED (h, i32, b, b)
constexpr uint64_t control_rva = 0x04507D60; // PLAYER::SET_PLAYER_CONTROL (player, flags, reason)
constexpr uint64_t model_rva = 0x03C0A460;   // ENTITY::GET_ENTITY_MODEL (h) -> u64
constexpr uint64_t event_rva = 0x029CC370;   // SCRIPT::GET_EVENT_DATA (group, index, out, bytes)
constexpr uint64_t list_rva = 0x029CC290;    // SCRIPT::_DEQUEUE_EVENTS_IN_GROUP (group, ?, types, count)
constexpr uint32_t interaction_event = 0x7D6FD320; // the group cell's upper half
constexpr size_t event_size = 0x60;
constexpr uint32_t atm_control = 0x95310819; // joaat("atmcontrol")
constexpr size_t max_atms = 16;

// Every ATM in the table of models that the scripts of 1.0.2.1 use
// (story000_script.rpf), but for the two made for cutscenes.
constexpr uint64_t atm_models[]{
    0xEC5FCEF29EDFCC56, // prop_am_atm_03a
    0x08D148587BC7400B, // prop_am_atm_05a
    0x291C1A572E738170, // prop_am_atm_05b
    0x12A9C71EF5A236F6, // prop_am_atm_bankofliberty_01a
    0xFE7B62C0C593BF6A, // prop_am_atm_bluecourt_01a
    0xB04DC47D9F146A23, // prop_am_atm_conv_01a
    0x8F05406F0830A899, // prop_am_atm_fleeca_01a
    0xBE6C72B30FB3C7AD, // prop_am_atm_generic_01a
    0xEFB39D51127C980C, // prop_am_atm_int_bankofliberty_01a
    0xB1DBD8E135A8BA41, // prop_am_atm_int_fleeca_01a
    0xCE0955C4EDBF3B0A, // prop_am_atm_int_lombank_01a
    0x849CBA833C6842C1, // prop_am_atm_int_mazebank_01a
    0x9330962B0BF3814C, // prop_am_atm_leonida_01a
    0x3D07DC0EFCE084B5, // prop_am_atm_lombank_01a
    0x8F5E4E9FECD583E2, // prop_am_atm_mazebank_01a
};

struct Event {
    enum Kind { used, released, model_seen } kind;
    Entity entity;
    uint64_t value; // model_seen: the model
};

struct Atm {
    Entity entity;
    bool held; // marked by us
    bool busy; // the player is using the stock screen: leave it alone
};

struct Use {
    Entity entity;
    std::array<uint32_t, event_size / 4> data;
    bool listed; // taken off the list, else blanked
};

thread_local bool own_call = false; // our own marks pass through the hook too

// Static: a game thread may still be in a detour after shutdown.
struct Mod {
    vise::Host host{nullptr};
    NativeHandler *in_use{}, *control{}, *model{}, *event{}, *list{};
    vise_handle_t hooks[5]{}, tick{}, hold{}, done{}, refuse{};
    std::atomic<bool> running{false}, holding{false};
    std::atomic<uint64_t> session{0}; // the first half of every entity's handle
    bool takeover = false; // set once, before running
    bool spotting = false; // on_model is in place; set once, before running

    std::mutex lock; // guards these eight
    std::vector<Entity> marked; // objects in use, newest last
    std::vector<uint64_t> models{std::begin(atm_models), std::end(atm_models)};
    std::vector<uint64_t> refused; // models our script cannot draw on
    std::vector<Event> events;
    std::vector<Entity> known; // ATMs seen, newest last
    std::vector<Use> uses;     // hidden events
    std::vector<Entity> taken; // ATMs whose events we hide
    Entity early{};            // the ATM last left alone because it was in use already

    // Script tick only.
    std::vector<Atm> atms;
    double hold_left = 0;
    double since_apply = 0;
    int logged = 0;
    bool finished = false;
} mod;

bool usable(const GameCall* call, int32_t count)
{
    return mod.running && call && call->args && call->arg_count >= count;
}

void add_event(const Event& e) // lock held
{
    const bool known = std::ranges::any_of(mod.events, [&](const Event& x) {
        return x.kind == e.kind && x.entity == e.entity;
    });
    if (!known && mod.events.size() < 64)
        mod.events.push_back(e);
}

void know(Entity entity) // lock held
{
    if (std::ranges::find(mod.known, entity) != mod.known.end())
        return;
    if (mod.known.size() >= 64)
        mod.known.erase(mod.known.begin());
    mod.known.push_back(entity);
}

// Detours run on any script thread and must not call natives or log.
void on_in_use(GameCall* call)
{
    if (!own_call && usable(call, 5)) {
        try {
            const Entity entity{call->args[0], call->args[1]};
            std::lock_guard guard(mod.lock);
            std::erase(mod.marked, entity);
            if (static_cast<uint32_t>(call->args[3])) {
                if (mod.marked.size() >= 16)
                    mod.marked.erase(mod.marked.begin());
                mod.marked.push_back(entity);
            } else {
                add_event({Event::released, entity, 0});
            }
        } catch (...) {
        }
    }
    mod.in_use(call);
}

void on_control(GameCall* call)
{
    if (usable(call, 3) && static_cast<uint32_t>(call->args[2]) == atm_control) {
        try {
            std::lock_guard guard(mod.lock);
            if (!mod.marked.empty())
                add_event({Event::used, mod.marked.back(), 0});
            else if (!mod.taken.empty())
                add_event({Event::used, mod.taken.back(), 0});
            else
                add_event({Event::used, Entity{}, 0});
        } catch (...) {
        }
    }
    mod.control(call);
}

void on_model(GameCall* call)
{
    const bool ok = usable(call, 2) && call->result;
    const Entity entity = ok ? Entity{call->args[0], call->args[1]} : Entity{};
    mod.model(call);
    if (!ok)
        return;
    const uint64_t model = call->result[0];
    if (!model)
        return; // no such entity: its handle says nothing about the others
    mod.session = entity.lo;
    try {
        std::lock_guard guard(mod.lock);
        if (std::ranges::find(mod.models, model) != mod.models.end())
        {
            know(entity);
            add_event({Event::model_seen, entity, model});
        }
    } catch (...) {
    }
}

// The event names what is used: when that is an ATM, know it, seen before or not.
void look(const uint32_t* data)
{
    const auto half = [&](int at) { return data[at] | static_cast<uint64_t>(data[at + 1]) << 32; };
    uint64_t args[2]{half(8), half(10)};
    if (!mod.model || !args[1] || !args[0] || args[0] != mod.session)
        return;
    uint64_t result[4]{};
    GameCall ask{args, result, 2, 0};
    mod.model(&ask);
    std::lock_guard guard(mod.lock);
    if (std::ranges::find(mod.models, result[0]) != mod.models.end())
        know({args[0], args[1]});
}

// Whether to hide this "player uses this" event: it is about an ATM, and not one
// the stock script was already working with when we came.
bool hide(const uint32_t* data, bool listed)
{
    Use use{};
    std::memcpy(use.data.data(), data, event_size);
    use.listed = listed;
    look(data);
    std::lock_guard guard(mod.lock);
    for (const auto& atm : mod.known) {
        const std::array<uint32_t, 2> id{static_cast<uint32_t>(atm.hi), static_cast<uint32_t>(atm.hi >> 32)};
        if (std::ranges::search(use.data, id).empty())
            continue;
        if (std::ranges::find(mod.taken, atm) == mod.taken.end()) {
            if (std::ranges::find(mod.marked, atm) != mod.marked.end()) {
                mod.early = atm;
                return false;
            }
            mod.taken.push_back(atm);
        }
        use.entity = atm;
        if (mod.uses.size() < 16)
            mod.uses.push_back(use);
        return true;
    }
    return false;
}

// A script asks which events it has: types[i] is the type of event i.
void on_list(GameCall* call)
{
    mod.list(call);
    if (!mod.holding || !usable(call, 4) || !call->args[2])
        return;
    try {
        auto* const types = reinterpret_cast<uint32_t*>(call->args[2]);
        const auto count = std::min(static_cast<uint32_t>(call->args[3]), 16u);
        for (uint32_t i = 0; i < count; ++i) {
            if (types[i] != interaction_event)
                continue;
            // Read it the way the script would.
            alignas(16) uint32_t data[event_size / 4 + 4]{};
            uint64_t args[4]{(static_cast<uint64_t>(interaction_event) << 32) | static_cast<uint32_t>(call->args[0]),
                             (static_cast<uint64_t>(interaction_event) << 32) | i,
                             reinterpret_cast<uint64_t>(data), event_size};
            uint64_t result[4]{};
            GameCall read{args, result, 4, 0};
            mod.event(&read);
            if (hide(data, true))
                types[i] = 0;
        }
    } catch (...) {
    }
}

void on_event(GameCall* call)
{
    mod.event(call);
    if (!mod.holding || !usable(call, 4) || call->args[0] >> 32 != interaction_event ||
        static_cast<uint32_t>(call->args[3]) != event_size || !call->args[2])
        return;
    try {
        auto* const out = reinterpret_cast<uint32_t*>(call->args[2]);
        if (hide(out, false))
            std::memset(out, 0, event_size);
    } catch (...) {
    }
}

void log(const std::string& text, vise_log_level_t level = VISE_LOG_INFO)
{
    mod.host.log(level, "atm-mod: " + text);
}

std::string hex(uint64_t value)
{
    char text[24];
    std::snprintf(text, sizeof(text), "0x%016llX", static_cast<unsigned long long>(value));
    return text;
}

bool exists(Entity entity)
{
    vise::NativeCall call;
    call.push_handle(entity);
    return mod.host.invoke_native(EN::DOES_ENTITY_EXIST, call) == VISE_OK && call.return_bool();
}

void set(Atm& atm, bool on)
{
    vise::NativeCall call;
    call.push_handle(atm.entity);
    call.push_i32(0);
    call.push_bool(on);
    call.push_bool(false);
    own_call = true;
    const auto status = mod.host.invoke_native(EN::_SET_ENTITY_INTERACTION_ENABLED, call);
    own_call = false;
    if (status != VISE_OK)
        log("could not mark " + hex(atm.entity.hi) + ", status " + std::to_string(status), VISE_LOG_WARN);
    else if (atm.held != on)
        log((on ? "stock prompt hidden: " : "stock prompt back: ") + hex(atm.entity.hi));
    atm.held = on && status == VISE_OK;
}

void learn(const Event& e)
{
    auto known = std::ranges::find(mod.atms, e.entity, &Atm::entity);
    if (e.kind == Event::released) {
        if (known != mod.atms.end())
            known->busy = false;
        return;
    }
    if (e.kind == Event::used) {
        const std::string script = mod.holding ? "script connected" : "script not connected";
        if (!e.entity.hi) {
            log("stock ATM used, but which one is not known (" + script + ")", VISE_LOG_WARN);
            return;
        }
        vise::NativeCall call;
        call.push_handle(e.entity);
        if (mod.host.invoke_native(EN::GET_ENTITY_MODEL, call) == VISE_OK && call.return_u64()) {
            const auto model = call.return_u64();
            std::lock_guard guard(mod.lock);
            const auto in = [](const auto& all, const auto& one) { return std::ranges::find(all, one) != all.end(); };
            // Why it was not ours
            log("stock ATM used: object " + hex(e.entity.hi) + ", model " + hex(model) + " (kind " +
                (in(mod.refused, model) ? "refused" : in(mod.models, model) ? "known" : "new") + ", object " +
                (in(mod.known, e.entity) ? "known" : "new") + ", " + script +
                (mod.early == e.entity ? ", in use before)" : ")"));
            mod.early = {};
            if (std::ranges::find(mod.refused, model) != mod.refused.end())
                return;
            if (std::ranges::find(mod.models, model) == mod.models.end() && mod.models.size() < 64)
                mod.models.push_back(model);
            know(e.entity);
        } else {
            log("stock ATM used, but its model could not be read", VISE_LOG_WARN);
        }
        if (known != mod.atms.end())
            known->busy = true;
        bool ours = false;
        {
            std::lock_guard guard(mod.lock);
            ours = std::ranges::find(mod.taken, e.entity) != mod.taken.end();
        }
        if (ours) {
            log("the stock screen opened all the same", VISE_LOG_WARN);
            mod.host.emit_event("atm-mod:stock", "{}");
        }
    }
    if (known != mod.atms.end())
        return;
    if (e.kind == Event::model_seen)
        log("ATM seen: object " + hex(e.entity.hi) + ", model " + hex(e.value));
    if (mod.atms.size() >= max_atms) {
        if (mod.atms.front().held && exists(mod.atms.front().entity))
            set(mod.atms.front(), false);
        mod.atms.erase(mod.atms.begin());
    }
    mod.atms.push_back({e.entity, false, e.kind == Event::used});
}

void send_atms()
{
    std::string json = "[";
    for (const auto& atm : mod.atms) {
        if (!atm.held && !mod.takeover)
            continue;
        vise::NativeCall call;
        call.push_handle(atm.entity);
        call.push_bool(true);
        if (mod.host.invoke_native(EN::GET_ENTITY_COORDS, call) != VISE_OK)
            continue;
        const auto at = call.return_vec3();
        char item[160];
        std::snprintf(item, sizeof(item), "%s{\"id\":\"%s\",\"x\":%.3f,\"y\":%.3f,\"z\":%.3f,\"stock\":%s}",
                      json.size() > 1 ? "," : "", hex(atm.entity.hi).c_str(), at.x, at.y, at.z,
                      mod.takeover ? "true" : "false");
        json += item;
    }
    mod.host.emit_event("atm-mod:atms", json + "]");
}

void send_use(const Use& use)
{
    if (mod.logged < 40) { // what the event holds, to learn from
        ++mod.logged;
        std::string text = "stock screen held back at " + hex(use.entity.hi) + (use.listed ? ":" : " (blanked):");
        for (size_t i = 0; i < use.data.size(); ++i)
            if (use.data[i]) {
                char item[24];
                std::snprintf(item, sizeof(item), " %zX:%08X", i * 4, use.data[i]);
                text += item;
            }
        log(text);
    }
    mod.host.emit_event("atm-mod:use", "{\"id\":\"" + hex(use.entity.hi) + "\"}");
}

void VISE_CALL on_done(void*, vise_str_view_t, vise_str_view_t)
{
    mod.finished = true;
}

// {"id":"0x..."}: our script cannot draw on this ATM. Its kind is the stock script's.
void VISE_CALL on_refuse(void*, vise_str_view_t, vise_str_view_t data) try
{
    const std::string text(data.data, data.len);
    const auto at = text.find("0x");
    const uint64_t id = at == text.npos ? 0 : std::strtoull(text.c_str() + at, nullptr, 16);
    Entity entity{};
    std::lock_guard guard(mod.lock);
    for (const auto& atm : mod.known)
        if (atm.hi == id)
            entity = atm;
    if (!entity.hi)
        return;
    vise::NativeCall call;
    call.push_handle(entity);
    if (mod.host.invoke_native(EN::GET_ENTITY_MODEL, call) != VISE_OK)
        return;
    const auto model = call.return_u64();
    std::erase(mod.models, model);
    mod.refused.push_back(model);
    std::erase(mod.known, entity);
    std::erase(mod.taken, entity);
    std::erase_if(mod.atms, [&](const Atm& atm) { return atm.entity == entity; });
    log("cannot draw on model " + hex(model) + "; it keeps the stock screen");
} catch (...) {
}

void VISE_CALL on_hold(void*, vise_str_view_t, vise_str_view_t)
{
    mod.hold_left = 3;
}

void VISE_CALL on_tick(void*, double dt) try
{
    std::vector<Event> events;
    std::vector<Use> uses;
    {
        std::lock_guard guard(mod.lock);
        events.swap(mod.events);
        uses.swap(mod.uses);
    }
    for (const auto& e : events)
        learn(e);
    for (const auto& use : uses)
        send_use(use);

    mod.hold_left -= dt;
    const bool hold = mod.hold_left > 0;
    if (hold != mod.holding) {
        mod.holding = hold;
        log(hold ? "script connected" : "script gone; stock ATMs back");
        if (!hold) {
            std::lock_guard guard(mod.lock);
            mod.taken.clear();
        }
        if (!hold)
            for (auto& atm : mod.atms)
                if (atm.held && exists(atm.entity))
                    set(atm, false);
    }
    if (mod.finished) {
        // The stock script never saw the player leave: undo its mark, if any.
        mod.finished = false;
        std::vector<Entity> stuck;
        {
            std::lock_guard guard(mod.lock);
            for (const auto& entity : mod.taken)
                if (std::erase(mod.marked, entity))
                    stuck.push_back(entity);
        }
        for (const auto& entity : stuck)
            if (exists(entity)) {
                Atm atm{entity, true, false};
                set(atm, false);
            }
    }
    mod.since_apply += dt;
    if (mod.since_apply < 0.5)
        return;
    mod.since_apply = 0;
    if (!mod.spotting) { // then nothing else tells what the game's handles start with
        vise::NativeCall call;
        if (mod.host.invoke_native(PL::PLAYER_PED_ID, call) == VISE_OK && call.return_handle().hi)
            mod.session = call.return_handle().lo;
    }
    std::erase_if(mod.atms, [](const Atm& atm) { return !exists(atm.entity); });
    if (!hold)
        return;
    for (auto& atm : mod.atms)
        if (!atm.busy && !mod.takeover)
            set(atm, true); // again each time: the game may clear it
    send_atms();
} catch (...) {
    own_call = false;
}

// For a native somebody else has hooked: its address, to call it through their
// hook. Null when neither the handler nor a jump is there.
NativeHandler* hooked_by_others(const vise_target_image_info_v1& image, uint64_t rva)
{
    std::array<uint8_t, 32> start{};
    if (rva + start.size() > image.image_size)
        return nullptr;
    std::memcpy(start.data(), reinterpret_cast<const void*>(image.base_address + rva), start.size());
    constexpr uint8_t check[] = {0x83, 0x79, 0x10};
    const bool jump = start[0] == 0xE9 || (start[0] == 0xFF && start[1] == 0x25) ||
                      (start[0] == 0x48 && start[1] == 0xB8 && start[10] == 0xFF && start[11] == 0xE0);
    if (!jump && std::ranges::search(start, check).empty())
        return nullptr;
    return reinterpret_cast<NativeHandler*>(image.base_address + rva);
}

// Hooks a native handler if it still looks like one: they all check their
// argument count early, with cmp dword ptr [rcx+10h], imm8.
vise_status_t hook(const vise::Host& api, const vise_target_image_info_v1& image, uint64_t rva,
                   NativeHandler* detour, NativeHandler** original, vise_handle_t* handle)
{
    std::array<uint8_t, 32> start{};
    if (rva + start.size() > image.image_size)
        return VISE_ERR_NOT_FOUND;
    std::memcpy(start.data(), reinterpret_cast<const void*>(image.base_address + rva), start.size());
    constexpr uint8_t check[] = {0x83, 0x79, 0x10};
    if (std::ranges::search(start, check).empty())
        return VISE_ERR_NOT_FOUND;
    return api.register_hook(rva, detour, original, handle, start);
}
} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info) try
{
    const vise::Host api(host);
    // Hooks arrived in ABI 1.6; nothing newer is used.
    if (!host || host->size < offsetof(vise_host_api_v1, unregister_hook) + sizeof(host->unregister_hook) ||
        host->abi_major != 1 || host->abi_minor < 6)
        return VISE_ERR_ABI_MISMATCH;
    if (mod.host)
        return VISE_ERR_ALREADY_REGISTERED;
    if (!api.has_hooks())
        return VISE_ERR_NOT_SUPPORTED;
    if (const auto status = vise::fill_info(info, "atm-mod", "1.2.3", "Chadwick2332"); status != VISE_OK)
        return status;
    info->abi_minor = 6;
    vise_target_image_info_v1 image{};
    image.size = sizeof(image);
    if (api.target_image(&image) != VISE_OK ||
        std::string_view(image.build.data, image.build.len).find("1.0.2.1") == std::string_view::npos) {
        api.log(VISE_LOG_ERROR, "atm-mod: not game build 1.0.2.1; doing nothing");
        return VISE_ERR_NOT_SUPPORTED;
    }
    mod.host = api;
    auto status = api.register_tick(on_tick, nullptr, &mod.tick);
    if (status == VISE_OK)
        status = api.subscribe_event("atm-mod:hold", on_hold, nullptr, &mod.hold);
    if (status == VISE_OK)
        status = api.subscribe_event("atm-mod:done", on_done, nullptr, &mod.done);
    if (status == VISE_OK)
        status = api.subscribe_event("atm-mod:refuse", on_refuse, nullptr, &mod.refuse);
    if (status == VISE_OK)
        status = hook(api, image, in_use_rva, on_in_use, &mod.in_use, &mod.hooks[0]);
    if (status == VISE_OK)
        status = hook(api, image, control_rva, on_control, &mod.control, &mod.hooks[1]);
    if (status != VISE_OK) {
        log("could not start, status " + std::to_string(status), VISE_LOG_ERROR);
        if (mod.hooks[0].id)
            api.unregister_hook(mod.hooks[0]);
        if (mod.hold.id)
            api.unsubscribe_event(mod.hold);
        if (mod.done.id)
            api.unsubscribe_event(mod.done);
        if (mod.refuse.id)
            api.unsubscribe_event(mod.refuse);
        if (mod.tick.id)
            api.unregister_tick(mod.tick);
        mod.host = vise::Host(nullptr);
        return status;
    }
    // Only needed to spot ATMs before they are used. Without it look() still asks what is used, when it can.
    const auto seen = hook(api, image, model_rva, on_model, &mod.model, &mod.hooks[2]);
    mod.spotting = seen == VISE_OK;
    if (!mod.spotting) {
        mod.model = hooked_by_others(image, model_rva);
        log("cannot spot ATMs in advance, status " + std::to_string(seen) +
                (mod.model ? "; each is looked at when it is used" : "; use one first"), VISE_LOG_WARN);
    }
    const auto event = hook(api, image, event_rva, on_event, &mod.event, &mod.hooks[3]);
    const auto list = event == VISE_OK ? hook(api, image, list_rva, on_list, &mod.list, &mod.hooks[4]) : event;
    mod.takeover = event == VISE_OK && list == VISE_OK;
    if (event == VISE_OK && !mod.takeover)
        api.unregister_hook(mod.hooks[3]);
    if (!mod.takeover)
        log("cannot use the game's own ATM interaction, status " + std::to_string(event == VISE_OK ? list : event) + "; offering ours", VISE_LOG_WARN);
    mod.running = true;
    log("ready");
    return VISE_OK;
} catch (...) {
    return VISE_ERR_INTERNAL;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1*)
{
    mod.running = false; // VISE has already removed the hooks
}
