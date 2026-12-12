extends RefCounted
## Authored maps for the fictional local game. Each call returns fresh data.
## A layout describes the same boxes used for visuals, collisions, and native nav.
const DEFAULT_ID: StringName = &"pitwall"

static func all() -> Array[Dictionary]:
    return [
        {
            "id": DEFAULT_ID,
            "title": "Pitwall Court",
            "subtitle": "Open central lane with low side barriers.",
            "field_size": Vector2(22.0, 14.0),
            "spawns": [Vector3(-6.5, 0, 0), Vector3(6.5, 0, 0)],
            "zones": [Vector3(-8.5, 0.08, 0), Vector3(8.5, 0.08, 0)],
            "cover": [
                [Vector3(-3.5, 0.55, -1.5), Vector3(3.0, 1.1, 0.65)],
                [Vector3(3.4, 0.55, 1.8), Vector3(2.8, 1.1, 0.65)],
                [Vector3(0.0, 0.35, 3.6), Vector3(2.0, 0.7, 0.55)],
            ],
        },
        {
            "id": &"tide_lock",
            "title": "Tide Lock",
            "subtitle": "Staggered floodgates. Follow the marked bypass lanes.",
            "field_size": Vector2(22.0, 14.0),
            "spawns": [Vector3(-6.6, 0, 2.4), Vector3(6.6, 0, -2.4)],
            "zones": [Vector3(-8.5, 0.08, 2.4), Vector3(8.5, 0.08, -2.4)],
            "cover": [
                [Vector3(-2.8, 0.60, 1.7), Vector3(1.45, 1.20, 4.20)],
                [Vector3(2.8, 0.60, -1.7), Vector3(1.45, 1.20, 4.20)],
                [Vector3(-5.8, 0.43, -4.5), Vector3(2.0, 0.86, 0.85)],
                [Vector3(5.8, 0.43, 4.5), Vector3(2.0, 0.86, 0.85)],
            ],
        },
    ]

static func find(id: StringName) -> Dictionary:
    for layout in all():
        if layout.id == id:
            return layout
    return {}
