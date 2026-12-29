#include "raster.h"
#include "terrain.h"
#include "game/effects.h"
#include "game/sprites.h"
#include <stdlib.h>
#include <string.h>
#include <stddef.h>

typedef unsigned char Pixel;
typedef struct { int width, height; const Pixel *pixels; } Sheet;
typedef struct { int left, top, right, bottom; } Box;
typedef struct {
    Pixel *base;
    int stride, width, height;
    Box clip;
    Damage *damage;
} Canvas;

enum { CLEAR = 255, TRANSPARENT = 254, SHEETS = 4, RECORD = 12 };
static struct {
    Sheet sheets[SHEETS];
    const Pixel *data, *rgb, *fade, *directory;
    int count;
} art;

/* The resource is big endian. On the Mac these fixed-size copies compile
   to word and longword loads, even if the allocator did not align a handle. */
static inline unsigned word(const Pixel *p)
{
#ifdef __m68k__
    uint16_t value;
    memcpy(&value,p,sizeof value);
    return value;
#else
    return p[0]*256u+p[1];
#endif
}

static inline uint32_t token(const Pixel *p)
{
#ifdef __m68k__
    uint32_t value;
    memcpy(&value,p,sizeof value);
    return value;
#else
    return ((uint32_t)word(p)<<16) | word(p+2);
#endif
}

/* Crops and clipped blits sample the original sheets or shape streams,
   applying the device palette after checking for transparency. */
static const Terrain *terrain;
/* Group the projected columns at load time. Each frame marks at most
   21 terrain blocks and 11 scanner blocks, even while scrolling. */
typedef struct { uint8_t top, bottom; } Extent;
static uint16_t ridge_row[RIDGE_HEIGHT];
static Extent ridge_bounds[2];
static int solid_columns;
static Extent extents[sizeof(Terrain) / sizeof(RidgeColumn) / TILE_W];
static const Pixel *recent[256];
static struct {
    Pixel ink[256], fade[16*256], dim[16*256];
    const Pixel *shapes;
    unsigned long start, size;
} native;

int raster_terrain(const void *data, unsigned long size)
{
    terrain = NULL;
    if (!data || size != sizeof(Terrain)) return 0;
    const Pixel *p = data;
    for (unsigned y=0;y<RIDGE_HEIGHT;++y) ridge_row[y]=y*RIDGE_WIDTH;
    solid_columns = 1;
    ridge_bounds[0] = ridge_bounds[1] = (Extent){RIDGE_HEIGHT,0};
    for (unsigned i=0;i<sizeof extents/sizeof *extents;++i) {
        unsigned top = RIDGE_HEIGHT, bottom = 0;
        for (int col=0;col<TILE_W;++col) {
            unsigned j = (i*TILE_W + col)*2;
            unsigned mask = p[j+1];
            if (!mask || mask>15 || (mask & (mask+1))) solid_columns = 0;
            if (!mask) continue;
            unsigned end = p[j]+32-__builtin_clz(mask);
            if (end > RIDGE_HEIGHT) return 0;
            top = imin(top,p[j]);
            bottom = imax(bottom,end);
        }
        extents[i] = (Extent){top,bottom};
        Extent *b = &ridge_bounds[i*TILE_W*sizeof(RidgeColumn) >= offsetof(Terrain,scanner)];
        b->top = imin(b->top,top);
        b->bottom = imax(b->bottom,bottom);
    }
    terrain = data;
    return 1;
}

unsigned long raster_work_size(void) { return native.size; }

/* In the mapped workspace each common pose gets three lists of stores.
   Each entry is a signed destination offset followed by its native pixels.
   A negative offset ends the list. Keep the resource and work size intact,
   using the ordinary row decoder for unusually large or dense shapes. */
enum { UNPACKED = -2 };
static inline void put_offset(Pixel *p, int16_t offset)
{
    memcpy(p,&offset,2);
}

static inline int offset_at(const Pixel *p)
{
    int16_t offset;
    memcpy(&offset,p,2);
    return offset;
}

static void prepare_blit(Pixel *out, const Pixel *shape, const Pixel *map)
{
    int h = word(shape+4), w = word(shape+6);
    put_offset(out,UNPACKED);
    if (w > RIDGE_WIDTH || (h-1)*RIDGE_WIDTH+w > INT16_MAX+1) return;
    int longs = 2, words = 2, bytes = 2;
    const Pixel *p = shape+8;
    for (int y=0;y<h;++y) {
        const Pixel *next = p+4+(token(p)&0xffffff);
        p += 4;
        while (p < next) {
            unsigned op = token(p);
            p += 4;
            if ((op>>24) != 2) continue;
            unsigned n = op&0xffffff;
            longs += 6*(n/4);
            words += 2*(n&2);
            bytes += 4*(n&1);
            p += (n+3)&~3u;
        }
    }
    if (longs+words+bytes > p+4-shape) return;
    Pixel *w2 = out+longs, *w1 = w2+words;
    p = shape+8;
    for (int y=0;y<h;++y) {
        const Pixel *next = p+4+(token(p)&0xffffff);
        p += 4;
        int at = y*RIDGE_WIDTH;
        while (p < next) {
            unsigned op = token(p), n = op&0xffffff;
            p += 4;
            if ((op>>24) != 2) { at += n; continue; }
            const Pixel *end = p+((n+3)&~3u);
            for (;n>=4;n-=4,at+=4,p+=4,out+=6) {
                put_offset(out,at);
                out[2] = map[p[0]]; out[3] = map[p[1]];
                out[4] = map[p[2]]; out[5] = map[p[3]];
            }
            if (n&2) {
                put_offset(w2,at);
                w2[2] = map[p[0]]; w2[3] = map[p[1]];
                w2 += 4; p += 2; at += 2;
            }
            if (n&1) {
                put_offset(w1,at++);
                w1[2] = map[p[0]];
                w1 += 4;
            }
            p = end;
        }
    }
    put_offset(out,-1);
    put_offset(w2,-1);
    put_offset(w1,-1);
}

