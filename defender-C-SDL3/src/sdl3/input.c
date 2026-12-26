#include "input.h"
#include "storage.h"
#include <string.h>

/* S/E/W/N represent A/B/X/Y in both layouts. Zero is a valid binding. */
#define EMPTY UINT16_MAX
#define AXIS_BASE 256
#define AXIS(id, positive) (AXIS_BASE + 2 * (id) + (positive))
static const uint32_t actions[PREF_ACTIONS] = {
    INPUT_UP, INPUT_DOWN, INPUT_THRUST, INPUT_FIRE, INPUT_FLIP, INPUT_SMARTBOMB,
    INPUT_HYPER, INPUT_1PLAYER, INPUT_2PLAYER, INPUT_PAUSE
};
static const uint16_t defaults[2][PREF_ACTIONS][PREF_SLOTS] = {
    {
        {SDL_SCANCODE_A, EMPTY}, {SDL_SCANCODE_Z, EMPTY}, {SDL_SCANCODE_O, EMPTY},
        {SDL_SCANCODE_SPACE, EMPTY}, {SDL_SCANCODE_I, EMPTY}, {SDL_SCANCODE_P, EMPTY},
        {SDL_SCANCODE_Q, EMPTY}, {SDL_SCANCODE_1, EMPTY}, {SDL_SCANCODE_2, EMPTY},
        {SDL_SCANCODE_ESCAPE, EMPTY}
    }, {
        {AXIS(SDL_GAMEPAD_AXIS_LEFTY, 0), SDL_GAMEPAD_BUTTON_DPAD_UP},
        {AXIS(SDL_GAMEPAD_AXIS_LEFTY, 1), SDL_GAMEPAD_BUTTON_DPAD_DOWN},
        {AXIS(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 1), EMPTY},
        {SDL_GAMEPAD_BUTTON_SOUTH, EMPTY}, {SDL_GAMEPAD_BUTTON_EAST, EMPTY},
        {SDL_GAMEPAD_BUTTON_WEST, EMPTY}, {AXIS(SDL_GAMEPAD_AXIS_LEFT_TRIGGER, 1), EMPTY},
        {SDL_GAMEPAD_BUTTON_START, EMPTY}, {SDL_GAMEPAD_BUTTON_BACK, EMPTY},
        {SDL_GAMEPAD_BUTTON_NORTH, EMPTY}
    }
};

enum { RELEASED, HELD, CAPTURED };
struct ControlDevice {
    ControlDevice *next;
    SDL_Gamepad *pad;
    Uint32 id;
    uint8_t state[SDL_SCANCODE_COUNT];
};

/* Translate once, before capture, menu navigation and flight input. */
static unsigned button_code(bool xbox, unsigned position)
{
    if (xbox) return position;
    switch (position) {
    case SDL_GAMEPAD_BUTTON_SOUTH: return SDL_GAMEPAD_BUTTON_EAST;
    case SDL_GAMEPAD_BUTTON_EAST: return SDL_GAMEPAD_BUTTON_SOUTH;
    case SDL_GAMEPAD_BUTTON_WEST: return SDL_GAMEPAD_BUTTON_NORTH;
    case SDL_GAMEPAD_BUTTON_NORTH: return SDL_GAMEPAD_BUTTON_WEST;
    default: return position;
    }
}

static bool bindable(int page, unsigned code)
{
    if (!page)
        return code > SDL_SCANCODE_UNKNOWN && code < SDL_SCANCODE_COUNT &&
               code != SDL_SCANCODE_F1 && code != SDL_SCANCODE_F11 &&
               *SDL_GetScancodeName((SDL_Scancode)code);
    if (code < SDL_GAMEPAD_BUTTON_COUNT) return code != SDL_GAMEPAD_BUTTON_LEFT_SHOULDER;
    if (code >= AXIS_BASE && code < AXIS(SDL_GAMEPAD_AXIS_LEFT_TRIGGER, 0)) return true;
    return code == AXIS(SDL_GAMEPAD_AXIS_LEFT_TRIGGER, 1) ||
           code == AXIS(SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 1);
}

