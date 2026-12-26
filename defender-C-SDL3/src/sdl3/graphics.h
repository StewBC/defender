#ifndef DEFENDER_SDL_GRAPHICS_H
#define DEFENDER_SDL_GRAPHICS_H
#include "game/sprites.h"
#include <SDL3/SDL.h>

typedef struct {
    SDL_Renderer *renderer;
    bool software;
    SDL_Texture *textures[DB_ART_COUNT];
} Graphics;

bool graphics_init(Graphics *graphics, SDL_Renderer *renderer, const char *asset_dir);
/* Clears and draws the scene. The caller presents it. */
bool graphics_draw(Graphics *graphics, const DrawList *list);
void graphics_destroy(Graphics *graphics);
#endif