void raster_map(const Pixel *map, Pixel *work)
{
    native.shapes = map ? work : NULL;
    for (int i=0;i<256;++i) native.ink[i] = map ? map[i] : i;
    for (int i=0;i<16*256;++i) native.fade[i] = native.ink[art.fade[i]];
    /* Pause dims pixels already in device space. Merged device colours
       use the first (priority) art colour, with black always kept black. */
    for (int l=0;l<16;++l) {
        for (int i=255;i>=0;--i)
            native.dim[l*256+native.ink[i]] = native.fade[l*256+i];
        native.dim[l*256+native.ink[CLEAR]] = native.ink[CLEAR];
    }
    if (!map) return;
    for (int i=0;i<art.count;++i) {
        unsigned long start = token(art.directory+i*RECORD+8);
        prepare_blit(work+(start-native.start),art.data+start,map);
    }
}

static inline Pixel device_color(Pixel p) { return native.ink[p]; }

static bool valid_shape(const Pixel *p, unsigned long length)
{
    if (length < 12 || token(p) || (length & 3)) return false;
    unsigned h = word(p+4), w = word(p+6);
    if (!h || !w || h > 480 || w > 768) return false;
    const Pixel *end = p + length - 4;
    p += 8;
    for (unsigned y = 0; y < h; ++y) {
        if (p >= end || p[0] != 1) return false;
        unsigned bytes = token(p) & 0xffffff;
        p += 4;
        if (bytes > (unsigned long)(end - p) || (bytes & 3)) return false;
        const Pixel *next = p + bytes;
        unsigned x = 0;
        while (p < next) {
            int op = p[0];
            unsigned run = token(p) & 0xffffff;
            p += 4;
            if (!run || run > w - x) return false;
            x += run;
            if (op == 3) continue;
            unsigned padded = (run + 3) & ~3u;
            if (op != 2 || padded > (unsigned long)(next - p)) return false;
            for (unsigned i = run; i < padded; ++i)
                if (p[i]) return false;
            p += padded;
        }
        if (x != w) return false;
    }
    return p == end && token(p) == 0;
}

int raster_init(const void *data, unsigned long size)
{
    const Pixel *p = data;
    art.data = NULL;
    unsigned long pos = 12 + 3*256 + 16*256;
    if (!p || size < pos || size > 0xffffff || memcmp(p, "DArt", 4) ||
        token(p+4) != size || !token(p+8) || token(p+8) > 65535) return 0;
    art.rgb = p + 12;
    art.fade = art.rgb + 3*256;
    art.count = token(p+8);
    for (int i = 0; i < SHEETS; ++i) {
        if (size-pos < 4) return 0;
        unsigned w = word(p+pos), h = word(p+pos+2);
        if (!w || w > 256 || !h || h > 256) return 0;
        art.sheets[i] = (Sheet){w, h, p+pos+4};
        pos += 4 + ((w*h + 3) & ~3u);
        if (pos > size) return 0;
    }
    art.directory = p + pos;
    pos += RECORD * art.count;
    if (pos > size) return 0;
    for (int i = 0; i < art.count; ++i) {
        const Pixel *entry = art.directory + i*RECORD;
        unsigned long stop = i+1 < art.count ? token(entry+RECORD+8) : size;
        int sheet = entry[0] >> 4;
        if (sheet >= SHEETS || entry[3] + word(entry+4) > (unsigned)art.sheets[sheet].width ||
            entry[2] + word(entry+6) > (unsigned)art.sheets[sheet].height ||
            (i && token(entry-RECORD) >= token(entry)) ||
            token(entry+8) != pos || stop <= pos || stop > size ||
            !valid_shape(p+pos, stop-pos)) return 0;
        pos = stop;
    }
    art.data = p;
    memset(recent,0,sizeof recent);
    native.start = token(art.directory+8);
    native.size = size-native.start;
    raster_map(NULL,NULL);
    return 1;
}

const unsigned char *raster_palette(void)
{
    return art.data ? art.rgb : NULL;
}

/* Project 768 x 480 into 320 x 200. Round edges to nearest, ties away
   from zero. The bounded numerator after shifting fits in a word.
   Multiplying by 43691 and shifting right 17 divides a word by 3. */
static inline int third(unsigned n)
{
#ifdef __m68k__
    /* Prevent GCC replacing the multiply by a train of shifts and adds. */
    __asm__("mulu.w #43691,%0" : "+d"(n) : : "cc");
    return n >> 17;
#else
    return ((uint32_t)(uint16_t)n * 43691u) >> 17;
#endif
}

static inline int edge(Coord v)
{
    uint32_t u = v < 0 ? -(uint32_t)v : (uint32_t)v;
    int pixel = third((5*u + 6*ONE) >> 18);
    return v < 0 ? -pixel : pixel;
}

static Box intersect(Box a, Box b)
{
    return (Box){imax(a.left,b.left), imax(a.top,b.top),
                 imin(a.right,b.right), imin(a.bottom,b.bottom)};
}

