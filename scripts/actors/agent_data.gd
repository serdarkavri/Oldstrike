class_name AgentData
extends Resource
## One playable character. Edit the .tres files in res://data/agents.

enum Team { CT, T }

@export var id: StringName
@export var display_name := ""
@export var callsign := ""
@export var team: Team = Team.CT
@export var faction := ""
@export var division := ""
## Translation key of the one-line description.
@export var role := ""
@export_multiline var bio := ""
@export var gear_style := ""
@export var preferred_weapon: StringName = &"m4a1"
@export var portrait_id: StringName = &""
@export_file("*.glb") var model_path := "res://assets/characters/soldier.glb"
@export_file("*.glb") var arms_path := "res://assets/characters/arms.glb"
@export var model_scale := 1.0
@export var uniform_color := Color(0.3, 0.42, 0.62)
@export var sleeve_color := Color(0.8, 0.75, 0.72)
@export var accent_color := Color(0.24, 0.52, 0.84)
@export var helmet_color := Color(0.14, 0.17, 0.21)
@export var reference_url := ""


static func faction_name(side: Team) -> String:
	return "S.A.S." if side == Team.CT else "Guerrilla"


func portrait_key() -> StringName:
	return portrait_id if portrait_id != &"" else id


func load_model() -> PackedScene:
	return load(model_path)


func load_arms() -> PackedScene:
	return load(arms_path)
