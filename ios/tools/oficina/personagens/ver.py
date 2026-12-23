"""Pictures of a figure in Cycles, on the processor: the same cameras, light and floor for every version, so that two of them can be compared.
`blender -b --factory-startup -t 10 -P ver.py -- OUT.png FILE.glb view[,view…] [clip@seconds | standing | rest | pose:name] [width]`"""
import math, os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector
import figura, poses

# Eye and aim in metres, in the frame of the figure (x to his left, y up, front towards +z), field of view in degrees, picture size.
VIEWS = dict(
    frente=((.35, 1.35, 3.3), (0, .92, 0), 38, (620, 1000)), costas=((-.35, 1.75, -3.35), (0, .95, 0), 36, (620, 1000)), jogo=((0, 2.0, -3.0), (0, 1.32, 0), 52, (900, 900)),
    lado=((3.4, 1.35, .2), (0, .92, 0), 38, (620, 1000)), direita=((-3.4, 1.35, .2), (0, .92, 0), 38, (620, 1000)), face=((0, 1.62, .95), (0, 1.60, .05), 22, (800, 900)), rosto=((.16, 1.63, .72), (0, 1.60, .05), 30, (800, 900)), perfil=((.75, 1.62, .1), (0, 1.60, .03), 30, (800, 900)), nuca=((-.12, 1.68, -.95), (0, 1.52, 0), 34, (800, 900)),
    maos=((1.05, .86, .55), (.26, .86, .06), 24, (800, 900)), ombros=((-.45, 1.6, -1.25), (0, 1.28, 0), 34, (900, 900)), peito=((.2, 1.35, 1.2), (0, 1.22, 0), 34, (900, 900)), barra=((-.3, .55, -1.4), (0, .3, 0), 34, (900, 900)), pes=((.35, .45, 1.0), (0, .1, .05), 34, (900, 700)), tres=((2.2, 1.5, 2.5), (0, .92, 0), 38, (620, 1000)))


def stage(sun=(-.45, .72, .55), exposure=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = 64; s.cycles.use_denoising = True; s.cycles.denoiser = 'OPENIMAGEDENOISE'
    s.cycles.max_bounces = 4; s.render.threads_mode = 'FIXED'; s.render.threads = 10; s.view_settings.view_transform = 'AgX'; s.view_settings.look = 'AgX - Medium High Contrast'; s.view_settings.exposure = exposure; s.render.image_settings.file_format = 'PNG'; s.render.use_persistent_data = True
    w = bpy.data.worlds.new('sky'); s.world = w; w.use_nodes = True; n = w.node_tree.nodes; bg = n['Background']; bg.inputs[1].default_value = .75
    r = n.new('ShaderNodeValToRGB'); t = n.new('ShaderNodeTexCoord'); x = n.new('ShaderNodeSeparateXYZ'); w.node_tree.links.new(t.outputs['Generated'], x.inputs[0]); w.node_tree.links.new(x.outputs[2], r.inputs[0]); w.node_tree.links.new(r.outputs[0], bg.inputs[0])
    m = n.new('ShaderNodeMath'); m.operation = 'MULTIPLY_ADD'; m.inputs[1].default_value = .5; m.inputs[2].default_value = .5; w.node_tree.links.new(x.outputs[2], m.inputs[0]); w.node_tree.links.new(m.outputs[0], r.inputs[0])
    e = r.color_ramp.elements; e[0].position, e[0].color = .42, (.36, .28, .20, 1); e[1].position, e[1].color = .62, (.55, .70, .95, 1)
    l = bpy.data.lights.new('sun', 'SUN'); l.energy = 4.2; l.angle = .02; l.color = (1, .93, .82); o = bpy.data.objects.new('sun', l); d = Vector((sun[0], -sun[2], sun[1])); o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); s.collection.objects.link(o)
    f = bpy.data.meshes.new('floor'); f.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)]); o = bpy.data.objects.new('floor', f); m = bpy.data.materials.new('floor'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.42, .33, .23, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .95; f.materials.append(m); s.collection.objects.link(o)
    c = bpy.data.objects.new('camera', bpy.data.cameras.new('camera')); s.collection.objects.link(c); s.camera = c; return s


def picture(data, ending, colour):
    p = os.path.join(tempfile.mkdtemp(), 'map' + ending); open(p, 'wb').write(data); i = bpy.data.images.load(p); i.colorspace_settings.name = 'sRGB' if colour else 'Non-Color'; return i


def surface(fig, plain=False, relief=False):
    m = bpy.data.materials.new('skin'); m.use_nodes = True; t = m.node_tree; b = t.nodes['Principled BSDF']
    if plain: b.inputs['Base Color'].default_value = (.6, .58, .55, 1); b.inputs['Roughness'].default_value = .8; return m
    def tex(kind, colour): n = t.nodes.new('ShaderNodeTexImage'); n.image = picture(*fig.picture(kind), colour); return n
    c, o, n = tex('colour', True), tex('orm', False), tex('normal', False); s = t.nodes.new('ShaderNodeSeparateColor'); k = t.nodes.new('ShaderNodeNormalMap'); k.uv_map = 'uv'
    top = t.nodes.new('ShaderNodeMath'); top.operation = 'MAXIMUM'; top.inputs[1].default_value = .35   # the floor of the engine
    t.links.new(c.outputs[0], b.inputs['Base Color']); t.links.new(o.outputs[0], s.inputs[0]); t.links.new(s.outputs[1], top.inputs[0]); t.links.new(top.outputs[0], b.inputs['Roughness']); t.links.new(n.outputs[0], k.inputs[1]); t.links.new(k.outputs[0], b.inputs['Normal'])
    if relief: t.links.remove(b.inputs['Base Color'].links[0]); b.inputs['Base Color'].default_value = (.6, .58, .55, 1)
    return m


def body(name, P, N, UV, F, material):
    """App axes to Blender axes, with the normals of the file."""
    m = bpy.data.meshes.new(name); m.from_pydata(np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1).tolist(), [], F.tolist()); m.update()
    at = np.zeros(len(m.loops), int); m.loops.foreach_get('vertex_index', at)
    if UV is not None: l = m.uv_layers.new(name='uv'); q = UV[at].copy(); q[:, 1] = 1 - q[:, 1]; l.data.foreach_set('uv', q.reshape(-1))
    m.polygons.foreach_set('use_smooth', np.ones(len(m.polygons), bool)); m.normals_split_custom_set_from_vertices(np.stack([N[:, 0], -N[:, 2], N[:, 1]], 1).tolist())
    m.materials.append(material); o = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(o); return o


