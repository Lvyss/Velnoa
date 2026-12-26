# Standar 3 Material Elderbrook City (Kayu, Batu, Besi)

Dokumen ini adalah **Art Bible & Panduan Teknis** untuk menjaga konsistensi visual seluruh bangunan dan *props* di **Elderbrook City** (`scenes/Valtheria/Greenhollow/Elderbrook City/`).

> **Prinsip Utama:**
> Setiap bangunan atau *prop* **tetap memiliki file tekstur albedo/atlas campurannya masing-masing** (agar bentuk susunan batu, lebar papan, jelaga tungku, lumut, kain, roti, ukiran, dll bebas menyesuaikan geometri aset tersebut dan tidak bertabrakan UV), namun **jenis material, keluarga warna, tekstur mikro, dan sifat PBR** untuk **Kayu**, **Batu**, dan **Besi** wajib mengacu pada 1 sumber pusat ini.

---

## 1. Arsitektur Library Pusat (`ElderbrookMaterials`)

Lokasi: `scenes/Valtheria/Greenhollow/Elderbrook City/Materials/`

| File | Fungsi |
|---|---|
| `elderbrook_material_palette.gd` | **Single Source of Truth** (`class_name ElderbrookMaterialPalette`): menyimpan seluruh konstanta warna sRGB, sub-varian, mortar, lumut, jelaga, patina, nilai `roughness`, `metallic`, serta fungsi `compensate_vcol()`. |
| `elderbrook_material_painter.gd` | **Mesin Lukis Hand-Painted** (`class_name ElderbrookMaterialPainter`): menyediakan fungsi `sample_wood()`, `sample_stone()`, `paint_masonry_region()`, `sample_iron()`, `make_orm()`, dan `bake_normal_region()`. |
| `Testing/ElderbrookMaterialShowcase.tscn` | **Mini-Diorama Pengujian 3D**: gerbang batu, pintu kayu, lentera besi menyala, jalan cobble, peti, serta display rak kayu & zirah baja dengan tombol `[F1]–[F4]` (Base Color → Texture → Shading → Full Lighting) dan `[1]–[4]` (Pagi/Siang/Sore/Malam). |
| `Testing/elderbrook_material_swatches.png` | Papan referensi cepat 12 sampel (Baris 1: Kayu, Baris 2: Batu, Baris 3: Besi & Baja). |

---

## 2. Tabel Standar Warna & PBR (`gl_compatibility` Calibrated)

Nilai albedo di bawah ini telah dikalibrasi secara fisik terhadap pencahayaan asli **`Greenhollow.tscn` (`day_night_cycle.gd`, `sun_energy = 1.42 – 1.62`, `ACES Tonemap exposure = 0.94`)** agar hasil di layar tidak pucat/terbakar putih di bawah sinar matahari maupun menghitam di area teduh.

### A. Material 1 — Kayu Elderbrook (*Rich Aged Warm Oak / Walnut*)
- **Karakter:** Cokelat *oak-walnut* hangat alami (tidak merah-oranye mencolok, tidak pucat kardus), serat memanjang tenang, alur sambungan papan gelap lembut dengan *catchlight* tipis di tepi papan.

| Varian (`WoodVariant`) | Peruntukan | Base Hex | Light Hex | Dark Hex | Crevice Hex | Roughness | Metallic |
|---|---|---|---|---|---|---|---|
| `TIMBER` | Balok struktur, tiang, rangka *half-timber*, kuda-kuda | `#5B422F` | `#765940` | `#412E20` | `#251911` | `0.82 – 0.92` | `0.00` |
| `PLANK` | Papan dinding, pintu gerbang, peti, rak, meja, tong, perisai | `#70533B` | `#8D6C4F` | `#523B29` | `#291C13` | `0.76 – 0.87` | `0.00` |
| `TRIM` | Gagang tombak/senjata, rak halus, tiang *display*, lis perabot | `#674B34` | `#836347` | `#4A3424` | `#261A11` | `0.62 – 0.74` | `0.00` |

### B. Material 2 — Batu Elderbrook (*Weathered Warm Limestone / Fieldstone*)
- **Karakter:** Batu kapur gunung *warm grey-taupe* berpori mineral halus (*matte*, bebas cincin kontur berulang), variasi halus antar blok hangat (*buff* `#6C6357`) dan sejuk (*slate* `#53514D`), tepi atas menangkap *dry-brush catchlight*, nat/mortar tipis berdebu.
- **Warna Pendamping Seragam:** Mortar Tembok `#3F3A33` · Nat Tanah Cobble `#413528` · Lumut Zaitun `#48572D` · Jelaga Tungku `#282522` · Plester Lapuk `#746E65`.

| Varian (`StoneVariant`) | Peruntukan | Base Hex | Warm / Cool | Bevel Catchlight | Roughness | Metallic |
|---|---|---|---|---|---|---|
| `ASHLAR` | Blok tembok kota, pilar gerbang, pondasi bangunan | `#7B756B` | `#8A7F70` / `#6D6A65` | `#A59E93` | `0.89 – 0.96` | `0.00` |
| `COBBLE` | Jalan batu *cobble*, *plaza* bundar, lantai platform | `#5F5A52` | `#6C6356` / `#53514C` | `#80796F` | `0.88 – 0.96` | `0.00` |
| `RUBBLE` | Batu kasar tungku, cerobong, sumur, *plinth* dasar | `#726C64` | `#807669` / `#65625D` | `#979086` | `0.90 – 0.97` | `0.00` |
| `CARVED` | Patung plaza, tutup pilar (*capstone*), *curb* tepi jalan | `#8B847A` | `#968D80` / `#7F7B74` | `#B0A99E` | `0.84 – 0.92` | `0.00` |

