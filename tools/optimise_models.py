# Makes heavy tile and prop models lighter for the game (performance pass, 5 Dec 2026).
# Run with Blender 5.3 (or pip's bpy 5.3):
#   blender -b -P tools/optimise_models.py -- <repo> <outdir> [files,comma,separated]
# Files are paths under assets/models without ".glb" (e.g. tiles/forest). With none
# given it does every file in JOBS. Then copy the .glb files back over the originals,
# run tools/glb_strip_icc.py on them, and open Godot so it re-imports them.
#
# What it does to each model:
# - Every tree (objects named "Tree...", all sharing one 5,000-triangle mesh) gets a
#   simplified copy of that mesh (TREE_TRIS triangles) and the trees are joined into one
#   object, "Trees". A forest tile drew 12-20 trees x 5,000 triangles = 60,000-100,000
#   triangles, more than everything else on the map put together, and Godot made no
#   lower-detail versions (LODs) of the tree mesh. Joined, Godot makes LODs of the whole
#   stand of trees and draws it as one object.
# - Any other prop mesh over PROP_LIMIT triangles (the Meshy boulders, "output_unwrapped")
#   is simplified to PROP_TRIS.
# - The hex ground itself is left alone (Godot's LODs already thin it out with distance).
# Run it again after tools/build_tile_kit.py remakes a tile, since the kit starts from
# the full-detail originals.
import bpy, sys, os

args = sys.argv[sys.argv.index('--') + 1:]
REPO, OUT = args[0], args[1]
ONLY = args[2].split(',') if len(args) > 2 else None
MODELS = os.path.join(REPO, 'assets/models')
TREE_TRIS = 700
PROP_LIMIT = 1500
PROP_TRIS = 900

JOBS = ['tiles/forest', 'tiles/forest_b', 'tiles/forest_c',
        'tiles/forest_living', 'tiles/forest_living_b', 'tiles/forest_living_c',
        'tiles/hills', 'tiles/hills_living', 'tiles/dead_land',
        'tiles/plains_c', 'tiles/plains_living_c']


def tris(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.polygons)


def simplify(obj, target):
    """Simplifies obj's mesh (made single-user first) to about target triangles."""
    before = tris(obj.data)
    if before <= target:
        return before, before
    obj.data = obj.data.copy()
    mod = obj.modifiers.new('Simplify', 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = target / before
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return before, tris(obj.data)


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]


def optimise(rel):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, rel + '.glb'))
    objs = [o for o in bpy.data.objects if o.type == 'MESH']
    trees = [o for o in objs if o.name.startswith('Tree')]
    if trees:
        before, after = simplify(trees[0], TREE_TRIS)
        for o in trees[1:]:
            o.data = trees[0].data
        # each tree keeps its own transform; joining applies them into one mesh
        bpy.ops.object.select_all(action='DESELECT')
        for o in trees:
            o.select_set(True)
        bpy.context.view_layer.objects.active = trees[0]
        bpy.ops.object.make_single_user(object=True, obdata=True)
        join(trees, 'Trees')
        print('  %d trees: %d -> %d triangles each' % (len(trees), before, after))
    done = {} # original mesh -> simplified mesh, so props that shared a mesh still do
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        if o.name.startswith('Tree') or o.name == 'Trees' or 'tile' in o.name.lower():
            continue
        if o.data in done:
            o.data = done[o.data]
        elif tris(o.data) > PROP_LIMIT:
            old = o.data
            before, after = simplify(o, PROP_TRIS)
            done[old] = o.data
            print('  %s: %d -> %d triangles' % (o.name, before, after))
    path = os.path.join(OUT, rel + '.glb')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_image_format='JPEG', export_jpeg_quality=85, export_apply=True)
    print('wrote', path)


for rel in (ONLY or JOBS):
    print('==', rel)
    optimise(rel)
