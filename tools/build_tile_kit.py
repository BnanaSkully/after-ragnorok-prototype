# Builds new hex tiles for After Ragnarok from Nathan's existing tile models.
# Run with Blender 5.3 (or pip's bpy 5.3):
#   blender -b -P tools/build_tile_kit.py -- <repo> <outdir> [names,comma,separated]
# Each tile is remade from Nathan's own tiles in assets/models/tiles, with a fixed seed,
# so it comes out the same every run. Then copy the .glb files into assets/models/tiles
# and run tools/glb_strip_icc.py on them.
import bpy, bmesh, sys, math, random, os
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index('--') + 1:]
REPO, OUT = args[0], args[1]
ONLY = args[2].split(',') if len(args) > 2 else None
TILES = os.path.join(REPO, 'assets/models/tiles')
TEX = os.path.join(REPO, 'concept_art/terrain') # dead_ground.jpg, dead_embers.jpg (made from Cracked Emberstone Lava Ground-1.png)
R = 0.98
A = R * math.sqrt(3) / 2


def inside_hex(x, y, inset=0.0):
    a = A - inset
    return abs(x) <= a and abs(x) / 2 + abs(y) * math.sqrt(3) / 2 <= a


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TILES, name + '.glb'))
    return [o for o in bpy.data.objects if o not in before]


def ground_of(objs):
    return next(o for o in objs if o.type == 'MESH' and 'tile' in o.name.lower())


def mat_index(obj, name):
    for i, m in enumerate(obj.data.materials):
        if m and m.name.startswith(name):
            return i
    return -1


def split_tufts(ground):
    """Moves the tuft faces into their own object, returns it (or None)."""
    idx = next((i for i, m in enumerate(ground.data.materials) if m and 'tuft' in m.name.lower()), -1)
    if idx < 0:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    ground.select_set(True)
    bpy.context.view_layer.objects.active = ground
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    ground.active_material_index = idx
    bpy.ops.object.material_slot_select()
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    tufts = [o for o in bpy.context.selected_objects if o != ground][0]
    tufts.name = 'Tufts'
    return tufts


def top_z(ground, x, y):
    ok, loc, n, i = ground.ray_cast(Vector((x, y, 5)), Vector((0, 0, -1)))
    return loc.z if ok else None


def random_spot(rng, rmin, rmax, inset=0.12, taken=(), gap=0.0):
    for _ in range(400):
        ang = rng.uniform(0, math.tau)
        r = math.sqrt(rng.uniform(rmin * rmin, rmax * rmax))
        x, y = math.cos(ang) * r, math.sin(ang) * r
        if not inside_hex(x, y, inset):
            continue
        if any((Vector((x, y)) - Vector(t)).length < gap for t in taken):
            continue
        return x, y
    return None


def rescatter_tufts(tufts, ground, rng, rmin=0.2, rmax=0.95, keep=1.0):
    bm = bmesh.new()
    bm.from_mesh(tufts.data)
    bm.verts.ensure_lookup_table()
    seen, islands = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, isl = [v], []
        seen.add(v)
        while stack:
            cur = stack.pop()
            isl.append(cur)
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        islands.append(isl)
    # blades that stand together form one tuft: group them by distance
    cents = [sum((v.co for v in isl), Vector()) / len(isl) for isl in islands]
    parent = list(range(len(islands)))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for i in range(len(cents)):
        for j in range(i + 1, len(cents)):
            if (cents[i].xy - cents[j].xy).length < 0.045:
                parent[find(i)] = find(j)
    groups = {}
    for i, isl in enumerate(islands):
        groups.setdefault(find(i), []).extend(isl)
    islands = list(groups.values())
    dead = []
    for isl in islands:
        if rng.random() > keep:
            dead.extend(isl)
            continue
        c = sum((v.co for v in isl), Vector()) / len(isl)
        low = min(v.co.z for v in isl)
        spot = random_spot(rng, rmin, rmax)
        z = top_z(ground, *spot)
        if z is None:
            continue
        rot = Matrix.Rotation(rng.uniform(0, math.tau), 3, 'Z')
        s = rng.uniform(0.85, 1.15)
        for v in isl:
            d = rot @ ((v.co - Vector((c.x, c.y, low))) * s)
            v.co = Vector((spot[0], spot[1], z - 0.01)) + d
    if dead:
        bmesh.ops.delete(bm, geom=list(set(dead)), context='VERTS')
    bm.to_mesh(tufts.data)
    bm.free()
    print('  tufts:', len(islands))