### C. Material 3 — Besi & Baja Elderbrook (*Wrought Iron & Hammered Steel*)
- **Catatan Penting Renderer `gl_compatibility`:** Pada OpenGL 3.3 tanpa *ReflectionProbe* lokal di tiap interior, `metallic > 0.80` membunuh *diffuse albedo* menjadi hitam pekat di area teduh. Karena itu standar Elderbrook memakai **`metallic = 0.38 – 0.44` + `metallic_specular = 0.50 – 0.56`** sehingga rona perak/charcoal *hand-painted* tetap terbaca jelas di ruang teduh sekaligus memantulkan kilau logam tajam saat terkena cahaya.

| Varian (`IronVariant`) | Peruntukan | Base Hex | Highlight Hex | Dark / Crevice | Patina Hex | Roughness | Metallic |
|---|---|---|---|---|---|---|---|
| `WROUGHT` *(Besi Tempa Gelap)* | Rangka lentera, engsel & *strap* gerbang, ring tong, klem, paron | `#2F3237` | `#585E67` | `#191B1F` / `#101114` | `#3C352F` | `0.42 – 0.56` | `0.44` |
| `FORGED` *(Baja Tempa Terang)* | Zirah pelat, helm, bilah pedang & tombak, *rim* perisai, paku keling | `#7A828C` | `#D5DDE6` | `#424851` / `#191B20` | `#70635B` | `0.28 – 0.42` | `0.38` |

---

## 3. Standar Kanal Tekstur ORM & Normal Map

Untuk semua atlas campuran bangunan (`StandardMaterial3D`):
1. **Peta ORM (`*_orm.png` atau `*_roughness.png` RGBA8):**
   - **Kanal Red (`0`):** Ambient Occlusion (`ao_light_affect = 0.32 – 0.36`)
   - **Kanal Green (`1`):** Roughness (`roughness = 1.0`, `roughness_texture_channel = 1`)
   - **Kanal Blue (`2`):** Metallic per-piksel (`metallic = 1.0`, `metallic_texture_channel = 2`) — memastikan kayu/batu `0.0` dan bagian besi `0.38 – 0.44` dalam 1 *draw call*!
2. **Normal Map:**
   - Gunakan kemiringan lembut (`normal_scale = 0.68 – 0.85`, `bake_normal_region` *strength* `0.95 – 1.45`) agar tepi batu terlihat membulat alami tanpa garis cincin hitam keras.
3. **Emission (bila ada kaca lentera):**
   - **WAJIB** set `emission_operator = 1` (*Multiply*), `emission = Color(1, 1, 1, 1)`, dan tekstur `emission` hitam `(0,0,0)` pada semua sel non-lampu.

---

## 4. Contoh Pemakaian untuk Bangunan Baru (`Inn`, `Guild`, `Toserba`, `PotionShop`)

```gdscript
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")

# 1. Mengambil piksel papan kayu vertikal (misal 4 papan di dalam 1 sel UV):
var res_wood := Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {
    "vertical": true, "planks": 4, "wear": 0.25, "seed": 101
})
albedo.set_pixel(x, y, res_wood["albedo"])
orm.set_pixel(x, y, Pnt.make_orm(res_wood["ao"], res_wood["rough"], res_wood["metal"]))

# 2. Melukis region tembok batu multi-ukuran otomatis lengkap dengan normal & ORM:
Pnt.paint_masonry_region(
    Rect2i(0, 512, 512, 512), Pal.StoneVariant.ASHLAR, 8, 5.0,
    albedo, normal, orm,
    {"bottom_moss": 0.35, "normal_strength": 1.15, "seed": 202}
)

# 3. Mengambil piksel besi tempa atau baja tempa:
var res_iron := Pnt.sample_iron(u, v, Pal.IronVariant.WROUGHT, {"patina": 0.25, "seed": 303})
```

---

## 5. Daftar 7 Aset Aktif yang Sudah Terstandarisasi

1. **Walls** (`Walls/walls_atlas_generator.gd.gd` → `walls_atlas_*.png` + `walls_atlas_mat.tres`)
2. **Roads — Cobble & Plaza** (`Roads/roads_generator_textures.gd` → `cobble_*.png`, `plaza_*.png`, `roads_mat.tres`)
3. **Blacksmith Body** (`Blacksmith/Body/blacksmith_atlas_generator.gd` → `blacksmith_atlas_*.png` + `blacksmith_atlas_mat.tres`)
4. **Blacksmith Armor** (`Blacksmith/Armor/armor_test_builder.gd` → `armor_atlas.png`, `armor_orm.png`, `armor_normal.png`, `armor_mat.tres`)
5. **Blacksmith Sword** (`Blacksmith/Sword/sword_test_builder.gd` → `sword_atlas.png`, `sword_mat.tres`)
6. **Food Stall** (`Food Stall/Body/food_stall_atlas_generator.gd` → `stand_atlas_*.png` + `food_stall_atlas_mat.tres`)
7. **Statue** (`Statue/statue_body_builder.gd` & `Statue/statue_atlas_generator.gd` → `statue_lowpoly_*.png` + `statue_lowpoly_mat.tres`)
