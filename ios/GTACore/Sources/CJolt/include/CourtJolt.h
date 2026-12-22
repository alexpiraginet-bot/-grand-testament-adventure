// The court of the Temple in Jolt Physics: furniture made of planks of different weight, and two hundred coins. It has a
// world of its own, because the coins need much finer contacts than the things of the village (CJolt.h).
#ifndef COURT_JOLT_H
#define COURT_JOLT_H

#include "CJolt.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct cc_court cc_court;

/// STONE (floor, walls, columns) meets FURNITURE and COIN. FURNITURE and COIN meet each other and themselves.
/// FEET are moved by the game and meet COIN only.
typedef enum { CC_STONE = 0, CC_FURNITURE = 1, CC_COIN = 2, CC_FEET = 3 } cc_layer;

/// A box, or an upright cylinder with the radius in `half.x` and half the height in `half.y`.
typedef struct {
    bool round;
    cj_vec3 half;
    /// Centre, relative to the origin of the body.
    cj_vec3 at;
    float density;
} cc_part;

typedef struct {
    float friction;
    float restitution;
    /// Per second, as in Rapier: a step divides the speed by 1 + damping × dt.
    float linear_damping;
    float angular_damping;
    /// Tests the whole way of each step, so that it cannot jump through something thin.
    bool swept;
} cc_material;

/// `step` is the only time step that will be used. Null when memory runs out.
cc_court *cc_create(uint32_t max_bodies, float gravity, float step);
void cc_destroy(cc_court *court);
/// False when a fixed buffer overflowed and contacts were dropped.
bool cc_step(cc_court *court);

void cc_add_stone(cc_court *court, cc_part part, float friction);
/// The origin of the body does not have to be its centre of mass. Starts awake.
cj_body cc_add_body(cc_court *court, cc_layer layer, const cc_part *parts, uint32_t count, cj_vec3 position, cj_quat rotation,
                    cc_material material);
cj_body cc_add_feet(cc_court *court, float radius, cj_vec3 position, float friction);
/// Reaches `position` in the next step.
void cc_move_feet(cc_court *court, cj_body feet, cj_vec3 position);

cj_state cc_get(const cc_court *court, cj_body body);
cj_vec3 cc_centre_of_mass(const cc_court *court, cj_body body);
/// Keeps the velocity.
void cc_place(cc_court *court, cj_body body, cj_vec3 position, cj_quat rotation);
/// Velocity of the centre of mass. Wakes the body.
void cc_push(cc_court *court, cj_body body, cj_vec3 velocity, cj_vec3 spin);
void cc_set_damping(cc_court *court, cj_body body, float linear, float angular);

#ifdef __cplusplus
}
#endif
#endif
