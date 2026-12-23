"""Cloth of Blender that follows a guide: some vertices are held, more or less, at places that change with time. Real seconds at
60 frames a second. Everything comes back as numbers: frames × vertices × 3, in the frame of the app (y up)."""
import os, struct, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from base import *

FPS = 60
# A frame of the solver is not tied to the frames a second: gravity moves a thing 9,81 mm/frame², so this makes seconds of it.
PACE = math.sqrt(1000) / FPS


def _points(path, frames):
    """The places of the guide in a file that the modifier `Mesh Cache` reads."""
    with open(path, 'wb') as f:
        t, n, _ = frames.shape; f.write(struct.pack('<12siiffi', b'POINTCACHE2\0', 1, n, 1.0, 1.0, t)); f.write(to_blender(frames.reshape(-1, 3)).astype('<f4').tobytes())


def _keys(owner, name, values):
    """One key a frame, only where it changes."""
    values = np.asarray(values, float)
    for i, v in enumerate(values):
        if i in (0, len(values) - 1) or v != values[i - 1] or v != values[i + 1]: setattr(owner, name, float(v)); owner.keyframe_insert(name, frame=i + 1)
    # Straight lines between keys, or a ramp overshoots.
    def curves(d):
        a = d.animation_data.action
        for layer in a.layers:
            for strip in layer.strips:
                for bag in strip.channelbags: yield from bag.fcurves
    for c in curves(owner.id_data):
        for k in c.keyframe_points: k.interpolation = 'LINEAR'


def simulate(P, F, guide=None, rest=None, holds=(), frames=60, bodies=(), moving=(), air=1.0, gravity=1.0, mass=.3, stretch=40, squeeze=None, shear=6, bend=.1, damping=5, quality=8, grip=1.0,
             friction=12, self_hit=None, pressure=0, fluid=0, shrink=None, gap=.008, wind=(), ground=True, keep=None, springs=None, volume=None, damp_bend=.5):
    """`holds`: pairs of (how much of each vertex, how much in each frame). `bodies` stand still, `moving` are (P, F, frames × n × 3)."""
    clear(); s = bpy.context.scene; s.render.fps = FPS; s.frame_end = frames; files = []
    def cached(o, X):
        p = tempfile.mktemp('.pc2'); _points(p, X); files.append(p); m = o.modifiers.new('guia', 'MESH_CACHE'); m.cache_format = 'PC2'; m.filepath = p; m.frame_start = 1; m.interpolation = 'NONE'
    if ground: floor(0, 14)
    for b in bodies: solid(*b, thick=.006)
    for BP, BF, X in moving:
        o = thing('corpo', BP, BF); cached(o, X); o.modifiers.new('c', 'COLLISION'); o.collision.thickness_outer = .006; o.collision.cloth_friction = 30; o.collision.use_culling = False
    o = thing('pano', P, F)
    if rest is not None:
        o.shape_key_add(name='Basis'); k = o.shape_key_add(name='rest'); k.data.foreach_set('co', to_blender(rest).reshape(-1)); k.value = 0
    if guide is not None: cached(o, guide)
    if len(holds):
        o.vertex_groups.new(name='pins')
        for i, (w, a) in enumerate(holds):
            g = o.vertex_groups.new(name=f'h{i}')
            for v, k in enumerate(w):
                if k > 0: g.add([v], float(k), 'REPLACE')
            m = o.modifiers.new(f'h{i}', 'VERTEX_WEIGHT_MIX'); m.vertex_group_a = 'pins'; m.vertex_group_b = f'h{i}'; m.default_weight_a = m.default_weight_b = 0; m.mix_mode = 'ADD'; m.mix_set = 'ALL'
            _keys(m, 'mask_constant', np.broadcast_to(a, frames))
    if shrink is not None:
        g = o.vertex_groups.new(name='shrink')
        for v, k in enumerate(shrink):
            if k > .01: g.add([v], float(k), 'REPLACE')
    m = o.modifiers.new('cloth', 'CLOTH'); c = m.settings; c.time_scale = PACE; c.quality, c.mass = quality, mass
    c.tension_stiffness, c.compression_stiffness, c.shear_stiffness, c.bending_stiffness = stretch, stretch if squeeze is None else squeeze, shear, bend
    c.tension_damping = c.compression_damping = c.shear_damping = damping; c.bending_damping = damp_bend
    if rest is not None: c.rest_shape_key = o.data.shape_keys.key_blocks['rest']
    if len(holds): c.vertex_group_mass = 'pins'; c.pin_stiffness = grip
    if shrink is not None: c.vertex_group_shrink = 'shrink'; c.shrink_min = 0; c.shrink_max = .9
    if pressure or fluid:
        c.use_pressure = True; c.uniform_pressure_force = pressure; c.fluid_density = fluid
        if volume: c.use_pressure_volume = True; c.target_volume = volume
    q = m.collision_settings; q.collision_quality = 4; q.distance_min = gap; q.friction = friction
    if self_hit: q.use_self_collision = True; q.self_distance_min = self_hit; q.self_friction = 6
    _keys(c, 'air_damping', np.broadcast_to(air, frames)); _keys(c.effector_weights, 'gravity', np.broadcast_to(gravity, frames))
    for w in wind:
        # `w`: where from, how strong in each frame, how uneven, seed, size of the gusts and kind.
        bpy.ops.object.effector_add(type=w.get('kind', 'WIND'), location=to_blender(np.array([w['at']], float))[0]); e = bpy.context.object
        d = np.array(w.get('to', (0, 0, 0)), float) - w['at']; e.rotation_euler = Vector(to_blender(d[None])[0]).to_track_quat('Z', 'Y').to_euler(); x = e.field; x.flow = w.get('flow', 0); x.noise = w.get('noise', 0); x.seed = w.get('seed', 1)
        if w.get('kind') == 'TURBULENCE': x.size = w.get('size', 1); x.use_global_coords = False
        _keys(x, 'strength', np.broadcast_to(w['strength'], frames))
        if 'path' in w:
            for f in range(frames): e.location = to_blender(w['path'][f][None])[0]; e.keyframe_insert('location', frame=f + 1)
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames; X = np.zeros((frames, len(P), 3), np.float32); a = np.zeros(len(P) * 3)
    for f in range(1, frames + 1):
        s.frame_set(f); e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); e.data.vertices.foreach_get('co', a); X[f - 1] = to_app(a.reshape(-1, 3))
    for p in files: os.remove(p)
    assert np.isfinite(X).all(), 'the cloth blew up'
    return X


def closed(X, start, period, lap):
    """A loop of `period` frames from `start`: its last `lap` frames turn into the ones before the start. The frame after the last is the first."""
    Y = X[start:start + period].copy()
    for i in range(lap):
        k = (i + 1) / (lap + 1); k = k * k * (3 - 2 * k); f = period - lap + i; Y[f] = mix(Y[f], X[start - lap + i], k)
    return Y
