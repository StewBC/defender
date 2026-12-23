/*
 * Dirty-rectangle drawing. The opaque terrain cache replaces the old skyline.
 * Do not clear the 768x480 view from here.
 */

#include <appkit/graphics.h>
#include <dpsclient/psops.h>
#include "blit.h"
#include "scanner.h"

#define MAX_DAMAGE 768

static NXRect damage[MAX_DAMAGE];
/* The HUD can be disturbed by both a new object and its next erase. */
static int hud_now, hud_erased, panels_now, panels_erased;
int frame_panels_dirty(void) { return panels_now | panels_erased; }
int frame_hud_dirty(void) { return hud_now || hud_erased; }

static int damage_count, erased_count;

static int clip_rect(float *x, float *y, float *w, float *h)
{
    float x1;
    float y1;

    if (*w <= 0.0 || *h <= 0.0)
        return 0;
    x1 = *x + *w;
    y1 = *y + *h;
    if (*x < 0.0)
        *x = 0.0;
    if (*y < 0.0)
        *y = 0.0;
    if (x1 > (float)FIELD_WIDTH)
        x1 = (float)FIELD_WIDTH;
    if (y1 > (float)FIELD_HEIGHT)
        y1 = (float)FIELD_HEIGHT;
    *w = x1 - *x;
    *h = y1 - *y;
    if (*w <= 0.0 || *h <= 0.0)
        return 0;
    return 1;
}

void frame_fill_view(float gray)
{
    NXRect area;

    PSsetgray(gray);
    NXSetRect(&area, 0.0, 0.0, (NXCoord)FIELD_WIDTH, (NXCoord)FIELD_HEIGHT);
    NXRectFill(&area);
    damage_count = 0;
    erased_count = -1;
    hud_now = 1;
    panels_now = 3;
}

/* Remove retained terrain without registering another erase next tick. */
void frame_clear_band(int y, int height)
{
    NXRect area;
    PSsetgray(NX_BLACK);
    NXSetRect(&area,0,y,FIELD_WIDTH,height);
    NXRectFill(&area);
}

void frame_add_rect(float x, float y, float w, float h)
{
    if (y+h>MAP_BOTTOM+2) {
        if (x<MAP_LEFT-1) panels_now|=1;
        if (x+w>MAP_LEFT+MAP_WIDTH+2) panels_now|=2;
    }
    if (y+h>MAP_BOTTOM-1 && (y<MAP_BOTTOM+2 ||
        (x+w>MAP_LEFT-1 && x<MAP_LEFT+MAP_WIDTH+2))) hud_now=1;
    if (damage_count >= MAX_DAMAGE) {
        /* Merge excess damage into the last box, retaining every pixel. */
        NXRect *r = &damage[MAX_DAMAGE-1];
        float right = r->origin.x+r->size.width, top = r->origin.y+r->size.height;
        if (!clip_rect(&x,&y,&w,&h)) return;
        if (x+w > right) right=x+w;
        if (y+h > top) top=y+h;
        if (x < r->origin.x) r->origin.x=x;
        if (y < r->origin.y) r->origin.y=y;
        r->size.width=right-r->origin.x;
        r->size.height=top-r->origin.y;
        return;
    }
    if (!clip_rect(&x, &y, &w, &h))
        return;
    NXSetRect(&damage[damage_count], (NXCoord)x, (NXCoord)y,
              (NXCoord)w, (NXCoord)h);
    damage_count++;
}

int frame_intersects(int x,int y,int w,int h)
{
    int i;
    for (i=0;i<damage_count;i++) {
        const NXRect *r=damage+i;
        if (r->origin.y<y+h && r->origin.y+r->size.height>y &&
            r->origin.x<x+w && r->origin.x+r->size.width>x) return 1;
    }
    return 0;
}

void frame_erase(void)
{
    panels_erased=panels_now;
    panels_now=0;
    hud_erased=hud_now;
    hud_now=0;
    if (erased_count >= 0) erased_count = damage_count;
    if (damage_count > 0) {
        PSsetgray(NX_BLACK);
        NXRectFillList(damage, damage_count);
        damage_count = 0;
    }
}

/* Read before the first new drawing command reuses the damage array.
 * A full clear invalidates the stationary image. */
int frame_erased(const NXRect **rects)
{
    int count = erased_count;
    *rects = damage;
    erased_count = 0;
    return count;
}

void frame_fill_rects(const NXRect *rects, int count, float gray)
{
    int i;

    if (count <= 0 || rects == 0)
        return;
    PSsetgray(gray);
    NXRectFillList(rects, count);
    for (i = 0; i < count; i++)
        frame_add_rect((float)rects[i].origin.x, (float)rects[i].origin.y,
                       (float)rects[i].size.width, (float)rects[i].size.height);
}
