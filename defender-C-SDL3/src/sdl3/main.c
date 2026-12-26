#include "game/game.h"
#include "platform/clock.h"
#include "input.h"
#include "graphics.h"
#include "audio.h"
#include "storage.h"
#include "platform/storage.h"
#include <SDL3/SDL_main.h>
#include <stdio.h>
#include <string.h>

static Game game;

int main(int argc, char **argv)
{
    SDL_Window *window = NULL;
    SDL_Renderer *renderer = NULL;
    Controls controls = {0};
    GameClock clock;
    Graphics graphics = {0};
    Audio audio = {0};
    char *assets = NULL, *dir = NULL;
    uint8_t scores[SCORE_BYTES];
    bool smoke = argc == 2 && !strcmp(argv[1], "--smoke");
    int status = 1;
    /* Desktop fullscreen works even when a macOS Spaces transition is denied. */
    SDL_SetHint(SDL_HINT_VIDEO_MAC_FULLSCREEN_SPACES, "0");
    if (!SDL_Init(SDL_INIT_VIDEO) ||
        !SDL_CreateWindowAndRenderer("Defender", VIEW_W, VIEW_H,
                SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY, &window, &renderer))
        goto done;
    bool audio_paused = false;
    bool vsync = SDL_SetRenderVSync(renderer, 1);
    game_init(&game, (uint32_t)SDL_GetTicksNS());
    const char *base = SDL_GetBasePath();
    if (!base || SDL_asprintf(&assets, "%sassets", base) < 0 ||
        !graphics_init(&graphics, renderer, assets)) goto done;
    if (!audio_open(&audio, &game.sound, assets))
        SDL_Log("Continuing without audio: %s", SDL_GetError());
    if (!smoke) {
        dir = SDL_GetPrefPath("Wessels", "Defender-SDL3");
        if (storage_read(dir, "scores.dat", scores, sizeof scores))
            scores_decode(game.best, scores);
    }
    controls_open(&controls, &game.prefs, window, dir);
    clock_reset(&clock, SDL_GetTicksNS());
    for (;;) {
        SDL_Event e;
        while (SDL_PollEvent(&e)) {
            bool suspended = controls.suspended;
            if (!controls_event(&controls, &e)) {
                status = 0;
                goto done;
            }
            if (controls.suspended != suspended) clock_reset(&clock, SDL_GetTicksNS());
        }
        bool suspended = controls.suspended && !smoke;
        if (!suspended) {
            unsigned ticks = clock_advance(&clock, SDL_GetTicksNS());
            while (ticks--) game_tick(&game, controls_sample(&controls));
        }
        bool pause_audio = suspended || game.paused || game.prefs.active;
        if (audio.device && pause_audio != audio_paused) {
            if (pause_audio) SDL_PauseAudioDevice(audio.device);
            else SDL_ResumeAudioDevice(audio.device);
            audio_paused = pause_audio;
        }
        if (suspended) {
            SDL_Delay(20);
            continue;
        }
        if (game.overflow) {
            SDL_SetError("Game capacity exceeded at tick %u", (unsigned)game.tick);
            goto done;
        }
        if (!graphics_draw(&graphics, &game.draw) || !SDL_RenderPresent(renderer)) goto done;
        if (smoke && game.tick >= 3) {
            SDL_Event quit = {.type = SDL_EVENT_QUIT};
            if (!SDL_PushEvent(&quit)) goto done;
        }
        if (!vsync) SDL_Delay(5);
    }
done:
    if (status) fprintf(stderr, "Defender: %s\n", SDL_GetError());
    if (game.dirty && !smoke) {
        scores_encode(game.best, scores);
        if (!storage_write(dir, "scores.dat", scores, sizeof scores))
            SDL_Log("Could not save scores: %s", SDL_GetError());
    }
    controls_close(&controls);
    audio_close(&audio);
    graphics_destroy(&graphics);
    SDL_free(dir);
    SDL_free(assets);
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();
    return status;
}
