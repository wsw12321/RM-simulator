extends RefCounted
## Version IDs keep old records distinct when a course layout changes.
static func all() -> Array[Dictionary]:
	return [
		{
			"id": "flow-v1", "title": "01 / FLOW", "subtitle": "Find the rhythm. Brake before the turn.",
			"spawn": Vector3(-8, 0, 6), "gold": 7.5, "silver": 11.0,
			"gates": [Vector3(-8, 0, 0), Vector3(-4, 0, -5), Vector3(2, 0, -5), Vector3(7, 0, 0), Vector3(7, 0, 6)],
			"obstacles": [
				[Vector3(-4, 0, 1), Vector3(1.2, 1, 5)],
				[Vector3(1.5, 0, 1), Vector3(1.2, 1, 6)],
				[Vector3(7.5, 0, -5.5), Vector3(3, 1, 1)],
			],
		},
		{
			"id": "switchback-v1", "title": "02 / SWITCHBACK", "subtitle": "Choose clean lines through the alternating barriers.",
			"spawn": Vector3(-9, 0, 6), "gold": 12.5, "silver": 17.0,
			"gates": [Vector3(-8, 0, -5.5), Vector3(-3, 0, -5.5), Vector3(-3, 0, 5.5), Vector3(3, 0, 5.5), Vector3(3, 0, -5.5), Vector3(8, 0, -5.5), Vector3(8, 0, 5.5)],
			"obstacles": [
				[Vector3(-5.5, 0, 2), Vector3(1, 1.2, 9)],
				[Vector3(0, 0, -2), Vector3(1, 1.2, 9)],
				[Vector3(5.5, 0, 2), Vector3(1, 1.2, 9)],
			],
		},
		{
			"id": "precision-v1", "title": "03 / PRECISION", "subtitle": "Slow is smooth. Thread the narrow corridors.",
			"spawn": Vector3(-9, 0, 5.5), "gold": 12.0, "silver": 16.5,
			"gates": [Vector3(-9, 0, -4.5), Vector3(-3, 0, -4.5), Vector3(-3, 0, 4.5), Vector3(3, 0, 4.5), Vector3(3, 0, -4.5), Vector3(9, 0, -4.5), Vector3(9, 0, 5.5)],
			"obstacles": [
				[Vector3(-6, 0, 2), Vector3(2.2, 1, 10)],
				[Vector3(0, 0, -2), Vector3(2.2, 1, 10)],
				[Vector3(6, 0, 2), Vector3(2.2, 1, 10)],
			],
		},
		{
			"id": "crossover-v1", "title": "04 / CROSSOVER", "subtitle": "Read the crossing. Change direction around both islands.",
			"spawn": Vector3(-9, 0, 6.5), "gold": 15.0, "silver": 21.0,
			"gates": [Vector3(-9, 0, 0), Vector3(-9, 0, -4.5), Vector3(-2.5, 0, -4.5), Vector3(2.5, 0, 4.5), Vector3(9, 0, 4.5), Vector3(9, 0, 0), Vector3(9, 0, -4.5), Vector3(2.5, 0, -4.5), Vector3(-2.5, 0, 4.5), Vector3(-9, 0, 4.5)],
			"obstacles": [
				[Vector3(-5.7, 0, 0), Vector3(3, 1.1, 4.4)],
				[Vector3(5.7, 0, 0), Vector3(3, 1.1, 4.4)],
			],
		},
	]
