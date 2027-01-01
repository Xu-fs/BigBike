"""Convert the project GLB to a packed, editable Blender 4.5 workshop file."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector, Quaternion


def validate():
    objects = bpy.data.objects
    assert sum(o.type == 'MESH' for o in objects) == 34
    assert bpy.context.scene.unit_settings.scale_length == 1
    assert any(i.packed_file for i in bpy.data.images)
    assert not any(i.filepath and not i.packed_file for i in bpy.data.images)
    assert len(bpy.data.materials) >= 5
    position = lambda name: objects[name].matrix_world.translation
    front, rear = position('FrontWheel'), position('RearWheel')
    assert (front-rear-Vector((0,1.22,0))).length < 1e-5
    for index, sign in enumerate((-1,1)):
        side = str(index)
        assert (position('Lower'+side)-front-Vector((.078*sign,0,0))).length < 1e-5
        assert (position('Grip'+side)-position('Glove'+side)).length < 1e-5
        assert (position('Shoe'+side)-position('Pedal'+side)-Vector((0,0,.013))).length < 1e-5
    crank = objects['Crank']
    initial = crank.rotation_quaternion.copy()
    start = position('Pedal0').copy()
    for step in range(25):
        crank.rotation_quaternion = Quaternion((1,0,0),step*3.141592653589793/12) @ initial
        bpy.context.view_layer.update()
        a, b = [position('Pedal'+i)-position('Crank') for i in ('0','1')]
        assert (a+b).length < 1e-5 and abs(a.yz.length-.17) < 1e-5
        if step == 12:
            assert abs((position('Pedal0')-start).length-.34) < 1e-5
    crank.rotation_quaternion = initial
    bpy.context.view_layer.update()
    print('PASS Blender', bpy.app.version_string, '34 meshes, embedded texture, 25 crank poses')


def build(source, target):
    if target.exists() or target.suffix != '.blend':
        raise ValueError('Choose a new .blend file')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assert bpy.ops.import_scene.gltf(filepath=str(source)) == {'FINISHED'}
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'METERS'
    scene.unit_settings.scale_length = 1
    groups = {}
    for name in ('Frame','Wheels and fork','Transmission','Cyclist and equipment','Contact guides'):
        group = bpy.data.collections.new(name)
        groups[name] = group
        scene.collection.children.link(group)
    for obj in list(scene.objects):
        if obj.name in ('Grip0','Grip1'):
            group = 'Contact guides'
        elif obj.name == 'Cyclist' or obj.parent == bpy.data.objects['Cyclist']:
            group = 'Cyclist and equipment'
        elif obj.name.startswith(('Caliper','Lower','Stanchion')) or obj.name.endswith('Wheel'):
            group = 'Wheels and fork'
        elif obj.name.startswith(('Chain','Crank','Pedal','Cassette')):
            group = 'Transmission'
        else:
            group = 'Frame'
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        groups[group].objects.link(obj)
        if obj.type == 'EMPTY':
            obj.empty_display_size = .04
        if obj.type == 'MESH':
            obj.data.name = obj.name
    for group in list(bpy.data.collections):
        if not group.objects and not group.children:
            bpy.data.collections.remove(group)
    # Keep pedal platforms level while the crank is rotated about its local X axle.
    crank = bpy.data.objects['Crank']
    for side in ('0','1'):
        pedal = bpy.data.objects['Pedal'+side]
        axle = bpy.data.objects.new('PedalAxle'+side, None)
        groups['Contact guides'].objects.link(axle)
        axle.empty_display_size = .035
        axle.parent = crank
        axle.location = crank.matrix_world.inverted() @ pedal.matrix_world.translation
        pedal.constraints.new('COPY_LOCATION').target = axle
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = crank
    scene['model'] = 'BigBike | 1 unit = 1 m | +Y forward | X axle | 0 left, 1 right'
    scene['pose'] = 'Static rider. Rotate Crank on X with cyclist collection hidden. Game IK lives in rider.gd.'
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                view = area.spaces.active
                view.region_3d.view_location = (0,0,.93)
                view.region_3d.view_distance = 3.6
                view.shading.color_type = 'VERTEX'
    bpy.ops.file.pack_all()
    bpy.context.view_layer.update()
    validate()
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(target), load_ui=False)
    validate()


if __name__ == '__main__':
    source, target = sys.argv[-2:]
    build(Path(source).resolve(strict=True), Path(target).resolve())
