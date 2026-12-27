/* Bake only terrain ink with the ordinary game and rasterizer. No Mac headers. */
#include "game/background.h"
#include "raster/raster.h"
#include "raster/terrain.h"
#include <stdio.h>
#include <string.h>

static Terrain terrain;
static Background bg;
static DrawList draw;
static unsigned char pixels[RIDGE_HEIGHT*RIDGE_WIDTH];

static int bake(RidgeColumn *out, double camera, bool scanner)
{
    draw_reset(&draw);
    ground_quads(&bg.ground, &draw, camera, scanner);
    if (draw.overflow || !draw.count ||
        !raster_draw(&draw,pixels,RIDGE_WIDTH,RIDGE_WIDTH,RIDGE_HEIGHT)) return 0;
    int first = scanner ? RIDGE_LEFT : 0, width = scanner ? RIDGE_MAP : RIDGE_WIDTH;
    for (int x=0;x<width;++x) {
        RidgeColumn col = {0};
        for (int y=0;y<RIDGE_HEIGHT;++y) {
            if (pixels[y*RIDGE_WIDTH+first+x] == 255) continue;
            if (!col.mask) col.first = y;
            if (y-col.first >= 8) return 0;
            col.mask |= 1u << (y-col.first);
        }
        out[x] = col;
    }
    return 1;
}

int main(int argc, char **argv)
{
    if (argc != 3) return 1;
    static unsigned char art[1<<20];
    FILE *f = fopen(argv[1],"rb");
    if (!f || !raster_init(art,fread(art,1,sizeof art,f)) || fclose(f)) return 1;
    uint32_t seed = 0;
    background_init(&bg,&seed);
    for (int p=0;p<RIDGE_PHASES;++p) {
        double phase = (double)p/RIDGE_PHASES;
        RidgeColumn *field = terrain.field[p], *map = terrain.scanner[p];
        for (int x=0;x<RIDGE_WORLD;x+=RIDGE_WIDTH)
            if (!bake(field+x,(x+phase)*WORLD_W/RIDGE_WORLD,false)) return 1;
        if (!bake(map,phase*WORLD_W/RIDGE_MAP,true)) return 1;
        memcpy(field+RIDGE_WORLD,field,RIDGE_WIDTH*sizeof *field);
        memcpy(map+RIDGE_MAP,map,RIDGE_MAP*sizeof *map);
    }
    f = fopen(argv[2],"wb");
    return !f || fwrite(&terrain,1,sizeof terrain,f) != sizeof terrain || fclose(f);
}
