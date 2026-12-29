#include "controls.h"
#include <string.h>

enum { NONE = 255, HELD = 1, SUPPRESS = 2 };
static const uint8_t defaults[BINDINGS] = {
    0,NONE, 6,NONE, 31,NONE, 49,NONE, 34,NONE, 35,NONE, 12,NONE, 18,NONE, 19,NONE, 53,NONE
};
static const unsigned actions[] = {
    INPUT_UP, INPUT_DOWN, INPUT_THRUST, INPUT_FIRE, INPUT_FLIP,
    INPUT_SMARTBOMB, INPUT_HYPER, INPUT_1PLAYER, INPUT_2PLAYER, INPUT_PAUSE
};

/* Physical ADB keys. Reserve F1, minus, equals and modifier keys. */
static const char *const names[128] = {
    "A","S","D","F","H","G","Z","X","C","V",NULL,"B","Q","W","E","R",
    "Y","T","1","2","3","4","6","5",NULL,"9","7",NULL,"8","0","R BRACKET","O",
    "U","L BRACKET","I","P","RETURN","L","J","QUOTE","K","SEMICOLON","BACKSLASH","COMMA",
    "SLASH","N","M","PERIOD","TAB","SPACE","GRAVE","DELETE", [53]="ESC",
    [65]="PAD DOT",[67]="PAD TIMES",[69]="PAD PLUS",[71]="CLEAR",
    [75]="PAD SLASH",[76]="ENTER",[78]="PAD MINUS",[81]="PAD EQUALS",
    [82]="PAD 0","PAD 1","PAD 2","PAD 3","PAD 4","PAD 5","PAD 6","PAD 7",
    [91]="PAD 8","PAD 9",[96]="F5","F6","F7","F3","F8","F9",
    [103]="F11",[109]="F10",[111]="F12",[114]="HELP","HOME","PAGE UP","DEL","F4","END",
    "F2","PAGE DOWN",[123]="LEFT","RIGHT","DOWN","UP"
};

static void labels(Controls *c, Prefs *p)
{
    for (int i=0;i<BINDINGS;++i) {
        int k = c->map[i];
        strcpy(p->labels[i/2][i%2], k == NONE ? "" : names[k]);
    }
}

static bool valid(const uint8_t *data)
{
    if (!data || memcmp(data,"DFK1",4)) return false;
    bool seen[128] = {false};
    for (int i=0;i<BINDINGS;++i) {
        int key = data[4+i];
        if (key == NONE) continue;
        if (key >= 128 || !names[key] || seen[key]) return false;
        seen[key] = true;
    }
    return true;
}

void controls_open(Controls *c, Prefs *p, const uint8_t *data)
{
    *c = (Controls){0};
    memcpy(c->map,valid(data) ? data+4 : defaults,BINDINGS);
    labels(c,p);
}

void controls_save(const Controls *c, uint8_t *data)
{
    memcpy(data,"DFK1",4);
    memcpy(data+4,c->map,BINDINGS);
}

void controls_clear(Controls *c, const uint8_t keys[16])
{
    c->input = (Input){0};
    if (keys) memcpy(c->physical,keys,sizeof c->physical);
    for (int i=0;i<128;++i) {
        int down = keys ? keys[i/8] & (1<<(i%8)) : c->down[i];
        c->down[i] = down ? SUPPRESS : 0;
    }
}

void controls_apply(Controls *c, Prefs *p, bool was_menu)
{
    if (p->active != was_menu) controls_clear(c,NULL);
    if (!p->reset && !p->clear) return;
    if (p->reset) memcpy(c->map,defaults,BINDINGS);
    else c->map[p->row*2+p->slot] = NONE;
    p->reset = p->clear = false;
    c->dirty = true;
    labels(c,p);
}

void controls_key(Controls *c, Prefs *p, int key, bool down)
{
    if (key < 0 || key >= 128 || down == !!c->down[key]) return;
    c->physical[key/8] ^= 1u<<(key%8);
    c->down[key] = down ? HELD : 0;
    if (down && p->selected && key != F1_KEY) {
        if (names[key]) {
            for (int i=0;i<BINDINGS;++i)
                if (c->map[i] == key) c->map[i] = NONE;
            c->map[p->row*2+p->slot] = key;
            p->selected = false;
            c->dirty = true;
            labels(c,p);
        }
        controls_clear(c,NULL);
        return;
    }
    const uint8_t *d = c->down;
    unsigned mask = d[F1_KEY] == HELD ? INPUT_PREFS : 0;
    if (p->active) {
        if (d[126]==HELD) mask |= INPUT_UP;
        if (d[125]==HELD) mask |= INPUT_DOWN;
        if (d[123]==HELD) mask |= INPUT_LEFT;
        if (d[124]==HELD) mask |= INPUT_RIGHT;
        if (d[36]==HELD || d[76]==HELD) mask |= INPUT_SELECT;
        if (d[51]==HELD || d[117]==HELD) mask |= INPUT_CLEAR;
        if (d[53]==HELD) mask |= INPUT_CANCEL;
    } else {
        for (int i=0;i<BINDINGS;++i)
            if (c->map[i]!=NONE && d[c->map[i]]==HELD) mask |= actions[i/2];
    }
    input_change(&c->input,mask);
}

/* Merge pending events and GetKeys. The event handler has already updated
   physical, including taps that started and ended between two game ticks.
   Preserve ascending key order when several keys change together. */
void controls_sample(Controls *c, Prefs *p, const uint8_t keys[16])
{
    /* The asynchronous key map may lead the Command-Q keyDown event. */
    bool command = keys[55/8] & (1u<<(55%8));
    for (int i=0;i<16;++i) {
        unsigned state = command ? 0 : keys[i];
        unsigned change = state ^ c->physical[i];
        for (int k=8*i;change;++k,change>>=1,state>>=1)
            if (change&1) controls_key(c,p,k,state&1);
    }
}
