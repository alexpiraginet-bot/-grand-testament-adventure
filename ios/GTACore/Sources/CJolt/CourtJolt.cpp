#include "CourtJolt.h"

#include <Jolt/Jolt.h>

#include <Jolt/Core/JobSystemSingleThreaded.h>
#include <Jolt/Core/TempAllocator.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Collision/BroadPhase/BroadPhaseLayer.h>
#include <Jolt/Physics/Collision/Shape/BoxShape.h>
#include <Jolt/Physics/Collision/Shape/CylinderShape.h>
#include <Jolt/Physics/Collision/Shape/SphereShape.h>
#include <Jolt/Physics/Collision/Shape/StaticCompoundShape.h>
#include <Jolt/Physics/PhysicsSettings.h>
#include <Jolt/Physics/PhysicsSystem.h>

#include <algorithm>
#include <new>

using namespace JPH;

namespace {

// A coin is 5.2 mm thick: Jolt's usual 2 cm of tolerance would swallow it.
constexpr float kConvexRadius = 0.003f;
constexpr float kPenetrationSlop = 0.0004f;
constexpr float kSpeculativeDistance = 0.004f;
constexpr float kMinBounceSpeed = 0.2f;
// Rapier waits this long too. Jolt's half second would freeze a table that hangs at its point of balance.
constexpr float kSecondsBeforeSleep = 2.0f;

constexpr BroadPhaseLayer kStill(0);
constexpr BroadPhaseLayer kMoving(1);

Vec3 vec(cj_vec3 v) { return Vec3(v.x, v.y, v.z); }
RVec3 point(cj_vec3 v) { return RVec3(v.x, v.y, v.z); }
Quat quat(cj_quat q) { return Quat(q.x, q.y, q.z, q.w).Normalized(); }
cj_vec3 plain(Vec3Arg v) { return {v.GetX(), v.GetY(), v.GetZ()}; }

class Layers final : public BroadPhaseLayerInterface {
public:
    uint GetNumBroadPhaseLayers() const override { return 2; }
    BroadPhaseLayer GetBroadPhaseLayer(ObjectLayer layer) const override { return layer == CC_STONE ? kStill : kMoving; }
#if defined(JPH_EXTERNAL_PROFILE) || defined(JPH_PROFILE_ENABLED)
    const char *GetBroadPhaseLayerName(BroadPhaseLayer layer) const override { return layer == kStill ? "still" : "moving"; }
#endif
};

class LayerVsBroad final : public ObjectVsBroadPhaseLayerFilter {
public:
    bool ShouldCollide(ObjectLayer layer, BroadPhaseLayer broad) const override {
        return broad == kMoving || layer == CC_FURNITURE || layer == CC_COIN;
    }
};

class LayerPairs final : public ObjectLayerPairFilter {
public:
    bool ShouldCollide(ObjectLayer a, ObjectLayer b) const override {
        if (a > b) std::swap(a, b);
        return b == CC_FEET ? a == CC_COIN : b != CC_STONE;
    }
};

// The original engine averages both materials.
float friction(const Body &a, const SubShapeID &, const Body &b, const SubShapeID &) { return 0.5f * (a.GetFriction() + b.GetFriction()); }
float restitution(const Body &a, const SubShapeID &, const Body &b, const SubShapeID &) {
    return 0.5f * (a.GetRestitution() + b.GetRestitution());
}

Ref<ConvexShapeSettings> solid(const cc_part &p) {
    const float thin = p.round ? std::min(p.half.x, p.half.y) : std::min({p.half.x, p.half.y, p.half.z});
    const float edge = std::min(kConvexRadius, 0.2f * thin);
    Ref<ConvexShapeSettings> s;
    if (p.round) s = new CylinderShapeSettings(p.half.y, p.half.x, edge);
    else s = new BoxShapeSettings(vec(p.half), edge);
    s->SetDensity(p.density);
    return s;
}

} // namespace

struct cc_court {
    Layers layers;
    LayerVsBroad broad;
    LayerPairs pairs;
    TempAllocatorImplWithMallocFallback scratch{4 * 1024 * 1024};
    JobSystemSingleThreaded jobs{cMaxPhysicsJobs};
    PhysicsSystem system;
    float step = 0;

    BodyInterface &bodies() { return system.GetBodyInterfaceNoLock(); }
    const BodyInterface &bodies() const { return system.GetBodyInterfaceNoLock(); }

    /// Jolt multiplies the speed by 1 − damping × dt.
    float damping(float rapier) const { return rapier / (1 + rapier * step); }

    cj_body add(const BodyCreationSettings &settings, EActivation activation) {
        const BodyID id = bodies().CreateAndAddBody(settings, activation);
        return id.IsInvalid() ? CJ_NO_BODY : id.GetIndexAndSequenceNumber();
    }
};