static const char *label(int page, uint16_t code)
{
    if (code == EMPTY) return "";
    if (!page) {
        switch (code) {
        case SDL_SCANCODE_MINUS: return "MINUS";
        case SDL_SCANCODE_LEFTBRACKET: return "LEFT BRACKET";
        case SDL_SCANCODE_RIGHTBRACKET: return "RIGHT BRACKET";
        case SDL_SCANCODE_BACKSLASH: return "BACKSLASH";
        case SDL_SCANCODE_SEMICOLON: return "SEMICOLON";
        case SDL_SCANCODE_GRAVE: return "GRAVE";
        case SDL_SCANCODE_COMMA: return "COMMA";
        case SDL_SCANCODE_SLASH: return "SLASH";
        default: return SDL_GetScancodeName((SDL_Scancode)code);
        }
    }
    switch (code) {
    case SDL_GAMEPAD_BUTTON_SOUTH: return "A";
    case SDL_GAMEPAD_BUTTON_EAST: return "B";
    case SDL_GAMEPAD_BUTTON_WEST: return "X";
    case SDL_GAMEPAD_BUTTON_NORTH: return "Y";
    case SDL_GAMEPAD_BUTTON_LEFT_SHOULDER: return "LB";
    case SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER: return "RB";
    case SDL_GAMEPAD_BUTTON_LEFT_STICK: return "LEFT STICK CLICK";
    case SDL_GAMEPAD_BUTTON_RIGHT_STICK: return "RIGHT STICK CLICK";
    case SDL_GAMEPAD_BUTTON_DPAD_UP: return "D PAD UP";
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN: return "D PAD DOWN";
    case SDL_GAMEPAD_BUTTON_DPAD_LEFT: return "D PAD LEFT";
    case SDL_GAMEPAD_BUTTON_DPAD_RIGHT: return "D PAD RIGHT";
    default: break;
    }
    if (code < SDL_GAMEPAD_BUTTON_COUNT)
        return SDL_GetGamepadStringForButton((SDL_GamepadButton)code);
    static const char *const axes[] = {
        "LEFT STICK LEFT", "LEFT STICK RIGHT", "LEFT STICK UP", "LEFT STICK DOWN",
        "RIGHT STICK LEFT", "RIGHT STICK RIGHT", "RIGHT STICK UP", "RIGHT STICK DOWN",
        "", "LT", "", "RT"
    };
    return axes[code - AXIS_BASE];
}

static void update_labels(Controls *c)
{
    for (int page = 0; page < 2; ++page) {
        for (int i = 0; i < PREF_ACTIONS; ++i) {
            for (int slot = 0; slot < PREF_SLOTS; ++slot) {
                char *name = c->prefs->labels[page][i][slot];
                const char *text = label(page, c->map[page][i][slot]);
                SDL_strlcpy(name, text ? text : "UNKNOWN", PREF_LABEL);
                SDL_strupr(name);
            }
        }
    }
}

enum { MAP_BYTES = 4 + 4 * PREF_ACTIONS * PREF_SLOTS + 1 };

static void save_map(Controls *c)
{
    uint8_t data[MAP_BYTES] = {'D', 'I', 'N', '3'};
    int n = 4;
    update_labels(c);
    for (int page = 0; page < 2; ++page) {
        for (int i = 0; i < PREF_ACTIONS; ++i) {
            for (int slot = 0; slot < PREF_SLOTS; ++slot) {
                uint16_t code = c->map[page][i][slot];
                data[n++] = (uint8_t)code;
                data[n++] = (uint8_t)(code >> 8);
            }
        }
    }
    data[n] = c->xbox;
    if (c->dir && !storage_write(c->dir, "input.dat", data, sizeof(data)))
        SDL_Log("Could not save input.dat: %s", SDL_GetError());
}

