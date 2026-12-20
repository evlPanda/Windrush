extends RefCounted
## Board-local targets for the anatomical left (index 0) and right (index 1) limbs.
## The mast sits at z = -0.50; negative z is toward the bow.

const DECK_Y := 0.20


static func feet(side: float) -> Array[Vector3]:
	var front := Vector3(-side * 0.12, DECK_Y, -0.12)
	var rear := Vector3(-side * 0.20, DECK_Y, 0.62)
	var left_front := (side + 1.0) * 0.5
	return [rear.lerp(front, left_front), front.lerp(rear, left_front)]


static func grips(side: float, rig_transform: Transform3D) -> Array[Vector3]:
	var front := rig_transform * Vector3(-side * 0.13, 1.32, 0.45)
	var rear := rig_transform * Vector3(-side * 0.13, 1.24, 1.10)
	var left_front := (side + 1.0) * 0.5
	return [rear.lerp(front, left_front), front.lerp(rear, left_front)]


static func yaw(side: float) -> float:
	# +1: chest faces the rig to starboard, left limbs lead. -1 reverses it.
	return -side * PI * 0.5


static func tack_yaw(from_side: float, progress: float) -> float:
	# Turn to face the mast from the bow, then face it from the opposite rail.
	return -from_side * (PI * 0.5 + PI * smoothstep(0.20, 0.68, progress))


static func tack_feet(from_side: float, progress: float) -> Array[Vector3]:
	var old := feet(from_side)
	var next := feet(-from_side)
	var old_front := 0 if from_side > 0.0 else 1
	var old_rear := 1 - old_front
	# Lead foot advances beside the mast; the other follows on the same side.
	var front_advance := Vector3(-from_side * 0.20, DECK_Y, -0.81)
	var rear_advance := Vector3(-from_side * 0.18, DECK_Y, -0.60)
	# Both rail crossings are ahead of the mast. One foot remains planted at a time.
	var front_across := Vector3(from_side * 0.20, DECK_Y, -0.84)
	var rear_across := Vector3(from_side * 0.15, DECK_Y, -1.04)
	var new_rear_middle := Vector3(from_side * 0.20, DECK_Y, -0.25)
	var front_path: Array[Vector3] = [old[old_front], front_advance, front_advance, front_across, front_across, new_rear_middle, new_rear_middle, next[old_front]]
	var rear_path: Array[Vector3] = [old[old_rear], old[old_rear], rear_advance, rear_advance, rear_across, rear_across, next[old_rear], next[old_rear]]
	var result: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	result[old_front] = _step_path(front_path, progress)
	result[old_rear] = _step_path(rear_path, progress)
	return result


static func _step_path(path: Array[Vector3], progress: float) -> Vector3:
	var step_count := path.size() - 1
	var time := clampf(progress, 0.0, 1.0) * step_count
	var index := mini(floori(time), step_count - 1)
	var phase := time - index
	var start := path[index]
	var finish := path[index + 1]
	return _step_between(start, finish, phase)


static func _step_between(start: Vector3, finish: Vector3, phase: float) -> Vector3:
	if start.is_equal_approx(finish):
		return start
	var at := start.lerp(finish, smoothstep(0.0, 1.0, phase))
	at.y += sin(clampf(phase, 0.0, 1.0) * PI) * 0.11
	return at


static func tack_grips(from_side: float, progress: float, rig_transform: Transform3D) -> Array[Vector3]:
	var old := grips(from_side, rig_transform)
	var next := grips(-from_side, rig_transform)
	var old_front := 0 if from_side > 0.0 else 1
	var old_rear := 1 - old_front
	var old_mast := rig_transform * Vector3(-from_side * 0.09, 1.35, -0.09)
	var new_mast := rig_transform * Vector3(from_side * 0.09, 1.32, -0.09)
	var other_mast := rig_transform * Vector3(from_side * 0.09, 1.49, -0.05)
	var lead_hand := old[old_front].lerp(old_mast, smoothstep(0.0, 0.23, progress))
	lead_hand = lead_hand.lerp(other_mast, smoothstep(0.32, 0.55, progress))
	lead_hand = lead_hand.lerp(next[old_front], smoothstep(0.84, 1.0, progress))
	var following_hand := old[old_rear].lerp(old_mast + Vector3.UP * 0.17, smoothstep(0.16, 0.34, progress))
	following_hand = following_hand.lerp(new_mast, smoothstep(0.45, 0.67, progress))
	following_hand = following_hand.lerp(next[old_rear], smoothstep(0.70, 0.90, progress))
	var result: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	result[old_front] = lead_hand
	result[old_rear] = following_hand
	return result


