#ifndef DEFENDER_STORAGE_H
#define DEFENDER_STORAGE_H
enum { FILE_SCORE, FILE_KEYS };
int storage_read(int kind, void *bytes, long length);
int storage_write(int kind, const void *bytes, long length);
#endif
