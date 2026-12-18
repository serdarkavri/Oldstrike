extends Node
## Autoload "Game": match setup, weapon and agent registry, loadout and career.

enum Mode { BOMB, TEAM_DEATHMATCH, FREE_FOR_ALL, GUN_GAME, CONQUEST }
enum Perk { NONE, QUICK_HANDS, LIGHT_FOOT, KEVLAR, SCAVENGER, ACCELERATE, RAPID_HEAL, EXTENDED_MAG, FMJ, UNDETECTABLE }

# Translation keys.
const MODE_KEYS: Array[String] = ["MODE_BOMB", "MODE_TDM", "MODE_FFA", "MODE_GUN_GAME", "MODE_CONQUEST"]
const PERK_KEYS: Array[String] = [
	"PERK_NONE", "PERK_QUICK_HANDS", "PERK_LIGHT_FOOT", "PERK_KEVLAR", "PERK_SCAVENGER",
	"PERK_ACCELERATE", "PERK_RAPID_HEAL", "PERK_EXTENDED_MAG", "PERK_FMJ", "PERK_UNDETECTABLE",
]
const DIFFICULTY_KEYS: Array[String] = ["EASY", "NORMAL", "HARD", "EXPERT"]
const KIND_KEYS: Array[String] = ["KIND_PISTOL", "KIND_SMG", "KIND_SHOTGUN", "KIND_RIFLE", "KIND_SNIPER", "KIND_MG", "KIND_KNIFE"]
const RANKS := 10
const PROFILE_PATH := "user://profile.cfg"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"

const WEAPONS: Array[WeaponData] = [
	preload("res://data/weapons/usp.tres"), preload("res://data/weapons/g18.tres"),
	preload("res://data/weapons/m9.tres"), preload("res://data/weapons/fn57.tres"),
	preload("res://data/weapons/tec9.tres"), preload("res://data/weapons/python.tres"),
	preload("res://data/weapons/deagle.tres"),
	preload("res://data/weapons/mac10.tres"), preload("res://data/weapons/mp5.tres"),
	preload("res://data/weapons/ump45.tres"), preload("res://data/weapons/vector.tres"),
	preload("res://data/weapons/p90.tres"),
	preload("res://data/weapons/m870.tres"), preload("res://data/weapons/m1014.tres"),
	preload("res://data/weapons/galil.tres"), preload("res://data/weapons/vhs2.tres"),
	preload("res://data/weapons/akm.tres"), preload("res://data/weapons/m4a1.tres"),
	preload("res://data/weapons/aug.tres"),
	preload("res://data/weapons/sv98.tres"), preload("res://data/weapons/svd.tres"),
	preload("res://data/weapons/awm.tres"),
	preload("res://data/weapons/m60.tres"), preload("res://data/weapons/m249.tres"),
	preload("res://data/weapons/knife.tres"), preload("res://data/weapons/bayonet.tres"),
	preload("res://data/weapons/karambit.tres"),
]
const AGENTS: Array[AgentData] = [
	preload("res://data/agents/ct_swat.tres"), preload("res://data/agents/ct_gear.tres"),
	preload("res://data/agents/ct_suit.tres"), preload("res://data/agents/ct_fg.tres"),
	preload("res://data/agents/t_balaclava.tres"), preload("res://data/agents/t_enforcer.tres"),
	preload("res://data/agents/t_stalker.tres"), preload("res://data/agents/t_insurgent.tres"),
]
## Gun Game ladder. A kill with the last weapon wins the match.
const GUN_GAME_LADDER: Array[StringName] = [&"mac10", &"mp5", &"p90", &"m4a1", &"akm", &"aug", &"m870",
	&"m249", &"awm", &"deagle", &"knife"]
## Pistols every side starts a Bomb Defusal half with.
const START_PISTOLS: Array[StringName] = [&"usp", &"g18"]

# Match setup chosen in the menu.
var mode: Mode = Mode.BOMB
var bot_count := 9
var difficulty := 1
## 0 = CT, 1 = T, 2 = random.
var side := 2
var rounds_to_win := 6
## Hardcore ruleset: 60 HP, no health regen, minimal HUD (no crosshair/hitmarker/radar).
var hardcore := false

# Loadout & modular weapon attachments.
var primary: StringName = &"m4a1"
var secondary: StringName = &"usp"
var knife: StringName = &"knife"
var perk: Perk = Perk.NONE
var primary_optic := 0
var primary_barrel := 0
var primary_laser := 0
var secondary_optic := 0
var secondary_barrel := 0
var secondary_laser := 0
var agent_ids: Array[StringName] = [&"ct_swat", &"t_balaclava"]
var player_name := ""

# Career.
var xp := 0
var total_kills := 0
var total_deaths := 0
var total_headshots := 0
var matches_played := 0
var matches_won := 0
var bombs_planted := 0
var bombs_defused := 0
var weapon_kills: Dictionary[StringName, int] = {}
var save_enabled := true


func _ready() -> void:
	load_profile()


func has_weapon(id: StringName) -> bool:
	return WEAPONS.any(func(data: WeaponData) -> bool: return data.id == id)


func weapon(id: StringName) -> WeaponData:
	for data in WEAPONS:
		if data.id == id:
			return data
	push_error("Unknown weapon: %s" % id)
	return WEAPONS[0]


func weapons_in_slot(slot: WeaponData.Slot) -> Array[WeaponData]:
	return WEAPONS.filter(func(data: WeaponData) -> bool: return data.slot == slot)


func agents_of(team: AgentData.Team) -> Array[AgentData]:
	return AGENTS.filter(func(data: AgentData) -> bool: return data.team == team)