static void load_map(Controls *c)
{
    uint8_t data[MAP_BYTES];
    if (!storage_read(c->dir, "input.dat", data, sizeof(data)) ||
        memcmp(data, "DIN3", 4) || data[MAP_BYTES-1] > 1) return;

    /* Validate the entire file before replacing any defaults. */
    uint16_t map[2][PREF_ACTIONS][PREF_SLOTS];
    int n = 4;
    for (int page = 0; page < 2; ++page) {
        for (int i = 0; i < PREF_ACTIONS; ++i) {
            for (int slot = 0; slot < PREF_SLOTS; ++slot) {
                uint16_t code = data[n] | (data[n+1] << 8);
                if (code != EMPTY && !bindable(page, code)) return;
                map[page][i][slot] = code;
                n += 2;
            }
        }
    }
    memcpy(c->map, map, sizeof(map));
    c->xbox = data[n] != 0;
}

static void apply_changes(Controls *c)
{
    Prefs *p = c->prefs;
    if (!p) return;
    bool layout_changed = c->xbox != p->xbox;
    if (layout_changed || c->menu != p->active) {
        /* A held fire button must not select a row on entry, and leaving
           with Escape or B must not pause or reverse on exit. */
        c->menu = p->active;
        c->input = (Input){0};
        for (ControlDevice *d = c->devices; d; d = d->next) {
            /* A held button will release under its new letter. Discard
               the old letter now so it cannot stick or trigger Back. */
            if (layout_changed && d->pad) {
                d->state[SDL_GAMEPAD_BUTTON_SOUTH] = d->state[SDL_GAMEPAD_BUTTON_EAST] = RELEASED;
                d->state[SDL_GAMEPAD_BUTTON_WEST] = d->state[SDL_GAMEPAD_BUTTON_NORTH] = RELEASED;
            }
            for (int i = 0; i < SDL_SCANCODE_COUNT; ++i)
                if (d->state[i] == HELD) d->state[i] = CAPTURED;
        }
    }
    if (!layout_changed && !p->reset && !p->clear) return;
    c->xbox = p->xbox;
    if (p->reset) memcpy(c->map[p->page], defaults[p->page], sizeof(c->map[p->page]));
    else if (p->clear) c->map[p->page][p->row][p->slot] = EMPTY;
    p->reset = p->clear = false;
    save_map(c);
}

void controls_open(Controls *c, Prefs *prefs, SDL_Window *window, const char *dir)
{
    *c = (Controls){.prefs = prefs, .window = window, .dir = dir};
    memcpy(c->map, defaults, sizeof(defaults));
    load_map(c);
    prefs->xbox = c->xbox;
    update_labels(c);
    /* SDL queues ADDED events for already connected gamepads on startup. */
    c->gamepads = SDL_InitSubSystem(SDL_INIT_GAMEPAD);
}

static ControlDevice **device(Controls *c, Uint32 id, bool pad)
{
    ControlDevice **link = &c->devices;
    while (*link && ((*link)->id != id || ((*link)->pad != NULL) != pad))
        link = &(*link)->next;
    return link;
}

static void remove_device(ControlDevice **link)
{
    ControlDevice *d = *link;
    if (!d) return;
    *link = d->next;
    if (d->pad) SDL_CloseGamepad(d->pad);
    SDL_free(d);
}

void controls_close(Controls *c)
{
    apply_changes(c);
    while (c->devices) remove_device(&c->devices);
    if (c->gamepads) SDL_QuitSubSystem(SDL_INIT_GAMEPAD);
    *c = (Controls){0};
}

static void add_device(Controls *c, Uint32 id, bool pad)
{
    ControlDevice **link = device(c, id, pad);
    if (*link) return;
    ControlDevice *d = SDL_calloc(1, sizeof(*d));
    if (!d) return;
    if (pad && !(d->pad = SDL_OpenGamepad(id))) {
        SDL_free(d);
        return;
    }
    d->id = id;
    *link = d;
}

