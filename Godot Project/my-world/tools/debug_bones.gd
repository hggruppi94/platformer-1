extends SceneTree

# Prints a model's leg bones at rest and in its idle, to find a rig that looks wrong in Godot but right in Blender.
#   godot --headless --path ... --script res://tools/debug_bones.gd -- <model>


func _initialize() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var body: Node3D = load(path).instantiate()
	root.add_child(body)
	var sk: Skeleton3D = body.find_child("*", true, false) as Skeleton3D
	for n in body.find_children("*", "Skeleton3D", true, false):
		sk = n
	for b in ["hips", "thigh.L", "shin.L", "foot.L", "upper_arm.L"]:
		var i := sk.find_bone(b)
		if i >= 0:
			print("REST ", b, " ", sk.get_bone_global_rest(i).origin)
	var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
	anim.play("idle")
	anim.seek(0.2, true)
	for b in ["hips", "thigh.L", "shin.L", "foot.L", "upper_arm.L"]:
		var i := sk.find_bone(b)
		if i >= 0:
			print("IDLE ", b, " ", sk.get_bone_global_pose(i).origin)
	for m in body.find_children("*", "MeshInstance3D", true, false):
		print("MESH ", m.name, " aabb ", (m as MeshInstance3D).get_aabb(), " skin ", (m as MeshInstance3D).skin != null)
	quit()
