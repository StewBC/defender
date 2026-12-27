#include "raster.h"
#include "terrain.h"
#include "game/effects.h"
#include "game/sprites.h"
#include <math.h>
#include <string.h>
#include <stddef.h>

typedef unsigned char Pixel;
typedef struct { int width, height; const Pixel *pixels; } Sheet;
typedef struct { int left, top, right, bottom; } Box;
typedef struct {
    Pixel *base;
    int stride, width, height;
    double scale;
    Box clip;
} Canvas;

enum { CLEAR = 255, TRANSPARENT = 254, SHEETS = 4, RECORD = 12 };
static struct {
    Sheet sheets[SHEETS];
    const Pixel *data, *rgb, *fade, *directory;
    int count;
} art;

/* The host decoder and the 68K share the same big-endian data. Byte loads
   keep this independent of alignment, including in a relocated handle. */
static unsigned word(const Pixel *p)
{
    return p[0] * 256u + p[1];
}

static unsigned long token(const Pixel *p)
{
    return ((unsigned long)word(p) << 16) | word(p + 2);
}

/* Keep the original resource immutable. Only opaque shape literals need a
   second copy. Fractional crops still sample the original sheets, checking
   transparency before mapping through a native fade ramp. */
static const Terrain *terrain;
static int sine(int angle);
static int16_t turns[4500];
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
    for (unsigned long i=0;i<size;i+=2) {
        unsigned mask = p[i+1];
        for (int y=p[i];mask;++y,mask>>=1)
            if (y >= RIDGE_HEIGHT) return 0;
    }
    terrain = data;
    return 1;
}

unsigned long raster_work_size(void) { return native.size; }