extern "C" {

cc_court *cc_create(uint32_t max_bodies, float gravity, float step) {
    // The registry of shape types belongs to CJolt.cpp, which fills it when the first shape is asked for.
    cj_shape_release(cj_shape_box({1, 1, 1}));
    cc_court *c = new (std::nothrow) cc_court();
    if (!c) return nullptr;
    c->step = step;
    c->system.Init(max_bodies, 1, 16384, 8192, c->layers, c->broad, c->pairs);
    PhysicsSettings s;
    s.mPenetrationSlop = kPenetrationSlop;
    s.mSpeculativeContactDistance = kSpeculativeDistance;
    s.mMinVelocityForRestitution = kMinBounceSpeed;
    s.mTimeBeforeSleep = kSecondsBeforeSleep;
    s.mMaxInFlightBodyPairs = 8192;
    s.mUseLargeIslandSplitter = false;
    c->system.SetPhysicsSettings(s);
    c->system.SetGravity(Vec3(0, gravity, 0));
    c->system.SetCombineFriction(friction);
    c->system.SetCombineRestitution(restitution);
    return c;
}

void cc_destroy(cc_court *c) {
    if (!c) return;
    BodyIDVector all;
    c->system.GetBodies(all);
    for (const BodyID &id : all) {
        c->bodies().RemoveBody(id);
        c->bodies().DestroyBody(id);
    }
    delete c;
}

bool cc_step(cc_court *c) { return c->system.Update(c->step, 1, &c->scratch, &c->jobs) == EPhysicsUpdateError::None; }

void cc_add_stone(cc_court *c, cc_part part, float friction) {
    BodyCreationSettings s(solid(part), point(part.at), Quat::sIdentity(), EMotionType::Static, CC_STONE);
    s.mFriction = friction;
    s.mRestitution = 0;
    c->add(s, EActivation::DontActivate);
}

cj_body cc_add_body(cc_court *c, cc_layer layer, const cc_part *parts, uint32_t count, cj_vec3 position, cj_quat rotation,
                    cc_material m) {
    Ref<ShapeSettings> shape;
    if (count == 1) {
        shape = solid(parts[0]);
    } else {
        Ref<StaticCompoundShapeSettings> planks = new StaticCompoundShapeSettings();
        for (uint32_t i = 0; i < count; ++i) planks->AddShape(vec(parts[i].at), Quat::sIdentity(), solid(parts[i]));
        shape = planks;
    }
    if (shape->Create().HasError()) return CJ_NO_BODY;
    BodyCreationSettings s(shape, point(position), quat(rotation), EMotionType::Dynamic, ObjectLayer(layer));
    s.mMotionQuality = m.swept ? EMotionQuality::LinearCast : EMotionQuality::Discrete;
    s.mFriction = m.friction;
    s.mRestitution = m.restitution;
    s.mLinearDamping = c->damping(m.linear_damping);
    s.mAngularDamping = c->damping(m.angular_damping);
    return c->add(s, EActivation::Activate);
}

cj_body cc_add_feet(cc_court *c, float radius, cj_vec3 position, float friction) {
    BodyCreationSettings s(new SphereShape(radius), point(position), Quat::sIdentity(), EMotionType::Kinematic, CC_FEET);
    s.mFriction = friction;
    s.mRestitution = 0;
    return c->add(s, EActivation::DontActivate);
}

void cc_move_feet(cc_court *c, cj_body feet, cj_vec3 position) {
    c->bodies().MoveKinematic(BodyID(feet), point(position), Quat::sIdentity(), c->step);
}

cj_state cc_get(const cc_court *c, cj_body body) {
    const BodyID id(body);
    const BodyInterface &bodies = c->bodies();
    RVec3 p;
    Quat q;
    Vec3 v, spin;
    bodies.GetPositionAndRotation(id, p, q);
    bodies.GetLinearAndAngularVelocity(id, v, spin);
    return {plain(Vec3(p)), {q.GetX(), q.GetY(), q.GetZ(), q.GetW()}, plain(v), plain(spin), bodies.IsActive(id)};
}

cj_vec3 cc_centre_of_mass(const cc_court *c, cj_body body) { return plain(Vec3(c->bodies().GetCenterOfMassPosition(BodyID(body)))); }

void cc_place(cc_court *c, cj_body body, cj_vec3 position, cj_quat rotation) {
    // `BodyInterface` would restart the wait before sleep, and coins under a table are given their height back all the time.
    BodyLockWrite lock(c->system.GetBodyLockInterfaceNoLock(), BodyID(body));
    if (lock.Succeeded()) lock.GetBody().SetPositionAndRotationInternal(point(position), quat(rotation), false);
}

void cc_push(cc_court *c, cj_body body, cj_vec3 velocity, cj_vec3 spin) {
    if (!c->bodies().IsActive(BodyID(body))) c->bodies().ActivateBody(BodyID(body));
    c->bodies().SetLinearAndAngularVelocity(BodyID(body), vec(velocity), vec(spin));
}

void cc_set_damping(cc_court *c, cj_body body, float linear, float angular) {
    BodyLockWrite lock(c->system.GetBodyLockInterfaceNoLock(), BodyID(body));
    if (!lock.Succeeded()) return;
    MotionProperties *motion = lock.GetBody().GetMotionProperties();
    motion->SetLinearDamping(c->damping(linear));
    motion->SetAngularDamping(c->damping(angular));
}

} // extern "C"