/* Menus have fixed controls so that an empty or unusual flight map never
   prevents changing a binding. Both stick and D-pad work on either page. */
static uint32_t menu_actions(const ControlDevice *d)
{
    const uint8_t *s = d->state;
    uint32_t held = 0;
    if (!d->pad) {
        if (s[SDL_SCANCODE_UP] == HELD) held |= INPUT_UP;
        if (s[SDL_SCANCODE_DOWN] == HELD) held |= INPUT_DOWN;
        if (s[SDL_SCANCODE_LEFT] == HELD) held |= INPUT_LEFT;
        if (s[SDL_SCANCODE_RIGHT] == HELD) held |= INPUT_RIGHT;
        if (s[SDL_SCANCODE_RETURN] == HELD) held |= INPUT_SELECT;
        if (s[SDL_SCANCODE_ESCAPE] == HELD) held |= INPUT_CANCEL;
        if (s[SDL_SCANCODE_BACKSPACE] == HELD || s[SDL_SCANCODE_DELETE] == HELD)
            held |= INPUT_CLEAR;
    } else {
        if (s[SDL_GAMEPAD_BUTTON_DPAD_UP] == HELD || s[AXIS(SDL_GAMEPAD_AXIS_LEFTY, 0)] == HELD)
            held |= INPUT_UP;
        if (s[SDL_GAMEPAD_BUTTON_DPAD_DOWN] == HELD || s[AXIS(SDL_GAMEPAD_AXIS_LEFTY, 1)] == HELD)
            held |= INPUT_DOWN;
        if (s[SDL_GAMEPAD_BUTTON_DPAD_LEFT] == HELD || s[AXIS(SDL_GAMEPAD_AXIS_LEFTX, 0)] == HELD)
            held |= INPUT_LEFT;
        if (s[SDL_GAMEPAD_BUTTON_DPAD_RIGHT] == HELD || s[AXIS(SDL_GAMEPAD_AXIS_LEFTX, 1)] == HELD)
            held |= INPUT_RIGHT;
        if (s[SDL_GAMEPAD_BUTTON_SOUTH] == HELD) held |= INPUT_SELECT;
        if (s[SDL_GAMEPAD_BUTTON_EAST] == HELD) held |= INPUT_CANCEL;
        if (s[SDL_GAMEPAD_BUTTON_WEST] == HELD) held |= INPUT_CLEAR;
    }
    return held;
}

/* WCInputManager combines devices after each event. Preserve a quick tap
   even when the corresponding release arrives before the next 30 Hz tick. */
static uint32_t held_actions(const Controls *c)
{
    uint32_t held = 0;
    for (ControlDevice *d = c->devices; d; d = d->next) {
        if (c->prefs->active) {
            held |= menu_actions(d);
            continue;
        }
        int page = d->pad != NULL;
        for (int i = 0; i < PREF_ACTIONS; ++i) {
            for (int slot = 0; slot < PREF_SLOTS; ++slot) {
                uint16_t code = c->map[page][i][slot];
                if (code != EMPTY && d->state[code] == HELD) held |= actions[i];
            }
        }
    }
    return held;
}

static void change(Controls *c, ControlDevice *d, unsigned code, bool down)
{
    if (!d || code >= SDL_SCANCODE_COUNT || (d->state[code] != RELEASED) == down) return;
    int page = d->pad != NULL;
    Prefs *p = c->prefs;
    /* A cancellation already queued this tick takes priority over a
       second button or a stick crossing the threshold in the same poll. */
    if (down && p->selected && (c->input.pressed & (INPUT_PREFS | INPUT_CANCEL))) {
        d->state[code] = CAPTURED;
        return;
    }
    if (down && d->pad && code == SDL_GAMEPAD_BUTTON_LEFT_SHOULDER) {
        c->input.pressed |= INPUT_PREFS | INPUT_PAD_PREFS;
        d->state[code] = CAPTURED;
        return;
    }
    if (down && p->selected && p->page == page && bindable(page, code)) {
        for (int i = 0; i < PREF_ACTIONS; ++i)
            for (int slot = 0; slot < PREF_SLOTS; ++slot)
                if (c->map[page][i][slot] == code) c->map[page][i][slot] = EMPTY;
        c->map[page][p->row][p->slot] = (uint16_t)code;
        p->selected = false;
        /* Ignore further axis samples until the newly bound stick returns
           to neutral, just as a key must come back up before another press. */
        d->state[code] = CAPTURED;
        save_map(c);
        return;
    }
    d->state[code] = down ? HELD : RELEASED;
}