static Box bounds(Rect r)
{
    return (Box){edge(r.x), edge(Q(VIEW_H)-r.y-r.h), edge(r.x+r.w), edge(Q(VIEW_H)-r.y)};
}

static Pixel ink(uint32_t rgba)
{
    /* Keep these in sync with INK in art.py. Bypass palette searches for the
       scanner and landscape, which account for most of the command stream. */
    switch (rgba >> 8) {
    case 0xffffff: return 0;
    case 0xff0000: return 1;
    case 0xffff00: return 2;
    case 0x00ff00: return 3;
    case 0x00ffff: return 4;
    case 0x0000ff: return 5;
    case 0xff00ff: return 6;
    case 0x996633: return 7;
    case 0x808080: return 8;
    case 0x153e91: return 9;
    case 0x971f37: return 10;
    case 0x5889ae: return 11;
    case 0: return CLEAR;
    }
    int best = 0, distance = 3*256*256;
    for (int i = 0; i < 256; i++) {
        int r = (int)(rgba >> 24) - art.rgb[3*i];
        int g = (int)((rgba >> 16)&255) - art.rgb[3*i+1];
        int b = (int)((rgba >> 8)&255) - art.rgb[3*i+2];
        int d = r*r + g*g + b*b;
        if (d < distance) { best = i; distance = d; }
    }
    return best;
}

/* Input is nonempty and clipped to the 320 by 200 plane. */
static inline void mark(Canvas *c, Box b)
{
    if (!c->damage) return;
    uint32_t bits = (UINT32_MAX >> ((unsigned)b.left/TILE_W)) &
                    ~(UINT32_MAX >> (((unsigned)b.right+TILE_W-1)/TILE_W));
    for (unsigned i=(unsigned)b.top/TILE_H;i<=((unsigned)b.bottom-1)/TILE_H;++i)
        c->damage->painted[i] |= bits;
}

/* The supplied terrain contains solid runs of one through four pixels.
   The ordinary 320-byte pitch needs no multiply or vertical clipping. */
static __attribute__((noinline)) void solid_ridge(Pixel *dst, const RidgeColumn *col,
                                                  int width, Pixel brown)
{
    do {
        Pixel *at = dst++ + ridge_row[col->first];
        unsigned mask = (col++)->mask;
        at[0] = brown;
        if (mask == 1) continue;
        at[RIDGE_WIDTH] = brown;
        if (mask <= 3) continue;
        at[2*RIDGE_WIDTH] = brown;
        if (mask == 15) at[3*RIDGE_WIDTH] = brown;
    } while (--width);
}

static bool ridge_draw(Canvas *c, Coord camera, bool scanner)
{
    if (!terrain || (uint32_t)camera > Q(WORLD_W)) return false;
    int size = scanner ? RIDGE_MAP : RIDGE_WORLD;
    /* The landscape and scanner have 40/3 and 5/6 phases per world unit. */
    uint32_t x5 = 5u*camera;
    int offset = scanner ? (x5 + 3*ONE)/(6*ONE) : (x5 + 3*ONE/16)/(3*ONE/8);
    if (offset == size*RIDGE_PHASES) offset = 0;
    if ((unsigned)offset >= (unsigned)size*RIDGE_PHASES) return false;
    int phase = offset%RIDGE_PHASES;
    int x = scanner ? RIDGE_LEFT : 0;
    int end = x + (scanner ? RIDGE_MAP : RIDGE_WIDTH);
    const RidgeColumn *col = (scanner ? terrain->scanner[phase] : terrain->field[phase])
                             + offset/RIDGE_PHASES;
    Pixel brown = device_color(ink(0x996633ff));
    if (c->clip.left >= end) return true;
    if (x < c->clip.left) { col += c->clip.left-x; x = c->clip.left; }
    end = imin(end,c->clip.right);
    if (c->damage && x < end) {
        unsigned index = ((const Pixel *)col - (const Pixel *)terrain)/sizeof *col;
        const Extent *span = extents + index/TILE_W;
        int right = x + TILE_W - index%TILE_W;
        for (int left=x;left<end;left=right,right+=TILE_W,++span) {
            if (span->top < span->bottom)
                mark(c,(Box){left,span->top,imin(end,right),span->bottom});
        }
    }
    if (solid_columns && c->stride == RIDGE_WIDTH &&
        c->clip.top <= ridge_bounds[scanner].top && c->clip.bottom >= ridge_bounds[scanner].bottom) {
        if (x < end) solid_ridge(c->base+x,col,end-x,brown);
        return true;
    }
    if (!c->clip.top && c->clip.bottom == RIDGE_HEIGHT) {
        /* The complete playfield uses the row bounds checked on load. */
        for (;x<end;++x,++col) {
            int at = col->first*c->stride+x;
            for (unsigned m=col->mask;m;m>>=1,at+=c->stride)
                if (m&1) c->base[at] = brown;
        }
        return true;
    }
    for (;x<end;++x,++col) {
        int y = col->first, at = y*c->stride+x;
        for (unsigned m=col->mask;m;m>>=1,at+=c->stride,++y)
            if ((m&1) && y>=c->clip.top && y<c->clip.bottom) c->base[at] = brown;
    }
    return true;
}

