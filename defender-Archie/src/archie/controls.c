#include "controls.h"
#include "storage.h"
#include <archie/keyboard.h>
#include <string.h>

/* Store RISC OS internal key numbers. F1 and F12 always work, even with
   an empty map. Omit Break, lock keys, mouse buttons and modifier aliases. */
enum { EMPTY = 255, KEY_COUNT = 128 };
#define KEY(k) [KEY_##k] = #k
static const char *const names[KEY_COUNT] = {
    KEY(A), KEY(B), KEY(C), KEY(D), KEY(E), KEY(F), KEY(G), KEY(H), KEY(I),
    KEY(J), KEY(K), KEY(L), KEY(M), KEY(N), KEY(O), KEY(P), KEY(Q), KEY(R),
    KEY(S), KEY(T), KEY(U), KEY(V), KEY(W), KEY(X), KEY(Y), KEY(Z),
    KEY(0), KEY(1), KEY(2), KEY(3), KEY(4), KEY(5), KEY(6), KEY(7), KEY(8), KEY(9),
    KEY(F2), KEY(F3), KEY(F4), KEY(F5), KEY(F6), KEY(F7), KEY(F8), KEY(F9),
    KEY(F10), KEY(F11), KEY(UP), KEY(DOWN), KEY(LEFT), KEY(RIGHT), KEY(ESC),
    KEY(RETURN), KEY(TAB), KEY(SPACE), KEY(BACKSPACE), KEY(DELETE), KEY(INSERT),
    KEY(HOME), KEY(END), KEY(PAGEUP), KEY(PAGEDOWN), KEY(LSHIFT), KEY(RSHIFT),
    KEY(LCTRL), KEY(RCTRL), KEY(LALT), KEY(RALT), KEY(MINUS), KEY(PLUS),
    KEY(COMMA), KEY(PERIOD), KEY(SLASH), KEY(BACKSLASH), KEY(SEMICOLON),
    KEY(TILDE), KEY(POUND), [KEY_DOUBLEQUOTES] = "QUOTE",
    [KEY_SQUAREBRACKETSTART] = "L BRACKET", [KEY_SQUAREBRACKETEND] = "R BRACKET",
    KEY(KP0), KEY(KP1), KEY(KP2), KEY(KP3), KEY(KP4), KEY(KP5), KEY(KP6),
    KEY(KP7), KEY(KP8), KEY(KP9), KEY(KPENTER), KEY(KPPLUS), KEY(KPMINUS),
    KEY(KPSLASH), KEY(KPPERIOD), KEY(KPHASH), KEY(KPASTERISK)
};
#undef KEY

static const uint32_t actions[PREF_ACTIONS] = {
    INPUT_UP, INPUT_DOWN, INPUT_THRUST, INPUT_FIRE, INPUT_FLIP, INPUT_SMARTBOMB,
    INPUT_HYPER, INPUT_1PLAYER, INPUT_2PLAYER, INPUT_PAUSE
};
static const uint8_t defaults[PREF_ACTIONS][PREF_SLOTS] = {
    {KEY_A, EMPTY}, {KEY_Z, EMPTY}, {KEY_O, EMPTY}, {KEY_SPACE, EMPTY},
    {KEY_I, EMPTY}, {KEY_P, EMPTY}, {KEY_Q, EMPTY}, {KEY_1, EMPTY},
    {KEY_2, EMPTY}, {KEY_ESC, EMPTY}
};

enum { RELEASED, HELD, BLOCKED };
static struct {
    Prefs *prefs;
    Input input;
    bool menu, capture, dirty;
    uint8_t keys[KEY_COUNT], map[PREF_ACTIONS][PREF_SLOTS];
} keyboard;

static void labels(void)
{
    for (int i = 0; i < PREF_ACTIONS; ++i)
        for (int j = 0; j < PREF_SLOTS; ++j) {
            int code = keyboard.map[i][j];
            strcpy(keyboard.prefs->labels[i][j], code == EMPTY ? "" : names[code]);
        }
}

static uint8_t checksum(const uint8_t *bytes)
{
    uint8_t sum = 0;
    for (int i = 0; i < KEY_BYTES - 1; ++i)
        sum = (uint8_t)(33 * sum + bytes[i]);
    return sum;
}

static void load_map(void)
{
    uint8_t data[KEY_BYTES];
    if (!storage_read_keys(data) || memcmp(data, "DAK1", 4) ||
        checksum(data) != data[KEY_BYTES - 1]) return;
    bool used[KEY_COUNT] = {false};
    for (int i = 4; i < KEY_BYTES - 1; ++i) {
        int key = data[i];
        if (key == EMPTY) continue;
        if (key >= KEY_COUNT || !names[key] || used[key]) return;
        used[key] = true;
    }
    memcpy(keyboard.map, data + 4, sizeof keyboard.map);
}