static void keyboard(Controls *c, const SDL_KeyboardEvent *key)
{
    if (key->repeat || c->suspended) return;
    bool down = key->type == SDL_EVENT_KEY_DOWN;
    if (key->scancode == SDL_SCANCODE_F1) {
        if (down) c->input.pressed |= INPUT_PREFS;
    } else if (key->scancode == SDL_SCANCODE_F11) {
        if (down && c->window) {
            bool fullscreen = (SDL_GetWindowFlags(c->window) & SDL_WINDOW_FULLSCREEN) != 0;
            if (!SDL_SetWindowFullscreen(c->window, !fullscreen))
                SDL_Log("Could not toggle fullscreen: %s", SDL_GetError());
        }
    } else {
        if (down) add_device(c, key->which, false);
        change(c, *device(c, key->which, false), key->scancode, down);
    }
}

bool controls_event(Controls *c, const SDL_Event *e)
{
    apply_changes(c);
    switch (e->type) {
    case SDL_EVENT_QUIT:
    case SDL_EVENT_WINDOW_CLOSE_REQUESTED:
        return false;
    case SDL_EVENT_WINDOW_FOCUS_LOST:
    case SDL_EVENT_WILL_ENTER_BACKGROUND:
        c->input = (Input){0};
        c->suspended = true;
        for (ControlDevice *d = c->devices; d; d = d->next)
            memset(d->state, RELEASED, sizeof(d->state));
        break;
    case SDL_EVENT_WINDOW_FOCUS_GAINED:
    case SDL_EVENT_DID_ENTER_FOREGROUND:
        c->suspended = false;
        break;
    case SDL_EVENT_KEY_UP:
    case SDL_EVENT_KEY_DOWN:
        keyboard(c, &e->key);
        break;
    case SDL_EVENT_KEYBOARD_REMOVED:
        remove_device(device(c, e->kdevice.which, false));
        break;
    case SDL_EVENT_GAMEPAD_ADDED:
        add_device(c, e->gdevice.which, true);
        break;
    case SDL_EVENT_GAMEPAD_REMOVED:
        remove_device(device(c, e->gdevice.which, true));
        break;
    case SDL_EVENT_GAMEPAD_BUTTON_UP:
    case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
        if (!c->suspended)
            change(c, *device(c, e->gbutton.which, true), button_code(c->xbox, e->gbutton.button),
                   e->type == SDL_EVENT_GAMEPAD_BUTTON_DOWN);
        break;
    case SDL_EVENT_GAMEPAD_AXIS_MOTION:
        if (!c->suspended && e->gaxis.axis < SDL_GAMEPAD_AXIS_COUNT) {
            ControlDevice *d = *device(c, e->gaxis.which, true);
            int axis = e->gaxis.axis, value = e->gaxis.value;
            /* A stick reversal can arrive without an intervening neutral.
               SDL trigger values cover just the positive half of that range. */
            if (axis < SDL_GAMEPAD_AXIS_LEFT_TRIGGER)
                change(c, d, AXIS(axis, 0), value <= -16384);
            change(c, d, AXIS(axis, 1), value >= 16384);
        }
        break;
    default:
        return true;
    }
    input_change(&c->input, held_actions(c));
    return true;
}

Input controls_sample(Controls *c)
{
    apply_changes(c);
    c->input.held = held_actions(c);
    return input_sample(&c->input);
}
