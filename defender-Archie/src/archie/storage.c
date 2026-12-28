#include "storage.h"
#include "platform/storage.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __archie__
#include <swis.h>
#else
#include <sys/stat.h>
#endif

/* Keep the unexpanded names short enough for ArchieSDK's stdio. Never
   fall back to the current directory when launched without !Run. */
static const char *directory(void)
{
    const char *override = getenv("Defender$Save");
#ifdef __archie__
    if (override && *override) return "<Defender$Save>";
    const char *app = getenv("Defender$Dir");
    return app && *app ? "<Defender$Dir>.Saves" : NULL;
#else
    return override && *override ? override : NULL;
#endif
}

static bool path_for(char *path, const char *dir, const char *name)
{
#ifdef __archie__
    const char separator = '.';
#else
    const char separator = '/';
#endif
    if (!dir) return false;
    size_t prefix = strlen(dir), leaf = strlen(name);
    if (prefix + 1 + leaf >= FILENAME_MAX) return false;
    memcpy(path, dir, prefix);
    path[prefix] = separator;
    memcpy(path + prefix + 1, name, leaf + 1);
    return true;
}

static bool read_file(const char *path, uint8_t *bytes, size_t length)
{
    FILE *fp = fopen(path, "rb");
    if (!fp) return false;
    bool ok = fread(bytes, 1, length, fp) == length && fgetc(fp) == EOF && !ferror(fp);
    return fclose(fp) == 0 && ok;
}

static bool load(const char *name, uint8_t *bytes, size_t length)
{
    char path[FILENAME_MAX];
    return path_for(path, directory(), name) && read_file(path, bytes, length);
}

static bool move_file(const char *from, const char *to)
{
#ifdef __archie__
    /* ArchieSDK 8.5's rename calls OS_FSControl 6 (Ex), not 25. */
    return !_swix(OS_FSControl, _IN(0)|_IN(1)|_IN(2), 25, from, to);
#else
    return rename(from, to) == 0;
#endif
}

static bool save(const char *name, const uint8_t *bytes, size_t length)
{
    const char *dir = directory();
    char path[FILENAME_MAX], temp[FILENAME_MAX];
    if (!path_for(path, dir, name) || !path_for(temp, dir, "DefNewData")) return false;
#ifdef __archie__
    /* OS_File 10 writes a stamped Data file and reports media errors. */
    _swix(OS_File, _IN(0)|_IN(1)|_IN(4), 8, dir, 0);
    if (_swix(OS_File, _IN(0)|_IN(1)|_IN(2)|_IN(4)|_IN(5),
              10, temp, 0xffd, bytes, bytes + length)) return false;
#else
    mkdir(dir, 0700);
    FILE *fp = fopen(temp, "wb");
    if (!fp) return false;
    bool written = fwrite(bytes, 1, length, fp) == length && !ferror(fp);
    if (fclose(fp) || !written) return false;
#endif
    if (move_file(temp, path)) return true;
#ifdef __archie__
    /* FileSwitch may reject a rename over an existing file. Move only
       the old regular file and keep it until its replacement is live. */
    char backup[FILENAME_MAX];
    int type;
    if (!_swix(OS_File, _IN(0)|_IN(1)|_OUT(0), 17, path, &type) && type == 1 &&
        path_for(backup, dir, !strcmp(name, "Keys") ? "OldKeys" : "OldScores") &&
        move_file(path, backup)) {
        if (move_file(temp, path)) {
            remove(backup);
            return true;
        }
        move_file(backup, path);
    }
#endif
    remove(temp);
    return false;
}

bool storage_load(HighScore best[8])
{
    uint8_t bytes[SCORE_BYTES];
    return load("Scores", bytes, sizeof bytes) && scores_decode(best, bytes);
}

bool storage_save(const HighScore best[8])
{
    uint8_t bytes[SCORE_BYTES];
    scores_encode(best, bytes);
    return save("Scores", bytes, sizeof bytes);
}

bool storage_read_keys(uint8_t bytes[KEY_BYTES])
{
    return load("Keys", bytes, KEY_BYTES);
}

bool storage_write_keys(const uint8_t bytes[KEY_BYTES])
{
    return save("Keys", bytes, KEY_BYTES);
}
