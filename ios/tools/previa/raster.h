// What Metal.swift asks of the software card in raster.cpp.
#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct SoftTexture { int format, width, height, layers, levels, bytes; unsigned char *data; size_t levelStart[16], layerSize; } SoftTexture;
typedef struct SoftDraw {
    int vertexFunction, fragmentFunction;        // -1 for none
    int constants;                               // bits of the function constants
    const void *vertexBuffers[16], *fragmentBuffers[16];
    const SoftTexture *vertexTextures[20], *fragmentTextures[20];
    const void *indices;                         // null without
    int wideIndices, count, start, instances, baseVertex, baseInstance;
    SoftTexture *color, *depth;
    int depthSlice, blends, source, target, sourceAlpha, targetAlpha, cutsByAlpha;
    int compare, writesDepth, cull, clockwise;
    float biasConstant, biasSlope, biasClamp;
} SoftDraw;
SoftTexture *soft_texture(int format, int width, int height, int layers, int levels);
void soft_texture_free(SoftTexture *t);
void soft_texture_fill(SoftTexture *t, int x, int y, int width, int height, int level, int layer, const void *bytes, int row);
void soft_texture_mipmaps(SoftTexture *t);
void soft_clear(SoftTexture *t, int layer, float r, float g, float b, float a);
void soft_copy(const SoftTexture *from, SoftTexture *to);
/// -1 when there is none with this name.
int soft_function(const char *name);
void soft_draw(const SoftDraw *d);
/// From here on every point remembers which of `draws` drawings it shows; 0 forgets them. `soft_shown` counts the points of each.
void soft_watch(int width, int height);
void soft_shown(int *points, int draws);
void soft_level_bias(float bias);
void soft_sha256(const void *bytes, size_t length, unsigned char *out);
long soft_inflate(const void *bytes, size_t length, void *out, size_t room);
#ifdef __cplusplus
}
#endif
