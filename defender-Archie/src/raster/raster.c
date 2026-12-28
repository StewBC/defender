/* Full redraw in a 320 x 200 Mode 13 viewport. All clip edges are half open.
   Assets use aligned little endian words on both ARM250 and the test host. */
#include "raster.h"
#include "game/sprites.h"
#include <math.h>
#include <stdio.h>
#include <string.h>

typedef unsigned char Pixel;
typedef struct { int width, height; const Pixel *data; } Sheet;
typedef struct { int l, t, r, b; } Box;
/* One bit per 16 x 4 tile. A fixed-size set cannot overflow, even for
   overlapping objects and the simultaneous planet and player bursts. */
typedef struct {
    Pixel *base;
    int stride;
    uint32_t rows[RASTER_H/4];
} Damage;
static Damage banks[2];
typedef struct { Pixel *base; int stride; Box clip; Damage *damage; } Canvas;

void raster_invalidate(void)
{
    banks[0].base = banks[1].base = NULL;
}

/* All input boxes have already been clipped to the active viewport. */
static inline void mark(Canvas *c, Box b)
{
    if (!c->damage) return;
    if (b.r-b.l >= 256 && b.b-b.t >= 128) {
        /* A full repaint is cheaper than retiring most of the tiles. */
        c->damage->base = NULL;
        c->damage = NULL;
        return;
    }
    uint32_t mask = (1u << ((b.r+15)>>4)) - (1u << (b.l>>4));
    for (int y = b.t>>2; y < (b.b+3)>>2; ++y) c->damage->rows[y] |= mask;
}

enum { SPRITES, FONT, LOGO, SIGNATURE, SHEETS, CLEAR = 1, SLOTS = 1024 };
static const Box full = {0, 0, RASTER_W, RASTER_H};
static uint32_t data[160 * 1024 / 4];
static const uint32_t *poses[SLOTS];
static Sheet sheets[SHEETS];
static const Pixel *fade;
static Pixel laser_x[34][33];
static struct { int x, y; Pixel tip; } beams[WCCOLOR_NUM_COLORS];
static bool ready;
static void build_shards(void);
static bool build_font(void);

static unsigned hash(uint32_t key)
{
    return (key * 2654435761u) >> 22;
}

/* Validate every row up front. The blitter can then skip straight to a
   clipped row and copy literal bytes without rechecking packet lengths. */
static uint32_t *validate(uint32_t *p, const uint32_t *end)
{
    if (end-p < 3) return NULL;
    uint32_t key = p[0], size = p[1];
    unsigned i = key >> 28, w = size & 255, h = (size >> 8) & 255;
    unsigned dw = (size >> 16) & 255, dh = size >> 24;
    if (i >= SHEETS || !w || !h || !dw || !dh ||
        (key & 255) + w > (unsigned)sheets[i].width ||
        ((key >> 8) & 255) + h > (unsigned)sheets[i].height) return NULL;
    unsigned slot = hash(key);
    while (poses[slot]) {
        if (*poses[slot] == key) return NULL;
        slot = (slot+1) & (SLOTS-1);
    }
    poses[slot] = p;
    p += 2;
    /* Compile sparse poses in place. One word per visible pixel holds
       its Mode 13 byte offset and ink. Dense poses keep their row runs. */
    uint32_t *start = p, pixels[256];
    unsigned used = 0;
    for (unsigned y = 0; y < dh; ++y) {
        if (p >= end || *p >> 24 != 1) return NULL;
        unsigned words = *p++ & 0xffffff;
        if (words > (unsigned)(end-p)) return NULL;
        const uint32_t *next = p + words;
        unsigned x = 0;
        while (p < next) {
            unsigned token = *p++, n = token & 0xffffff;
            if (!n || n > dw-x) return NULL;
            x += n;
            if (token >> 24 == 3) continue;
            unsigned count = (n+3)/4;
            if (token >> 24 != 2 || count > (unsigned)(next-p)) return NULL;
            for (unsigned j = n; j < count*4; ++j)
                if (((const Pixel *)p)[j]) return NULL;
            if (used+n <= sizeof pixels / sizeof *pixels) {
                for (unsigned j = 0; j < n; ++j)
                    pixels[used+j] = ((y*RASTER_W+x-n+j)<<8) | ((const Pixel *)p)[j];
            }
            used += n;
            p += count;
        }
        if (x != dw) return NULL;
    }
    if (p >= end || *p) return NULL;
    if (used <= sizeof pixels / sizeof *pixels && used <= (unsigned)(p-start)) {
        *start = 0x80000000u | used;
        memcpy(start+1, pixels, used*sizeof *pixels);
    }
    return p+1;
}

bool raster_init(const char *path)
{
    ready = false;
    raster_invalidate();
    FILE *file = path ? fopen(path, "rb") : NULL;
    if (!file) return false;
    size_t size = fread(data, 1, sizeof data, file);
    Pixel excess;
    bool ok = !fread(&excess, 1, 1, file) && !ferror(file);
    fclose(file);
    if (!ok || size < 12+4096 || size%4 || memcmp(data, "DA01", 4) ||
        data[1] != size || !data[2] || data[2] > 768) return false;

    fade = (const Pixel *)(data+3);
    uint32_t *p = data + 3 + 1024, *end = data + size/4;
    for (int i = 0; i < SHEETS; ++i) {
        if (p >= end) return false;
        unsigned width = *p & 65535, height = *p++ >> 16;
        if (!width || !height || width > 256 || height > 256) return false;
        unsigned words = (width*height+3)/4;
        if (words > (unsigned)(end-p)) return false;
        sheets[i] = (Sheet){width, height, (const Pixel *)p};
        p += words;
    }
    memset(poses, 0, sizeof poses);
    for (unsigned i = 0; i < data[2]; ++i) {
        p = validate(p, end);
        if (!p) return false;
    }
    /* All nine laser phases crop a 15 x 1 dashed strip to at most
       33 columns. Precompute nearest source centres for either direction. */
    for (int w = 1; w <= 33; ++w)
        for (int x = 0; x < w; ++x)
            laser_x[w][x] = (2*x+1)*15/(2*w);
    const Sheet *sheet = sheets+SPRITES;
    for (int i = 0; i < WCCOLOR_NUM_COLORS; ++i) {
        Rect strip = sprite_make(DB_LASERS, i, 0, 0, 1).src;
        Rect tip = sprite_make(DB_COLORS, i, 0, 0, 1).src;
        if (strip.w != 15 || strip.h != 1 || strip.x < 0 || strip.x+15 > sheet->width ||
            strip.y < 0 || strip.y >= sheet->height || tip.x < 0 || tip.x >= sheet->width ||
            tip.y < 0 || tip.y >= sheet->height) return false;
        beams[i].x = (int)strip.x*256;
        beams[i].y = (int)strip.y*256;
        beams[i].tip = sheet->data[(int)tip.y*sheet->width+(int)tip.x];
    }
    ready = p == end && build_font();
    if (ready) build_shards();
    return ready;
}

