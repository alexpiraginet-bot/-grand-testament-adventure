// The inner loops of BlockPacker.swift: 16 pixels at a time.
#ifndef CBLOCKS_H
#define CBLOCKS_H
#include <stdint.h>

/// `rgba` has w × h pixels of 4 bytes. Writes ((w + 3) / 4) × ((h + 3) / 4) blocks of two words. Alpha is ignored.
void blocks_pack(const uint8_t *_Nonnull rgba, int w, int h, uint64_t *_Nonnull out);

/// Half of the picture on each side, at least one pixel. `light` has the 256 values of sRGB as light and `shade` 8193 steps back; null for numbers.
void blocks_half(const uint8_t *_Nonnull rgba, int w, int h, const float *_Nullable light, const uint8_t *_Nullable shade, uint8_t *_Nonnull out);

#endif