## The character the player picked for that side.
func agent(team: AgentData.Team) -> AgentData:
	for data in AGENTS:
		if data.id == agent_ids[team]:
			return data
	return agents_of(team)[0]


func level() -> int:
	return int(StrikeCore.level(xp))


func xp_for_level(value: int) -> int:
	return int(StrikeCore.xp_for_level(value))


func rank_key(value: int) -> String:
	return "RANK_%d" % int(StrikeCore.rank_index(value))


func is_team_mode() -> bool:
	return mode in [Mode.BOMB, Mode.TEAM_DEATHMATCH, Mode.CONQUEST]


func attachments_for(slot: WeaponData.Slot) -> AttachmentData:
	if slot == WeaponData.Slot.PRIMARY:
		return AttachmentData.make(primary_optic, primary_barrel, primary_laser)
	if slot == WeaponData.Slot.SECONDARY:
		return AttachmentData.make(secondary_optic, secondary_barrel, secondary_laser)
	return AttachmentData.new()


func favourite_weapon() -> StringName:
	var best: StringName = StrikeCore.favourite_weapon(weapon_kills)
	return best


func load_profile() -> void:
	var data: Dictionary = StrikeCore.profile_load(PROFILE_PATH)
	if data.is_empty():
		return
	xp = maxi(int(data.get("xp", 0)), 0)
	total_kills = maxi(int(data.get("kills", 0)), 0)
	total_deaths = maxi(int(data.get("deaths", 0)), 0)
	total_headshots = maxi(int(data.get("headshots", 0)), 0)
	matches_played = maxi(int(data.get("matches", 0)), 0)
	matches_won = maxi(int(data.get("wins", 0)), 0)
	bombs_planted = maxi(int(data.get("planted", 0)), 0)
	bombs_defused = maxi(int(data.get("defused", 0)), 0)
	player_name = String(data.get("name", "")).left(16)
	weapon_kills.clear()
	var saved_kills: Dictionary = data.get("weapon_kills", {})
	for item in WEAPONS:
		var count := int(saved_kills.get(item.id, 0))
		if count > 0:
			weapon_kills[item.id] = count
	mode = clampi(int(data.get("game_mode", mode)), 0, MODE_KEYS.size() - 1) as Mode
	bot_count = clampi(int(data.get("bots", bot_count)), 1, 11)
	difficulty = clampi(int(data.get("difficulty", difficulty)), 0, DIFFICULTY_KEYS.size() - 1)
	side = clampi(int(data.get("side", side)), 0, 2)
	rounds_to_win = clampi(int(data.get("rounds", rounds_to_win)), 2, 13)
	hardcore = bool(data.get("hardcore", hardcore))
	perk = clampi(int(data.get("perk", perk)), 0, PERK_KEYS.size() - 1) as Perk
	primary = _saved_weapon(data, "primary", primary, WeaponData.Slot.PRIMARY)
	secondary = _saved_weapon(data, "secondary", secondary, WeaponData.Slot.SECONDARY)
	knife = _saved_weapon(data, "knife", knife, WeaponData.Slot.MELEE)
	primary_optic = clampi(int(data.get("primary_optic", primary_optic)), 0, AttachmentData.Optic.size() - 1)
	primary_barrel = clampi(int(data.get("primary_barrel", primary_barrel)), 0, AttachmentData.Barrel.size() - 1)
	primary_laser = clampi(int(data.get("primary_laser", primary_laser)), 0, AttachmentData.Laser.size() - 1)
	secondary_optic = clampi(int(data.get("secondary_optic", secondary_optic)), 0, AttachmentData.Optic.size() - 1)
	secondary_barrel = clampi(int(data.get("secondary_barrel", secondary_barrel)), 0, AttachmentData.Barrel.size() - 1)
	secondary_laser = clampi(int(data.get("secondary_laser", secondary_laser)), 0, AttachmentData.Laser.size() - 1)
	for team in 2:
		var saved := StringName(data.get("agent_%d" % team, agent_ids[team]))
		for agent_data in agents_of(team as AgentData.Team):
			if agent_data.id == saved:
				agent_ids[team] = saved


func _saved_weapon(data: Dictionary, key: String, fallback: StringName, slot: WeaponData.Slot) -> StringName:
	var id := StringName(data.get(key, fallback))
	return id if has_weapon(id) and weapon(id).slot == slot else fallback


func save_profile() -> void:
	if not save_enabled:
		return
	var kills := {}
	for id in weapon_kills:
		kills[id] = weapon_kills[id]
	var data := {
		"xp": xp, "kills": total_kills, "deaths": total_deaths, "headshots": total_headshots,
		"matches": matches_played, "wins": matches_won, "planted": bombs_planted, "defused": bombs_defused,
		"name": player_name, "weapons": kills,
		"game_mode": mode, "bots": bot_count, "difficulty": difficulty, "side": side,
		"rounds": rounds_to_win, "hardcore": hardcore, "perk": perk, "primary": primary,
		"secondary": secondary, "knife": knife, "agent_0": agent_ids[0], "agent_1": agent_ids[1],
		"primary_optic": primary_optic, "primary_barrel": primary_barrel, "primary_laser": primary_laser,
		"secondary_optic": secondary_optic, "secondary_barrel": secondary_barrel, "secondary_laser": secondary_laser,
	}
	var result: Dictionary = StrikeCore.profile_save(PROFILE_PATH, data)
	if not result.get("ok", false):
		push_warning("Profile not saved: error %d" % int(result.get("code", -1)))
