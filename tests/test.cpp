// Runs atm-mod against a stand-in for VISE and the game. "test takeover" checks
// the way with the game's own interaction, "test" the fallback,
// "test takeover blind" the first way while something else has hooked GET_ENTITY_MODEL.
#include <vise.hpp>
#include <vise_natives.hpp>
#include <windows.h>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <vector>
namespace EN = vise::natives::ENTITY;
struct GameCall { uint64_t* args; uint64_t* result; int32_t n; int32_t r; };
using Fn = void (*)(GameCall*);
struct Call { uint64_t hash; std::vector<uint64_t> args; };
static vise_tick_fn tick; static vise_event_fn hold, done, refuse;
static std::map<uint64_t, Fn> detours;
static bool stock_opened = false;
static std::string logs, sent, used, build = "1.0.2.1";
static std::map<uint64_t, uint64_t> models; // entity -> model; missing = does not exist
static std::vector<Call> calls;
static int originals = 0, failures = 0, unhooked = 0;
static bool model_taken = false; // another mod has the hook on GET_ENTITY_MODEL
static uint8_t* image;
constexpr uint64_t in_use = 0x03C13DF0, control = 0x04507D60, model = 0x03C0A460, event = 0x029CC370, list = 0x029CC290, image_size = 0x05000000;
static uint32_t event_data[24], listed_types[8];
constexpr uint64_t session = 0xF0DFCDB10C5BD80C;
#define CHECK(x) do { if (!(x)) { ++failures; std::printf("FAIL line %d: %s\n", __LINE__, #x); } } while (0)

static void original(GameCall* c) { ++originals; if (c->n == 4 && static_cast<uint32_t>(c->args[3]) == 8) std::memcpy(reinterpret_cast<void*>(c->args[2]), listed_types, 32);
    else if (c->n == 4 && static_cast<uint32_t>(c->args[1]) == 2) std::memcpy(reinterpret_cast<void*>(c->args[2]), event_data, sizeof event_data); if (c->n == 2) c->result[0] = models[c->args[1]]; }
static void game(uint64_t rva, std::vector<uint64_t> a) // the game's script calls a native
{
    uint64_t r[1]{};
    GameCall c{a.data(), r, static_cast<int32_t>(a.size()), 0};
    detours[rva](&c);
}
// Arguments carry the type tags seen in the traces.
static void mark(uint64_t e, bool on) { game(in_use, {session, e, 0x100000000, 0x200000000ull + on, 0x200000001}); }
static void lock_controls(uint32_t reason) { game(control, {0x2FE5AF54, 5, 0x100000000ull + reason}); }
static int marks(uint64_t e, uint64_t on)
{
    int n = 0;
    for (auto& c : calls) n += c.args[0] == session && c.args[1] == e && c.args[2] == 0 && c.args[3] == on && c.args[4] == 0;
    return n;
}
// The game's script reads an event about an entity; true when it still sees it.
static bool reads(uint64_t e, uint32_t type = 0x7D6FD320, uint64_t size = 0x60)
{
    for (int i = 0; i < 24; ++i) event_data[i] = 0x1000 + i;
    event_data[7] = static_cast<uint32_t>(e); event_data[8] = static_cast<uint32_t>(e >> 32);
    alignas(16) uint32_t out[26]; for (auto& x : out) x = 0xEEEEEEEE;
    game(event, {static_cast<uint64_t>(type) << 32, 2, reinterpret_cast<uint64_t>(out), size});
    CHECK(out[24] == 0xEEEEEEEE && out[25] == 0xEEEEEEEE); // nothing past the end
    const bool same = std::memcmp(out, event_data, sizeof event_data) == 0;
    bool blank = true; for (int i = 0; i < 24; ++i) blank = blank && out[i] == 0;
    CHECK(same != blank);
    return same;
}
// The game's script asks for its events: number 2 is an interaction with an entity.
static bool lists(uint64_t e)
{
    for (int i = 0; i < 24; ++i) event_data[i] = 0x1000 + i;
    event_data[8] = static_cast<uint32_t>(session); event_data[9] = static_cast<uint32_t>(session >> 32);
    event_data[10] = static_cast<uint32_t>(e); event_data[11] = static_cast<uint32_t>(e >> 32);
    const uint32_t all[8]{0x63991843, 0x7D6FD320, 0x7D6FD320, 0x5EEA8E78, 0, 0, 0, 0};
    std::memcpy(listed_types, all, sizeof all);
    uint32_t types[10]{}; types[8] = types[9] = 0x7D6FD320; uint64_t next[7]{};
    game(list, {0x200000000, reinterpret_cast<uint64_t>(next), reinterpret_cast<uint64_t>(types), 0x400000008});
    CHECK(types[0] == all[0] && types[1] == all[1] && types[3] == all[3] && types[8] == 0x7D6FD320 && types[9] == 0x7D6FD320);
    CHECK(types[2] == 0 || types[2] == 0x7D6FD320);
    return types[2] != 0;
}
static void t(double dt = .6) { calls.clear(); sent.clear(); used.clear(); stock_opened = false; tick(nullptr, dt); }
static void keep() { hold(nullptr, {}, {}); }
static bool has(const char* s) { return logs.find(s) != logs.npos; }