static func running_feet(side: float, amount: float, carve: float = 0.0) -> Array[Vector3]:
	var result := feet(side)
	var front := 0 if side > 0.0 else 1
	var rear := 1 - front
	# Step the rear foot onto the inside rail first, leaving the front foot planted.
	result[rear] = _step_between(result[rear], Vector3(side * 0.24, DECK_Y, 0.67), maxf(amount * 2.0, carve))
	result[front] = _step_between(result[front], Vector3(-side * 0.18, DECK_Y, 0.55), (amount - 0.50) * 2.0)
	return result


static func running_grips(side: float, amount: float, rig_transform: Transform3D) -> Array[Vector3]:
	var result := grips(side, rig_transform)
	var front := 0 if side > 0.0 else 1
	var rear := 1 - front
	result[front] = result[front].lerp(rig_transform * Vector3(-side * 0.16, 1.29, 0.59), amount)
	result[rear] = result[rear].lerp(rig_transform * Vector3(-side * 0.13, 1.19, 1.20), amount)
	return result


static func gybe_yaw(from_side: float, progress: float, exit_run: float) -> float:
	# The rider turns through a forward-facing stance while staying aft of the mast.
	return yaw(-from_side) * smoothstep(0.20, 0.90, progress) * (1.0 - exit_run * smoothstep(0.70, 1.0, progress))


static func gybe_sail_yaw(from_side: float, progress: float, exit_opening: float) -> float:
	# Keep the sail across the board during the foot change. Release it around
	# the BOW, through +/- PI, and catch it on the new side. Never interpolate
	# via zero: that would sweep the free end of the boom over the rider aft.
	var flip := smoothstep(0.43, 0.75, progress)
	return from_side * lerpf(PI * 0.5, TAU - exit_opening, flip)


static func gybe_feet(from_side: float, progress: float, exit_run: float) -> Array[Vector3]:
	var old := running_feet(from_side, 1.0)
	var next := running_feet(-from_side, exit_run)
	var old_front := 0 if from_side > 0.0 else 1
	var old_rear := 1 - old_front
	var new_rear := Vector3(from_side * 0.21, DECK_Y, 0.89)
	var new_front := Vector3(from_side * 0.12, DECK_Y, 0.23)
	# The old front foot steps back across the deck, then the old rear foot
	# advances to the new leading position. Both stay behind the mast.
	var front := _step_between(old[old_front], new_rear, progress / 0.28)
	front = _step_between(front, next[old_front], (progress - 0.66) / 0.17)
	var rear := _step_between(old[old_rear], new_front, (progress - 0.28) / 0.26)
	rear = _step_between(rear, next[old_rear], (progress - 0.83) / 0.17)
	var result: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	result[old_front] = front
	result[old_rear] = rear
	return result


static func gybe_grips(from_side: float, progress: float, rig_transform: Transform3D, free_hand: Vector3, exit_run: float) -> Array[Vector3]:
	var old := running_grips(from_side, 1.0, rig_transform)
	var next := running_grips(-from_side, exit_run, rig_transform)
	var old_front := 0 if from_side > 0.0 else 1
	var old_rear := 1 - old_front
	# The old front hand guides the mast while the rear hand lets the sail go.
	var mast_grip := rig_transform * Vector3(0.0, 1.35, -0.045)
	var lead := old[old_front].lerp(mast_grip, smoothstep(0.20, 0.39, progress))
	lead = lead.lerp(next[old_front], smoothstep(0.85, 1.0, progress))
	var released := old[old_rear].lerp(free_hand, smoothstep(0.35, 0.43, progress))
	released = released.lerp(next[old_rear], smoothstep(0.74, 0.86, progress))
	var result: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	result[old_front] = lead
	result[old_rear] = released
	return result