def place_on(obj, ground, x, y, sink=0.01, spin=None, rng=None):
    z = top_z(ground, x, y)
    # the object's lowest point sits on the ground
    low = min((obj.matrix_world @ Vector(c)).z for c in obj.bound_box) - obj.location.z
    obj.location = Vector((x, y, z - low - sink))
    if spin is not None:
        obj.rotation_euler.z = spin


def boulders(scale_range, count, rng, ground, taken, gap, rmin=0.35, rmax=0.85):
    """Copies of Nathan's hill boulders, smaller, scattered."""
    objs = load('hills')
    src = [o for o in objs if o.name.startswith('Boulder')]
    for o in objs:
        if o not in src:
            bpy.data.objects.remove(o)
    out = []
    for i in range(count):
        b = rng.choice(src).copy()
        b.parent = None
        bpy.context.collection.objects.link(b)
        b.location = (0, 0, 0)
        s = rng.uniform(*scale_range)
        b.scale = (b.scale[0] * s, b.scale[1] * s, b.scale[2] * s * rng.uniform(0.8, 1.0))
        b.rotation_euler.z = rng.uniform(0, math.tau)
        bpy.context.view_layer.update()
        spot = random_spot(rng, rmin, rmax, 0.2, taken, gap)
        if spot is None:
            bpy.data.objects.remove(b)
            continue
        taken.append(spot)
        place_on(b, ground, *spot, sink=0.03 * s)
        out.append(b)
    for o in src:
        bpy.data.objects.remove(o)
    return out


def shrink_images(limit=1024):
    for im in bpy.data.images:
        if im.size[0] > limit or im.size[1] > limit:
            im.scale(limit, limit)
            im.pack()


def export(name):
    shrink_images()
    path = os.path.join(OUT, name + '.glb')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_image_format='JPEG', export_jpeg_quality=85, export_apply=True)
    print('wrote', path)


def image(path):
    return bpy.data.images.load(path, check_existing=True)


def set_base_image(mat, img):
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE':
            n.image = img


# --- tiles ----------------------------------------------------------------------

def hills_living():
    fresh()
    objs = load('hills')
    g = ground_of(objs)
    grass = image(os.path.join(REPO, 'concept_art/terrain/Meshy_AI_Tileable Northern Grassland.png'))
    for m in g.data.materials:
        if m.name.startswith('Ash ground'):
            set_base_image(m, grass)
            m.name = 'Hills grass'
        elif m.name.startswith('Ash tuft'):
            m.name = 'Plains tuft'
    export('hills_living')


def plains_variant(src, name, seed, stones):
    fresh()
    rng = random.Random(seed)
    objs = load(src)
    g = ground_of(objs)
    t = split_tufts(g)
    if t:
        rescatter_tufts(t, g, rng, keep=rng.uniform(0.75, 1.0))
    taken = []
    if stones:
        boulders((0.4, 0.6), stones, rng, g, taken, 0.35)
    export(name)


def forest_variant(src, name, seed, trees, clearing, stones=0):
    """trees: how many to keep; clearing: (angle, radius) of an open patch, or None."""
    fresh()
    rng = random.Random(seed)
    objs = load(src)
    g = ground_of(objs)
    t = split_tufts(g)
    if t:
        rescatter_tufts(t, g, rng, keep=0.8)
    ts = [o for o in objs if o.name.startswith('Tree')]
    rng.shuffle(ts)
    taken = []
    keep = ts[:trees]
    for o in ts[trees:]:
        bpy.data.objects.remove(o)
    cl = None
    if clearing:
        cl = Vector((math.cos(clearing[0]), math.sin(clearing[0]))) * 0.45
    for o in keep:
        for _ in range(200):
            spot = random_spot(rng, 0.22, 0.88, 0.14, taken, 0.17)
            if spot and (cl is None or (Vector(spot) - cl).length > clearing[1]):
                break
        taken.append(spot)
        s = rng.uniform(0.85, 1.2)
        o.scale = (s, s, s)
        o.rotation_euler.z = rng.uniform(0, math.tau)
        bpy.context.view_layer.update()
        place_on(o, g, *spot, sink=0.01)
    if stones:
        boulders((0.4, 0.55), stones, rng, g, taken, 0.3, 0.3, 0.8)
    export(name)


