#ifndef SCANNER_H
#define SCANNER_H

#define MAP_WIDTH 384
#define MAP_HEIGHT 75
#define MAP_LEFT 192
#define MAP_BOTTOM 402
#define MAP_STRIDE (2*MAP_WIDTH/4)

enum MapKind { MAP_HUMAN, MAP_LANDER, MAP_MUTANT, MAP_BOMBER, MAP_POD, MAP_SWARMER, MAP_BAITER };

unsigned char *scanner_bitmap(void);
void scanner_begin(void);
void scanner_mark(enum MapKind kind, float x, float y, int phase);
void scanner_ship(float screen_x, float y, int right);
void scanner_draw(int terrain);
void shell_map(int source_x,int x,int y,int w,int h);
void wave_scan(void);
void player_scan(void);

#endif
