#ifndef BLIT_H
#define BLIT_H

#include <objc/objc.h>
#include <appkit/graphics.h>
#include <dpsclient/event.h>

#define FIELD_WIDTH 768
#define FIELD_HEIGHT 480
#define FRAME_HZ 30

void frame_fill_view(float gray);
void frame_clear_band(int y, int height);
int frame_hud_dirty(void);
int frame_panels_dirty(void);
void frame_erase(void);
void frame_add_rect(float x, float y, float w, float h);
int frame_intersects(int x,int y,int w,int h);
void frame_fill_rects(const NXRect *rects, int count, float gray);
int frame_erased(const NXRect **rects);
void shell_ground(int x, int image_bottom, int left, int bottom, int w, int h, int flash);
void shell_composite(id image, const NXPoint *point);

#endif
