#include "CJolt.h"

#include <Jolt/Jolt.h>

#include <Jolt/Core/Factory.h>
#include <Jolt/Core/JobSystemSingleThreaded.h>
#include <Jolt/Core/TempAllocator.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Collision/BroadPhase/BroadPhaseLayer.h>
#include <Jolt/Physics/Collision/CollideShape.h>
#include <Jolt/Physics/Collision/ContactListener.h>
#include <Jolt/Physics/Collision/Shape/BoxShape.h>
#include <Jolt/Physics/Collision/Shape/CapsuleShape.h>
#include <Jolt/Physics/Collision/Shape/ConvexHullShape.h>
#include <Jolt/Physics/Collision/Shape/MeshShape.h>
#include <Jolt/Physics/PhysicsSettings.h>
#include <Jolt/Physics/PhysicsSystem.h>
#include <Jolt/RegisterTypes.h>

#include <algorithm>
#include <mutex>
#include <new>
#include <vector>

#define CJ_TEXT_(x) #x
#define CJ_TEXT(x) CJ_TEXT_(x)

using namespace JPH;

namespace {

// Jolt's defaults suit crates of a metre. These objects start at 5 cm.
constexpr float kConvexRadius = 0.004f;
constexpr float kPenetrationSlop = 0.002f;
constexpr float kSpeculativeDistance = 0.01f;
constexpr float kMinBounceSpeed = 0.3f;
// An object pinned between the hero and a wall is let through him instead of through the wall.
constexpr float kHeroMaxDepth = 0.08f;
// Speculative contacts are reported before the shapes meet.
constexpr float kTouchGap = 0.004f;
// A world of 4096 bodies has room for 5400 nodes, and each body that enters alone takes one or two.
constexpr uint32_t kEntriesBeforeOrder = 1024;
constexpr uint64 kIgnoreHero = uint64(1) << 32;
constexpr uint64 kGround = uint64(1) << 33;

constexpr BroadPhaseLayer kStill(0);
constexpr BroadPhaseLayer kMoving(1);

Vec3 vec(cj_vec3 v) { return Vec3(v.x, v.y, v.z); }
RVec3 point(cj_vec3 v) { return RVec3(v.x, v.y, v.z); }
Quat quat(cj_quat q) { return Quat(q.x, q.y, q.z, q.w).Normalized(); }
cj_vec3 plain(Vec3Arg v) { return {v.GetX(), v.GetY(), v.GetZ()}; }

bool meets(ObjectLayer a, ObjectLayer b) {
    if (a > b) std::swap(a, b);
    switch (a) {
        case CJ_SOLID: case CJ_RESTING: return b == CJ_LOOSE;
        case CJ_LOOSE: return true;
        default: return false;
    }
}

class Layers final : public BroadPhaseLayerInterface {
public:
    uint GetNumBroadPhaseLayers() const override { return 2; }
    BroadPhaseLayer GetBroadPhaseLayer(ObjectLayer layer) const override { return layer == CJ_SOLID ? kStill : kMoving; }
#if defined(JPH_EXTERNAL_PROFILE) || defined(JPH_PROFILE_ENABLED)
    const char *GetBroadPhaseLayerName(BroadPhaseLayer layer) const override { return layer == kStill ? "still" : "moving"; }
#endif
};

class LayerVsBroad final : public ObjectVsBroadPhaseLayerFilter {
public:
    bool ShouldCollide(ObjectLayer layer, BroadPhaseLayer broad) const override {
        return broad == kMoving || layer == CJ_LOOSE;
    }
};

class LayerPairs final : public ObjectLayerPairFilter {
public:
    bool ShouldCollide(ObjectLayer a, ObjectLayer b) const override { return meets(a, b); }
};

bool person(const Body &b) { return b.GetObjectLayer() == CJ_PERSON || b.GetObjectLayer() == CJ_HERO; }

// The original engine averages both materials. People are slippery and never bounce anything.
float friction(const Body &a, const SubShapeID &, const Body &b, const SubShapeID &) {
    if (person(a) || person(b)) return std::min(a.GetFriction(), b.GetFriction());
    return 0.5f * (a.GetFriction() + b.GetFriction());
}
float restitution(const Body &a, const SubShapeID &, const Body &b, const SubShapeID &) {
    if (person(a) || person(b)) return std::min(a.GetRestitution(), b.GetRestitution());
    return 0.5f * (a.GetRestitution() + b.GetRestitution());
}

class Listener final : public ContactListener {
public:
    std::vector<cj_touch> touches;

