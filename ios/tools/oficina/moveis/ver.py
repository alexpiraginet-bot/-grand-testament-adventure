"""Pictures of what moves: a stage of sand, a sun and a camera in Cycles on the CPU, and frames put side by side."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tecido import *
import folha

PICTURES = os.environ.get('TEX', '')
_folha_material = folha.material


class Stage:
    def __init__(self, eye, look, wide=36, size=(640, 480), samples=24, ground=(.36, .29, .2), sun=(.85, .12, .75), water=None):
        clear(); s = self.scene = bpy.context.scene; r = s.render; r.engine = 'CYCLES'; s.cycles.device = 'CPU'; r.threads_mode = 'FIXED'; r.threads = 10; s.cycles.samples = samples; s.cycles.use_denoising = True; s.cycles.max_bounces = 3
        s.cycles.transparent_max_bounces = 24; s.cycles.seed = 1; r.resolution_x, r.resolution_y = size; r.use_persistent_data = True; s.view_settings.view_transform = 'AgX'; r.image_settings.file_format = 'PNG'
        g = thing('chao', [[-60, 0, -60], [60, 0, -60], [60, 0, 60], [-60, 0, 60]], [[0, 3, 2], [0, 2, 1]]); g.data.materials.append(self.plain('chao', ground))
        w = bpy.data.worlds.new('ceu'); s.world = w; w.use_nodes = True; b = w.node_tree.nodes['Background']; b.inputs[0].default_value = (.5, .66, .95, 1); b.inputs[1].default_value = .8
        l = bpy.data.lights.new('sol', 'SUN'); l.energy = 4.2; l.angle = .012; l.color = (1, .88, .7); o = bpy.data.objects.new('sol', l); s.collection.objects.link(o); o.rotation_euler = sun
        c = bpy.data.cameras.new('c'); c.lens = wide; self.camera = o = bpy.data.objects.new('c', c); s.collection.objects.link(o); s.camera = o; self.aim(eye, look); self.things = {}
        if water is not None:
            q = thing('agua', [[-60, water, -60], [60, water, -60], [60, water, 60], [-60, water, 60]], [[0, 3, 2], [0, 2, 1]]); m = self.plain('agua', (.55, .75, .72), .03); m.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = .16; q.data.materials.append(m); q.visible_shadow = False

    def aim(self, eye, look):
        a, b = (Vector(to_blender(np.array([p], float))[0]) for p in (eye, look)); self.camera.location = a; self.camera.rotation_euler = (b - a).to_track_quat('-Z', 'Y').to_euler()

    def plain(self, name, color, rough=1.0):
        m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough; return m

    def put(self, name, P, F, UV=None, C=None, material='jute', dye=None):
        """The thing `name`, new or moved."""
        o = self.things.get(name)
        if o is not None and len(o.data.vertices) != len(P): bpy.data.objects.remove(o); o = None
        if o is None:
            o = self.things[name] = thing(name, P, F, UV); m = o.data
            if C is not None: c = m.attributes.new('cor', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.concatenate([C, np.ones((len(P), 1))], 1).astype(np.float32).reshape(-1))
            m.materials.append(_folha_material(material, PICTURES, dye) if isinstance(material, str) else material); m.polygons.foreach_set('use_smooth', np.ones(len(m.polygons), bool))
        else: o.data.vertices.foreach_set('co', to_blender(P).astype(np.float32).reshape(-1)); o.data.update()
        return o

    def drop(self, name):
        o = self.things.pop(name, None)
        if o is not None: bpy.data.objects.remove(o)

    def shot(self, path):
        self.scene.render.filepath = path; bpy.ops.render.render(write_still=True); return path


def pixels(path):
    i = bpy.data.images.load(path); a = np.zeros(i.size[0] * i.size[1] * 4, np.float32); i.pixels.foreach_get(a); a = a.reshape(i.size[1], i.size[0], 4)[::-1, :, :3]; bpy.data.images.remove(i); return a


def board(paths, columns, out, gap=6):
    """Pictures in rows, one JPEG."""
    A = [pixels(p) for p in paths]; h, w = A[0].shape[:2]; rows = -(-len(A) // columns); B = np.ones((rows * (h + gap) - gap, columns * (w + gap) - gap, 4), np.float32)
    for i, a in enumerate(A): y, x = (i // columns) * (h + gap), (i % columns) * (w + gap); B[y:y + h, x:x + w, :3] = a
    i = bpy.data.images.new('b', B.shape[1], B.shape[0]); i.pixels.foreach_set(B[::-1].reshape(-1)); i.file_format = 'JPEG'; i.filepath_raw = out; i.save(quality=90)
    for p in paths: os.remove(p)
    print('IMAGEM', out, B.shape[1], 'x', B.shape[0])