def pose_of(fig, words):
    if words == 'rest': return fig.rest()
    walk = next(c for c in fig.clips if 'walk' in c)
    if words == 'standing': return fig.standing(walk)
    if words.startswith('pose:'): return poses.make(fig, words[5:], walk)
    if words.startswith('idle') and not any('idle' in c for c in fig.clips): return fig.standing(walk)   # what the game does with a file that has none
    clip, t = words.split('@'); clip = next(c for c in fig.clips if clip in c); return fig.at(clip, float(t))


def shoot(scene, view, path, scale=1.0, drop=(0, 0, 0), samples=None):
    lamp = Vector((-.45, .55 if VIEWS[view][0][2] < 0 else -.55, .72)); bpy.data.objects['sun'].rotation_euler = lamp.to_track_quat('Z', 'Y').to_euler()   # over the shoulder of whoever looks
    eye, aim, fov, size = VIEWS[view]; c = scene.camera; e, a = Vector((eye[0] + drop[0], -eye[2] - drop[2], eye[1] + drop[1])), Vector((aim[0] + drop[0], -aim[2] - drop[2], aim[1] + drop[1])); c.location = e; c.rotation_euler = (e - a).to_track_quat('Z', 'Y').to_euler()
    c.data.sensor_fit = 'VERTICAL'; c.data.angle = math.radians(fov); c.data.clip_start = .02; scene.render.resolution_x, scene.render.resolution_y = int(size[0] * scale), int(size[1] * scale); scene.render.filepath = path
    if samples: scene.cycles.samples = samples
    bpy.ops.render.render(write_still=True)


def load(path): i = bpy.data.images.load(path, check_existing=False); a = np.zeros(i.size[0] * i.size[1] * 4, np.float32); i.pixels.foreach_get(a); a = a.reshape(i.size[1], i.size[0], 4)[::-1]; bpy.data.images.remove(i); return a


def save(path, a, quality=92):
    i = bpy.data.images.new('sheet', a.shape[1], a.shape[0]); b = np.ones((a.shape[0], a.shape[1], 4), np.float32); b[..., :3] = a[::-1, :, :3]; i.pixels.foreach_set(b.reshape(-1)); s = bpy.context.scene.render.image_settings; i.filepath_raw = path; i.file_format = 'JPEG' if path.endswith('.jpg') else 'PNG'; i.save(quality=quality); bpy.data.images.remove(i)


def row(pictures, gap=6):
    h = max(p.shape[0] for p in pictures); out = []
    for p in pictures:
        q = np.full((h, p.shape[1] + gap, 4), .08, np.float32); q[..., 3] = 1; q[:p.shape[0], :p.shape[1]] = p; out.append(q)
    return np.concatenate(out, 1)


def facing(fig, P):
    """Turns the figure so that it looks towards +z, and puts the soles on the floor."""
    w = fig.world(fig.rest()); d = w[fig.find('RightToeBase')][2, 3] - w[fig.find('RightFoot')][2, 3]; s = 1 if d > 0 else -1; return P * [s, 1, s]


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; out, files, views = a[0], a[1].split(','), a[2].split(','); words = a[3] if len(a) > 3 else 'standing'; scale = float(a[4]) if len(a) > 4 else 1.0; plain = len(a) > 5 and a[5] == 'barro'; relief = len(a) > 5 and a[5] == 'relevo'
    figs = [figura.Figure(f) for f in files]; sheet = []
    s = stage()
    for k, fig in enumerate(figs):
        mat = surface(fig, plain, relief); shots = []
        for one in words.split(','):
            P, N = fig.posed(pose_of(fig, one)); P, N = facing(fig, P), facing(fig, N); P[:, 1] -= P[:, 1].min(); o = body('b', P, N, fig.UV, fig.F, mat)
            for v in views: p = os.path.join(tempfile.gettempdir(), f'v{os.getpid()}.png'); shoot(s, v, p, scale); shots.append(load(p))
            bpy.data.objects.remove(o)
        sheet.append(row(shots))
    w = max(r.shape[1] for r in sheet); save(out, np.concatenate([np.pad(r, ((0, 6), (0, w - r.shape[1]), (0, 0))) for r in sheet], 0)); print('FEITO', out)