def charcoal_material():
    m = bpy.data.materials.new('Charred wood')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.045, 0.038, 0.034, 1)
    b.inputs['Roughness'].default_value = 0.95
    return m


def ember_material():
    m = bpy.data.materials.new('Ember tips')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.2, 0.05, 0.02, 1)
    b.inputs['Emission Color'].default_value = (1.0, 0.32, 0.06, 1)
    b.inputs['Emission Strength'].default_value = 1.5
    return m


def stump(rng, char, ember, height, radius):
    """A burnt, snapped-off trunk: a tapered 7-sided post with a jagged top."""
    bm = bmesh.new()
    sides = 7
    rings = [(0.0, radius * 1.25), (height * 0.15, radius), (height * 0.75, radius * 0.8)]
    vs = []
    for z, r in rings:
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            rr = r * rng.uniform(0.88, 1.08)
            ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)))
        vs.append(ring)
    top = []
    for i in range(sides):
        a = math.tau * i / sides
        rr = radius * 0.7
        top.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, height * rng.uniform(0.8, 1.15))))
    vs.append(top)
    for k in range(len(vs) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]))
    tip = bm.verts.new((rng.uniform(-0.2, 0.2) * radius, rng.uniform(-0.2, 0.2) * radius, height * 0.85))
    tip_faces = []
    for i in range(sides):
        tip_faces.append(bm.faces.new((top[i], top[(i + 1) % sides], tip)))
    me = bpy.data.meshes.new('Stump')
    bm.to_mesh(me)
    bm.free()
    me.materials.append(char)
    me.materials.append(ember)
    for p in me.polygons[-sides:]:
        p.material_index = 1 if rng.random() < 0.6 else 0
    for p in me.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new('Stump', me)
    bpy.context.collection.objects.link(o)
    return o


def log(rng, char, length, radius):
    bpy.ops.mesh.primitive_cylinder_add(vertices=7, radius=radius, depth=length)
    o = bpy.context.active_object
    o.name = 'Fallen log'
    o.rotation_euler = (math.pi / 2, 0, rng.uniform(0, math.tau))
    o.data.materials.append(char)
    return o


def dead_land():
    fresh()
    rng = random.Random(7)
    objs = load('plains')
    g = ground_of(objs)
    t = split_tufts(g)
    if t:
        rescatter_tufts(t, g, rng, keep=0.2)
    m = next(m for m in g.data.materials if m.name.startswith('Ash ground'))
    m.name = 'Dead ground'
    nt = m.node_tree
    tex = next(n for n in nt.nodes if n.type == 'TEX_IMAGE')
    tex.image = image(os.path.join(TEX, 'dead_ground.jpg'))
    em = nt.nodes.new('ShaderNodeTexImage')
    em.image = image(os.path.join(TEX, 'dead_embers.jpg'))
    uv = tex.inputs['Vector'].links[0].from_socket if tex.inputs['Vector'].is_linked else None
    if uv:
        nt.links.new(uv, em.inputs['Vector'])
    bsdf = nt.nodes['Principled BSDF']
    nt.links.new(em.outputs['Color'], bsdf.inputs['Emission Color'])
    bsdf.inputs['Emission Strength'].default_value = 0.6
    char, ember = charcoal_material(), ember_material()
    taken = []
    for i in range(6):
        spot = random_spot(rng, 0.3, 0.85, 0.16, taken, 0.2)
        if not spot:
            continue
        taken.append(spot)
        s = stump(rng, char, ember, rng.uniform(0.12, 0.28), rng.uniform(0.045, 0.07))
        s.rotation_euler = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, math.tau))
        bpy.context.view_layer.update()
        place_on(s, g, *spot, sink=0.015)
    for i in range(2):
        spot = random_spot(rng, 0.35, 0.75, 0.25, taken, 0.3)
        if not spot:
            continue
        taken.append(spot)
        lg = log(rng, char, rng.uniform(0.28, 0.4), rng.uniform(0.028, 0.04))
        bpy.context.view_layer.update()
        place_on(lg, g, *spot, sink=0.012)
    boulders((0.35, 0.5), 2, rng, g, taken, 0.3)
    export('dead_land')


# --- board props: shores and the board's edge ------------------------------------------
# Props are sized in hex units like the tiles. Shore pieces stand on the water
# (base at y = 0 = the water line) against a land tile's side: they run along X and
# face -Y in Blender (+Z in Godot, out over the water).

