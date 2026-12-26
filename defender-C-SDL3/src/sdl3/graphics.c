#include "sdl3/graphics.h"
#include <math.h>

void graphics_destroy(Graphics *g)
{
    for (int i = 0; i < DB_ART_COUNT; i++) {
        if (g->textures[i]) SDL_DestroyTexture(g->textures[i]);
    }
    *g = (Graphics){0};
}

bool graphics_init(Graphics *g, SDL_Renderer *renderer, const char *asset_dir)
{
    static const char *const names[DB_ART_COUNT] = {
        [DB_FONT_PNG] = "font.png", [DB_SPRITES_PNG] = "sprites.png",
        [DB_LOGO_PNG] = "logo.png", [DB_WESSELS_PNG] = "wessels.png"
    };
    *g = (Graphics){.renderer = renderer};
    if (!SDL_SetRenderLogicalPresentation(renderer, VIEW_W, VIEW_H, SDL_LOGICAL_PRESENTATION_LETTERBOX)
        || !SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND)) return false;
    g->software = !SDL_strcmp(SDL_GetRendererName(renderer), "software");

    for (int i = 0; i < DB_ART_COUNT; i++) {
        if (!names[i]) continue;
        char *path;
        if (SDL_asprintf(&path, "%s/%s", asset_dir, names[i]) < 0) goto fail;
        SDL_Surface *pixels = SDL_LoadPNG(path);
        SDL_free(path);
        if (!pixels) goto fail;
        g->textures[i] = SDL_CreateTextureFromSurface(renderer, pixels);
        SDL_DestroySurface(pixels);
        if (!g->textures[i] || !SDL_SetTextureScaleMode(g->textures[i], SDL_SCALEMODE_NEAREST)
            || !SDL_SetTextureBlendMode(g->textures[i], SDL_BLENDMODE_BLEND)) goto fail;
    }
    return true;
fail:
    graphics_destroy(g);
    return false;
}

static bool blit(Graphics *g, const Sprite *s)
{
    SDL_Texture *image = g->textures[s->image];
    if (!image) return SDL_SetError("Missing sprite sheet %d", s->image);
    if (s->alpha <= 0 || !s->sx || !s->sy || !s->src.w || !s->src.h) return true;

    SDL_FRect src = {s->src.x, image->h - s->src.y - s->src.h, s->src.w, s->src.h};
    float w = fabsf(s->sx) * src.w, h = fabsf(s->sy) * src.h;
    /* The engine pivot lies outside its own rectangle. Mirror it along
       with the pixels to leave it attached in both directions. */
    SDL_FPoint pivot = {s->px * s->sx, -s->py * s->sy};
    SDL_FlipMode flip = SDL_FLIP_NONE;
    if (s->sx < 0) {
        pivot.x += w;
        flip |= SDL_FLIP_HORIZONTAL;
    }
    if (s->sy < 0) flip |= SDL_FLIP_VERTICAL;
    else pivot.y += h;
    SDL_FRect dst = {s->x - pivot.x, VIEW_H - s->y - pivot.y, w, h};
    /* SDL's software renderer truncates both origin and extent. Round
       adjacent edges together so fractional glyphs and slices meet. */
    if (g->software && !s->rotation && (w != floorf(w) || h != floorf(h))) {
        dst.w = roundf(dst.x + w) - roundf(dst.x);
        dst.h = roundf(dst.y + h) - roundf(dst.y);
        dst.x = roundf(dst.x);
        dst.y = roundf(dst.y);
    }
    return SDL_SetTextureAlphaModFloat(image, fminf(s->alpha, 1))
        && SDL_RenderTextureRotated(g->renderer, image, &src, &dst, -s->rotation, &pivot, flip);
}

static bool quad(SDL_Renderer *renderer, const Point points[4], uint32_t rgba, bool snap)
{
    SDL_FColor c = {(rgba >> 24) / 255.f, ((rgba >> 16) & 255) / 255.f,
                   ((rgba >> 8) & 255) / 255.f, (rgba & 255) / 255.f};
    SDL_Vertex vertices[4];
    for (int i = 0; i < 4; ++i) {
        float x = points[i].x, y = VIEW_H - points[i].y;
        /* Software SDL can turn flat strips into rectangles and truncate
           their widths. Snap shared edges to avoid gaps in the scanner. */
        if (snap) {
            x = roundf(x);
            y = roundf(y);
        }
        vertices[i] = (SDL_Vertex){{x, y}, c, {0, 0}};
    }
    const int indices[] = {0, 1, 2, 0, 2, 3};
    return SDL_RenderGeometry(renderer, NULL, vertices, 4, indices, 6);
}

static bool stroke(SDL_Renderer *renderer, Rect r, float width, uint32_t rgba)
{
    double length = hypot(r.w, r.h);
    if (!length) return true;
    double dx = -r.h * width / (2 * length), dy = r.w * width / (2 * length);
    double x = r.x, y = r.y, x2 = x + r.w, y2 = y + r.h;
    Point corners[4] = {{x + dx, y + dy}, {x - dx, y - dy},
                        {x2 - dx, y2 - dy}, {x2 + dx, y2 + dy}};
    return quad(renderer, corners, rgba, false);
}

static bool shape(Graphics *g, const DrawCommand *cmd)
{
    SDL_Renderer *renderer = g->renderer;
    if (cmd->kind == DRAW_QUAD)
        return quad(renderer, cmd->data.quad.points, cmd->data.quad.rgba, g->software);
    Rect r = cmd->data.shape.rect;
    uint32_t rgba = cmd->data.shape.rgba;
    SDL_FRect dst = {r.x, VIEW_H - r.y - r.h, r.w, r.h};
    SDL_Rect clip = {dst.x, dst.y, dst.w, dst.h};
    switch (cmd->kind) {
    case DRAW_RECT:
        return SDL_SetRenderDrawColor(renderer, rgba >> 24, rgba >> 16, rgba >> 8, rgba)
            && SDL_RenderFillRect(renderer, &dst);
    case DRAW_LINE:
        return stroke(renderer, r, cmd->data.shape.width, rgba);
    case DRAW_CLIP:
        return SDL_SetRenderClipRect(renderer, &clip);
    case DRAW_UNCLIP:
        return SDL_SetRenderClipRect(renderer, NULL);
    default:
        return SDL_SetError("Invalid drawing command");
    }
}

bool graphics_draw(Graphics *g, const DrawList *list)
{
    SDL_Renderer *renderer = g->renderer;
    if (list->overflow) return SDL_SetError("Exceeded %d drawing commands", DRAW_CAPACITY);
    if (!SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255) || !SDL_RenderClear(renderer)) return false;
    for (DrawLayer layer = LAYER_BACKGROUND; layer < LAYER_COUNT; layer++) {
        if (!SDL_SetRenderClipRect(renderer, NULL)) return false;
        for (int i = 0; i < list->count; i++) {
            const DrawCommand *cmd = &list->commands[i];
            if (cmd->layer != layer) continue;
            if (cmd->kind == DRAW_SPRITE) {
                if (!blit(g, &cmd->data.sprite)) return false;
            } else if (!shape(g, cmd)) return false;
        }
    }
    return true;
}