static void save_map(void)
{
    uint8_t data[KEY_BYTES] = {'D', 'A', 'K', '1'};
    memcpy(data + 4, keyboard.map, sizeof keyboard.map);
    data[KEY_BYTES - 1] = checksum(data);
    keyboard.dirty = !storage_write_keys(data);
}

void controls_init(Prefs *prefs)
{
    memset(&keyboard, 0, sizeof keyboard);
    keyboard.prefs = prefs;
    memcpy(keyboard.map, defaults, sizeof defaults);
    load_map();
    labels();
}

/* Swallow keys still down when changing context. In particular, Return
   must not bind itself and Escape on menu exit must not toggle pause. */
static void apply_changes(void)
{
    Prefs *p = keyboard.prefs;
    if (keyboard.menu != p->active || keyboard.capture != p->selected) {
        keyboard.menu = p->active;
        keyboard.capture = p->selected;
        keyboard.input = (Input){0};
        for (int i = 0; i < KEY_COUNT; ++i)
            if (keyboard.keys[i] == HELD) keyboard.keys[i] = BLOCKED;
        if (!p->active && keyboard.dirty) save_map();
    }
    if (p->reset || p->clear) {
        if (p->reset) memcpy(keyboard.map, defaults, sizeof defaults);
        else keyboard.map[p->row][p->slot] = EMPTY;
        p->reset = p->clear = false;
        keyboard.dirty = true;
        labels();
    }
}

static void bind_key(int key)
{
    Prefs *p = keyboard.prefs;
    for (int i = 0; i < PREF_ACTIONS; ++i)
        for (int j = 0; j < PREF_SLOTS; ++j)
            if (keyboard.map[i][j] == key) keyboard.map[i][j] = EMPTY;
    keyboard.map[p->row][p->slot] = (uint8_t)key;
    keyboard.dirty = true;
    labels();
    p->selected = false;
}

static bool poll_key(int key)
{
    if (!k_checkKeypress(key)) keyboard.keys[key] = RELEASED;
    else if (keyboard.keys[key] == RELEASED) keyboard.keys[key] = HELD;
    return keyboard.keys[key] == HELD;
}

static uint32_t menu_actions(void)
{
    const uint8_t *s = keyboard.keys;
    uint32_t mask = 0;
    if (s[KEY_UP] == HELD) mask |= INPUT_UP;
    if (s[KEY_DOWN] == HELD) mask |= INPUT_DOWN;
    if (s[KEY_LEFT] == HELD) mask |= INPUT_LEFT;
    if (s[KEY_RIGHT] == HELD) mask |= INPUT_RIGHT;
    if (s[KEY_RETURN] == HELD || s[KEY_KPENTER] == HELD) mask |= INPUT_SELECT;
    if (s[KEY_DELETE] == HELD || s[KEY_BACKSPACE] == HELD) mask |= INPUT_CLEAR;
    if (s[KEY_ESC] == HELD) mask |= INPUT_CANCEL;
    return mask;
}

bool controls_poll(void)
{
    if (k_checkKeypress(KEY_F12)) return false;
    apply_changes();
    uint32_t held = poll_key(KEY_F1) ? INPUT_PREFS : 0;
    if (keyboard.menu || held) {
        /* Track all bindable keys during setup, including keys that were
           already down on entry. Scan only assigned keys during play. */
        int first = EMPTY;
        for (int i = 0; i < KEY_COUNT; ++i)
            if (names[i] && poll_key(i) && first == EMPTY) first = i;
        if (keyboard.capture) {
            if (!held && !(keyboard.input.pressed & INPUT_PREFS) && first != EMPTY)
                bind_key(first);
        } else if (keyboard.menu) held |= menu_actions();
    } else {
        for (int i = 0; i < PREF_ACTIONS; ++i)
            for (int j = 0; j < PREF_SLOTS; ++j) {
                int code = keyboard.map[i][j];
                if (code != EMPTY && poll_key(code)) held |= actions[i];
            }
    }
    input_change(&keyboard.input, held);
    return true;
}

Input controls_sample(void)
{
    apply_changes();
    return input_sample(&keyboard.input);
}

void controls_close(void)
{
    if (!keyboard.prefs) return;
    apply_changes();
    if (keyboard.dirty) save_map();
    keyboard.prefs = NULL;
}
