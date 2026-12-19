#ifndef WORLD_H
#define WORLD_H

#define WORLD_SCREENS 8
#define WORLD_STRIPS_PER_SCREEN 16
#define WORLD_NUM_STRIPS (WORLD_SCREENS * WORLD_STRIPS_PER_SCREEN)
#define WORLD_STARS_PER_SCREEN 25
#define WORLD_NUM_STARS (WORLD_STARS_PER_SCREEN * WORLD_SCREENS)

void world_init(void);
unsigned char *world_terrain(int *width, int *height, int *stride);
float world_field_w(void);
float world_field_h(void);
float world_draw_x(void);
void world_set_draw_x(float x);
float world_ground_at(float world_x);
void world_scroll(float velocity);
void world_step(void);
/* Remaining frames include the one about to be drawn. */
#define GROUND_TICKS 135
void world_break_ground(void);
void world_reset_ground(void);
int world_ground_ticks(void);
void world_draw(int terrain);
void world_draw_demo(int frame);
/* Hide stars intersecting a retained text area, in view coordinates. */
void world_draw_behind(int terrain,int left,int bottom,int right,int top);

#endif
