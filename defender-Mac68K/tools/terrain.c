/* Project the original mitred ridge off-line. Only the resulting column
   masks and the shared height samples are needed by the 68030. */
#include "raster/terrain.h"
#include "game/globals.h"
#include "game/ridge.h"
#include <math.h>
#include <stdio.h>
#include <string.h>

typedef struct { double x, y; } Vector;
static Terrain terrain;
static uint8_t pixels[RIDGE_HEIGHT][RIDGE_WIDTH];

static double height(int i)
{
    return (ground_rows[i] - 200) * (-VIEW_H / 200.0);
}

enum { MAP_LEFT = 192, MAP_WIDTH = 384, MAP_BOTTOM = 405 };
static const double map_x = 1.0 / 16, map_y = 2.5 / 16;

static Vector normal(double width, double rise)
{
    double length = hypot(width, rise);
    return (Vector){-rise / length, width / length};
}

/* For each join only the centre X changes as the camera moves. Keep the
   field and scanner projections in double precision, shared by both players. */
typedef struct { double dx, top, bottom; } Join;

static Join project(double y, Vector prev, Vector n, bool map)
{
    /* Compute mitres before the scanner's nonuniform Y stretch. */
    double radius = map ? 16 : 2;
    double sy = map ? map_y : 1;
    double factor = radius / (1 + prev.x * n.x + prev.y * n.y);
    double dx = (prev.x + n.x) * factor;
    double dy = (prev.y + n.y) * factor;
    double cy = (map ? MAP_BOTTOM : 0) + y * sy;
    return (Join){dx * (map ? map_x : 1), cy + dy * sy, cy - dy * sy};
}

static int snap(double x) { return (int)(x < 0 ? x - 0.5 : x + 0.5); }
static int min_i(int x, int y) { return x < y ? x : y; }
static int max_i(int x, int y) { return x > y ? x : y; }

static void quad(Vector a, Vector b, Vector c, Vector d)
{
    Vector points[] = {a,b,c,d};
    int x[4], y[4], top = RIDGE_HEIGHT, bottom = 0;
    for (int i = 0; i < 4; ++i) {
        x[i] = snap(points[i].x * (RIDGE_WIDTH / (double)VIEW_W));
        y[i] = snap(RIDGE_HEIGHT - points[i].y * (RIDGE_WIDTH / (double)VIEW_W));
        top = min_i(top,y[i]);
        bottom = max_i(bottom,y[i]);
    }
    top = max_i(top,0);
    bottom = min_i(bottom,RIDGE_HEIGHT);
    for (int row = top; row < bottom; ++row) {
        int left = RIDGE_WIDTH, right = 0;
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
        left = max_i(left,0);
        right = min_i(right,RIDGE_WIDTH);
        if (right > left) memset(pixels[row]+left,1,right-left);
    }
}

static void project_view(double camera, bool map)
{
    int count = GROUND_COUNT;
    double width = (double)WORLD_W / count;
    int i = (int)(camera * count / WORLD_W);
    double x = i * width - camera;
    int strips = map ? count : count / (WORLD_W / VIEW_W);
    Vector prev = normal(width, height(i) - height((i + count - 1) % count));
    Vector upper = {0}, lower = {0};
    for (int j = 0; j <= strips + 1; ++j) {
        int next = i + 1 == count ? 0 : i + 1;
        double y = height(i);
        Vector n = normal(width, height(next) - y);
        Join join = project(y, prev, n, map);
        prev = n;
        /* Keep the repeated addition in world units to match C rounding. */
        double cx = map ? MAP_LEFT + x * map_x : x;
        Vector top = {cx + join.dx, join.top};
        Vector bottom = {cx - join.dx, join.bottom};
        if (j) quad(upper, lower, bottom, top);
        upper = top;
        lower = bottom;
        x += width;
        i = next;
    }
}

static int bake(RidgeColumn *out, double camera, bool scanner)
{
    memset(pixels,0,sizeof pixels);
    project_view(camera,scanner);
    int first = scanner ? RIDGE_LEFT : 0, width = scanner ? RIDGE_MAP : RIDGE_WIDTH;
    for (int x=0;x<width;++x) {
        RidgeColumn col = {0};
        for (int y=0;y<RIDGE_HEIGHT;++y) {
            if (!pixels[y][first+x]) continue;
            if (!col.mask) col.first = y;
            if (y-col.first >= 8) return 0;
            col.mask |= 1u << (y-col.first);
        }
        out[x] = col;
    }
    return 1;
}

/* A walker chooses its next Y using the truncated ground height.
   At whole heights the original binary64 interpolation can land just
   above or below an integer. Preserve that ordering in two bits per X
   (0 exact, 1 above, 2 below), with no floating point at play time. */
static int write_ties(const char *path)
{
    FILE *out = fopen(path, "w");
    if (!out) return 0;
    fputs("static const uint8_t ground_ties[WORLD_W / 4] = {\n", out);
    double width = (double)WORLD_W / GROUND_COUNT;
    unsigned packed = 0;
    for (int x = 0; x < WORLD_W; ++x) {
        int i = x * GROUND_COUNT / WORLD_W;
        double y = height(i), next = height((i+1) % GROUND_COUNT);
        double h = y + (next - y) / width * (x - i * width);
        double rounded = round(h);
        if (fabs(h - rounded) < 1e-9) {
            unsigned code = h < rounded ? 2 : h > rounded;
            packed |= code << (2 * (x & 3));
        }
        if ((x & 3) == 3) {
            fprintf(out, "%u,%s", packed, (x & 127) == 127 ? "\n" : "");
            packed = 0;
        }
    }
    fputs("};\n", out);
    int failed = ferror(out);
    return !fclose(out) && !failed;
}

int main(int argc, char **argv)
{
    if (argc != 3 || !write_ties(argv[2])) return 1;
    for (int p=0;p<RIDGE_PHASES;++p) {
        double phase = (double)p/RIDGE_PHASES;
        RidgeColumn *field = terrain.field[p], *map = terrain.scanner[p];
        for (int x=0;x<RIDGE_WORLD;x+=RIDGE_WIDTH)
            if (!bake(field+x,(x+phase)*WORLD_W/RIDGE_WORLD,false)) return 1;
        if (!bake(map,phase*WORLD_W/RIDGE_MAP,true)) return 1;
        memcpy(field+RIDGE_WORLD,field,RIDGE_WIDTH*sizeof *field);
        memcpy(map+RIDGE_MAP,map,RIDGE_MAP*sizeof *map);
    }
    FILE *f = fopen(argv[1],"wb");
    return !f || fwrite(&terrain,1,sizeof terrain,f) != sizeof terrain || fclose(f);
}