    ValidateResult OnContactValidate(const Body &a, const Body &b, RVec3Arg, const CollideShapeResult &result) override {
        // Between a triangle of twelve metres and a thing of twenty centimetres that has just touched it the shortest way out comes out wrong now
        // and then, in one throw of four hundred: downwards. The thing was pushed through the ground and fell for ever. Nothing leaves the ground
        // that way; in the next step, a little deeper in it, the way is found.
        // The axis is the way of the second body.
        const float up = result.mPenetrationAxis.GetY();
        if (a.GetUserData() & kGround) return up < 0 ? ValidateResult::RejectContact : ValidateResult::AcceptContact;
        if (b.GetUserData() & kGround) return up > 0 ? ValidateResult::RejectContact : ValidateResult::AcceptContact;
        const Body *hero = a.GetObjectLayer() == CJ_HERO ? &a : b.GetObjectLayer() == CJ_HERO ? &b : nullptr;
        if (!hero) return ValidateResult::AcceptAllContactsForThisBodyPair;
        const Body &object = hero == &a ? b : a;
        if ((object.GetUserData() & kIgnoreHero) || result.mPenetrationDepth > kHeroMaxDepth)
            return ValidateResult::RejectAllContactsForThisBodyPair;
        return ValidateResult::AcceptAllContactsForThisBodyPair;
    }
    void OnContactAdded(const Body &a, const Body &b, const ContactManifold &m, ContactSettings &) override { note(a, b, m); }
    void OnContactPersisted(const Body &a, const Body &b, const ContactManifold &m, ContactSettings &) override { note(a, b, m); }

private:
    void note(const Body &a, const Body &b, const ContactManifold &m) {
        const bool first = a.GetObjectLayer() == CJ_PERSON;
        if ((!first && b.GetObjectLayer() != CJ_PERSON) || m.mPenetrationDepth < -kTouchGap) return;
        const cj_touch t = first ? cj_touch{uint32_t(a.GetUserData()), uint32_t(b.GetUserData())}
                                 : cj_touch{uint32_t(b.GetUserData()), uint32_t(a.GetUserData())};
        for (const cj_touch &o : touches)
            if (o.person == t.person && o.object == t.object) return;
        touches.push_back(t);
    }
};

// The registry of shape types belongs to the process, not to a world, and is never torn down.
void start() {
    static std::once_flag once;
    std::call_once(once, [] {
        RegisterDefaultAllocator();
        Factory::sInstance = new Factory();
        RegisterTypes();
    });
}

} // namespace

struct cj_shape {
    RefConst<Shape> shape;
};

struct cj_world {
    Layers layers;
    LayerVsBroad broad;
    LayerPairs pairs;
    Listener listener;
    TempAllocatorImplWithMallocFallback scratch{4 * 1024 * 1024};
    JobSystemSingleThreaded jobs{cMaxPhysicsJobs};
    PhysicsSystem system;

    BodyInterface &bodies() { return system.GetBodyInterfaceNoLock(); }
    const BodyInterface &bodies() const { return system.GetBodyInterfaceNoLock(); }

    /// Bodies that came in since the tree was in order, and the steps since the last of them. The tree gives the room of its old nodes back
    /// only in a step, and where nothing is loose there is none: whoever walked on for long enough closed the game, because the engine aborts
    /// when it has no node left.
    uint32_t entered = 0, steps = 0;
    void enter() {
        steps = 0;
        if (++entered < kEntriesBeforeOrder) return;
        entered = 0;
        system.OptimizeBroadPhase();
    }

    cj_body add(const BodyCreationSettings &settings) {
        enter();
        const BodyID id = bodies().CreateAndAddBody(settings, EActivation::DontActivate);
        return id.IsInvalid() ? CJ_NO_BODY : id.GetIndexAndSequenceNumber();
    }
};

static cj_shape *keep(const ShapeSettings &settings) {
    const ShapeSettings::ShapeResult result = settings.Create();
    if (result.HasError()) return nullptr;
    return new (std::nothrow) cj_shape{result.Get()};
}

