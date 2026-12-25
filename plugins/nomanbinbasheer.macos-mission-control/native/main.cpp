// The optional Hyprland half of Mission Control: tells the shell how far the
// fingers have moved while a swipe is still going on. Everything visual is in
// the shell. Based on Liftoff by itskaitou (MIT, see LICENSE.liftoff).

#include <algorithm>
#include <chrono>
#include <cmath>
#include <optional>
#include <stdexcept>
#include <string>
#include <unordered_map>

extern "C" {
#include <lauxlib.h>
#include <lua.h>
}

#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/keybinds/Manager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/input/trackpad/TrackpadGestures.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>

#include "Hotkey.hpp"
#include "Swipe.hpp"

static CSwipe                  g_swipe;
static uint32_t                g_fingers = 0;                  // 0 while no gesture of ours is registered
static bool                    g_haveUp = false, g_haveDown = false;
static CHyprSignalListener     g_onBegin, g_onUpdate, g_onEnd, g_onKey, g_onButton;
static uint32_t                g_heldButtons = 0;              // Super + button presses we kept, as bits
static std::optional<uint32_t> g_heldKey;                      // a key press we kept, so its release is ours too

static uint64_t                now() {
    using namespace std::chrono;
    return duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
}

static bool locked() {
    return g_pSessionLockManager && g_pSessionLockManager->isSessionLocked();
}

static void post(std::string&& event, std::string&& data = "") {
    if (const auto& sock = IPC::Socket2::sock())
        sock->postEvent({.event = std::move(event), .data = std::move(data)});
}

static void send(std::string&& data) {
    post("mcswipe", std::move(data));
}

class CMissionGesture : public ITrackpadGesture {
  public:
    explicit CMissionGesture(bool up) : m_up(up) {}

    // A config reload throws every gesture away, ours included.
    ~CMissionGesture() override {
        (m_up ? g_haveUp : g_haveDown) = false;
    }

    void begin(const STrackpadGestureBegin& e) override {
        ITrackpadGesture::begin(e);
        m_live = !locked();
        if (!m_live)
            return;
        send(CSwipe::started(m_up ? 'u' : 'd'));
        m_first = true;
    }

    void update(const STrackpadGestureUpdate& e) override {
        if (!e.swipe || !m_live)
            return;
        send(CSwipe::moved(-(m_first ? g_swipe.travelled() : e.swipe->delta.y) * e.scale, e.swipe->timeMs));
        m_first = false;
    }

    void end(const STrackpadGestureEnd& e) override {
        if (m_live)
            send(CSwipe::finished(!e.swipe || e.swipe->cancelled, e.swipe ? e.swipe->timeMs : 0));
        m_live = false;
    }

  private:
    bool m_up    = true;
    bool m_first = false;
    bool m_live  = false;
};

// What this key does here, with the modifiers that are down; null for nothing.
static const Keybinds::SBindMetadata* boundTo(uint32_t keycode, auto&& wanted) {
    const auto keyboard = g_pSeatManager ? g_pSeatManager->m_keyboard.lock() : nullptr;
    const auto state    = keyboard ? (keyboard->m_xkbSymState ? keyboard->m_xkbSymState : keyboard->m_xkbState) : nullptr;
    if (!state || !Keybinds::mgr())
        return nullptr;

    const auto code = keycode + 8; // evdev to xkb
    const auto sym  = xkb_keysym_to_lower(xkb_state_key_get_one_sym(state, code));
    const auto mods = keyboard->getModifiers() & ~(Input::HL_MODIFIER_CAPS | Input::HL_MODIFIER_MOD2);
    for (const auto& bind : Keybinds::mgr()->registry().binds()) {
        if (!bind || !bind->enabled() || bind->modifierMask() != mods || !wanted(bind->metadata()))
            continue;
        if (std::ranges::any_of(bind->keys(), [&](const auto& key) {
                return !key.isMod() && ((key.keysym() && xkb_keysym_to_lower(*key.keysym()) == sym) || (key.keycode() && *key.keycode() == code));
            }))
            return &bind->metadata();
    }
    return nullptr;
}