void raster_map(const Pixel *map, Pixel *work)
{
    const Pixel *source = art.data + native.start;
    native.shapes = source;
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
    memcpy(work,source,native.size);
    Pixel *p = work;
    for (int i=0;i<art.count;++i) {
        int rows = word(p+4);
        p += 8;
        while (rows--) {
            Pixel *next = p+4+(token(p)&0xffffff);
            p += 4;
            while (p<next) {
                unsigned op = *p, n = token(p)&0xffffff;
                p += 4;
                if (op == 2) {
                    for (unsigned j=0;j<n;++j) p[j] = map[p[j]];
                    p += (n+3)&~3u;
                }
            }
        }
        p += 4;
    }
    native.shapes = work;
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
    for (int i=0;i<4500;++i) turns[i] = sine(i%3600);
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

static inline int min_i(int a, int b) { return a < b ? a : b; }
static inline int max_i(int a, int b) { return a > b ? a : b; }
static inline int snap(double x) { return (int)(x < 0 ? x - 0.5 : x + 0.5); }
static inline int edge_x(const Canvas *c, double x) { return snap(x*c->scale); }
static inline int edge_y(const Canvas *c, double y) { return snap(c->height - y*c->scale); }

/* The 362 ground strips dominate software floating-point work. On a
   software-FP 68K, read the high word of a positive binary64 and project
   its leading bits in 1/1024 world units. The discarded part changes the
   numerator by less than five. If this interval touches a rounding boundary
   use the original floating-point rule, including at exact half pixels. */
static inline int ground_edge(const Canvas *c, double v, bool vertical)
{
#if defined(__m68k__) || defined(TEST_INTEGER_EDGES)
    uint64_t bits;
    memcpy(&bits,&v,sizeof bits);
    uint32_t hi = bits >> 32;
    unsigned shift = 1033u - (hi >> 20);
    if (shift <= 20) {
        unsigned q = ((hi & 0xfffff) | 0x100000) >> shift;
        unsigned n = q * (c->width == 320 ? 5 : 4) + 6144;
        unsigned edge = n / 12288, rem = n % 12288;
        if (rem && rem < 12283)
            return vertical ? c->height - (int)edge : (int)edge;
    }
#endif
    return vertical ? edge_y(c,v) : edge_x(c,v);
}

static Box intersect(Box a, Box b)
{
    return (Box){max_i(a.left,b.left), max_i(a.top,b.top),
                 min_i(a.right,b.right), min_i(a.bottom,b.bottom)};
}

static Box bounds(const Canvas *c, Rect r)
{
    return (Box){edge_x(c,r.x), edge_y(c,r.y+r.h), edge_x(c,r.x+r.w), edge_y(c,r.y)};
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

static bool ridge_draw(Canvas *c, double camera, bool scanner)
{
    if (!terrain || c->width != RIDGE_WIDTH) return false;
    int size = scanner ? RIDGE_MAP : RIDGE_WORLD;
    int offset = snap(camera*(size*RIDGE_PHASES/(double)WORLD_W));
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
    end = min_i(end,c->clip.right);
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
    for (int y = b.top; y < b.bottom; ++y) {
        Pixel *row = c->base + y*c->stride;
        if (alpha == 255) {
            memset(row + b.left, paint, b.right - b.left);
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

/* Convex strips. Intersect at pixel centres in each row, using the same
   integer endpoints on both sides of a shared terrain edge. */
static void quad(Canvas *c, const Point points[4], uint32_t rgba)
{
    int x[4], y[4], top = c->height, bottom = 0;
    for (int i = 0; i < 4; ++i) {
        x[i] = ground_edge(c,points[i].x,false);
        y[i] = ground_edge(c,points[i].y,true);
        top = min_i(top,y[i]);
        bottom = max_i(bottom,y[i]);
    }
    Pixel color = ink(rgba);
    /* Flat scanner strips are often just one pixel wide. A subpixel strip
       whose two edges round to the same column has no area to cover. */
    if (x[0] == x[1] && x[2] == x[3] && y[0] == y[3] && y[1] == y[2]) {
        fill(c, (Box){min_i(x[0],x[2]), top, max_i(x[0],x[2]), bottom}, color, rgba & 255);
        return;
    }
    top = max_i(top,c->clip.top);
    bottom = min_i(bottom,c->clip.bottom);
    for (int row = top; row < bottom; ++row) {
        int left = c->width, right = 0;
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

static void stroke(Canvas *c, Rect r, double width, uint32_t rgba)
{
    if (width <= 0 || (!r.w && !r.h)) return;
    if (!r.w || !r.h) {
        Rect rect = {r.x + (r.w ? (r.w < 0 ? r.w : 0) : -width/2),
                     r.y + (r.h ? (r.h < 0 ? r.h : 0) : -width/2),
                     r.w ? fabs(r.w) : width, r.h ? fabs(r.h) : width};
        Box b = bounds(c,rect);
        if (b.right == b.left) ++b.right;
        if (b.bottom == b.top) ++b.bottom;
        fill(c,b,ink(rgba),rgba & 255);
        return;
    }
    double radius = width/(2*hypot(r.w,r.h));
    double dx = -r.h*radius, dy = r.w*radius;
    Point corners[4] = {{r.x+dx,r.y+dy},{r.x-dx,r.y-dy},
                        {r.x+r.w-dx,r.y+r.h-dy},{r.x+r.w+dx,r.y+r.h+dy}};
    quad(c,corners,rgba);
}

/* Return a precomputed pose only for a complete, unmodified crop. */
static const Pixel *find_shape(const Sprite *s, int sheet, int pose)
{
    float scale = fabsf(s->sx);
    if (scale != fabsf(s->sy)) return NULL;
    int id = scale == 3 ? 0 : scale == 2 ? 1 : scale == 2.5f ? 2 :
             scale == 4 ? 3 : scale == 1.98f ? 4 : scale == 1.67f ? 5 : -1;
    if (id < 0 || s->src.x != (int)s->src.x || s->src.y != (int)s->src.y) return NULL;
    unsigned long key = ((unsigned long)sheet << 28) | ((unsigned long)id << 24) |
                        ((unsigned long)pose << 16) | ((unsigned)s->src.y << 8) |
                        (unsigned)s->src.x;
    /* Keep directory entries, not mapped addresses, across palette changes. */
    unsigned slot = (key ^ (key>>8)*13 ^ (key>>16)*7 ^ (key>>24)) & 255;
    const Pixel *cached = recent[slot];
    if (cached && token(cached)==key && s->src.w==word(cached+4) && s->src.h==word(cached+6))
        return native.shapes + (token(cached+8)-native.start);
    int lo = 0, hi = art.count;
    while (lo < hi) {
        int mid = (lo+hi)/2;
        const Pixel *entry = art.directory + RECORD*mid;
        unsigned long found = token(entry);
        if (found < key) lo = mid+1;
        else if (found > key) hi = mid;
        else if (s->src.w != word(entry+4) || s->src.h != word(entry+6)) return NULL;
        else {
            recent[slot] = entry;
            return native.shapes + (token(entry+8)-native.start);
        }
    }
    return NULL;
}

static void blit(Canvas *c, const Pixel *shape, int left, int top)
{
    Box b = {left,top,left+(int)word(shape+6),top+(int)word(shape+4)};
    Box clip = intersect(b,c->clip);
    if (clip.left >= clip.right || clip.top >= clip.bottom) return;
    bool inside = b.left == clip.left && b.right == clip.right;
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
                if (inside) {
                    /* Typical glyph and hull runs are only a few bytes. */
                    Pixel *out = row+x;
                    int j = 0;
                    for (;j+4<=n;j+=4) memcpy(out+j,p+j,4);
                    for (;j<n;++j) out[j] = p[j];
                }
                else {
                    int from = max_i(x,clip.left), to = min_i(x+n,clip.right);
                    if (to > from) memcpy(row+from,p+(from-x),to-from);
                }
                p += (n+3) & ~3;
            }
            x += n;
        }
    }
}

/* Uncached crops use the original indexed sheets, with fractional edges
   retained until the final transform. Sampling is bounded by the clip. */
static void scaled(Canvas *c, const Sprite *s, const Sheet *sheet, Box dst, const Pixel *fade)
{
    Box b = intersect(dst,c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    int xs[320];
    double dx = s->src.w / (dst.right-dst.left);
    double dy = s->src.h / (dst.bottom-dst.top);
    for (int x = b.left; x < b.right; ++x) {
        int i = s->sx < 0 ? dst.right-1-x : x-dst.left;
        xs[x] = (int)(s->src.x + (i+0.5)*dx);
    }
    for (int y = b.top; y < b.bottom; ++y) {
        int j = s->sy < 0 ? y-dst.top : dst.bottom-1-y;
        int v = (int)(s->src.y + (j+0.5)*dy);
        if (v >= sheet->height) continue;
        const Pixel *src = sheet->pixels + (sheet->height-1-v)*sheet->width;
        Pixel *row = c->base + y*c->stride;
        for (int x = b.left; x < b.right; ++x) {
            if (xs[x] >= sheet->width) continue;
            Pixel p = src[xs[x]];
            if (p != TRANSPARENT) row[x] = fade[p];
        }
    }
}

/* Invert the pivot transform, walking the source in 16.16 increments so
   arbitrary rotation (in particular ground debris) needs no per-pixel FPU. */
static void rotated(Canvas *c, const Sprite *s, const Sheet *sheet, const Pixel *fade)
{
    double theta = s->rotation * 0.017453292519943295;
    double co = cos(theta), si = sin(theta);
    double sx = s->sx*c->scale, sy = s->sy*c->scale;
    double cx = s->x*c->scale, cy = c->height - s->y*c->scale;
    double w = s->src.w, h = s->src.h;
    double x = (w/2-s->px)*sx, y = (h/2-s->py)*sy;
    double ox = cx + x*co - y*si, oy = cy - x*si - y*co;
    double rx = (fabs(w*sx*co)+fabs(h*sy*si))/2;
    double ry = (fabs(w*sx*si)+fabs(h*sy*co))/2;
    Box b = intersect((Box){snap(ox-rx),snap(oy-ry),snap(ox+rx),snap(oy+ry)},c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    int du = snap(65536*co/sx), dv = snap(-65536*si/sy);
    int u0 = snap(s->src.x*65536), v0 = snap(s->src.y*65536);
    unsigned uw = snap(w*65536), vh = snap(h*65536);
    double first = b.left + 0.5 - cx;
    for (int row = b.top; row < b.bottom; ++row) {
        double dy = cy - (row+0.5);
        int u = snap(65536*(s->px+(first*co+dy*si)/sx));
        int v = snap(65536*(s->py+(dy*co-first*si)/sy));
        Pixel *out = c->base + row*c->stride;
        for (int col = b.left; col < b.right; ++col, u += du, v += dv) {
            if ((unsigned)u >= uw || (unsigned)v >= vh) continue;
            int srcx = (u0+u)>>16, srcy = (v0+v)>>16;
            if (srcx >= sheet->width || srcy >= sheet->height) continue;
            Pixel p = sheet->pixels[(sheet->height-1-srcy)*sheet->width+srcx];
            if (p != TRANSPARENT) out[col] = fade[p];
        }
    }
}

/* Ground fragments use one source pixel. Rotate the two coverage tests
   directly, in screen coordinates. Effects advances in tenths of a degree;
   interpolate a quarter-wave Q14 sine table instead of calling libm 512
   times per destroyed-planet frame. No geometry or RNG state is changed. */
static int sine(int angle)
{
    static const int16_t values[] = {
        0,286,572,857,1143,1428,1713,1997,2280,2563,2845,3126,
        3406,3686,3964,4240,4516,4790,5063,5334,5604,5872,6138,6402,
        6664,6924,7182,7438,7692,7943,8192,8438,8682,8923,9162,9397,
        9630,9860,10087,10311,10531,10749,10963,11174,11381,11585,11786,11982,
        12176,12365,12551,12733,12911,13085,13255,13421,13583,13741,13894,14044,
        14189,14330,14466,14598,14726,14849,14968,15082,15191,15296,15396,15491,
        15582,15668,15749,15826,15897,15964,16026,16083,16135,16182,16225,16262,
        16294,16322,16344,16362,16374,16382,16384,
    };
    int sign = angle >= 1800 ? -1 : 1;
    if (angle >= 1800) angle -= 1800;
    if (angle > 900) angle = 1800-angle;
    int k = angle/10, rem = angle%10;
    int value = values[k];
    if (rem) value += (values[k+1]-value)*rem/10;
    return sign*value;
}

static void particle(Canvas *c, const Sprite *s, Pixel color, bool square)
{
    /* 3072 subpixels represent both screen scales exactly, with eight
       fractional bits per game unit. Constrain the scan to five rows. */
    int unit = c->width == 320 ? 1280 : 1024;
    int x = (int)(s->x*unit);
    int y = c->height*3072 - (int)(s->y*unit);
    if (square) {
        int r = 4*unit;
        Box box = {(x-r+1536)/3072,(y-r+1536)/3072,
                   (x+r+1536)/3072,(y+r+1536)/3072};
        fill(c,box,color,255);
        return;
    }
    int mx = x/3072, my = y/3072;
    Box b = intersect((Box){mx-2,my-2,mx+3,my+3},c->clip);
    if (b.left >= b.right || b.top >= b.bottom) return;
    int angle = (int)(s->rotation*10 + 0.5f) % 3600;
    if (angle < 0) angle += 3600;
    int co = turns[angle+900], si = turns[angle];
    int dx = b.left*3072 + 1536 - x, dy = b.top*3072 + 1536 - y;
    int u = co*dx - si*dy, v = -si*dx - co*dy;
    int rw = 9*unit*8192, rh = 6*unit*8192;
    int dc = co*3072, ds = si*3072;
    if (b.right-b.left == 5) {
        /* Fixed five-column footprint. Bias once per fragment,
           so each pixel needs just two unsigned comparisons. */
        u += rw;
        v += rh;
        for (int j=b.top;j<b.bottom;++j,u-=ds,v-=dc) {
            Pixel *row = c->base + j*c->stride + b.left;
            int a = u, d = v;
            for (int i=0;i<5;++i,a+=dc,d-=ds)
                if ((unsigned)a < 2u*rw && (unsigned)d < 2u*rh) row[i] = color;
        }
        return;
    }
    for (int j = b.top; j < b.bottom; ++j, u -= ds, v -= dc) {
        Pixel *row = c->base + j*c->stride;
        int a = u, d = v;
        for (int i = b.left; i < b.right; ++i, a += dc, d -= ds)
            if ((unsigned)(a+rw) < 2u*rw && (unsigned)(d+rh) < 2u*rh)
                row[i] = color;
    }
}

/* The view divides the world exactly. Reduce the common camera displacement
   once, then wrap the small integral velocity offsets with comparisons. */
static bool burst_draw(Canvas *c, const Burst *b)
{
    int level = b->alpha >= 1 ? 15 : snap(b->alpha*15);
    if (level <= 0) return true;
    Sprite s = sprite_make(DB_COLORS,b->swatch,0,0,1);
    const Sheet *sheet = &art.sheets[0];
    int x = (int)s.src.x, y = (int)s.src.y;
    if (s.src.w != 1 || s.src.h != 1 || (unsigned)x >= (unsigned)sheet->width ||
        (unsigned)y >= (unsigned)sheet->height) return false;
    Pixel index = sheet->pixels[(sheet->height-1-y)*sheet->width+x];
    if (index == TRANSPARENT) return true;
    Pixel color = native.fade[level*256+index];
    if (b->pieces) {
        if (!b->angles) return false;
        double start = fmod(wrap_x(b->pieces[0].x+b->origin.x),VIEW_W);
        for (int i=0;i<256;++i) {
            const Fragment *d = b->pieces+i;
            double dy = d->y + d->vy*b->age;
            if (dy < -6 || dy > VIEW_H+6) continue;
            double dx = start + 3*i + d->vx*b->age;
            if (dx < 0) dx += VIEW_W;
            if (dx >= 2*VIEW_W) dx -= 2*VIEW_W;
            else if (dx >= VIEW_W) dx -= VIEW_W;
            s.x = dx;
            s.y = dy;
            s.rotation = b->angles[i];
            particle(c,&s,color,false);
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
            double dx = b->origin.x + speeds[i].x*b->age;
            if (dx < 0) dx += WORLD_W;
            else if (dx >= WORLD_W) dx -= WORLD_W;
            if (dx > VIEW_W+4) continue;
            s.x = dx;
            s.y = b->origin.y + speeds[i].y*b->age;
            particle(c,&s,color,true);
        }
    }
    return true;
}

/* Consecutive fragments share one swatch and fade. Validate those once,
   consuming only commands with identical source, pivot, size and alpha.
   Keep x, y and the debris angle independent. */
static int particles(Canvas *c, const DrawCommand *cmd, int n, Pixel color)
{
    const Sprite *first = &cmd->data.sprite;
    const size_t metrics = offsetof(Sprite,rotation) - offsetof(Sprite,px);
    bool square = first->sx == 8;
    for (int i = 0; i < n; ++i) {
        const Sprite *s = &cmd[i].data.sprite;
        if (i && (cmd[i].kind != DRAW_SPRITE || cmd[i].layer != cmd->layer ||
                  memcmp(first,s,offsetof(Sprite,x)) ||
                  memcmp(&first->px,&s->px,metrics) ||
                  memcmp(&first->alpha,&s->alpha,sizeof s->alpha) ||
                  (square && s->rotation))) return i;
        particle(c,s,color,square);
    }
    return n;
}

static bool sprite(Canvas *c, const DrawCommand *cmd, int n, int *index)
{
    const Sprite *s = &cmd->data.sprite;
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
    if (!(r.x >= 0 && r.y >= 0 && r.w > 0 && r.h > 0 &&
          r.x+r.w <= sheet->width && r.y+r.h <= sheet->height)) return false;
    int level = s->alpha >= 1 ? 15 : snap(s->alpha*15);
    if (!level) return true;
    const Pixel *fade = native.fade + level*256;
    if (s->id == DB_COLORS && r.w == 1 && r.h == 1 && s->px == .5f && s->py == .5f &&
        ((s->sx == 9 && s->sy == 6) || (s->sx == 8 && s->sy == 8 && !s->rotation))) {
        Pixel pixel = sheet->pixels[(sheet->height-1-(int)r.y)*sheet->width+(int)r.x];
        if (pixel != TRANSPARENT) *index += particles(c,cmd,n,fade[pixel]) - 1;
        return true;
    }
    double x0 = -s->px*s->sx, y0 = -s->py*s->sy;
    double x1 = x0 + r.w*s->sx, y1 = y0 + r.h*s->sy;
    double left = s->sx < 0 ? x1 : x0, top = s->sy < 0 ? y0 : y1;
    if (c->width == 320 && level == 15) {
        int turn = !s->rotation ? 0 : s->rotation == 90 ? 1 :
                   s->rotation == 180 ? 2 : s->rotation == 270 ? 3 : -1;
        if (turn >= 0) {
            int pose = (turn << 2) | (s->sy < 0 ? 2 : 0) | (s->sx < 0);
            if (turn == 2) pose = (pose & 3) ^ 3; /* Same as flipping both axes. */
            const Pixel *shape = find_shape(s,i,pose);
            if (shape) {
                double w = fabs(r.w*s->sx), h = fabs(r.h*s->sy);
                for (int j = 0; j < turn; ++j) {
                    double old = left;
                    left = -top;
                    top = old + w;
                    double temp = w; w = h; h = temp;
                }
                int x = edge_x(c,s->x+left), y = edge_y(c,s->y+top);
                /* Anchor the exhaust at the hull edge, including when facing
                   left. Rounding both widths separately can open a 1px gap. */
                if (!turn && (s->id == DB_THRUST || s->id == DB_IDLE) && s->px > r.w) {
                    double half = (s->px-r.w)*fabs(s->sx);
                    int hull = edge_x(c,s->x-half);
                    x = hull + (s->sx < 0 ? edge_x(c,half*2) : -(int)word(shape+6));
                }
                blit(c,shape,x,y);
                return true;
            }
        }
    }
    if (s->rotation) rotated(c,s,sheet,fade);
    else {
        Box b = {edge_x(c,s->x+left),edge_y(c,s->y+top),
                 edge_x(c,s->x+left+fabs(r.w*s->sx)),edge_y(c,s->y+top-fabs(r.h*s->sy))};
        if (b.left == b.right && r.w >= 1) ++b.right;
        if (b.top == b.bottom && r.h >= 1) ++b.bottom;
        scaled(c,s,sheet,b,fade);
    }
    return true;
}

int raster_draw(const void *list, unsigned char *pixels, int stride, int width, int height)
{
    const DrawList *draw = list;
    if (!art.data || !pixels || !draw || draw->overflow ||
        draw->count < 0 || draw->count > DRAW_CAPACITY || stride < width || stride > 65535 ||
        !((width == 320 && height == 200) || (width == 256 && height == 160))) return 0;
    Box full = {0,0,width,height};
    Canvas c = {pixels,stride,width,height,(double)width / VIEW_W,full};
    if (stride == width) memset(pixels,device_color(CLEAR),width*height);
    else for (int y = 0; y < height; ++y) memset(pixels+y*stride,device_color(CLEAR),width);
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
            case DRAW_CLIP: c.clip = intersect(bounds(&c,cmd->data.shape.rect),full); break;
            case DRAW_UNCLIP: c.clip = full; break;
            case DRAW_SPRITE:
                if (!sprite(&c,cmd,draw->count-i,&i)) return 0;
                break;
            case DRAW_QUAD: quad(&c,cmd->data.quad.points,cmd->data.quad.rgba); break;
            case DRAW_LINE: stroke(&c,cmd->data.shape.rect,cmd->data.shape.width,
                                   cmd->data.shape.rgba); break;
            case DRAW_RECT: {
                Rect r = cmd->data.shape.rect;
                if (r.w <= 0 || r.h <= 0) break;
                Box b = bounds(&c,r);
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
    return 1;
}
