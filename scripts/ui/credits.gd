class_name Credits
extends RefCounted
## Shown from the main menu. CC BY requires the authors to stay credited.

const LICENSE := "https://creativecommons.org/licenses/by/4.0/"
## [used for, title, author, source]
const MODELS: Array = [
	["M4A1 and the recorded reload motion", "M4 - FPS Weapon Animations Pack (v.1)", "BarcodeGames", "https://sketchfab.com/3d-models/m4-fps-weapon-animations-pack-v1-662fc74dda2646cfb48fc610705768ef"],
	["AKM", "AKM Assault Rifle | Game Ready Model", "kennethtzh", "https://sketchfab.com/3d-models/akm-assault-rifle-game-ready-model-8b6ce77441f8446786e0680d61d327db"],
	["MP5", "H&K MP5A4 SMG w/ dedicated HG", "Javier Clemente García (ElGEOsProds)", "https://sketchfab.com/3d-models/hk-mp5a4-smg-w-dedicated-hg-eaa17c750e0f47cabb6647145c5fc51a"],
	["M870", "Remington 870 (PBR|GR)", "tris.blend", "https://sketchfab.com/3d-models/remington-870-pbrgr-26e37df4c38c4e8a9da8adeb4b66bff6"],
	["SV-98, scope of the SVD", "SV-98M Sniper rifle", "AlexFinsher", "https://sketchfab.com/3d-models/sv-98m-sniper-rifle-bf79b7f1d4304123823bb345848de80f"],
	["M60", "M60 Light Machine Gun", "Pieter Ferreira", "https://sketchfab.com/3d-models/m60-light-machine-gun-cbf408387dc94a30abe11afb3698ac13"],
	["M9", "Beretta M9", "emran.bayati", "https://sketchfab.com/3d-models/beretta-m9-d1200d9aa28f466484f7d3fdd7724e76"],
	["Python .357", "GameReady: Colt Python Revolver", "HYQQM", "https://sketchfab.com/3d-models/gameready-colt-python-revolver-3def6e3980e64dfa832f298004ce1b94"],
	["KA-7 knife", "Combat Knife", "OverLord", "https://sketchfab.com/3d-models/combat-knife-48e00da7aeb94530a5d0e0c3d58ca274"],
	["HE grenade", "Defensive Frag Grenade NR 330 C2", "Evhen Avramenko", "https://sketchfab.com/3d-models/defensive-frag-grenade-nr-330-c2-a93bbcd741674088b16c0dc875cdd89e"],
	["USP-45 S", "Heckler & Koch USP Pistol", "Urpo", "https://sketchfab.com/3d-models/heckler-koch-usp-pistol-972e3643000246e8959a6df509557bcc"],
	["G18", "G18", "IVA", "https://sketchfab.com/3d-models/g18-fdd5cdd7b31c49f2b16a868ebdf4a75f"],
	["FIVE-SEVEN", "FN Five-seveN", "simon_fischer", "https://sketchfab.com/3d-models/fn-five-seven-4583bf36ff2644e2800b6719fac274dc"],
	["TEC-9", "Tec-9", "neyr", "https://sketchfab.com/3d-models/tec-9-4150563248d94261acc3217c5158193b"],
	["DE .50", "Desert Eagle", "ELIZION", "https://sketchfab.com/3d-models/desert-eagle-cabde59f5cf24effaf80536e35d04e95"],
	["MAC-10", "Mac-10", "BRAIN_ZIP", "https://sketchfab.com/3d-models/mac-10-383a9aae6d4f448c9669582b9f4c23a0"],
	["UMP-45", "HK UMP-45", "ecler", "https://sketchfab.com/3d-models/hk-ump-45-3d24cb9e55cc4c06bd3b2de18e37bbb3"],
	["VECTOR, reflex sight of the P90 and VHS-2", "KRISS Vector Submachine Gun", "xylvnking", "https://sketchfab.com/3d-models/kriss-vector-submachine-gun-97b2e14a4a7b404d8c913990a9adafb5"],
	["P90", "FN P90 - LowPoly model", "Ivan.Konrad", "https://sketchfab.com/3d-models/fn-p90-lowpoly-model-af2274dbed31422eb7142d354424bcba"],
	["M1014", "Shotgun Benelli M4", "drollShark", "https://sketchfab.com/3d-models/shotgun-benelli-m4-e0d23db5a8b64ff2980875834b425c4b"],
	["GALIL ACE", "Galil Ace", "MarkLevin", "https://sketchfab.com/3d-models/galil-ace-5471bfc3d66a402f8eb4fda52b62a2df"],
	["VHS-2", "HS Produkt VHS-2 Rifle", "TacticalGlaceon", "https://sketchfab.com/3d-models/hs-produkt-vhs-2-rifle-ac28660865054dc19fbd77d3c5a1941f"],
	["AUG A3", "Steyr AUG A3", "Dmitriev Evgeny", "https://sketchfab.com/3d-models/steyr-aug-a3-62ca412c88a64c0287774496b7f351fc"],
	["SVD", "SVD (Dragunov) *Updated*", "WillyG99", "https://sketchfab.com/3d-models/svd-dragunov-updated-d4a9412275aa4974b146ad8ce9dc5fc2"],
	["AWM", "AWM Sniper Rifle", "UnSkillZ", "https://sketchfab.com/3d-models/awm-sniper-rifle-b7d187569cfd4a8fbb9fe10e76737dd8"],
	["M249", "M249 Machine Gun", "Kendrick Russell", "https://sketchfab.com/3d-models/m249-machine-gun-bf0105376a2d4c37926f3ce95316460d"],
	["M9 BAYONET", "M9 Bayonet knife", "Michael Karel", "https://sketchfab.com/3d-models/m9-bayonet-knife-eb61a59f65e449d2a2eabbaef76a4a43"],
	["KARAMBIT", "Karambit", "Diamonddogkz", "https://sketchfab.com/3d-models/karambit-dfd7606f189a413681305a39b8841ce8"],
	["Flashbang", "M84 Stun Grenade \"Flashbang\"", "Vanillatography", "https://sketchfab.com/3d-models/m84-stun-grenade-flashbang-3dbda8fe68ff4efdbf59f7d414c5619c"],
	["Smoke grenade", "M18 Smoke Grenade Green", "Hitansh 3D", "https://sketchfab.com/3d-models/m18-smoke-grenade-green-7e7bbd1eb478426dbd9b4f2f5820f7e8"],
	["Molotov", "Molotov Cocktail", "LiliumLetifer", "https://sketchfab.com/3d-models/molotov-cocktail-e57a0fd669974a3dab7d3919bda9032c"],
	["Agent Kaya", "S.W.A.T. Operator", "Mateusz Woliński", "https://sketchfab.com/3d-models/swat-operator-9e82fabf26194896b5ad4a364d864eab"],
	["Agent Atmaca", "Soldier Full Tactical Gear", "DanlyVostok", "https://sketchfab.com/3d-models/soldier-full-tactical-gear-850593a8c7114c188395ba1849a66eb9"],
	["Agent Doruk", "Military tactical suit (LowPolyGameReady)", "DanlyVostok", "https://sketchfab.com/3d-models/military-tactical-suit-lowpolygameready-ef698ce36b1545a78ce592dd3db4c7ed"],
	["Agent Poyraz", "Soldier. Game Ready", "asshair365", "https://sketchfab.com/3d-models/soldier-game-ready-ca2962e93f984443bea22807970df6b2"],
	["Agent Gölge", "terrorist", "DJMaesen", "https://sketchfab.com/3d-models/terrorist-ccce1abd9086451da3bed9ec30c82c37"],
	["Agent Çakal", "enemy", "DJMaesen", "https://sketchfab.com/3d-models/enemy-15557449d29144c49e02942d87c7316f"],
	["Agent Akrep", "Stalker (Mercenary)", "KpecT18", "https://sketchfab.com/3d-models/stalker-mercenary-4d1c5aa051aa4914b973596e576577af"],
	["Agent Kuzgun", "Insurgent. Low poly Game ready", "asshair365", "https://sketchfab.com/3d-models/insurgent-low-poly-game-ready-b0f2d80c7cea42629bdf1ff8e835b4b7"],
	["Containers", "Shipping Container", "Egor Gulyushkin", "https://sketchfab.com/3d-models/shipping-container-429e58a328374df4921b8a12bc142b28"],
	["Crates and barrels", "Crates And Barrels", "Mateusz Woliński", "https://sketchfab.com/3d-models/crates-and-barrels-5ae3c72285474862a89d69c2f2ad2246"],
	["Road barriers", "Concrete Barrier", "Erroratten", "https://sketchfab.com/3d-models/concrete-barrier-afaab6285c484c36aab250e06727d471"],
]
const OTHERS: Array[String] = [
	"Movement: 100STYLE dataset by Ian Mason, Sebastian Starke and Taku Komura, CC BY 4.0, retargeted to the characters\n    https://ianxmason.github.io/100style  ·  https://zenodo.org/record/8127870",
	"Movement: the CMU Graphics Lab Motion Capture Database, created with funding from NSF EIA-0196217\n    http://mocap.cs.cmu.edu",
	"Death animation: Quaternius, Universal Animation Library (CC0)",
	"Textures: Poly Haven (CC0)",
	"Sounds: OpenGameArt.org, The Free Firearm Sound Library, 100 CC0 SFX, 100 CC0 metal and wood SFX, Different steps, Gun reload sounds, Gun reload lock or click sound (all CC0); the rest was made for this game",
	"Font: Barlow Condensed, copyright 2017 The Barlow Project Authors (SIL Open Font License 1.1)",
	"C4 model, icons and map: made for this game",
	"Engine: Godot Engine (MIT), godotengine.org/license",
]


static func text() -> String:
	var lines: Array[String] = ["3D models from Sketchfab, licensed CC BY 4.0 (" + LICENSE + ").",
		"Changed for this game: scaled, polygons and textures reduced, parts removed, added or recoloured, characters fitted to one skeleton.", ""]
	for row: Array in MODELS:
		lines.append("%s: \"%s\" by %s\n    %s" % row)
	lines.append("")
	lines.append_array(OTHERS)
	return "\n".join(lines)