int main(int argc, char** argv)
{
    const std::string way = argc > 2 ? argv[2] : "";
    const bool half = way == "half", blind = way == "blind", takeover = argc > 1 && !half;
    image = static_cast<uint8_t*>(VirtualAlloc(nullptr, image_size, MEM_RESERVE, PAGE_READWRITE));
    for (auto rva : {in_use, control, model, event, list}) VirtualAlloc(image + (rva & ~0xFFFull), 0x2000, MEM_COMMIT, PAGE_READWRITE);
    const auto lib = LoadLibraryW(L"plugins\\atm-mod.asi");
    CHECK(lib); if (!lib) return 1;
    vise_host_api_v1 h{}; h.size = sizeof h; h.abi_major = 1; h.abi_minor = 5;
    h.log = [](void*, vise_log_level_t, vise_str_view_t m) { logs.append(m.data, m.len); logs += '\n'; };
    h.query_capability = [](void*, vise_str_view_t, int32_t* o) -> vise_status_t { *o = 1; return VISE_OK; };
    h.target_image = [](void*, vise_target_image_info_v1* i) -> vise_status_t {
        i->base_address = reinterpret_cast<uint64_t>(image); i->image_size = image_size; i->build = vise::view(build); return VISE_OK; };
    h.register_tick = [](void*, vise_tick_fn f, void*, vise_handle_t* o) -> vise_status_t { tick = f; o->id = 1; return VISE_OK; };
    h.subscribe_event = [](void*, vise_str_view_t n, vise_event_fn f, void*, vise_handle_t* o) -> vise_status_t {
        if (std::string(n.data, n.len) == "atm-mod:done") { done = f; o->id = 3; return VISE_OK; }
        if (std::string(n.data, n.len) == "atm-mod:refuse") { refuse = f; o->id = 9; return VISE_OK; }
        CHECK(std::string(n.data, n.len) == "atm-mod:hold"); hold = f; o->id = 2; return VISE_OK; };
    h.emit_event = [](void*, vise_str_view_t n, vise_str_view_t p, uint32_t) -> vise_status_t {
        if (std::string(n.data, n.len) == "atm-mod:use") { used.append(p.data, p.len); return VISE_OK; }
        if (std::string(n.data, n.len) == "atm-mod:stock") { stock_opened = true; return VISE_OK; }
        CHECK(std::string(n.data, n.len) == "atm-mod:atms"); sent.assign(p.data, p.len); return VISE_OK; };
    h.unregister_tick = h.unsubscribe_event = [](void*, vise_handle_t) -> vise_status_t { return VISE_OK; };
    h.unregister_hook = [](void*, vise_handle_t) -> vise_status_t { ++unhooked; return VISE_OK; };
    h.register_hook = [](void*, const vise_hook_desc_v1* d, vise_handle_t* o) -> vise_status_t {
        CHECK(d->expected_len == 32);
        if (model_taken && d->target_rva == model) return VISE_ERR_NOT_SUPPORTED;
        *d->original = reinterpret_cast<void*>(&original); detours[d->target_rva] = reinterpret_cast<Fn>(d->detour);
        o->id = static_cast<uint32_t>(4 + detours.size()); return VISE_OK; };
    h.invoke_native = [](void*, uint64_t hash, vise_native_ctx_v1* c) -> vise_status_t {
        c->return_count = 1;
        if (hash == EN::DOES_ENTITY_EXIST) c->returns[0] = models.contains(c->args[1]);
        else if (hash == EN::GET_ENTITY_MODEL) c->returns[0] = models[c->args[1]];
        else if (hash == vise::natives::PLAYER::PLAYER_PED_ID) { c->returns[0] = session; c->returns[1] = 0x77; c->return_count = 2; }
        else if (hash == EN::GET_ENTITY_COORDS) { const float v[4]{1.5f, -2.f, 3.25f, 0.f}; std::memcpy(c->returns, v, sizeof v); c->return_count = 2; }
        else {
            CHECK(hash == EN::_SET_ENTITY_INTERACTION_ENABLED);
            calls.push_back({hash, {c->args, c->args + c->arg_count}});
            GameCall g{c->args, c->returns, static_cast<int32_t>(c->arg_count), 0}; detours[in_use](&g); // as in the game: through the hook
        }
        return VISE_OK; };
    const auto init = reinterpret_cast<vise_status_t(VISE_CALL*)(const vise_host_api_v1*, vise_plugin_info_v1*)>(GetProcAddress(lib, "vise_plugin_init"));
    const auto down = reinterpret_cast<vise_plugin_shutdown_fn>(GetProcAddress(lib, "vise_plugin_shutdown"));
    vise_plugin_info_v1 info{}; info.size = sizeof info;

    CHECK(init(&h, &info) == VISE_ERR_ABI_MISMATCH); h.abi_minor = 6; // VISE too old for hooks
    build = "1.0.3.0"; CHECK(init(&h, &info) == VISE_ERR_NOT_SUPPORTED && has("not game build")); build = "1.0.2.1";
    CHECK(init(&h, &info) == VISE_ERR_NOT_FOUND && detours.empty() && has("could not start")); // wrong bytes
    const uint8_t good[] = {0x56, 0x48, 0x83, 0xEC, 0x30, 0x83, 0x79, 0x10, 0x00};
    std::memcpy(image + in_use, good, sizeof good);
    CHECK(init(&h, &info) == VISE_ERR_NOT_FOUND && unhooked == 1); // second function wrong: first hook taken back
    detours.clear();
    std::memcpy(image + control, good, sizeof good); std::memcpy(image + model, good, sizeof good);
    if (takeover) std::memcpy(image + event, good, sizeof good), std::memcpy(image + list, good, sizeof good);
    else if (half) std::memcpy(image + event, good, sizeof good); // the list hook does not fit
    if (blind) {
        // The other mod's jump at the start: mov rax, <its detour>; jmp rax
        model_taken = true;
        uint8_t jump[] = {0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xE0};
        const auto to = reinterpret_cast<uint64_t>(&original); std::memcpy(jump + 2, &to, 8);
        std::memcpy(image + model, jump, sizeof jump); std::memcpy(image + model + 16, good, sizeof good);
        DWORD old; VirtualProtect(image + (model & ~0xFFFull), 0x2000, PAGE_EXECUTE_READWRITE, &old);
    }
    const auto st = init(&h, &info); CHECK(st == VISE_OK && detours.size() == (blind ? 4u : takeover ? 5u : half ? 4u : 3u) && info.abi_minor == 6);
    if (st != VISE_OK) { std::printf("init %d\n%s", static_cast<int>(st), logs.c_str()); return 1; }

    constexpr uint64_t atm = 0x2037A6B2AABD6, atm2 = 0x2037A6B2AABD7, door = 0x202F86B2AABD0, blue = 0x1122334455667788;
    models = {{atm, blue}, {atm2, blue}, {door, 0x99}};
    constexpr uint64_t court = 0x2037A6B2AABD8;
    models[court] = 0xFE7B62C0C593BF6A;
    if (blind) { // a known kind is ours the first time all the same
        CHECK(has("cannot spot ATMs in advance"));
        keep(); t(); CHECK(!lists(court)); CHECK(lists(door)); t(.016); CHECK(used == R"({"id":"0x0002037A6B2AABD8"})");
        std::printf(failures ? "%d FAILED\n" : "all blind checks passed\n", failures);
        if (failures) std::printf("%s", logs.c_str());
        return failures != 0;
    }
    if (takeover) {
        lock_controls(0x95310819); t(); CHECK(has("stock ATM used, but which one is not known (script not connected)"));
        game(model, {session, court}); game(model, {session, door});
        CHECK(reads(court)); t(); CHECK(calls.empty() && sent.empty() && used.empty()); // no script: hands off
        keep(); t();
        CHECK(calls.empty() && has("script connected")); // the stock prompt stays
        CHECK(sent == R"([{"id":"0x0002037A6B2AABD8","x":1.500,"y":-2.000,"z":3.250,"stock":true}])");
        CHECK(!reads(court)); CHECK(reads(door)); CHECK(reads(court, 0x2BDD985F)); CHECK(reads(court, 0x7D6FD320, 0x40));
        t(.016); CHECK(used == R"({"id":"0x0002037A6B2AABD8"})" && has("held back at 0x0002037A6B2AABD8 (blanked): 0:00001000"));
        CHECK(!reads(court)); t(.016); CHECK(used.size() == 27); t(.016); CHECK(used.empty()); // each once
        // Off the list for good, also when the stock script marks the ATM in use
        CHECK(!lists(court)); CHECK(lists(door)); t(.016);
        CHECK(used.size() == 27 && has("held back at 0x0002037A6B2AABD8: 0:00001000"));
        mark(court, true); CHECK(!lists(court)); CHECK(!reads(court)); t(.016); CHECK(!stock_opened && calls.empty());
        lock_controls(0x95310819); t(.016); CHECK(stock_opened && has("opened all the same"));
        done(nullptr, {}, {}); keep(); t(.016); CHECK(marks(court, 0) == 1 && calls.size() == 1); // the mark is undone
        done(nullptr, {}, {}); t(.016); CHECK(calls.empty()); CHECK(!lists(court)); t(.016);
        lock_controls(0x95310819); t(.016); CHECK(stock_opened); mark(court, false); t(.016); // noticed without a mark too
        // An unknown kind of ATM opens the stock screen the first time, to its end
        keep(); CHECK(reads(atm)); mark(atm, true); lock_controls(0x95310819); t();
        CHECK(has("model 0x1122334455667788 (kind new, object new, script connected)")); CHECK(reads(atm));
        mark(atm, false); CHECK(!reads(atm)); t(); CHECK(used.find("ABD6") != used.npos && calls.empty());
        // A known kind that no script ever asked about is ours the first time it is used
        constexpr uint64_t fleeca = 0x2037A6B2AABE0, fleeca2 = 0x2037A6B2AABE1;
        models[fleeca] = models[fleeca2] = 0x8F05406F0830A899;
        game(model, {0, 0}); // also right after a script asked about no entity at all
        CHECK(!lists(fleeca)); t(.016); CHECK(used == R"({"id":"0x0002037A6B2AABE0"})");
        // The log tells why a stock screen opened: marked in use before we heard of it, or no telling which ATM
        constexpr uint64_t early = 0x2037A6B2AABF0; models[early] = 0x8F05406F0830A899;
        mark(early, true); CHECK(lists(early)); lock_controls(0x95310819); t(.016);
        CHECK(has("model 0x8F05406F0830A899 (kind known, object known, script connected, in use before)"));
        mark(early, false); CHECK(!lists(early)); t(.016);
        // One our script cannot draw on goes back to the stock script, and so do others like it
        const std::string answer = R"({"id":"0x0002037A6B2AABE0"})";
        refuse(nullptr, {}, vise::view(answer)); CHECK(has("cannot draw on model 0x8F05406F0830A899"));
        CHECK(lists(fleeca)); CHECK(lists(fleeca2)); CHECK(!lists(court)); t(.016);
        mark(fleeca, true); lock_controls(0x95310819); t(); mark(fleeca, false); CHECK(lists(fleeca)); // using it does not teach it again
        refuse(nullptr, {}, {}); CHECK(!lists(court)); t(.016);
        keep(); t(3.1); CHECK(has("script gone") && calls.empty()); CHECK(reads(court)); CHECK(lists(court)); // switched off
        keep(); t(.016); CHECK(!reads(court));
        down(&h); CHECK(reads(court)); CHECK(lists(court));
        std::printf(failures ? "%d FAILED\n" : "all takeover checks passed\n", failures);
        if (failures) std::printf("%s", logs.c_str());
        return failures != 0;
    }
    CHECK(has("offering ours") && unhooked == (half ? 2 : 1));
    game(model, {session, court}); game(model, {session, door}); t();
    CHECK(has("ATM seen: object 0x0002037A6B2AABD8") && calls.empty() && sent.empty()); // no script: hands off
    keep(); t(); CHECK(marks(court, 1) == 1 && calls.size() == 1 && has("script connected"));
    CHECK(sent == R"([{"id":"0x0002037A6B2AABD8","x":1.500,"y":-2.000,"z":3.250,"stock":false}])");
    t(.016); CHECK(calls.empty()); t(); CHECK(marks(court, 1) == 1); // kept on

    mark(door, true); lock_controls(0xF9EC8070); keep(); t(); CHECK(!has("stock ATM used")); mark(door, false);
    // An unknown kind of ATM is used while we keep marking the known one.
    mark(atm, true); keep(); t(); lock_controls(0x95310819); keep(); t();
    CHECK(has("stock ATM used: object 0x0002037A6B2AABD6, model 0x1122334455667788"));
    CHECK(marks(atm, 1) == 0 && marks(court, 1) == 1 && sent.find("ABD6") == sent.npos); // not while it is open
    mark(atm, false); keep(); t(); CHECK(marks(atm, 1) == 1 && sent.find("ABD6") != sent.npos);
    game(model, {session, atm2}); keep(); t(); CHECK(marks(atm2, 1) == 1); // same kind, never used

    models.erase(atm2); keep(); t(); CHECK(marks(atm2, 1) == 0 && calls.size() == 2); // gone
    t(3.1); CHECK(marks(court, 0) == 1 && marks(atm, 0) == 1 && marks(court, 1) == 0 && has("script gone") && sent.empty());
    t(); CHECK(calls.empty());
    keep(); t(); CHECK(marks(court, 1) == 1 && marks(atm, 1) == 1); // script back
    down(&h); const int before = originals; mark(atm, true); CHECK(originals == before + 1); // stopped: passes through
    std::printf(failures ? "%d FAILED\n" : "all checks passed\n", failures);
    if (failures) std::printf("%s", logs.c_str());
    return failures != 0;
}