static void fill(Canvas *c, Box b, Pixel color, int alpha)
{
    if (!alpha) return;
    Pixel paint = device_color(color);
    b = intersect(b, c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    mark(c,b);
    for (int y = b.top; y < b.bottom; ++y) {
        Pixel *row = c->base + y*c->stride;
        if (alpha == 255) {
            /* Scanner marks and stars usually cover one or two bytes. */
            int w = b.right-b.left;
            if (w <= 2) {
                row[b.left] = paint;
                if (w == 2) row[b.left+1] = paint;
            } else memset(row+b.left,paint,w);
        } else if (color == CLEAR) {
            const Pixel *fade = native.dim + 256*((255-alpha+8)/17);
            for (int x = b.left; x < b.right; ++x) row[x] = fade[row[x]];
        } else {
            static const Pixel bayer[] = {0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
            for (int x = b.left; x < b.right; ++x)
                if (16*bayer[(y&3)*4 + (x&3)] < alpha) row[x] = paint;
        }
    }
}

/* Stars and scanner marks are opaque squares at most two pixels
   across. Project their far edge from the same numerator as the near
   edge. Keep the general path for negative coordinates and overlays. */
static __attribute__((noinline)) void dot(Canvas *c, const Rect *r, uint32_t rgba)
{
    unsigned x = 5u*r->x + 6*ONE;
    unsigned y = 5u*(Q(VIEW_H)-r->y-r->h) + 6*ONE;
    unsigned size = 5u*r->w;
    int left = third(x >> 18), top = third(y >> 18);
    if (left >= c->clip.right || top >= c->clip.bottom) return;
    int right = imin(c->clip.right,imax(left+1,third((x+size) >> 18)));
    int bottom = imin(c->clip.bottom,imax(top+1,third((y+size) >> 18)));
    left = imax(left,c->clip.left);
    top = imax(top,c->clip.top);
    if (left >= right || top >= bottom) return;
    if (c->damage) {
        uint32_t mask = (0x80000000u >> (left >> 4)) | (0x80000000u >> ((right-1) >> 4));
        c->damage->painted[top >> 2] |= mask;
        c->damage->painted[(bottom-1) >> 2] |= mask;
    }
    Pixel *out = c->base + top*c->stride + left;
    Pixel colour = device_color(ink(rgba));
    out[0] = colour;
    if (right-left == 2) out[1] = colour;
    if (bottom-top == 2) {
        out[c->stride] = colour;
        if (right-left == 2) out[c->stride+1] = colour;
    }
}

/* All line commands are horizontal or vertical scanner rails. */
static void stroke(Canvas *c, Rect r, Coord width, uint32_t rgba)
{
    if (width <= 0 || (!r.w && !r.h)) return;
    Rect rect = {r.x + (r.w ? imin(0,r.w) : -width/2),
                 r.y + (r.h ? imin(0,r.h) : -width/2),
                 r.w ? abs(r.w) : width, r.h ? abs(r.h) : width};
    Box b = bounds(rect);
    if (b.right == b.left) ++b.right;
    if (b.bottom == b.top) ++b.bottom;
    fill(c,b,ink(rgba),rgba & 255);
}

/* Return a precomputed pose only for a complete, unmodified crop. */
static __attribute__((noinline)) const Pixel *find_shape(const Sprite *s, int sheet, int pose)
{
    Coord scale = abs(s->sx);
    if (scale != abs(s->sy) || ((s->src.x | s->src.y | s->src.w | s->src.h) & (ONE-1))) return NULL;
    int id = scale == Q(3) ? 0 : scale == Q(2) ? 1 : scale == Q(5)/2 ? 2 :
             scale == Q(4) ? 3 : scale == Q(198)/100 ? 4 : scale == Q(167)/100 ? 5 : -1;
    if (id < 0) return NULL;
    uint32_t key = ((uint32_t)sheet << 28) | ((uint32_t)id << 24) |
                   ((uint32_t)pose << 16) | ((uint32_t)s->src.y >> 8) |
                   ((uint32_t)s->src.x >> 16);
    /* Keep directory entries, not mapped addresses, across palette changes. */
    unsigned slot = (key ^ (key>>8)*13 ^ (key>>16)*7 ^ (key>>24)) & 255;
    const Pixel *cached = recent[slot];
    if (cached && token(cached)==key && s->src.w==Q(word(cached+4)) && s->src.h==Q(word(cached+6)))
        return art.data + token(cached+8);
    int lo = 0, hi = art.count;
    while (lo < hi) {
        int mid = (lo+hi)/2;
        const Pixel *entry = art.directory + RECORD*mid;
        unsigned long found = token(entry);
        if (found < key) lo = mid+1;
        else if (found > key) hi = mid;
        else if (s->src.w != Q(word(entry+4)) || s->src.h != Q(word(entry+6))) return NULL;
        else {
            recent[slot] = entry;
            return art.data + token(entry+8);
        }
    }
    return NULL;
}

/* All destination offsets were validated at palette setup. A fully
   visible shape needs no row loop, skip tokens or per-run size tests. */
static __attribute__((noinline)) void stamp(Pixel *dst, const Pixel *p)
{
    int at;
    while ((at=offset_at(p)) >= 0) {
        memcpy(dst+at,p+2,4);
        p += 6;
    }
    p += 2;
    while ((at=offset_at(p)) >= 0) {
        memcpy(dst+at,p+2,2);
        p += 4;
    }
    p += 2;
    while ((at=offset_at(p)) >= 0) {
        dst[at] = p[2];
        p += 4;
    }
}

static __attribute__((noinline)) void blit(Canvas *c, const Pixel *shape, int left, int top)
{
    Box b = {left,top,left+(int)word(shape+6),top+(int)word(shape+4)};
    if (native.shapes && c->stride == RIDGE_WIDTH &&
        left >= c->clip.left && top >= c->clip.top &&
        b.right <= c->clip.right && b.bottom <= c->clip.bottom) {
        const Pixel *runs = native.shapes+(shape-art.data-native.start);
        if (offset_at(runs) != UNPACKED) {
            mark(c,b);
            stamp(c->base+top*RIDGE_WIDTH+left,runs);
            return;
        }
    }
    Box clip = intersect(b,c->clip);
    if (clip.left >= clip.right || clip.top >= clip.bottom) return;
    mark(c,clip);
    const Pixel *p = shape+8;
    for (int y = top; y < clip.top; ++y) p += 4 + (token(p) & 0xffffff);
    for (int y = clip.top; y < clip.bottom; ++y) {
        Pixel *row = c->base + y*c->stride;
        int x = left;
        const Pixel *next = p + 4 + (token(p) & 0xffffff);
        p += 4;
        while (p < next) {
            int op = p[0], n = token(p) & 0xffffff;
            p += 4;
            if (op == 2) {
                int from = imax(x,clip.left), to = imin(x+n,clip.right);
                for (int j=from;j<to;++j) row[j] = native.ink[p[j-x]];
                p += (n+3) & ~3;
            }
            x += n;
        }
    }
}

/* Build one axis of the nearest-neighbour resampler. Retain fractional
   slice positions until a sample is taken. The common one-to-one case
   (signature) skips the division. Reversed axes use the same centres. */
static void samples(uint8_t *out, Coord start, Coord span, int size,
                    int first, int count, bool reverse)
{
    int index = reverse ? count-1 : 0;
    int increment = reverse ? -1 : 1;
    if (reverse) first = size - count - first;
    if (span == Q(size)) {
        int p = whole(start + HALF) + first;
        for (int i=0;i<count;++i,index+=increment) out[index] = p++;
        return;
    }
    if (!(start & (ONE-1)) && span == ONE) {
        memset(out,whole(start),count);
        return;
    }
    /* Evaluate floor(start + (i+1/2)*span/size) exactly, even if
       span/size is a repeating fraction. Carry the division remainder. */
    Coord step = span/size;
    int residual = span-step*size;
    int error = (step&1)*size + residual*(2*first+1);
    Coord pos = start + step/2 + step*first;
    if (error >= 2*size) {
        int carry = error/(2*size);
        pos += carry;
        error -= carry*(2*size);
    }
    for (int i=0;i<count;++i,index+=increment) {
        out[index] = (uint32_t)pos>>16;
        pos += step;
        error += 2*residual;
        if (error >= 2*size) {
            ++pos;
            error -= 2*size;
        }
    }
}

/* Each alien splits into twenty tiny crops. These destination sizes
   use exact midpoint samples at halves, quarters or sixths of the crop.
   Avoid the division and remainder loop for each axis of every piece. */
static void chip(Pixel *out, int stride, const Sheet *sheet, const Pixel *fade,
                 const Rect *r, int w, int h)
{
    int x0 = (r->x + (r->w >> w)) >> 16; /* Half for one column, quarter for two. */
    int x1 = (r->x + (3*r->w >> 2)) >> 16;
    int ys[3];
    if (h == 2) {
        ys[0] = (r->y + (3*r->h >> 2)) >> 16;
        ys[1] = (r->y + (r->h >> 2)) >> 16;
    } else {
        ys[h/2] = (r->y + (r->h >> 1)) >> 16;
        if (h == 3) {
            int start = 6*r->y;
            ys[0] = third((start+5*r->h)>>17);
            ys[2] = third((start+r->h)>>17);
        }
    }
    for (int j=0;j<h;++j) {
        const Pixel *row = sheet->pixels + (sheet->height-1-ys[j])*sheet->width;
        Pixel p = row[x0];
        if (p != TRANSPARENT) out[0] = fade[p];
        if (w == 2) {
            p = row[x1];
            if (p != TRANSPARENT) out[1] = fade[p];
        }
        if (j+1 < h) out += stride;
    }
}

/* The two shaded laser segments share a 15-pixel source strip. Cache
   sample positions only, so a new palette or fade level needs no rebuild. */
static void strip(Pixel *out, const Pixel *src, const Pixel *fade,
                  int width, int first, int count, bool reverse)
{
    static uint8_t centers[34][34];
    uint8_t *x = centers[width];
    if (!x[33]) {
        for (int i=0;i<width;++i) x[i] = (2*i+1)*15/(2*width);
        x[33] = 1;
    }
    int step = 1;
    if (reverse) { first = width-first-1; step = -1; }
    for (int i=0;i<count;++i,first+=step) {
        Pixel p = src[x[first]];
        if (p != TRANSPARENT) out[i] = fade[p];
    }
}

/* All gameplay rotations are quarter turns. A non-cached crop, including
   a dimmed pose, uses the original indexed sheet and native fade ramp. */
static __attribute__((noinline)) void scaled(Canvas *c, const Sprite *s, const Sheet *sheet, Box dst,
                   const Pixel *fade, int turn)
{
    Box b = intersect(dst,c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    mark(c,b);
    int w = dst.right-dst.left, h = dst.bottom-dst.top;
    int dx = b.left-dst.left, dy = b.top-dst.top;
    int cols = b.right-b.left, rows = b.bottom-b.top;
    if (!turn && s->src.h == ONE && !((s->src.x | s->src.y) & (ONE-1))) {
        const Pixel *src = sheet->pixels + (sheet->height-1-(s->src.y>>16))*sheet->width +
                           (s->src.x>>16);
        if (s->src.w == ONE) {
            if (*src == TRANSPARENT) return;
            Pixel colour = fade[*src];
            for (int y=b.top;y<b.bottom;++y) {
                Pixel *out = c->base+y*c->stride+b.left;
                if (cols <= 3) {
                    out[0] = colour;
                    if (cols >= 2) out[1] = colour;
                    if (cols == 3) out[2] = colour;
                } else memset(out,colour,cols);
            }
            return;
        }
        if (s->src.w == Q(15) && h == 1 && w <= 33) {
            strip(c->base+b.top*c->stride+b.left,src,fade,w,dx,cols,s->sx<0);
            return;
        }
    }
    if (!turn && w <= 2 && h <= 3 && w == cols && h == rows && s->sx > 0 && s->sy > 0) {
        chip(c->base+b.top*c->stride+b.left,c->stride,sheet,fade,&s->src,w,h);
        return;
    }
    uint8_t xs[RIDGE_WIDTH], ys[RIDGE_WIDTH];
    bool swap = turn & 1;
    samples(xs,s->src.x,s->src.w,swap ? h : w,swap ? dy : dx,swap ? rows : cols,
            (s->sx < 0) != (turn == 1 || turn == 2));
    samples(ys,s->src.y,s->src.h,swap ? w : h,swap ? dx : dy,swap ? cols : rows,
            (s->sy < 0) != (turn == 0 || turn == 1));
    for (int j = 0; j < rows; ++j) {
        Pixel *row = c->base + (b.top+j)*c->stride + b.left;
        if (!swap) {
            const Pixel *src = sheet->pixels + (sheet->height-1-ys[j])*sheet->width;
            for (int i = 0; i < cols; ++i) {
                Pixel p = src[xs[i]];
                if (p != TRANSPARENT) row[i] = fade[p];
            }
        } else {
            const Pixel *src = sheet->pixels + xs[j];
            for (int i = 0; i < cols; ++i) {
                Pixel p = src[(sheet->height-1-ys[i])*sheet->width];
                if (p != TRANSPARENT) row[i] = fade[p];
            }
        }
    }
}

/* Quarter-pixel phases, projected at build time. Smaller footprints
   repeat their first pixel to keep the twelve stores branch-free. */
typedef struct { uint32_t mask; uint16_t offset[12]; } Shard;
#include "shards.inc"

static void shard(Canvas *c, Coord x, Coord y, unsigned angle, Pixel color)
{
    /* Input X wraps at VIEW_W. Add four pixels to Y before unsigned
       division to accommodate debris crossing the top of the display. */
    int u = third((5*x)>>16), v = third((5*(Q(VIEW_H)-y)+Q(48))>>16);
    int left = (u>>2)-2, top = (v>>2)-6;
    const Shard *shape = shards + shard_index[((angle+5)/10)%180][(v&3)*4+(u&3)];
    uint32_t mask = shape->mask;
    if (left >= c->clip.left && left+5 <= c->clip.right &&
        top >= c->clip.top && top+5 <= c->clip.bottom) {
        if (c->damage) {
            uint32_t bits = (0x80000000u >> (left>>4)) | (0x80000000u >> ((left+4)>>4));
            c->damage->painted[top>>2] |= bits;
            c->damage->painted[(top>>2)+1] |= bits;
        }
        if (c->stride == RIDGE_WIDTH) {
            Pixel *base = c->base + ridge_row[top] + left;
            const uint16_t *at = shape->offset;
            base[at[0]] = color; base[at[1]] = color; base[at[2]] = color;
            base[at[3]] = color; base[at[4]] = color; base[at[5]] = color;
            base[at[6]] = color; base[at[7]] = color; base[at[8]] = color;
            base[at[9]] = color; base[at[10]] = color; base[at[11]] = color;
            return;
        }
        for (int j=0;j<5;++j,mask>>=5) {
            Pixel *row = c->base + (top+j)*c->stride + left;
            if (mask&1) row[0] = color;
            if (mask&2) row[1] = color;
            if (mask&4) row[2] = color;
            if (mask&8) row[3] = color;
            if (mask&16) row[4] = color;
        }
    } else {
        Box b = intersect(c->clip,(Box){left,top,left+5,top+5});
        if (b.left >= b.right || b.top >= b.bottom) return;
        mark(c,b);
        mask >>= (b.top-top)*5 + b.left-left;
        for (int j=b.top;j<b.bottom;++j,mask>>=5) {
            Pixel *row = c->base + j*c->stride;
            unsigned bits = mask;
            for (int i=b.left;i<b.right;++i,bits>>=1)
                if (bits&1) row[i] = color;
        }
    }
}

static void spark(Canvas *c, Coord x, Coord y, Pixel color)
{
    y = Q(VIEW_H)-y;
    Box box = {edge(x-Q(4)),edge(y-Q(4)),edge(x+Q(4)),edge(y+Q(4))};
    Box b = intersect(box,c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    mark(c,b);
    int w = b.right-b.left;
    for (int j=b.top;j<b.bottom;++j) {
        Pixel *row = c->base + j*c->stride + b.left;
        row[0] = color;
        if (w >= 2) row[1] = color;
        if (w >= 3) row[2] = color;
        if (w == 4) row[3] = color;
    }
}

/* The view divides the world exactly. Reduce the common camera displacement
   once, then wrap the small integral velocity offsets with comparisons. */
static __attribute__((noinline)) bool burst_draw(Canvas *c, const Burst *b)
{
    int level = b->alpha >= ONE ? 15 : nearest(b->alpha*15);
    if (level <= 0) return true;
    Sprite s = sprite_make(DB_COLORS,b->swatch,0,0,ONE);
    const Sheet *sheet = &art.sheets[0];
    int x = whole(s.src.x), y = whole(s.src.y);
    if (s.src.w != ONE || s.src.h != ONE || (unsigned)x >= (unsigned)sheet->width ||
        (unsigned)y >= (unsigned)sheet->height) return false;
    Pixel index = sheet->pixels[(sheet->height-1-y)*sheet->width+x];
    if (index == TRANSPARENT) return true;
    Pixel color = native.fade[level*256+index];
    if (b->pieces) {
        if (!b->angles) return false;
        Coord start = wrap_x(b->pieces[0].x+b->origin.x) % Q(VIEW_W);
        for (int i=0;i<256;++i) {
            const Fragment *d = b->pieces+i;
            Coord dy = d->y + Q(d->vy*b->age);
            if (dy < -Q(6) || dy > Q(VIEW_H+6)) continue;
            Coord dx = start + Q(3*i + d->vx*b->age);
            if (dx < 0) dx += Q(VIEW_W);
            if (dx >= Q(2*VIEW_W)) dx -= Q(2*VIEW_W);
            else if (dx >= Q(VIEW_W)) dx -= Q(VIEW_W);
            shard(c,dx,dy,b->angles[i],color);
        }
    } else {
        static Point speeds[96];
        static uint32_t seed;
        static bool ready;
        if (!ready || seed != b->seed) {
            seed = b->seed;
            ship_speeds(speeds,seed);
            ready = true;
        }
        for (int i=0;i<96;++i) {
            Coord dx = b->origin.x + speeds[i].x*b->age;
            if (dx < 0) dx += Q(WORLD_W);
            else if (dx >= Q(WORLD_W)) dx -= Q(WORLD_W);
            if (dx > Q(VIEW_W+4)) continue;
            spark(c,dx,b->origin.y + speeds[i].y*b->age,color);
        }
    }
    return true;
}

static __attribute__((noinline)) bool sprite(Canvas *c, const Sprite *s)
{
    if (s->alpha <= 0 || !s->src.w || !s->src.h || !s->sx || !s->sy) return true;
    int i;
    switch (s->image) {
    case DB_SPRITES_PNG: i = 0; break;
    case DB_FONT_PNG: i = 1; break;
    case DB_LOGO_PNG: i = 2; break;
    case DB_WESSELS_PNG: i = 3; break;
    default: return false;
    }
    const Sheet *sheet = &art.sheets[i];
    Rect r = s->src;
    if (r.x < 0 || r.y < 0 || r.w <= 0 || r.h <= 0 ||
        r.x > Q(sheet->width)-r.w || r.y > Q(sheet->height)-r.h) return false;
    /* A scattering effect can have a hundred small pieces wrapped
       to the far side of the world. Discard those before scaling. */
    if (s->x >= Q(VIEW_W+128) && !s->rotation && abs(s->sx) <= Q(4) &&
        abs(s->px) <= Q(16) && r.w <= Q(16)) return true;
    int level = s->alpha >= ONE ? 15 : nearest(s->alpha*15);
    if (!level) return true;
    int turn = 0, pose = s->sx < 0;
    Coord left, top, w = 0, h = 0;
    if (!s->rotation && s->sy == Q(3) && abs(s->sx) == Q(3)) {
        /* The common hull, glyph and explosion poses have an integral
           scale. Their fractional pivots still use full 16.16 precision. */
        left = 3*(pose ? s->px-r.w : -s->px);
        top = 3*(r.h-s->py);
        w = 3*r.w;
        h = 3*r.h;
    } else if (!s->rotation && s->sy == Q(3) && r.h == ONE &&
               (r.w == ONE || r.w == Q(15)) && !(s->px | s->py)) {
        /* Laser poses use the lower corner as their anchor. */
        w = r.w == ONE ? abs(s->sx) : 15*abs(s->sx);
        left = pose ? -w : 0;
        top = h = Q(3);
    } else {
        turn = !s->rotation ? 0 : s->rotation == 90 ? 1 :
               s->rotation == 180 ? 2 : s->rotation == 270 ? 3 : -1;
        if (turn < 0) return false;
        pose |= (turn << 2) | (s->sy < 0 ? 2 : 0);
        if (turn == 2) pose = (pose & 3) ^ 3;
        left = product(s->sx < 0 ? r.w-s->px : -s->px,s->sx);
        top = product(s->sy < 0 ? -s->py : r.h-s->py,s->sy);
        if (turn) {
            w = product(r.w,abs(s->sx));
            h = product(r.h,abs(s->sy));
            for (int j=0;j<turn;++j) {
                Coord old = left;
                left = -top;
                top = old + w;
                Coord temp = w; w = h; h = temp;
            }
        }
    }
    int x = edge(s->x+left), y = edge(Q(VIEW_H)-s->y-top);
    if (x >= c->clip.right || y >= c->clip.bottom) return true;
    const Pixel *shape = level == 15 ? find_shape(s,i,pose) : NULL;
    if (shape) {
        /* Anchor the exhaust at the hull edge. Rounding both widths
           independently can open a one-pixel gap on reversal. */
        if (!turn && (s->id == DB_THRUST || s->id == DB_IDLE) && s->px > r.w) {
            Coord half = product(s->px-r.w,abs(s->sx));
            int hull = edge(s->x-half);
            x = hull + (s->sx < 0 ? edge(half*2) : -(int)word(shape+6));
        }
        blit(c,shape,x,y);
        return true;
    }
    if (!turn && !w) {
        w = product(r.w,abs(s->sx));
        h = product(r.h,abs(s->sy));
    }
    Box b = {x,y,edge(s->x+left+w),edge(Q(VIEW_H)-s->y-top+h)};
    if (b.left == b.right && r.w >= ONE) ++b.right;
    if (b.top == b.bottom && r.h >= ONE) ++b.bottom;
    scaled(c,s,sheet,b,native.fade + level*256,turn);
    return true;
}

/* Four scanlines per band. Write one tile per inner iteration, using
   four longwords per row. Fixed size copies also handle odd pitches. */
static __attribute__((noinline)) void erase_previous(Pixel *pixels, int stride,
                                                     Pixel black, Damage *damage)
{
    uint32_t clear = black * 0x01010101u;
    for (int i=0;i<TILE_ROWS;++i) {
        uint32_t bits = damage->painted[i];
        damage->changed[i] = bits;
        damage->painted[i] = 0;
        while (bits) {
            unsigned left;
            unsigned count = take_span(&bits,&left);
            Pixel *start = pixels + i*TILE_H*stride + left;
            for (int y=0;y<TILE_H;++y) {
                Pixel *row = start+y*stride;
                unsigned n = count;
                do {
                    memcpy(row, &clear, 4);
                    memcpy(row+4, &clear, 4);
                    memcpy(row+8, &clear, 4);
                    memcpy(row+12, &clear, 4);
                    row += TILE_W;
                } while (--n);
            }
        }
    }
}

static int render(const DrawList *draw, Pixel *pixels, int stride, Damage *damage, int reset)
{
    if (!art.data || !pixels || !draw || draw->overflow ||
        draw->count < 0 || draw->count > DRAW_CAPACITY ||
        stride < RIDGE_WIDTH || stride > 65535) return 0;
    if (!reset && draw->picture && damage->picture == draw->picture) {
        /* Keep painted for erasing this picture when it eventually changes.
           The presenter still validates the device and runs the live meter. */
        memset(damage->changed,0,sizeof damage->changed);
        return 1;
    }
    Box full = {0,0,RIDGE_WIDTH,RIDGE_HEIGHT};
    Canvas c = {pixels,stride,RIDGE_WIDTH,RIDGE_HEIGHT,full,damage};
    Pixel black = device_color(CLEAR);
    if (reset) {
        if (stride == RIDGE_WIDTH) memset(pixels,black,RIDGE_WIDTH*RIDGE_HEIGHT);
        else for (int y=0;y<RIDGE_HEIGHT;++y) memset(pixels+y*stride,black,RIDGE_WIDTH);
        if (damage) memset(damage,0,sizeof *damage);
    } else {
        erase_previous(pixels,stride,black,damage);
    }
    for (DrawLayer layer = LAYER_BACKGROUND; layer < LAYER_COUNT; ++layer) {
        c.clip = full;
        for (int i = 0; i < draw->count; ++i) {
            const DrawCommand *cmd = &draw->commands[i];
            if (cmd->layer != layer) continue;
            switch (cmd->kind) {
            case DRAW_TERRAIN:
                if (!ridge_draw(&c,cmd->data.terrain.camera,cmd->data.terrain.scanner)) return 0;
                break;
            case DRAW_BURST:
                if (!burst_draw(&c,&cmd->data.burst)) return 0;
                break;
            case DRAW_CLIP: c.clip = intersect(bounds(cmd->data.shape.rect),full); break;
            case DRAW_UNCLIP: c.clip = full; break;
            case DRAW_SPRITE:
                if (!sprite(&c,&cmd->data.sprite)) return 0;
                break;
            case DRAW_LINE: stroke(&c,cmd->data.shape.rect,cmd->data.shape.width,
                                   cmd->data.shape.rgba); break;
            case DRAW_RECT: {
                Rect r = cmd->data.shape.rect;
                if (r.w <= 0 || r.h <= 0) break;
                if (r.w <= Q(4) && r.w == r.h && r.x >= 0 && r.y <= Q(VIEW_H)-r.h &&
                    (cmd->data.shape.rgba & 255) == 255) {
                    dot(&c,&cmd->data.shape.rect,cmd->data.shape.rgba);
                    break;
                }
                Box b = bounds(r);
                if (b.left == b.right) ++b.right;
                if (b.top == b.bottom) ++b.bottom;
                uint32_t rgba = cmd->data.shape.rgba;
                fill(&c,b,ink(rgba),rgba & 255);
                break;
            }
            default: return 0;
            }
        }
    }
    if (damage) {
        damage->picture = draw->picture;
        for (int i=0;i<TILE_ROWS;++i)
            damage->changed[i] = reset ? ALL_TILES : damage->changed[i] | damage->painted[i];
    }
    return 1;
}

int raster_draw(const void *list, Pixel *pixels, int stride, int width, int height)
{
    return width == RIDGE_WIDTH && height == RIDGE_HEIGHT &&
           render(list,pixels,stride,NULL,1);
}

int raster_update(const void *list, Pixel *pixels, int stride, Damage *damage, int reset)
{
    return damage && render(list,pixels,stride,damage,reset);
}