def tex_material(name, path, rough=0.9, tint=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage')
    t.image = image(path)
    if tint:
        mix = nt.nodes.new('ShaderNodeMix')
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs['Factor'].default_value = 1.0
        nt.links.new(t.outputs['Color'], mix.inputs['A'])
        mix.inputs['B'].default_value = tint
        nt.links.new(mix.outputs['Result'], b.inputs['Base Color'])
    else:
        nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    return m


def flat_material(name, colour, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = colour
    b.inputs['Roughness'].default_value = rough
    return m


def box_uv(o, size=1.0):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.cube_project(cube_size=size)
    bpy.ops.object.mode_set(mode='OBJECT')


def column(rng, x, y, r, top, bottom, side_mat, top_mat):
    """A basalt column: a slightly uneven hex prism with a tilted top."""
    bm = bmesh.new()
    lo, hi = [], []
    tilt = Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15)))
    turn = rng.uniform(0, math.tau)
    for i in range(6):
        a = turn + math.tau * i / 6
        rr = r * rng.uniform(0.9, 1.05)
        px, py = math.cos(a) * rr, math.sin(a) * rr
        lo.append(bm.verts.new((x + px, y + py, bottom)))
        hi.append(bm.verts.new((x + px, y + py, top + tilt.x * px * 3 + tilt.y * py * 3)))
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bm.faces.new(list(reversed(lo)))
    topf = bm.faces.new(hi)
    me = bpy.data.meshes.new('Column')
    bm.to_mesh(me)
    bm.free()
    me.materials.append(side_mat)
    me.materials.append(top_mat)
    me.polygons[-1].material_index = 1
    o = bpy.data.objects.new('Column', me)
    bpy.context.collection.objects.link(o)
    return o


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    return o


def reeds(rng, x, y, count, mat):
    """A clump of reeds: thin three-sided blades leaning out a little."""
    bm = bmesh.new()
    for k in range(count):
        bx, by = x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.04, 0.04)
        h = rng.uniform(0.2, 0.34)
        w = 0.012
        lean = Vector((rng.uniform(-0.04, 0.04), rng.uniform(-0.05, 0.0), 0))
        base = [bm.verts.new((bx + math.cos(a) * w, by + math.sin(a) * w, -0.02)) for a in (0, 2.1, 4.2)]
        tip = bm.verts.new((bx + lean.x, by + lean.y, h))
        for i in range(3):
            bm.faces.new((base[i], base[(i + 1) % 3], tip))
    me = bpy.data.meshes.new('Reeds')
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new('Reeds', me)
    bpy.context.collection.objects.link(o)
    return o


def shore(name, seed, with_reeds):
    fresh()
    rng = random.Random(seed)
    basalt = os.path.join(REPO, 'concept_art/terrain/Basalt Cliff Face.png')
    side = tex_material('Shore rock', basalt, tint=(1.3, 1.3, 1.35, 1))
    top = tex_material('Shore rock top', os.path.join(REPO, 'concept_art/terrain/Cracked Frost-Dusted Basalt Texture.png'), tint=(1.2, 1.22, 1.15, 1))
    reed = flat_material('Reed', (0.38, 0.37, 0.16, 1))
    cols = []
    x = -0.38
    while x < 0.38:
        r = rng.uniform(0.06, 0.1)
        cols.append(column(rng, x, rng.uniform(-0.08, 0.02), r, rng.uniform(0.05, 0.2), -0.12, side, top))
        if rng.random() < 0.35:   # a second, lower one in front
            cols.append(column(rng, x + rng.uniform(-0.03, 0.03), rng.uniform(-0.15, -0.09), r * 0.7, rng.uniform(-0.01, 0.06), -0.12, side, top))
        x += r * 2 + rng.uniform(0.02, 0.12)
    o = join(cols, 'Shore rocks')
    box_uv(o, 0.6)
    if with_reeds:
        for k in range(rng.randint(2, 3)):
            reeds(rng, rng.uniform(-0.35, 0.35), rng.uniform(-0.14, -0.05), rng.randint(7, 12), reed)
    export(name)


