#ifndef DEFENDER_RASTER_H
#define DEFENDER_RASTER_H

/* Keep 'DArt' 128 locked and unmodified from successful initialisation
   until the last draw. No Toolbox or game types cross this boundary. */
int raster_init(const void *data, unsigned long size);
const unsigned char *raster_palette(void); /* 256 RGB triples, white 0, black 255 */
int raster_terrain(const void *data, unsigned long size);
unsigned long raster_work_size(void);
/* Pass a 256-entry mapping and a persistent raster_work_size() byte buffer,
   or NULL for both to restore canonical art indices. */
void raster_map(const unsigned char *map, unsigned char *work);
int raster_draw(const void *list, unsigned char *pixels, int stride, int width, int height);

#endif