/* Q8 game positions. Extract the leading bits of IEEE binary32 and
   binary64 directly to avoid soft-float helper calls on every edge.
   The high word covers all source coordinates and sizes exactly for
   integral crops. Game positions are bounded by one 6144-unit circuit. */
static inline int fixed(float value)
{
    union { float f; uint32_t bits; } v = {value};
    unsigned shift = 142u - ((v.bits >> 23) & 255);
    if (shift > 23) return 0;
    int n = ((v.bits & 0x7fffff) | 0x800000) >> shift;
    return v.bits >> 31 ? -n : n;
}

static inline int coord(double value)
{
    union { double d; uint64_t bits; } v = {value};
    uint32_t hi = v.bits >> 32;
    unsigned shift = 1035u - ((hi >> 20) & 2047);
    if (shift > 20) return 0;
    int n = ((hi & 0xfffff) | 0x100000) >> shift;
    return hi >> 31 ? -n : n;
}

static inline int edge(int n)
{
    /* Q8 * 5/12. Divide by 1024 first, then use a reciprocal for /3.
       This is exact for |n| < 32768 game units and needs no ARM divide. */
    unsigned a = ((unsigned)(n < 0 ? -n : n)*5 + 1536) >> 10;
    int result = (a * 43691u) >> 17;
    return n < 0 ? -result : result;
}

static inline int min_i(int a, int b) { return a < b ? a : b; }
static inline int max_i(int a, int b) { return a > b ? a : b; }

static Box intersect(Box a, Box b)
{
    return (Box){max_i(a.l,b.l), max_i(a.t,b.t), min_i(a.r,b.r), min_i(a.b,b.b)};
}

static Pixel ink(uint32_t rgba)
{
    /* Nearest VIDC entries for the game's solid colours, see tools/art.py. */
    switch (rgba >> 8) {
    case 0xffffff: return 255;
    case 0xff0000: return 21;
    case 0xffff00: return 118;
    case 0x00ff00: return 97;
    case 0x00ffff: return 234;
    case 0x0000ff: return 137;
    case 0xff00ff: return 158;
    case 0x996633: return 50;
    case 0x808080: return 208;
    case 0x153e91: return 160;
    case 0x971f37: return 18;
    case 0x5889ae: return 197;
    case 0: return 0;
    }
    int best = 0, distance = 3*256*256;
    for (int i = 0; i < 256; ++i) {
        int r = (int)(rgba >> 24) - 17*(((i>>1)&8) | (i&7));
        int g = (int)((rgba >> 16)&255) - 17*(((i>>3)&12) | (i&3));
        int b = (int)((rgba >> 8)&255) - 17*(((i>>4)&8) | ((i>>1)&4) | (i&3));
        int d = r*r + g*g + b*b;
        if (d < distance) { best = i; distance = d; }
    }
    return best;
}