// Is this whatever key closes a window here? Super + W, unless it was changed.
static bool closesWindow(uint32_t keycode) {
    return boundTo(keycode, [](const auto& m) { return m.handler == "HL.Dispatcher(close)"; });
}

// Or one that moves a window to a workspace, Super + Shift + a number: which one?
static int movesWindow(uint32_t keycode) {
    const auto* m = boundTo(keycode, [](const auto& m) { return m.description && moveSlot(*m.description); });
    return m ? moveSlot(*m->description) : 0;
}

static void drop(uint32_t fingers, bool up) {
    if (g_pTrackpadGestures)
        (void)g_pTrackpadGestures->removeGesture(fingers, up ? TRACKPAD_GESTURE_DIR_UP : TRACKPAD_GESTURE_DIR_DOWN, Input::HL_MODIFIER_NONE, 1.F, false);
}

static void unbind() {
    if (g_haveUp)
        drop(g_fingers, true);
    if (g_haveDown)
        drop(g_fingers, false);
    g_haveUp = g_haveDown = false;
    g_fingers             = 0;
    g_swipe.setFingers(0);
}

// hl.plugin.missioncontrol.bind(fingers) -> true, or nil and the reason
static int luaBind(lua_State* L) {
    const double n = luaL_checknumber(L, 1);
    if (n != std::floor(n) || n < 3 || n > 5)
        return luaL_error(L, "missioncontrol.bind: fingers must be 3, 4 or 5");

    unbind();
    const auto fingers = static_cast<uint32_t>(n);
    for (const bool up : {true, false}) {
        // Whatever had the swipe makes way; often nothing did. Unsetting it in the
        // config would put an error on the screen in that case, even inside pcall.
        drop(fingers, up);
        const auto added = g_pTrackpadGestures->addGesture(makeUnique<CMissionGesture>(up), fingers, up ? TRACKPAD_GESTURE_DIR_UP : TRACKPAD_GESTURE_DIR_DOWN,
                                                           Input::HL_MODIFIER_NONE, 1.F, false);
        if (!added) {
            lua_pushnil(L);
            lua_pushstring(L, added.error().c_str());
            return 2;
        }
        (up ? g_haveUp : g_haveDown) = true;
    }

    g_fingers = fingers;
    g_swipe.setFingers(fingers);
    lua_pushboolean(L, true);
    return 1;
}

// Which windows drew something new, for as long as the overview is up. The shell
// takes a new picture of those only: asked for the next picture of a window,
// Hyprland sends one with every frame of the screen, changed or not, and our own
// drawing makes that frame. One listener for each surface; the shell calling
// set_open every two seconds picks up surfaces that came since.
static std::unordered_map<CWLSurfaceResource*, CHyprSignalListener> g_watched;

static void watchWindows(bool on) {
    g_watched.clear();
    if (!on || !Desktop::windowState())
        return;
    for (const auto& w : Desktop::windowState()->windows()) {
        if (!w || !w->mapped() || !w->wlSurface() || !w->wlSurface()->resource())
            continue;
        const auto address = std::format("{:x}", reinterpret_cast<uintptr_t>(w.get()));
        w->wlSurface()->resource()->breadthfirst(
            [&address](SP<CWLSurfaceResource> s, const Vector2D&, void*) {
                g_watched[s.get()] = s->m_events.commit.listen([address, ref = WP<CWLSurfaceResource>{s}] {
                    const auto surface = ref.lock();
                    if (surface && (surface->m_current.updated.bits.damage || surface->m_current.updated.bits.buffer) && g_swipe.isOpen(now()))
                        post("mcdrew", std::string{address});
                });
            },
            nullptr);
    }
    post("mcwatching");
}

// hl.plugin.missioncontrol.set_open(open), renewed by the shell while it is up
static int luaSetOpen(lua_State* L) {
    const bool open = lua_toboolean(L, 1);
    g_swipe.setOpen(open, now());
    watchWindows(open);
    return 0;
}

