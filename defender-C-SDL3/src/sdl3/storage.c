#include "storage.h"
#include <SDL3/SDL.h>

bool storage_read(const char *dir, const char *name, void *data, size_t length)
{
    char *path;
    if (!dir || SDL_asprintf(&path, "%s/%s", dir, name) < 0) return false;
    SDL_IOStream *in = SDL_IOFromFile(path, "rb");
    SDL_free(path);
    if (!in) return false;
    bool ok = SDL_GetIOSize(in) == (Sint64)length && SDL_ReadIO(in, data, length) == length;
    return SDL_CloseIO(in) && ok;
}

bool storage_write(const char *dir, const char *name, const void *data, size_t length)
{
    char *path, *temp;
    if (!dir || SDL_asprintf(&path, "%s/%s", dir, name) < 0) return false;
    bool ok = false;
    if (SDL_asprintf(&temp, "%s.tmp", path) >= 0) {
        ok = SDL_SaveFile(temp, data, length) && SDL_RenamePath(temp, path);
        if (!ok) SDL_RemovePath(temp);
        SDL_free(temp);
    }
    SDL_free(path);
    return ok;
}