static void fill(Canvas *c, Box b, Pixel color, unsigned alpha)
{
    if (!alpha) return;
    b = intersect(c->clip, b);
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    for (int y = b.t; y < b.b; ++y) {
        Pixel *row = c->base + c->stride*y;
        if (alpha == 255) {
            if (b.r-b.l >= 16) {
                memset(row+b.l,color,b.r-b.l);
                continue;
            }
            for (int x = b.l; x < b.r; ++x) row[x] = color;
        } else if (!color) {
            const Pixel *dim = fade + 256*((255-alpha+8)/17);
            for (int x = b.l; x < b.r; ++x) row[x] = dim[row[x]];
        } else {
            static const Pixel bayer[] = {0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
            for (int x = b.l; x < b.r; ++x)
                if (16*bayer[(y&3)*4 + (x&3)] < alpha) row[x] = color;
        }
    }
}

/* The IIgs row samples already specify Y from the top of a 200-row screen.
   Project once from the immutable control points. Repeat one screen after
   the seam, as in the IIgs. Game collisions retain the continuous height. */
typedef struct { Pixel top, bottom; } Span;
/* ARM250 can fetch the absolute byte offset and height in one word.
   The top row is retained for clipping and nonstandard host strides. */
typedef struct { Pixel height, top; uint16_t offset; } Column;
static Column terrain[2560+320] __attribute__((aligned(4)));
static Column scanner[160+160] __attribute__((aligned(4)));
static Span bounds[(2560+320)/16], map_bounds[(160+160)/16];

static void measure(Span *blocks, const Column *spans, int count)
{
    for (int i=0; i<count; ++i) {
        int top = RASTER_H, bottom = 0;
        for (int x=0; x<16; ++x) {
            top = min_i(top,spans->top);
            bottom = max_i(bottom,spans->top + spans->height);
            ++spans;
        }
        blocks[i] = (Span){top,bottom};
    }
}
static const uint8_t *cached_rows;
static bool compact;
static Span extent[2];

static void project(const uint8_t *rows)
{
    for (int i = 0; i < 320; ++i) {
        int y = rows[i], rise = rows[i == 319 ? 0 : i+1] - y;
        /* Approximate the projected stroke radius in sixteenths of a pixel.
           On the steepest rise (7 rows) the extra width prevents pinholes. */
        int radius = 13 + (rise*rise+4)/9;
        for (int n = 0; n < 8; ++n) {
            int mid = y*16 + rise*(2*n+1);
            int top = (mid-radius+8) >> 4;
            terrain[8*i+n] = (Column){((mid+radius+8) >> 4)-top, top, 0};
        }
    }
    memcpy(terrain+2560, terrain, 320*sizeof *terrain);
    /* 405-unit origin and 5/32 of field height, sampled at pixel centres.
       Join successive heights across the map's own wrap too. */
    int prev = (rows[319]*5 - 33 + 16)/32;
    for (int i = 0; i < 160; ++i) {
        int top = (rows[2*i+1]*5 - 33 + 16)/32;
        int start = min_i(top,prev+1);
        scanner[i] = scanner[i+160] = (Column){max_i(top+2,prev+1)-start, start, 0};
        prev = top;
    }
    compact = true;
    for (int m=0; m<2; ++m) {
        Column *p = m ? scanner : terrain;
        int top = RASTER_H, bottom = 0;
        for (int i=0; i<(m ? 320 : 2880); ++i) {
            top = min_i(top,p[i].top);
            int offset = p[i].top*320+i, height = p[i].height;
            p[i].offset = offset;
            bottom = max_i(bottom,p[i].top+height);
            if (height < 1 || height > 3 || offset > 65535 || bottom > RASTER_H)
                compact = false;
        }
        extent[m] = (Span){top,bottom};
    }
    measure(bounds, terrain, (2560+320)/16);
    measure(map_bounds, scanner, (160+160)/16);
    cached_rows = rows;
}

static void ground(Canvas *c, const DrawCommand *cmd)
{
    const uint8_t *rows = cmd->data.ground.rows;
    if (!rows || cmd->data.ground.count != 320) return;
    if (cached_rows != rows) project(rows);
    bool map = cmd->data.ground.map;
    int left = map ? 80 : 0, width = map ? 160 : 320;
    unsigned phase = cmd->data.ground.phase;
    if (phase > (map ? 160u : 2560u)) return;
    Box b = intersect(c->clip, (Box){left, 0, left+width, RASTER_H});
    if (b.l >= b.r || b.t >= b.b) return;
    if (c->damage) {
        /* 16-column world blocks overlap at most two screen tiles. */
        int start = phase + b.l-left;
        const Span *range = (map ? map_bounds : bounds) + (start>>4);
        for (int x = b.l-(start&15); x < b.r; x += 16, ++range) {
            Box box = {max_i(x,b.l),range->top,min_i(x+16,b.r),range->bottom};
            if (box.b <= RASTER_H) mark(c,box);
            else mark(c,b);
        }
    }
    const Column *span = (map ? scanner : terrain) + phase + (b.l-left);
#ifdef __arm__
    if (compact && b.t <= extent[map].top && b.b >= extent[map].bottom &&
        c->stride == 320 && b.r-b.l == width) {
        /* Offset includes world X. Subtract the camera once. In the
           little-endian word the two low bits encode a height of 1..3.
           Shifting bit zero to the sign bit puts bit one into carry.
           HS then selects heights 2 and 3, HI only height 3. */
        uintptr_t base = (uintptr_t)c->base + left - phase;
        const Column *end = span + width;
        __asm__ volatile (
            "add r4, %1, #320\n"
            "add r5, %1, #640\n"
            "mov r6, #50\n"
            "1: ldmia %0!, {r0-r3}\n"
            ".irp col, r0,r1,r2,r3\n"
            "movs ip, \\col, lsl #31\n"
            "strb r6, [%1, \\col, lsr #16]\n"
            "strhsb r6, [r4, \\col, lsr #16]\n"
            "strhib r6, [r5, \\col, lsr #16]\n"
            ".endr\n"
            "cmp %0, %2\n"
            "bne 1b" : "+&r"(span) : "r"(base), "r"(end)
            : "r0","r1","r2","r3","r4","r5","r6","ip","cc","memory");
        return;
    }
#endif
    for (int x = b.l; x < b.r; ++x, ++span) {
        int top = max_i(span->top,b.t), bottom = min_i(span->top+span->height,b.b);
        for (int y = top; y < bottom; ++y) c->base[y*c->stride+x] = 50;
    }
}

static void quad(Canvas *c, const Point points[4], uint32_t rgba)
{
    int x[4], y[4], top = RASTER_H, bottom = 0;
    for (int i = 0; i < 4; ++i) {
        x[i] = edge(coord(points[i].x));
        y[i] = edge(VIEW_H*256 - coord(points[i].y));
        top = min_i(top,y[i]);
        bottom = max_i(bottom,y[i]);
    }
    Pixel color = ink(rgba);
    for (int row = max_i(top,c->clip.t); row < min_i(bottom,c->clip.b); ++row) {
        int left = RASTER_W, right = 0;
        for (int i = 0; i < 4; ++i) {
            int j = (i+1) & 3;
            if ((y[i] <= row) == (y[j] <= row)) continue;
            int a = y[i] < y[j] ? i : j, b = a == i ? j : i;
            int height = y[b]-y[a];
            int off = (2*(row-y[a])+1)*(x[b]-x[a]);
            int col = x[a] + (off + (off < 0 ? -height : height))/(2*height);
            left = min_i(left, col);
            right = max_i(right, col);
        }
        fill(c, (Box){left,row,right,row+1}, color, rgba & 255);
    }
}

/* At most two adjacent rows and columns after projection. */
static inline void paint_dot(Canvas *c, Box b, uint32_t rgba)
{
    b = intersect(c->clip,b);
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    Pixel color = ink(rgba);
    Pixel *line = c->base + b.t*c->stride + b.l;
    line[0] = color;
    if (b.r-b.l == 2) line[1] = color;
    if (b.b-b.t == 2) {
        line[c->stride] = color;
        if (b.r-b.l == 2) line[c->stride+1] = color;
    }
}

/* The game supplies stars and rails in Q8 already. */
static void dot(Canvas *c, const DrawCommand *cmd)
{
    int x = cmd->data.dot.x, y = VIEW_H*256-cmd->data.dot.y;
    int w = cmd->data.dot.w, h = cmd->data.dot.h;
    Box b = {edge(x),edge(y-h),edge(x+w),edge(y)};
    if (b.l == b.r) ++b.r;
    if (b.t == b.b) ++b.b;
    if (b.r-b.l > 2 || b.b-b.t > 2) {
        fill(c,b,ink(cmd->data.dot.rgba),255);
        return;
    }
    paint_dot(c,b,cmd->data.dot.rgba);
}

static void blips(Canvas *c, const DrawCommand *cmd)
{
    for (int i = 0; i < cmd->data.blips.count; ++i) {
        const MapDot *p = cmd->data.blips.point+i;
        int x = p->x, y = VIEW_H*256-p->y;
        Box b = {edge(x),edge(y-960),edge(x+960),edge(y)};
        paint_dot(c,b,p->rgba);
    }
}

static void shape(Canvas *c, const DrawCommand *cmd)
{
    const Rect *r = &cmd->data.shape.rect;
    int x = coord(r->x), y = VIEW_H*256 - coord(r->y);
    int w = coord(r->w), h = coord(r->h);
    uint32_t rgba = cmd->data.shape.rgba;
    if (cmd->kind == DRAW_LINE) {
        int width = fixed(cmd->data.shape.width);
        if (width <= 0 || (!w && !h)) return;
        if (w && h) {
            double radius = cmd->data.shape.width/(2*sqrt(r->w*r->w + r->h*r->h));
            double a = -r->h*radius, b = r->w*radius;
            Point points[] = {{r->x+a,r->y+b},{r->x-a,r->y-b},
                              {r->x+r->w-a,r->y+r->h-b},{r->x+r->w+a,r->y+r->h+b}};
            quad(c, points, rgba);
            return;
        }
        if (w < 0) { x += w; w = -w; }
        if (h < 0) { y -= h; h = -h; }
        if (!w) { x -= width/2; w = width; }
        if (!h) { y += width/2; h = width; }
    }
    Box b = {edge(x), edge(y-h), edge(x+w), edge(y)};
    if (cmd->kind == DRAW_CLIP) {
        c->clip = intersect(full, b);
        return;
    }
    if (w && b.r == b.l) ++b.r;
    if (h && b.b == b.t) ++b.b;
    fill(c, b, ink(rgba), rgba & 255);
}

static const uint32_t *find_pose(int image, int pose, int scale, int x, int y, int w, int h)
{
    if (image == FONT && scale == 614) scale = 640; /* Same 1:1 mask. */
    int tag = scale == 768 ? 0 : scale == 506 ? 1 : scale == 640 ? 2 :
              scale == 512 ? 3 : scale == 614 ? 5 : -1;
    if (tag < 0 || ((x|y|w|h) & 255)) return NULL;
    if (image == FONT) y &= 15*256;
    unsigned key = (image << 28) | (tag << 24) | (pose << 16) | y | (x >> 8);
    unsigned slot = hash(key);
    while (poses[slot]) {
        const uint32_t *p = poses[slot];
        if (p[0] == key) return (int)(p[1] & 65535) == (h | (w >> 8)) ? p+1 : NULL;
        slot = (slot+1) & (SLOTS-1);
    }
    return NULL;
}

static void blit(Canvas *c, const uint32_t *p, int x, int y, int tint)
{
    int w = (*p >> 16) & 255, h = *p >> 24;
    ++p;
    Box b = intersect(c->clip, (Box){x, y, x+w, y+h});
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    bool inside = b.l == x && b.r == x+w;
    if (*p & 0x80000000u) {
        const uint32_t *end = p+1+(*p & 0x7fffffff);
        ++p;
        if (inside && y == b.t && y+h == b.b && c->stride == RASTER_W) {
            Pixel *out = c->base + y*RASTER_W + x;
            if (tint < 0) {
                for (; p < end; ++p) out[*p >> 8] = (Pixel)*p;
            } else {
                for (; p < end; ++p) out[*p >> 8] = tint;
            }
        } else {
            for (; p < end; ++p) {
                unsigned offset = *p >> 8;
                int row = y + (int)(offset / RASTER_W), col = x + (int)(offset % RASTER_W);
                if (row >= b.t && row < b.b && col >= b.l && col < b.r)
                    c->base[row*c->stride+col] = tint < 0 ? (Pixel)*p : tint;
            }
        }
        return;
    }
    for (int j = y; j < b.t; ++j) p += 1 + (*p & 0xffffff);
    if (inside) {
        /* Walk directly in destination order. The input was checked on
           load, so each skip or literal advances by exactly its length. */
        for (int j = b.t; j < b.b; ++j) {
            Pixel *out = c->base + j*c->stride+x;
            const uint32_t *next = p + 1 + (*p & 0xffffff);
            ++p;
            while (p < next) {
                unsigned token = *p++, n = token & 0xffffff;
                if (token >> 24 == 2) {
                    const Pixel *src = (const Pixel *)p;
                    if (tint < 0) {
                        for (unsigned i = 0; i < n; ++i) out[i] = src[i];
                    } else {
                        for (unsigned i = 0; i < n; ++i) out[i] = tint;
                    }
                    p += (n+3)>>2;
                }
                out += n;
            }
        }
        return;
    }
    for (int j = b.t; j < b.b; ++j) {
        const uint32_t *next = p + 1 + (*p & 0xffffff);
        ++p;
        Pixel *line = c->base + j*c->stride;
        int col = x;
        while (p < next) {
            unsigned token = *p++;
            int n = token & 0xffffff;
            if (token >> 24 == 2) {
                const Pixel *src = (const Pixel *)p;
                int begin = max_i(col,b.l);
                int end = min_i(col+n,b.r);
                if (tint >= 0) {
                    for (int i = begin; i < end; ++i) line[i] = tint;
                } else {
                    for (int i = begin; i < end; ++i) line[i] = src[i-col];
                }
                p += (n+3)/4;
            }
            col += n;
        }
    }
}

/* Resolve each glyph once per size. Font masks share their first
   frame's 2.5,3.5 pivot, even for the wider letters. */
static const uint32_t *letters[3][GLYPHS];
static const Pixel colours[] = {255, 158, 137, 234, 97, 118, 21};

static bool build_font(void)
{
    if (sprite_count(DB_FONT_PNG) != GLYPHS) return false;
    for (int i = 0; i < GLYPHS; ++i) {
        Sprite s = sprite_make(DB_FONT_PNG,i,0,0,1);
        if (s.px != 2.5f || s.py != 3.5f || s.src.h != 7) return false;
        for (int j = 0; j < 3; ++j) {
            letters[j][i] = find_pose(FONT,0,512+j*128,coord(s.src.x),
                                      coord(s.src.y),coord(s.src.w),7*256);
            if (!letters[j][i]) return false;
        }
    }
    return true;
}

static void text_run(Canvas *c, const TextRun *run)
{
    int scale = run->scale, font = run->font;
    if (scale < 512 || scale > 768 || font >= WCCOLOR_NUM_COLORS ||
        run->length > sizeof run->glyphs) return;
    const uint32_t *const *poses = letters[(scale-512)>>7];
    int x = fixed(run->x)-5*scale/2;
    int y = edge(VIEW_H*256-fixed(run->y)-7*scale/2);
    int tint = fade[15*256+colours[6-font]];
    int space = (*poses[3]&255)+1; /* Spaces advance by the width of zero. */
    if (run->center) {
        int width = 0, start = -1, end = 0;
        for (int i = 0; i < run->length; ++i) {
            int g = run->glyphs[i];
            if (g >= GLYPHS) width += space;
            else {
                if (start < 0) start = width;
                end = width + (*poses[g]&255);
                width = end+1;
            }
        }
        x = (VIEW_W*256-(start+end)*scale)/2;
    }
    for (int i = 0; i < run->length; ++i) {
        int g = run->glyphs[i];
        if (g >= GLYPHS) x += space*scale;
        else {
            const uint32_t *p = poses[g];
            blit(c,p,edge(x),y,tint);
            x += ((*p&255)+1)*scale;
        }
    }
}

/* The logo and actor slices are at most eight source
   pixels per axis. For these, multiply by ceil(2^20 / (2*extent)).
   The error is below 15*2048/2^20, less than the minimum gap 1/16
   between any two distinct quotients, so truncation stays exact. */
static int sample(int i, int size, int extent)
{
    static const unsigned reciprocal[] = {
        0,524288,262144,174763,131072,104858,87382,74899,65536
    };
    if (extent <= 8 && size <= 8*256)
        return ((2*i+1)*size*reciprocal[extent])>>20;
    return (2*i+1)*size/(2*extent);
}

/* Uncached crops retain the source's fractional slice boundaries.
   Sample pixel centres, advancing by a rational step to avoid drift. */
static void scaled(Canvas *c, const Sheet *sheet, Box dst, int sx, int sy,
                   int w, int h, bool flipx, bool flipy, const Pixel *dim)
{
    Box b = intersect(dst, c->clip);
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    int dw = dst.r-dst.l, dh = dst.b-dst.t;
    if (w == 15*256 && h == 256 && !((sx|sy)&255) && dw <= 33) {
        const Pixel *src = sheet->data + (sy>>8)*sheet->width + (sx>>8);
        for (int y = b.t; y < b.b; ++y) {
            Pixel *line = c->base + y*c->stride;
            int i = flipx ? dst.r-1-b.l : b.l-dst.l;
            for (int x = b.l; x < b.r; ++x, i += flipx ? -1 : 1) {
                Pixel p = src[laser_x[dw][i]];
                if (p != CLEAR) line[x] = dim[p];
            }
        }
        return;
    }
    int cols[RASTER_W];
    for (int x = b.l; x < b.r; ++x) {
        int i = flipx ? dst.r-1-x : x-dst.l;
        cols[x] = (sx + sample(i,w,dw)) >> 8;
    }
    for (int y = b.t; y < b.b; ++y) {
        int i = flipy ? y-dst.t : dst.b-1-y;
        int row = (sy + sample(i,h,dh)) >> 8;
        const Pixel *src = sheet->data + row*sheet->width;
        Pixel *line = c->base + y*c->stride;
        for (int x = b.l; x < b.r; ++x) {
            Pixel p = src[cols[x]];
            if (p != CLEAR) line[x] = dim[p];
        }
    }
}

/* Project the centre once. Every pen stroke then copies the very same
   pixels as the finished 1:1 pose, including its single-pixel edges. */
static void signature(Canvas *c, const DrawCommand *cmd)
{
    const Sheet *sheet = sheets + SIGNATURE;
    int left = edge(fixed(cmd->data.signature.x)) - 77;
    int bottom = edge(VIEW_H*256 - fixed(cmd->data.signature.y)) + 16;
    int frame = cmd->data.signature.frame * 32;
    if (sheet->width < 154 || frame < 0 || frame+32 > sheet->height) return;
    for (int i = 0; i < cmd->data.signature.count; ++i) {
        const Stroke *p = cmd->data.signature.path+i;
        int x = left+p->u, y = bottom-p->v;
        Box b = intersect(c->clip, (Box){x, y-p->h, x+p->w, y});
        if (b.l >= b.r || b.t >= b.b) continue;
        mark(c,b);
        for (int j = b.t; j < b.b; ++j) {
            const Pixel *src = sheet->data + (frame+bottom-1-j)*sheet->width;
            Pixel *dst = c->base + j*c->stride;
            for (int k = b.l; k < b.r; ++k) {
                Pixel ink = src[k-left];
                if (ink != CLEAR) dst[k] = ink;
            }
        }
    }
}

/* The logo's 210 pieces share just 35 X and six Y positions. Clip and
   sample each axis once, then paint in descending row and column order
   so that the final overlapping pose matches the individual sprites. */
typedef struct { int first, stop, src[8]; } SliceSpan;

static bool slice_span(SliceSpan *span, int pos, int size, int source, int scale,
                       bool reverse, int lo, int hi, int limit)
{
    int start = edge(pos), end = edge(pos + size*scale);
    if (start == end && size >= 256) ++end;
    span->first = max_i(start,lo);
    span->stop = min_i(end,hi);
    if (span->first >= span->stop || end-start > 8 || source < 0 ||
        size <= 0 || source+size > limit*256) return false;
    for (int i = span->first; i < span->stop; ++i) {
        int j = reverse ? end-1-i : i-start;
        span->src[i-span->first] = (source+sample(j,size,end-start)) >> 8;
    }
    return true;
}

static void slices(Canvas *c, const SliceBatch *s)
{
    const SliceAxis *a = s->axes;
    /* Enemy entries and explosions are often entirely offscreen.
       For |time| <= 48, width <= 15 and drift <= 5 * 16, every
       centre lies within 45 + 7.5 * 48 + 80 of the origin. Another
       27 units cover both pivots, rounding and the last visible pixel. */
    int tick = (int)s->time;
    if (!s->logo && tick >= -48 && tick <= 1) {
        int x = (int)s->x;
        if (x < 0) x += WORLD_W;
        if (x >= WORLD_W) x -= WORLD_W;
        if (x > VIEW_W+512 && x < WORLD_W-512) return;
    }
    int cols = s->logo ? 35 : 5, rows = s->logo ? 6 : 4;
    int scale = s->logo ? 2 : 3;
    const Sheet *sheet = sheets + (s->logo ? LOGO : SPRITES);
    /* Axis zero's velocity is the half-width or half-height pivot.
       A reversed pivot rounds to binary32 before Q8 conversion. */
    int w = coord(a[0].size);
    int left = s->reverse ? (fixed(a[0].size-a[0].speed)-w)*scale
                          : -coord(a[0].speed)*scale;
    int py = coord(a[cols].speed);
    SliceSpan columns[35], row;
    int count = 0;
    /* The 164-wide title has one integral origin and 35 columns.
       Compute its X in thirty-fifths. Wrapped negative columns cannot
       re-enter the view, and no right-hand column reaches WORLD_W.
       At visible X (< 1024), half a binary32 ulp is below 1/(35*256).
       Thus truncating the exact rational to Q8 gives the same edges. */
    bool title = s->logo && s->x == VIEW_W/2 && tick >= -44 && tick <= 1 &&
                 a[0].speed == 82 && !s->outward;
    for (int i = cols-1; i >= 0; --i) {
        int pos;
        if (title) {
            int n = (VIEW_W/2 + 82*tick)*35 + (2-tick)*164*i;
            if ((unsigned)n >= 1024*35) continue;
            /* 35*29960 = 2^20 + 24. For n < 35840 the error is
               below 1/35. Use the same reciprocal on the remainder. */
            int q = n*29960 >> 20;
            pos = q*256 + (((n-35*q)*29960) >> 12);
        } else {
            double x = s->x + a[i].offset + a[i].speed*s->time;
            pos = fixed(wrap_x(s->outward ? x+s->dx : x));
        }
        int source = coord(a[s->reverse ? cols-1-i : i].start);
        if (slice_span(columns+count,pos+left,w,source,scale,s->reverse,
                       c->clip.l,c->clip.r,sheet->width)) ++count;
    }
    if (!count) return;
    for (int j = rows-1; j >= 0; --j) {
        const SliceAxis *v = a+cols+j;
        double y = s->y + v->offset + v->speed*s->time;
        int pos = VIEW_H*256 - fixed(s->outward ? y+s->dy : y);
        int h = coord(v->size);
        if (!slice_span(&row,pos-(h-py)*scale,h,coord(v->start),scale,true,
                        c->clip.t,c->clip.b,sheet->height)) continue;
        for (int i = 0; i < count; ++i) {
            const SliceSpan *col = columns+i;
            mark(c,(Box){col->first,row.first,col->stop,row.stop});
            for (int y = row.first; y < row.stop; ++y) {
                const Pixel *src = sheet->data + row.src[y-row.first]*sheet->width;
                Pixel *line = c->base + y*c->stride;
                for (int x = col->first; x < col->stop; ++x) {
                    Pixel p = src[col->src[x-col->first]];
                    if (p != CLEAR) line[x] = p;
                }
            }
        }
    }
}

/* Same sampling and Q8 edge rounding as four individual sprites. */
static void laser(Canvas *c, const DrawCommand *cmd)
{
    unsigned color = cmd->data.laser.color;
    if (color >= WCCOLOR_NUM_COLORS) return;
    int level = min_i(15, (fixed(cmd->data.laser.alpha)*15+128)>>8);
    if (level <= 0) return;
    const Pixel *dim = fade + level*256;
    int y = VIEW_H*256-fixed(cmd->data.laser.y);
    int top = edge(y-3*256), bottom = edge(y);
    for (int i = 0; i < 4; ++i) {
        int x = fixed(cmd->data.laser.x[i]);
        int span = fixed(cmd->data.laser.sx[i])*(i < 2 ? 15 : 1);
        Box b = {edge(x+min_i(span,0)),top,edge(x+max_i(span,0)),bottom};
        if (i < 2) {
            scaled(c,sheets+SPRITES,b,beams[color].x,beams[color].y,
                   15*256,256,span<0,false,dim);
        } else {
            Pixel tip = beams[i == 3 ? WCCOLOR_WHITE : color].tip;
            if (tip != CLEAR) fill(c,b,dim[tip],255);
        }
    }
}

/* Rotated particles and unanticipated poses. Sine in Q12 with one-degree
   resolution. The ordinary bomber quarter turns use pre-rotated runs. */
static int sine(int a)
{
    static const int16_t values[] = {
        0,71,143,214,286,357,428,499,570,641,711,782,852,
        921,991,1060,1129,1198,1266,1334,1401,1468,1534,1600,1666,1731,
        1796,1860,1923,1986,2048,2110,2171,2231,2290,2349,2408,2465,2522,
        2578,2633,2687,2741,2793,2845,2896,2946,2996,3044,3091,3138,3183,
        3228,3271,3314,3355,3396,3435,3474,3511,3547,3582,3617,3650,3681,
        3712,3742,3770,3798,3824,3849,3873,3896,3917,3937,3956,3974,3991,
        4006,4021,4034,4046,4056,4065,4074,4080,4086,4090,4094,4095,4096,
    };
    int sign = a >= 180 ? -1 : 1;
    if (a >= 180) a -= 180;
    if (a > 90) a = 180-a;
    return sign*values[a];
}

/* Compile the 9 x 6 ground shards once, at quarter-pixel phases.
   One 25-bit mask holds the complete footprint. A half-turn preserves
   the rectangle. No trigonometry during bursts. */
static uint32_t shards[180][4][4];

static void build_shards(void)
{
    for (int a = 0; a < 180; ++a) {
        int co = sine(a+90), si = sine(a);
        for (int fy = 0; fy < 4; ++fy) {
            for (int fx = 0; fx < 4; ++fx) {
                uint32_t mask = 0;
                for (int j = 0; j < 5; ++j) {
                    for (int i = 0; i < 5; ++i) {
                        /* Pixel centres relative to the pivot, in eighths
                           of a screen pixel. Half extents are 15 and 10. */
                        int dx = 8*i-13-2*fx, dy = 8*j-13-2*fy;
                        int u = co*dx - si*dy, v = -si*dx - co*dy;
                        if ((unsigned)(u+15*4096) < 30*4096 &&
                            (unsigned)(v+10*4096) < 20*4096)
                            mask |= 1u << (5*j+i);
                    }
                }
                shards[a][fy][fx] = mask;
            }
        }
    }
}

static inline int direction(float rotation)
{
    int angle = (fixed(rotation)+128)>>8;
    if ((unsigned)angle >= 1440) angle %= 180;
    if (angle < 0) angle += 180;
    if (angle >= 720) angle -= 720;
    if (angle >= 360) angle -= 360;
    if (angle >= 180) angle -= 180;
    return angle;
}

static inline void stamp(Pixel *out, uint32_t mask, Pixel color)
{
    /* Corners are always empty, the centre is always set. One shift
       tests two neighbours in the ARM sign and carry flags. */
#if defined(__arm__)
#define PAIR(shift, a, b) "movs ip, %1, lsl #" #shift "\n" \
                          "strmib %2, [%0, #" #a "]\n" \
                          "strcsb %2, [%0, #" #b "]\n"
    __asm__ volatile (
        PAIR(30,1,2)
        "tst %1, #8\n"
        "strneb %2, [%0, #3]\n"
        PAIR(26,320,321)
        PAIR(24,322,323)
        PAIR(22,324,640)
        "tst %1, #2048\n"
        "strneb %2, [%0, #641]\n"
        "strb %2, [%0, #642]\n"
        PAIR(18,643,644)
        PAIR(16,960,961)
        PAIR(14,962,963)
        "tst %1, #524288\n"
        "strneb %2, [%0, #964]\n"
        PAIR(10,1281,1282)
        "tst %1, #8388608\n"
        "strneb %2, [%0, #1283]"
        : : "r"(out), "r"(mask), "r"(color) : "ip","memory","cc");
#undef PAIR
#else
    for (int j = 0; j < 5; ++j) {
        Pixel *line = out + j*RASTER_W;
        if (mask & (1u << (5*j))) line[0] = color;
        if (mask & (2u << (5*j))) line[1] = color;
        if (mask & (4u << (5*j))) line[2] = color;
        if (mask & (8u << (5*j))) line[3] = color;
        if (mask & (16u << (5*j))) line[4] = color;
    }
#endif
}

/* Only edge fragments and padded surfaces need per-pixel clipping. */
static void partial_shard(Canvas *c, int left, int top, uint32_t mask, Pixel color)
{
    Box b = intersect(c->clip,(Box){left,top,left+5,top+5});
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    for (int j = b.t; j < b.b; ++j) {
        Pixel *line = c->base + j*c->stride;
        uint32_t row = mask >> (5*(j-top) + b.l-left);
        for (int i = b.l; i < b.r; ++i, row >>= 1)
            if (row&1) line[i] = color;
    }
}

static inline void shard(Canvas *c, int x, int y, float rotation, Pixel color)
{
    x *= 5;
    y = (VIEW_H*256-y)*5;
    if (x < -3*3072 || y < -3*3072 ||
        x > (RASTER_W+3)*3072 || y > (RASTER_H+3)*3072) return;
    /* Add a four-pixel bias to keep both divisions unsigned and exact. */
    int u = (((x+4*3072)>>8)*43691u)>>17;
    int v = (((y+4*3072)>>8)*43691u)>>17;
    int left = (u>>2)-6, top = (v>>2)-6;
    uint32_t mask = shards[direction(rotation)][v&3][u&3];
    if (c->stride == RASTER_W && left >= c->clip.l && top >= c->clip.t &&
        left+5 <= c->clip.r && top+5 <= c->clip.b) {
        mark(c,(Box){left,top,left+5,top+5});
        stamp(c->base + top*RASTER_W + left,mask,color);
    } else partial_shard(c,left,top,mask,color);
}

static void particles(Canvas *c, const ParticleBatch *batch)
{
    const Sheet *sheet = sheets + SPRITES;
    int level = min_i(15,(fixed(batch->alpha)*15+128)>>8);
    if (level <= 0 || (unsigned)batch->u >= (unsigned)sheet->width ||
        (unsigned)batch->v >= (unsigned)sheet->height) return;
    Pixel p = sheet->data[batch->v*sheet->width + batch->u];
    if (p == CLEAR) return;
    Pixel color = fade[level*256 + p];
    if (batch->shards) {
        /* A planet's 256 pieces make a full clear cheaper next time. */
        if (c->damage) {
            c->damage->base = NULL;
            c->damage = NULL;
        }
        if (c->stride == RASTER_W && !c->clip.l && !c->clip.t &&
            c->clip.r == RASTER_W && c->clip.b == RASTER_H) {
            /* Ground X is wrapped to [0,768]. Subtract the two-pixel
               pivot after projection. Unsigned bounds catch both sides. */
            for (int i = 0; i < 4; ++i) {
                const Particle *a = &batch->point[i];
                int y = (VIEW_H*256-a->y)*5;
                if ((unsigned)(y+3*3072) > (RASTER_H+6)*3072) continue;
                int u = ((a->x*5>>8)*43691u)>>17;
                int v = (((y+4*3072)>>8)*43691u)>>17;
                int left = (u>>2)-2, top = (v>>2)-6;
                uint32_t mask = shards[direction(a->angle)][v&3][u&3];
                if ((unsigned)left <= RASTER_W-5 && (unsigned)top <= RASTER_H-5)
                    stamp(c->base + top*RASTER_W + left,mask,color);
                else partial_shard(c,left,top,mask,color);
            }
        } else {
            for (int i = 0; i < 4; ++i) {
                const Particle *a = &batch->point[i];
                shard(c,a->x,a->y,a->angle,color);
            }
        }
    } else {
        for (int i = 0; i < 4; ++i) {
            int x = batch->point[i].x, y = VIEW_H*256 - batch->point[i].y;
            Box b = {edge(x-1024),edge(y-1024),edge(x+1024),edge(y+1024)};
            b = intersect(c->clip,b);
            if (b.l >= b.r || b.t >= b.b) continue;
            mark(c,b);
            /* Each projected side covers 3 or 4 pixels before clipping. */
            int w = b.r-b.l;
            for (int j = b.t; j < b.b; ++j) {
                Pixel *row = c->base + j*c->stride + b.l;
                row[0] = color;
                if (w >= 2) row[1] = color;
                if (w >= 3) row[2] = color;
                if (w == 4) row[3] = color;
            }
        }
    }
}

static void rotated(Canvas *c, const Sheet *sheet, const Sprite *s, const Pixel *dim,
                    int u0, int v0, int w, int h, int sx, int sy, int angle)
{
    int co = sine((angle+90)%360), si = sine(angle);
    double cs = co/4096., sn = si/4096.;
    double dx = sx*(5./3072), dy = sy*(5./3072);
    double cx = s->x*(5./12), cy = RASTER_H - s->y*(5./12);
    double x = (w/512.-s->px)*dx, y = (h/512.-s->py)*dy;
    double ox = cx + cs*x-sn*y, oy = cy - sn*x-cs*y;
    double rx = (fabs(cs*w*dx)+fabs(sn*h*dy))/512.;
    double ry = (fabs(sn*w*dx)+fabs(cs*h*dy))/512.;
    Box b = intersect(c->clip, (Box){(int)(ox-rx), (int)(oy-ry), (int)(ox+rx+1), (int)(oy+ry+1)});
    if (b.l >= b.r || b.t >= b.b) return;
    mark(c,b);
    int du = (int)(65536*cs/dx), dv = (int)(-65536*sn/dy);
    double first = b.l + 0.5 - cx;
    for (int j = b.t; j < b.b; ++j) {
        double up = cy - (j+0.5);
        int u = (int)(65536*(s->px + (cs*first+sn*up)/dx));
        int v = (int)(65536*(s->py + (cs*up-sn*first)/dy));
        Pixel *row = c->base + j*c->stride;
        for (int i = b.l; i < b.r; ++i, u += du, v += dv) {
            if ((unsigned)u >= (unsigned)w*256 || (unsigned)v >= (unsigned)h*256) continue;
            int srcx = (u0 + (u>>8))>>8, srcy = (v0 + (v>>8))>>8;
            Pixel p = sheet->data[srcy*sheet->width + srcx];
            if (p != CLEAR) row[i] = dim[p];
        }
    }
}

static void sprite(Canvas *c, const Sprite *s)
{
    int image;
    switch (s->image) {
    case DB_SPRITES_PNG: image = SPRITES; break;
    case DB_FONT_PNG: image = FONT; break;
    case DB_LOGO_PNG: image = LOGO; break;
    case DB_WESSELS_PNG: image = SIGNATURE; break;
    default: return;
    }
    const Sheet *sheet = sheets + image;
    int u = coord(s->src.x), v = coord(s->src.y), w = coord(s->src.w), h = coord(s->src.h);
    if (u < 0 || v < 0 || w <= 0 || h <= 0 ||
        u+w > sheet->width*256 || v+h > sheet->height*256) return;
    int sx = fixed(s->sx), sy = fixed(s->sy);
    int level = min_i(15, (fixed(s->alpha)*15+128)>>8);
    if (!sx || !sy || level <= 0) return;
    const Pixel *dim = fade + level*256;
    if (s->id == DB_COLORS && w == 256 && h == 256 && sx == 9*256 && sy == 6*256 &&
        fixed(s->px) == 128 && fixed(s->py) == 128) {
        Pixel p = sheet->data[(v>>8)*sheet->width + (u>>8)];
        if (p != CLEAR) shard(c,fixed(s->x),fixed(s->y),s->rotation,dim[p]);
        return;
    }
    int angle = fixed(s->rotation);
    if (angle) {
        angle = ((angle+128)>>8) % 360;
        if (angle < 0) angle += 360;
    }
    int x = fixed(s->x), y = VIEW_H*256 - fixed(s->y);
    int px = fixed(s->px), py = fixed(s->py);
    int ax = sx < 0 ? -sx : sx, ay = sy < 0 ? -sy : sy;
    int left = ((sx < 0 ? w : 0)-px)*sx/256;
    int top = ((sy < 0 ? 0 : h)-py)*sy/256;
    if (ax == ay && (level == 15 || image == FONT) &&
        (!angle || angle == 90 || angle == 180 || angle == 270)) {
        int pose = (angle ? angle/90*4 : 0) + (sx < 0) + 2*(sy < 0);
        if (angle == 180) pose = (pose & 3) ^ 3;
        const uint32_t *run = find_pose(image, pose, ax, u, v, w, h);
        if (run) {
            int span = w*ax/256;
            for (int a = 0; a < angle; a += 90) {
                int old = left;
                left = -top;
                top = old + span;
                span = a == 90 ? w*ax/256 : h*ay/256;
            }
            int dx = edge(x+left), dy = edge(y-top);
            if (!angle && (s->id == DB_THRUST || s->id == DB_IDLE) && px > w) {
                /* The exhaust's right edge meets the hull exactly, even
                   at a phase where rounding both widths would leave a gap. */
                int half = (px-w)*ax/256;
                dx = edge(x-half) + (sx < 0 ? edge(2*half) : -(int)((*run>>16)&255));
            }
            int tint = -1;
            if (image == FONT) {
                if ((v>>12) >= 7) return;
                tint = dim[colours[v>>12]];
            }
            blit(c,run,dx,dy,tint);
            return;
        }
    }
    if (angle) {
        rotated(c,sheet,s,dim,u,v,w,h,sx,sy,angle);
        return;
    }
    Box b = {edge(x+left),edge(y-top),edge(x+left+w*ax/256),edge(y-top+h*ay/256)};
    if (b.l == b.r && w >= 256) ++b.r;
    if (b.t == b.b && h >= 256) ++b.b;
    if (w == 256 && h == 256 && !((u|v)&255)) {
        Pixel p = sheet->data[(v>>8)*sheet->width + (u>>8)];
        if (p != CLEAR) fill(c, b, dim[p], 255);
    } else {
        scaled(c,sheet,b,u,v,w,h,sx<0,sy<0,dim);
    }
}

static void clear(Pixel *pixels, int stride)
{
#if defined(__arm__)
    /* SDK memset uses byte stores. On the uncached ARM250 a block store
       keeps the memory bus sequential. No unaligned or partial words. */
    if (stride == RASTER_W && !((uintptr_t)pixels & 3)) {
        Pixel *end = pixels + RASTER_W*RASTER_H;
        __asm__ volatile (
            "mov r2, #0\n"
            "mov r3, #0\n"
            "mov r4, #0\n"
            "mov r5, #0\n"
            "mov r6, #0\n"
            "mov r7, #0\n"
            "mov r8, #0\n"
            "mov r9, #0\n"
            "1: stmia %0!, {r2-r9}\n"
            "stmia %0!, {r2-r9}\n"
            "cmp %0, %1\n"
            "bne 1b"
            : "+&r"(pixels) : "r"(end)
            : "r2","r3","r4","r5","r6","r7","r8","r9","cc","memory");
        return;
    }
#endif
    for (int y = 0; y < RASTER_H; ++y) memset(pixels + y*stride, 0, RASTER_W);
}

static void retire(Damage *bank)
{
#if defined(__arm__)
    if (bank->stride == 320 && !((uintptr_t)bank->base & 3)) {
        /* Four sequential word writes per tile row, and no address
           multiplication or alignment tests inside the scan. */
        uint32_t *masks = bank->rows;
        Pixel *base = bank->base;
        __asm__ volatile (
            "mov r0, #50\n"
            "mov r2, #0\n"
            "mov r3, #0\n"
            "mov r4, #0\n"
            "mov r5, #0\n"
            "1: ldr r1, [%0], #4\n"
            "str r2, [%0, #-4]\n"
            "cmp r1, #0\n"
            "beq 4f\n"
            "mov r6, %1\n"
            "2: movs r1, r1, lsr #1\n"
            "bcc 3f\n"
            "stmia r6, {r2-r5}\n"
            "add r7, r6, #320\n"
            "stmia r7, {r2-r5}\n"
            "add r7, r7, #320\n"
            "stmia r7, {r2-r5}\n"
            "add r7, r7, #320\n"
            "stmia r7, {r2-r5}\n"
            "3: add r6, r6, #16\n"
            "bne 2b\n"
            "4: add %1, %1, #1280\n"
            "subs r0, r0, #1\n"
            "bne 1b"
            : "+&r"(masks), "+&r"(base) :
            : "r0","r1","r2","r3","r4","r5","r6","r7","cc","memory");
        return;
    }
#endif
    for (int i = 0; i < RASTER_H/4; ++i) {
        uint32_t mask = bank->rows[i];
        if (!mask) continue;
        bank->rows[i] = 0;
        Pixel *tile = bank->base + 4*i*bank->stride;
        for (; mask; mask >>= 1, tile += 16) {
            if (!(mask & 1)) continue;
            for (int y = 0; y < 4; ++y) {
                Pixel *line = tile + y*bank->stride;
                memset(line, 0, 16);
            }
        }
    }
}

static void render(const DrawList *list, Pixel *pixels, int stride, Damage *bank)
{
    if (!ready || !list || !pixels || stride < RASTER_W || stride > 65535 ||
        list->overflow || list->count < 0 || list->count > DRAW_CAPACITY) {
        if (bank) bank->base = NULL;
        return;
    }
    /* Clearing dense scenes linearly is cheaper than tracking hundreds
       of mostly overlapping marks. A skipped display never touches a bank. */
    if (bank && list->count > 240) {
        bank->base = NULL;
        bank = NULL;
    }
    if (bank && bank->base == pixels && bank->stride == stride) retire(bank);
    else {
        clear(pixels, stride);
        if (bank) {
            bank->base = pixels;
            bank->stride = stride;
            memset(bank->rows, 0, sizeof bank->rows);
        }
    }
    Canvas c = {pixels, stride, full, bank};
    /* Link indices backwards to keep the original order on each layer. */
    int first[LAYER_COUNT] = {-1,-1,-1,-1}, next[DRAW_CAPACITY];
    for (int i=list->count-1; i>=0; --i) {
        unsigned layer = list->commands[i].layer;
        if (layer >= LAYER_COUNT) continue;
        next[i] = first[layer];
        first[layer] = i;
    }
    for (DrawLayer layer = LAYER_BACKGROUND; layer < LAYER_COUNT; ++layer) {
        c.clip = full;
        for (int i = first[layer]; i >= 0; i = next[i]) {
            const DrawCommand *cmd = &list->commands[i];
            switch (cmd->kind) {
            case DRAW_SPRITE: sprite(&c, &cmd->data.sprite); break;
            case DRAW_SIGNATURE: signature(&c,cmd); break;
            case DRAW_TEXT: text_run(&c,&cmd->data.text); break;
            case DRAW_SLICES: slices(&c,&cmd->data.slices); break;
            case DRAW_PARTICLES: particles(&c,&cmd->data.particles); break;
            case DRAW_LASER: laser(&c,cmd); break;
            case DRAW_GROUND: ground(&c, cmd); break;
            case DRAW_BLIPS: blips(&c,cmd); break;
            case DRAW_DOT: dot(&c,cmd); break;
            case DRAW_QUAD: quad(&c, cmd->data.quad.points, cmd->data.quad.rgba); break;
            case DRAW_UNCLIP: c.clip = full; break;
            default: shape(&c,cmd); break;
            }
        }
    }
}

void raster_draw(const DrawList *list, Pixel *pixels, int stride)
{
    for (int i = 0; i < 2; ++i)
        if (banks[i].base == pixels) banks[i].base = NULL;
    render(list,pixels,stride,NULL);
}

void raster_update(const DrawList *list, Pixel *pixels, int stride, unsigned bank)
{
    if (bank > 1) {
        raster_draw(list,pixels,stride);
        return;
    }
    if (banks[bank^1].base == pixels) banks[bank^1].base = NULL;
    render(list,pixels,stride,banks+bank);
}
