// The small part of Jolt Physics this game uses, as plain C so that Swift needs no C++ interoperability.
// Metres, kilograms, seconds and radians. Quaternions are x, y, z, w. One world belongs to one thread.
#ifndef CJOLT_H
#define CJOLT_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct cj_world cj_world;
typedef struct cj_shape cj_shape;
typedef uint32_t cj_body;
#define CJ_NO_BODY 0xffffffffu

typedef struct { float x, y, z; } cj_vec3;
typedef struct { float x, y, z, w; } cj_quat;

/// Who meets whom:
/// SOLID (ground, walls, piers, fixtures) meets LOOSE.
/// RESTING is an object nobody has touched yet. It has no weight and meets LOOSE only, so it stays exactly where it was
/// placed, even on a slope.
/// LOOSE meets everything.
/// PERSON and HERO are moved by the game and meet LOOSE only.
typedef enum {
    CJ_SOLID = 0,
    CJ_RESTING = 1,
    CJ_LOOSE = 2,
    CJ_PERSON = 3,
    CJ_HERO = 4
} cj_layer;

typedef struct {
    float mass;
    float friction;
    float restitution;
    float linear_damping;
    float angular_damping;
} cj_material;

typedef struct {
    cj_vec3 position;
    cj_quat rotation;
    /// Velocity of the centre of mass.
    cj_vec3 velocity;
    cj_vec3 spin;
    bool awake;
} cj_state;

typedef struct {
    uint32_t person;
    uint32_t object;
} cj_touch;

/// Version of the engine compiled in, such as "5.7.0".
const char *cj_engine_version(void);

/// Null when memory runs out.
cj_world *cj_world_create(uint32_t max_bodies, float gravity);
void cj_world_destroy(cj_world *world);
/// Advances once by `dt`. False when a fixed buffer overflowed and contacts were dropped.
bool cj_world_step(cj_world *world, float dt);
uint32_t cj_world_awake(const cj_world *world);
uint32_t cj_world_bodies(const cj_world *world);

/// Null when the points have no volume.
cj_shape *cj_shape_hull(const cj_vec3 *points, uint32_t count);
cj_shape *cj_shape_box(cj_vec3 half);
void cj_shape_release(cj_shape *shape);

cj_body cj_add_box(cj_world *world, cj_vec3 half, cj_vec3 position, cj_quat rotation, float friction, float restitution);
/// Triangles are counter-clockwise seen from the side that collides. Vertices are relative to `origin`.
cj_body cj_add_ground(cj_world *world, const cj_vec3 *vertices, uint32_t vertex_count, const uint32_t *indices,
                      uint32_t triangle_count, cj_vec3 origin, float friction, float restitution);
/// A standing capsule moved by the game. `height` includes both caps. `position` is its centre.
cj_body cj_add_person(cj_world *world, cj_layer layer, float radius, float height, cj_vec3 position, uint32_t tag);
/// Starts asleep in the layer RESTING.
cj_body cj_add_object(cj_world *world, const cj_shape *shape, cj_vec3 position, cj_quat rotation, cj_material material,
                      uint32_t tag);
/// An object that never moves, such as a full amphora.
cj_body cj_add_fixture(cj_world *world, const cj_shape *shape, cj_vec3 position, cj_quat rotation, float friction,
                       float restitution);
void cj_remove(cj_world *world, cj_body body);

/// Puts a solid somewhere else and wakes what is near it.
void cj_move_solid(cj_world *world, cj_body body, cj_vec3 position, cj_quat rotation);
/// Gives a person the velocity that reaches `position` in `dt`.
void cj_move_person(cj_world *world, cj_body body, cj_vec3 position, float dt);
void cj_teleport(cj_world *world, cj_body body, cj_vec3 position, cj_quat rotation);

cj_state cj_get(const cj_world *world, cj_body body);
void cj_set_velocity(cj_world *world, cj_body body, cj_vec3 velocity, cj_vec3 spin);
/// Impulse in N s at a point in the world.
void cj_impulse(cj_world *world, cj_body body, cj_vec3 impulse, cj_vec3 point);
/// Turns a RESTING object into a LOOSE one with its weight, and wakes it.
void cj_loosen(cj_world *world, cj_body body);
/// A disabled object keeps its body and touches nothing: it is in the hero's hands.
void cj_set_enabled(cj_world *world, cj_body body, bool enabled);
void cj_wake(cj_world *world, cj_body body);
void cj_sleep(cj_world *world, cj_body body);
/// While set, the hero passes through the object: it has just left his hands.
void cj_ignore_hero(cj_world *world, cj_body body, bool ignore);

/// Contacts between a CJ_PERSON and an object during the last step, by tag.
uint32_t cj_touches(const cj_world *world, cj_touch *out, uint32_t capacity);

#ifdef __cplusplus
}
#endif
#endif
