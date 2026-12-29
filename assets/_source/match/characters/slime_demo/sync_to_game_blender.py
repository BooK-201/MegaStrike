"""Headless Blender entry used by sync_to_game.cmd.

Reads the saved slime_demo.blend, exports only the shared rig and skinned mesh,
then leaves Godot import to the caller. It never saves the .blend.
"""

import sys
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parents[5]
OUTPUT = ROOT / "assets" / "match" / "characters" / "slime_demo" / "slime_demo.glb"
REQUIRED_ACTIONS = ("idle", "move", "strike", "hit", "cast", "jump", "squeeze")


def main() -> None:
	armature = bpy.data.objects.get("Slime_Rig")
	body = bpy.data.objects.get("Slime_Body")
	if armature is None or armature.type != "ARMATURE":
		raise RuntimeError("找不到骨架对象 Slime_Rig，请保留该对象名。")
	if body is None or body.type != "MESH":
		raise RuntimeError("找不到网格对象 Slime_Body，请保留该对象名。")
	missing = [name for name in REQUIRED_ACTIONS if bpy.data.actions.get(name) is None]
	if missing:
		raise RuntimeError("缺少动作：" + ", ".join(missing))

	scene = bpy.context.scene
	scene.frame_set(1)
	if armature.animation_data is None:
		armature.animation_data_create()
	armature.animation_data.action = bpy.data.actions["idle"]

	bpy.ops.object.select_all(action="DESELECT")
	armature.select_set(True)
	body.select_set(True)
	bpy.context.view_layer.objects.active = armature

	result = bpy.ops.export_scene.gltf(
		filepath=str(OUTPUT),
		export_format="GLB",
		use_selection=True,
		export_animations=True,
		export_animation_mode="ACTIONS",
		export_force_sampling=True,
		export_frame_step=1,
		export_frame_range=False,
		export_anim_slide_to_zero=True,
		export_skins=True,
		export_def_bones=False,
		export_apply=True,
		export_materials="EXPORT",
		export_vertex_color="ACTIVE",
		export_all_vertex_colors=False,
		export_lights=False,
		export_cameras=False,
		export_yup=True,
		export_extras=True,
		export_optimize_animation_size=False,
		export_reset_pose_bones=True,
		export_rest_position_armature=True,
	)
	if "FINISHED" not in result:
		raise RuntimeError("glTF 导出没有完成。")
	print("SLIME_GLB_UPDATED", OUTPUT)


try:
	main()
except Exception as error:
	print("SLIME_SYNC_ERROR:", error)
	sys.exit(1)