// hl.plugin.missioncontrol.no_focus(), for a desktop with nothing on it. Hyprland
// gives the keyboard back to the last window, even one that is out of sight.
static int luaNoFocus(lua_State* L) {
    if (const auto& focus = Desktop::focusState())
        focus->resetWindowFocus();
    return 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_heldButtons = 0; // these can outlive an unload
    g_heldKey.reset();

    // Built for another Hyprland, the structs may not line up. Refuse to load
    // rather than bring the desktop down; the overview works without us.
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[missioncontrol] built for a different Hyprland, rebuild it");

    if (!HyprlandAPI::addLuaFunction(handle, "missioncontrol", "bind", luaBind) || !HyprlandAPI::addLuaFunction(handle, "missioncontrol", "set_open", luaSetOpen) ||
        !HyprlandAPI::addLuaFunction(handle, "missioncontrol", "no_focus", luaNoFocus))
        throw std::runtime_error("[missioncontrol] could not register its Lua functions");

    auto& swipe = Event::bus()->m_events.gesture.swipe;

    g_onBegin = swipe.begin.listen([](const IPointer::SSwipeBeginEvent& e, Event::SCallbackInfo& info) {
        if (g_swipe.begin(locked() ? 0 : e.fingers, now()).claim)
            info.cancelled = true;
    });
    g_onUpdate = swipe.update.listen([](const IPointer::SSwipeUpdateEvent& e, Event::SCallbackInfo& info) {
        auto r = g_swipe.update(e.delta.x, e.delta.y, e.timeMs);
        if (r.claim)
            info.cancelled = true;
        if (r.message)
            send(std::move(*r.message));
    });
    g_onEnd = swipe.end.listen([](const IPointer::SSwipeEndEvent& e, Event::SCallbackInfo& info) {
        auto r = g_swipe.end(e.cancelled, e.timeMs);
        if (r.claim)
            info.cancelled = true;
        if (r.message)
            send(std::move(*r.message));
    });

    // These would close or move the window that has the keyboard, unseen. While
    // the overview is up they are about the one under the pointer instead.
    g_onKey = Event::bus()->m_events.input.keyboard.key.listen([](const IKeyboard::SKeyEvent& e, Event::SCallbackInfo& info) {
        if (e.state == WL_KEYBOARD_KEY_STATE_RELEASED) {
            if (g_heldKey != e.keycode)
                return;
            g_heldKey.reset();
            info.cancelled = true;
        } else if (e.state == WL_KEYBOARD_KEY_STATE_PRESSED && g_swipe.isOpen(now()) && !locked()) {
            const int slot = movesWindow(e.keycode);
            if (!slot && !closesWindow(e.keycode))
                return;
            g_heldKey      = e.keycode;
            info.cancelled = true;
            if (slot)
                post("mcmove", std::to_string(slot));
            else
                post("mcclose");
        }
    });

    // Super + drag moves or resizes a window on the desktop, and would do that to
    // one hidden behind the overview.
    g_onButton = Event::bus()->m_events.input.mouse.button.listen([](const IPointer::SButtonEvent& e, Event::SCallbackInfo& info) {
        constexpr uint32_t LEFT = 0x110, RIGHT = 0x111; // BTN_LEFT, BTN_RIGHT
        if (e.button != LEFT && e.button != RIGHT)
            return;
        const uint32_t bit = e.button == LEFT ? 1 : 2;
        if (e.state == WL_POINTER_BUTTON_STATE_RELEASED) {
            if (!(g_heldButtons & bit))
                return;
            g_heldButtons &= ~bit;
        } else {
            const auto mods = g_pInputManager->getModsFromAllKBs() & ~(Input::HL_MODIFIER_CAPS | Input::HL_MODIFIER_MOD2);
            if (!g_swipe.isOpen(now()) || locked() || mods != Input::HL_MODIFIER_META)
                return;
            g_heldButtons |= bit;
        }
        info.cancelled = true;
    });

    return {.name = "missioncontrol", .description = "Lets Mission Control follow your fingers", .author = "nomanbinbasheer, after itskaitou's Liftoff", .version = "1.0.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_onBegin.reset();
    g_onUpdate.reset();
    g_onEnd.reset();
    g_onKey.reset();
    g_onButton.reset();
    g_watched.clear();
    // Its code goes away with this library, so it cannot stay registered.
    unbind();
}