extern "C" {

const char *cj_engine_version(void) {
    return CJ_TEXT(JPH_VERSION_MAJOR) "." CJ_TEXT(JPH_VERSION_MINOR) "." CJ_TEXT(JPH_VERSION_PATCH);
}

cj_world *cj_world_create(uint32_t max_bodies, float gravity) {
    start();
    cj_world *w = new (std::nothrow) cj_world();
    if (!w) return nullptr;
    w->system.Init(max_bodies, 1, 4096, 2048, w->layers, w->broad, w->pairs);
    PhysicsSettings s;
    s.mPenetrationSlop = kPenetrationSlop;
    s.mSpeculativeContactDistance = kSpeculativeDistance;
    s.mMinVelocityForRestitution = kMinBounceSpeed;
    s.mMaxInFlightBodyPairs = 4096;
    s.mUseLargeIslandSplitter = false;
    w->system.SetPhysicsSettings(s);
    w->system.SetGravity(Vec3(0, gravity, 0));
    w->system.SetCombineFriction(friction);
    w->system.SetCombineRestitution(restitution);
    w->system.SetContactListener(&w->listener);
    return w;
}

void cj_world_destroy(cj_world *w) {
    if (!w) return;
    BodyIDVector all;
    w->system.GetBodies(all);
    for (const BodyID &id : all) cj_remove(w, id.GetIndexAndSequenceNumber());
    delete w;
}

bool cj_world_step(cj_world *w, float dt) {
    w->listener.touches.clear();
    if (++w->steps > 3) w->entered = 0;
    return w->system.Update(dt, 1, &w->scratch, &w->jobs) == EPhysicsUpdateError::None;
}

uint32_t cj_world_awake(const cj_world *w) { return w->system.GetNumActiveBodies(EBodyType::RigidBody); }
uint32_t cj_world_bodies(const cj_world *w) { return w->system.GetNumBodies(); }

cj_shape *cj_shape_hull(const cj_vec3 *points, uint32_t count) {
    start();
    Array<Vec3> list;
    list.reserve(count);
    for (uint32_t i = 0; i < count; ++i) list.push_back(vec(points[i]));
    ConvexHullShapeSettings settings(list, kConvexRadius);
    settings.mHullTolerance = 1.0e-4f;
    settings.SetEmbedded();
    return keep(settings);
}

cj_shape *cj_shape_box(cj_vec3 half) {
    start();
    BoxShapeSettings settings(vec(half), std::min(kConvexRadius, 0.5f * std::min({half.x, half.y, half.z})));
    settings.SetEmbedded();
    return keep(settings);
}

void cj_shape_release(cj_shape *shape) { delete shape; }

cj_body cj_add_box(cj_world *w, cj_vec3 half, cj_vec3 position, cj_quat rotation, float friction, float restitution) {
    BoxShapeSettings box(vec(half), std::min(kConvexRadius, 0.5f * std::min({half.x, half.y, half.z})));
    box.SetEmbedded();
    const ShapeSettings::ShapeResult shape = box.Create();
    if (shape.HasError()) return CJ_NO_BODY;
    BodyCreationSettings s(shape.Get(), point(position), quat(rotation), EMotionType::Static, CJ_SOLID);
    s.mFriction = friction;
    s.mRestitution = restitution;
    return w->add(s);
}

cj_body cj_add_ground(cj_world *w, const cj_vec3 *vertices, uint32_t vertex_count, const uint32_t *indices,
                      uint32_t triangle_count, cj_vec3 origin, float friction, float restitution) {
    VertexList points;
    points.reserve(vertex_count);
    for (uint32_t i = 0; i < vertex_count; ++i) points.push_back(Float3(vertices[i].x, vertices[i].y, vertices[i].z));
    IndexedTriangleList triangles;
    triangles.reserve(triangle_count);
    for (uint32_t i = 0; i < triangle_count; ++i)
        triangles.push_back(IndexedTriangle(indices[3 * i], indices[3 * i + 1], indices[3 * i + 2], 0));
    MeshShapeSettings mesh(std::move(points), std::move(triangles));
    mesh.SetEmbedded();
    const ShapeSettings::ShapeResult shape = mesh.Create();
    if (shape.HasError()) return CJ_NO_BODY;
    BodyCreationSettings s(shape.Get(), point(origin), Quat::sIdentity(), EMotionType::Static, CJ_SOLID);
    s.mFriction = friction;
    s.mRestitution = restitution;
    s.mUserData = kGround;
    return w->add(s);
}

cj_body cj_add_person(cj_world *w, cj_layer layer, float radius, float height, cj_vec3 position, uint32_t tag) {
    const float half = std::max(0.001f, 0.5f * height - radius);
    BodyCreationSettings s(new CapsuleShape(half, radius), point(position), Quat::sIdentity(), EMotionType::Kinematic,
                           ObjectLayer(layer));
    s.mFriction = 0.08f;
    s.mRestitution = 0;
    s.mUserData = tag;
    return w->add(s);
}

cj_body cj_add_object(cj_world *w, const cj_shape *shape, cj_vec3 position, cj_quat rotation, cj_material m, uint32_t tag) {
    BodyCreationSettings s(shape->shape.GetPtr(), point(position), quat(rotation), EMotionType::Dynamic, CJ_RESTING);
    s.mMotionQuality = EMotionQuality::LinearCast;
    s.mEnhancedInternalEdgeRemoval = true;
    s.mFriction = m.friction;
    s.mRestitution = m.restitution;
    s.mGravityFactor = 0;
    s.mLinearDamping = m.linear_damping;
    s.mAngularDamping = m.angular_damping;
    s.mOverrideMassProperties = EOverrideMassProperties::CalculateInertia;
    s.mMassPropertiesOverride.mMass = m.mass;
    s.mUserData = tag;
    return w->add(s);
}

cj_body cj_add_fixture(cj_world *w, const cj_shape *shape, cj_vec3 position, cj_quat rotation, float friction,
                       float restitution) {
    BodyCreationSettings s(shape->shape.GetPtr(), point(position), quat(rotation), EMotionType::Static, CJ_SOLID);
    s.mFriction = friction;
    s.mRestitution = restitution;
    return w->add(s);
}

void cj_remove(cj_world *w, cj_body body) {
    const BodyID id(body);
    if (w->bodies().IsAdded(id)) w->bodies().RemoveBody(id);
    w->bodies().DestroyBody(id);
}

void cj_move_solid(cj_world *w, cj_body body, cj_vec3 position, cj_quat rotation) {
    const BodyID id(body);
    BodyInterface &bodies = w->bodies();
    AABox reach = bodies.GetTransformedShape(id).GetWorldSpaceBounds();
    bodies.SetPositionAndRotation(id, point(position), quat(rotation), EActivation::DontActivate);
    reach.Encapsulate(bodies.GetTransformedShape(id).GetWorldSpaceBounds());
    reach.ExpandBy(Vec3::sReplicate(0.05f));
    bodies.ActivateBodiesInAABox(reach, SpecifiedBroadPhaseLayerFilter(kMoving), ObjectLayerFilter());
}

void cj_move_person(cj_world *w, cj_body body, cj_vec3 position, float dt) {
    w->bodies().MoveKinematic(BodyID(body), point(position), Quat::sIdentity(), dt);
}

void cj_teleport(cj_world *w, cj_body body, cj_vec3 position, cj_quat rotation) {
    w->bodies().SetPositionAndRotation(BodyID(body), point(position), quat(rotation), EActivation::DontActivate);
    if (w->bodies().GetMotionType(BodyID(body)) != EMotionType::Static)
        w->bodies().SetLinearAndAngularVelocity(BodyID(body), Vec3::sZero(), Vec3::sZero());
}

cj_state cj_get(const cj_world *w, cj_body body) {
    const BodyID id(body);
    const BodyInterface &bodies = w->bodies();
    RVec3 p;
    Quat q;
    Vec3 v, spin;
    bodies.GetPositionAndRotation(id, p, q);
    bodies.GetLinearAndAngularVelocity(id, v, spin);
    cj_state s;
    s.position = plain(Vec3(p));
    s.rotation = {q.GetX(), q.GetY(), q.GetZ(), q.GetW()};
    s.velocity = plain(v);
    s.spin = plain(spin);
    s.awake = bodies.IsActive(id);
    return s;
}

void cj_set_velocity(cj_world *w, cj_body body, cj_vec3 velocity, cj_vec3 spin) {
    w->bodies().SetLinearAndAngularVelocity(BodyID(body), vec(velocity), vec(spin));
}

void cj_impulse(cj_world *w, cj_body body, cj_vec3 impulse, cj_vec3 at) {
    w->bodies().AddImpulse(BodyID(body), vec(impulse), point(at));
}

void cj_loosen(cj_world *w, cj_body body) {
    const BodyID id(body);
    if (w->bodies().GetObjectLayer(id) != CJ_LOOSE) {
        w->bodies().SetObjectLayer(id, CJ_LOOSE);
        w->bodies().SetGravityFactor(id, 1);
        w->bodies().InvalidateContactCache(id);
    }
    w->bodies().ActivateBody(id);
}

void cj_set_enabled(cj_world *w, cj_body body, bool enabled) {
    const BodyID id(body);
    if (w->bodies().IsAdded(id) == enabled) return;
    if (enabled) w->enter(), w->bodies().AddBody(id, EActivation::DontActivate);
    else w->bodies().RemoveBody(id);
}

void cj_wake(cj_world *w, cj_body body) { w->bodies().ActivateBody(BodyID(body)); }
void cj_sleep(cj_world *w, cj_body body) { w->bodies().DeactivateBody(BodyID(body)); }

void cj_ignore_hero(cj_world *w, cj_body body, bool ignore) {
    const BodyID id(body);
    const uint64 data = w->bodies().GetUserData(id);
    const uint64 next = ignore ? data | kIgnoreHero : data & ~kIgnoreHero;
    if (next == data) return;
    w->bodies().SetUserData(id, next);
    w->bodies().InvalidateContactCache(id);
}

uint32_t cj_touches(const cj_world *w, cj_touch *out, uint32_t capacity) {
    const uint32_t n = uint32_t(w->listener.touches.size());
    for (uint32_t i = 0; i < std::min(n, capacity); ++i) out[i] = w->listener.touches[i];
    return n;
}

} // extern "C"
