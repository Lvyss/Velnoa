res://
│
├── project.godot Main Scene -> Valtheria.tscn
│
├── core/ SISTEM GLOBAL
│ ├── Player/
│ │ ├── Player.tscn [buat dulu]
│ │ ├── Player.gd [buat dulu]
│ │ ├── CameraRig.tscn [buat dulu] kamera TPP
│ │ └── sprites/ [nanti]
│ ├── WorldManager/ [nanti] streaming chunk
│ └── GameState/ [nanti] save, quest, flag
│
├── entities/ YANG BERGERAK / HIDUP
│ ├── Enemies/
│ │ ├── Goblin/ [nanti] Goblin.tscn, .gd, sprites/
│ │ └── Wolf/ [nanti]
│ ├── Npcs/
│ │ └── Blacksmith/ [nanti] orangnya, bukan bangunan
│ └── Animals/ [nanti]
│
├── items/ BARANG
│ ├── Weapons/
│ │ └── IronSword/ [nanti] .tscn (3D), .tres (data), icon.png
│ ├── Armor/ [nanti]
│ ├── Consumables/
│ │ └── HealthPotion/ [nanti]
│ └── Materials/ [nanti]
│
├── ui/ [nanti] HUD, inventory, dialog, menu
│
├── shared/ DIPAKAI LEBIH DARI SATU AREA
│ ├── nature/ [nanti] model pohon, batu, rumput
│ ├── props/ [nanti] pagar, tong, peti
│ ├── materials/ [nanti]
│ └── shaders/ [nanti]
│
└── scenes/ DUNIA (TEMPAT)
└── Valtheria/
├── Valtheria.tscn [buat dulu] cahaya, environment, Player, Greenhollow
│
├── Greenhollow/
│ ├── Greenhollow.tscn [buat dulu] Terrain + Elderbrook
│ │
│ ├── Terrain/ [ada]
│ │ ├── source/ heightmap sumber
│ │ └── chunks/ [nanti] potongan otomatis
│ │
│ ├── Nature/ [nanti] penempatan pohon, rumput (MultiMesh)
│ │
│ ├── Elderbrook/
│ │ ├── Elderbrook.tscn [buat dulu] <- tempat kamu kerja
│ │ ├── ElderbrookTest.tscn [buat dulu] preview + cahaya + pemain
│ │ ├── Walls/ [buat dulu] greybox 200 x 150 m, 4 gerbang
│ │ ├── Plaza/ [buat dulu] 30 m + sumur
│ │ ├── Roads/ [buat dulu]
│ │ ├── Props/ [nanti] pohon tua, kebun
│ │ │
│ │ ├── Guild/ [ada, selesai]
│ │ │ ├── Guild.tscn
│ │ │ ├── GuildInterior.tscn
│ │ │ ├── meshes/ (sekarang: mesh)
│ │ │ ├── materials/
│ │ │ └── textures/ (sekarang: materials/Textures)
│ │ ├── AlchemistHouse/ [ada] pondok kanan
│ │ ├── Inn/ [ada] isi masih placeholder
│ │ ├── Blacksmith/ [ada] rapikan Armor/Body/Sword
│ │ ├── FoodStall/ [ada]
│ │ ├── GeneralStore/ [ada]
│ │ └── PotionShop/ [ada] hapus folder "contoh"
│ │
│ └── GravenmawDungeon/ [ada]
│ └── GravenmawDungeon.tscn [nanti]
│
└── Aldmere/ [nanti] pola sama seperti Greenhollow
