# S22: low-poly hen for game/chicken/chicken_model.glb. Owner: S22.
# Run inside Blender (Blender MCP: exec(open(PATH).read()) with OUT set, or blender -b -P this file).
# Builds into its own collection, exports only that, then removes it, so the open .blend is left as it was.
# Coordinates: Blender Z up, the hen faces -Y (glTF export turns that into Godot +Z, the chicken's forward).
# Origin = ground between the feet. About 0.5 m tall with the comb, matching the 0.2 m collision sphere.
import bpy
import math
import os

OUT = globals().get("OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)),
	"../../../the-last-fire-mage/game/chicken/chicken_model.glb"))

COLOURS = {
	"Feather": (0.96, 0.91, 0.82),
	"Wing": (0.88, 0.79, 0.66),
	"Tail": (0.78, 0.62, 0.45),
	"Comb": (0.86, 0.13, 0.1),
	"Beak": (0.96, 0.66, 0.16),
	"Eye": (0.04, 0.03, 0.03),
}


def srgb_to_linear(c):
	return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def material(name):
	mat = bpy.data.materials.get("S22_Chicken_" + name) or bpy.data.materials.new("S22_Chicken_" + name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes.get("Principled BSDF")
	bsdf.inputs["Base Color"].default_value = (*srgb_to_linear(COLOURS[name]), 1.0)
	bsdf.inputs["Roughness"].default_value = 0.9
	return mat


coll = bpy.data.collections.new("S22_Chicken")
bpy.context.scene.collection.children.link(coll)
parts = []


def add(obj, mat_name):
	for c in obj.users_collection:
		c.objects.unlink(obj)
	coll.objects.link(obj)
	obj.data.materials.clear()
	obj.data.materials.append(material(mat_name))
	parts.append(obj)
	return obj


def sphere(loc, scale, mat_name, seg=10, rings=6, rot=(0, 0, 0)):
	bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1.0, location=loc, rotation=rot)
	o = bpy.context.active_object
	o.scale = scale
	return add(o, mat_name)


def cone(loc, r1, r2, depth, rot, mat_name, verts=5):
	bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
	return add(bpy.context.active_object, mat_name)


def cyl(loc, r, depth, mat_name, rot=(0, 0, 0)):
	bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=depth, location=loc, rotation=rot)
	return add(bpy.context.active_object, mat_name)


def box(loc, scale, mat_name, rot=(0, 0, 0)):
	bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
	o = bpy.context.active_object
	o.scale = scale
	return add(o, mat_name)


# Body: a plump egg, breast forward and low, rump high.
sphere((0, 0.02, 0.22), (0.15, 0.2, 0.145), "Feather", rot=(math.radians(-12), 0, 0))
sphere((0, -0.09, 0.2), (0.12, 0.1, 0.12), "Feather", seg=8, rings=5)  # breast
# Neck and head.
sphere((0, -0.13, 0.31), (0.075, 0.08, 0.1), "Feather", seg=8, rings=5)
sphere((0, -0.16, 0.39), (0.075, 0.08, 0.075), "Feather", seg=8, rings=5)
# Tail: three fanned feathers sweeping up and back.
for i, yaw in enumerate((-0.35, 0.0, 0.35)):
	cone((math.sin(yaw) * 0.05, 0.2, 0.34 + (0.02 if i == 1 else 0.0)), 0.06, 0.0, 0.22,
		(math.radians(-35), 0, yaw), "Tail", verts=4)
# Wings folded on the sides.
for s in (-1, 1):
	sphere((s * 0.135, 0.04, 0.24), (0.035, 0.15, 0.085), "Wing", seg=8, rings=5, rot=(math.radians(-10), 0, 0))
# Comb: three bumps; wattle under the beak.
for i, (y, z) in enumerate(((-0.12, 0.455), (-0.155, 0.47), (-0.19, 0.455))):
	sphere((0, y, z), (0.018, 0.025, 0.035), "Comb", seg=6, rings=4)
sphere((0, -0.215, 0.335), (0.018, 0.018, 0.032), "Comb", seg=6, rings=4)
# Beak points forward (-Y).
cone((0, -0.245, 0.385), 0.028, 0.0, 0.07, (math.radians(90), 0, 0), "Beak", verts=4)
# Eyes.
for s in (-1, 1):
	sphere((s * 0.06, -0.195, 0.405), (0.013, 0.013, 0.013), "Eye", seg=6, rings=4)
# Legs and feet.
for s in (-1, 1):
	cyl((s * 0.05, 0.0, 0.06), 0.012, 0.12, "Beak")
	for yaw in (-0.5, 0.0, 0.5):
		box((s * 0.05 + math.sin(yaw) * 0.03, -math.cos(yaw) * 0.03, 0.006), (0.012, 0.06, 0.012), "Beak",
			rot=(0, 0, yaw))

# Join into one mesh (one draw call per material), flat shaded.
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
	o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
hen = bpy.context.active_object
hen.name = "Chicken"
hen.data.name = "ChickenMesh"
# Origin at the ground between the feet, no node offset in the glTF.
bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for p in hen.data.polygons:
	p.use_smooth = False

os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", use_selection=True,
	export_apply=True, export_yup=True, export_materials="EXPORT")
STATS = {"verts": len(hen.data.vertices), "tris": sum(len(p.vertices) - 2 for p in hen.data.polygons),
	"materials": len(hen.data.materials), "out": os.path.abspath(OUT)}

# Leave the open .blend as we found it.
bpy.data.objects.remove(hen, do_unlink=True)
bpy.data.collections.remove(coll)
for name in COLOURS:
	m = bpy.data.materials.get("S22_Chicken_" + name)
	if m and m.users == 0:
		bpy.data.materials.remove(m)
