#ifndef DEFENDER_STORAGE_H
#define DEFENDER_STORAGE_H
#include <stddef.h>
#include <stdbool.h>

bool storage_read(const char *dir, const char *name, void *data, size_t length);
bool storage_write(const char *dir, const char *name, const void *data, size_t length);
#endif