def edge_cliff(name, seed):
    """A chunk of the board's edge: basalt columns that fall away into the void.
    Covers about one hex (pointy-top, 1.0 apart); tops at or under the tiles' ground."""
    fresh()
    rng = random.Random(seed)
    side = tex_material('Edge basalt', os.path.join(REPO, 'concept_art/terrain/Rugged Columnar Basalt Cliff Face.png'), tint=(0.55, 0.57, 0.62, 1))
    top = tex_material('Edge top', os.path.join(REPO, 'concept_art/terrain/Cracked Frost-Dusted Basalt Texture.png'), tint=(0.5, 0.52, 0.5, 1))
    cols, taken = [], []
    for k in range(60):
        spot = random_spot(rng, 0.0, 1.0, 0.0)
        r = rng.uniform(0.17, 0.28)
        if any((Vector(spot) - Vector(t[:2])).length < (r + t[2]) * 0.95 for t in taken):
            continue
        taken.append((spot[0], spot[1], r))
        top_z = rng.uniform(-0.08, 0.34)
        cols.append(column(rng, spot[0], spot[1], r, top_z, top_z - rng.uniform(1.6, 2.6), side, top))
    o = join(cols, 'Edge cliff')
    box_uv(o, 0.8)
    export(name)


def ridge(name, seed, length, height):
    """A far mountain range for the backdrop: a row of rough peaks, dark rock and
    dull snow on top. Seen only from far away, so plain colours, no textures."""
    fresh()
    rng = random.Random(seed)
    rock = flat_material('Far rock', (0.07, 0.08, 0.1, 1), 1.0)
    snow = flat_material('Far snow', (0.32, 0.34, 0.38, 1), 1.0)
    peaks = []
    x = -length / 2
    while x < length / 2:
        h = height * rng.uniform(0.45, 1.0)
        r = h * rng.uniform(0.7, 1.1)
        bpy.ops.mesh.primitive_cone_add(vertices=rng.randint(5, 7), radius1=r, depth=h, location=(x, rng.uniform(-0.6, 0.6), h / 2 - 0.3))
        c = bpy.context.active_object
        c.rotation_euler.z = rng.uniform(0, math.tau)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.subdivide(number_cuts=2)
        bpy.ops.object.mode_set(mode='OBJECT')
        for v in c.data.vertices:
            n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * r * 0.12
            v.co += n
        peaks.append(c)
        x += r * rng.uniform(0.8, 1.3)
    o = join(peaks, 'Ridge')
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.clear()
    o.data.materials.append(rock)
    o.data.materials.append(snow)
    top = max(v.co.z for v in o.data.vertices)
    for p in o.data.polygons:
        z = sum(o.data.vertices[i].co.z for i in p.vertices) / len(p.vertices)
        p.material_index = 1 if (z > top * 0.62 and p.normal.z > 0.35) else 0
        p.use_smooth = False
    export(name)


JOBS = {
    'hills_living': hills_living,
    'plains_living_b': lambda: plains_variant('plains_living', 'plains_living_b', 11, 0),
    'plains_living_c': lambda: plains_variant('plains_living', 'plains_living_c', 23, 2),
    'plains_b': lambda: plains_variant('plains', 'plains_b', 31, 0),
    'plains_c': lambda: plains_variant('plains', 'plains_c', 47, 2),
    'forest_living_b': lambda: forest_variant('forest_living', 'forest_living_b', 5, 16, (1.0, 0.3)),
    'forest_living_c': lambda: forest_variant('forest_living', 'forest_living_c', 9, 12, None, 1),
    'forest_b': lambda: forest_variant('forest', 'forest_b', 13, 16, (2.5, 0.3)),
    'forest_c': lambda: forest_variant('forest', 'forest_c', 17, 12, None, 1),
    'dead_land': dead_land,
    'shore_rocks_a': lambda: shore('shore_rocks_a', 101, True),
    'shore_rocks_b': lambda: shore('shore_rocks_b', 102, False),
    'shore_rocks_c': lambda: shore('shore_rocks_c', 103, True),
    'edge_cliff_a': lambda: edge_cliff('edge_cliff_a', 201),
    'edge_cliff_b': lambda: edge_cliff('edge_cliff_b', 202),
    'far_ridge_a': lambda: ridge('far_ridge_a', 301, 10.0, 3.2),
    'far_ridge_b': lambda: ridge('far_ridge_b', 302, 8.0, 4.2),
}
for k, f in JOBS.items():
    if ONLY is None or k in ONLY:
        print('==', k)
        f()
