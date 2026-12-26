# Peta File & Panduan Pengelolaan — Terrain, Atmosfer, & Jalan Greenhollow

> **Terakhir diverifikasi:** OpenGL 3.3 `gl_compatibility` (`0` shader error, `0` referensi rusak). `10` file lama/duplikat (`19` file termasuk `.import`/`.uid`) sudah dibersihkan.

---

## 1. Hierarki Scene Utama

```text
Valtheria.tscn (Root Dunia)
├── Player.tscn                 (Karakter, Kamera TPP far=2500m, PlanarSpriteShadow)
├── DebugOverlay.gd             (HUD [F3]: FPS, Draw Calls, Tris, Jam, Hotkey)
└── Greenhollow.tscn            (Region Greenhollow @ (-1458, 0, 640))
    ├── WorldEnvironment        (Langit Awan Volumetrik, Kabut Dinamis, ACES, Glow)
    ├── Sun (day_night_cycle.gd)(Orbit 24 Jam, Cuaca Awan, Lentera Kota, Shadow)
    ├── CinemaVignette          (Vignette halus)
    ├── Terrain                 (GreenhollowTerrain.tscn: 19 Chunk 4-LOD, Ocean, River)
    └── Elderbrook              (Elderbrook.tscn @ (3.84, 10, 82.37): Kota, Walls, Roads, PlanarShadows)
```

---

## 2. Daftar Lengkap Fungsi Per File

### A. Konfigurasi Proyek, Dunia, & Pemain

| File                                            | Status           | Fungsi & Data yang Disimpan                                                                                                                                                                                                                              |
| ----------------------------------------------- | ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `project.godot`                                 | **Edit Manual**  | Setting engine (`gl_compatibility`, `Jolt Physics`, shadow `2048` soft filter `2`) + **6 Shader Global** (`valtheria_sun_dir`, `valtheria_sun_color`, `valtheria_sky_top`, `valtheria_sky_horizon`, `valtheria_cloud_params`, `valtheria_shadow_color`). |
| `scenes/Valtheria/Valtheria.tscn`               | **Scene Utama**  | Root dunia Valtheria: menempatkan `Greenhollow`, `Player` utama di dekat Gerbang Selatan, dan `DebugOverlay`.                                                                                                                                            |
| `scenes/Valtheria/Greenhollow/Greenhollow.tscn` | **Scene Region** | Root region Greenhollow: menggabungkan `WorldEnvironment`, `Sun` (`day_night_cycle.gd`), `CinemaVignette`, `GreenhollowTerrain`, dan `Elderbrook`.                                                                                                       |
| `core/Player/Player.tscn` & `Player.gd`         | **Edit Manual**  | Kontrol gerak (`1,5 / 4,5 / 7 m/s`), kamera TPP (`near=0,15 far=2500`), touch UI, auto-deduplikasi jika ada `Player` ganda, dan generator `PlanarSpriteShadow` (2 tris, aktif saat mode Planar Shadow `[R]`).                                            |
| `core/Debug/DebugOverlay.gd`                    | **Edit Manual**  | HUD debug `[F3]`: FPS, draw calls, triangles, VRAM, posisi, jam & fase waktu, jenis awan, mode shadow, & daftar hotkey.                                                                                                                                  |

---

### B. Core Generator & Shader Terrain (`scenes/Valtheria/Greenhollow/Terrain/`)

| File                                                                                     | Status                    | Fungsi & Data yang Disimpan                                                                                                                                                                                                                               |
| ---------------------------------------------------------------------------------------- | ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `greenhollow_terrain_config.gd`                                                          | **PUSAT EDIT**            | **Satu-satunya file angka untuk revisi terrain:** ukuran region (`1152×768 m`), posisi kota, tinggi bukit/gua, jalur sungai & cabang utara, koordinat 5 jalan tanah (segaris gerbang), jarak 4-LOD, & radius collision streaming.                         |
| `greenhollow_terrain_builder.gd`                                                         | **Tombol Run**            | `EditorScript` untuk rebuild terrain dari Godot Editor (`File → Run`). Memanggil `greenhollow_terrain_generator.gd`.                                                                                                                                      |
| `greenhollow_terrain_generator.gd`                                                       | **Mesin Generator**       | Membangun heightmap `1 m/px`, memotong area Aldmere NE, memahat bukit/pantai/sungai/jalan, menghasilkan splatmap `2560×2048`, memotong 19 chunk × 4 LOD + edge skirt + collision, chunk Ocean adaptif, mesh RiverWater, & pack `GreenhollowTerrain.tscn`. |
| `greenhollow_textures_generator.gd`                                                      | **Generator Tekstur**     | Menghasilkan 4 set tekstur PBR seamless `1024×1024` (`grass`, `dirt`, `sand`, `rock`: albedo/normal/hr) bergaya kuas hand-painted + `terrain_noise_lut.png`.                                                                                              |
| `greenhollow_chunk_streamer.gd`                                                          | **Runtime Script**        | Terpasang di `GreenhollowTerrain`: hanya mengaktifkan `HeightMapShape3D` chunk dalam radius `340 m` dari kamera (dicek tiap `0,4 s`) untuk hemat Jolt Physics.                                                                                            |
| `GreenhollowTerrain.tscn`                                                                | **Auto-Generated**        | Scene jadi terrain (19 chunk 4-LOD + collision, 18 chunk `Ocean`, `RiverWater`). Jangan edit manual — ubah via config lalu rebuild.                                                                                                                       |
| `greenhollow_terrain.gdshader` & `greenhollow_terrain_mat.tres`                          | **Shader & Mat (LOD0/1)** | Shader terrain utama: 1024px Anisotropic, dual-scale `rot37()` anti-tiling, height-blend, distance softening (`>135 m` jadi 0 fetch detail), bayangan awan bergerak, pantai basah, & dasar laut.                                                          |
| `greenhollow_terrain_far.gdshader` & `greenhollow_terrain_far_mat.tres`                  | **Shader & Mat (LOD2/3)** | Shader ultra-ringan (3 fetch total) untuk bukit & gunung jauh (`>440 m`) dengan warna makro yang 100% sama dengan shader utama (0 belang antar LOD).                                                                                                      |
| `greenhollow_water.gdshader`, `greenhollow_ocean_mat.tres`, `greenhollow_river_mat.tres` | **Shader & Mat Air**      | Shader air anime realistis (Laut & Sungai): busa pantai/arus sungai + Fresnel refleksi warna langit real-time + kilau pantulan Matahari/Bulan.                                                                                                            |
| `greenhollow_greybox.gdshader` & `greenhollow_greybox_mat.tres`                          | **Debug Greybox**         | Shader garis kontur elevasi (hanya dipakai jika `BUILD_STAGE` diubah ke `2` atau `3` di config).                                                                                                                                                          |

---

### C. Atmosfer, Langit Awan, Siklus Siang–Malam, & Bayangan (`Terrain/shadows/`)

| File                                                              | Status                   | Fungsi & Data yang Disimpan                                                                                                                                                                                                                                                              |
| ----------------------------------------------------------------- | ------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `day_night_cycle.gd`                                              | **PUSAT ATMOSFER**       | `@tool` script pada node `Sun`: mengatur orbit 24 jam (Matahari siang & Bulan malam), 6 fase warna/kabut/langit/awan, acak 5 jenis awan dunia nyata per hari (`[C]`), nyala/flicker/halo lentera kota otomatis, sinkron 6 shader global, dan toggle shadow `[R]` (`2K-Soft` ↔ `Planar`). |
| `valtheria_sky.gdshader` & `valtheria_sky_mat.tres`               | **Shader Langit & Awan** | Langit Rayleigh+Mie, bintang kelap-kelip, Bulan berkawah, serta **3 ketinggian awan dunia nyata** (Cirrus tinggi, Altocumulus berombak dengan underlighting senja, & Cumulus 3D kembang kol berbayang multiple-scattering) yang bergerak & melengkung mengikuti bumi.                    |
| `cloud_lut_generator.gd`                                          | **Generator LUT**        | Script sekali jalan untuk membuat ulang `cloud_shape_lut.png` (Perlin-Worley cauliflower `512×512`).                                                                                                                                                                                     |
| `planar_shadow.gdshader` & `planar_shadow_mat.tres`               | **Shader Planar**        | Proyeksi bayangan gepeng 1-pass (Hardware Stencil anti double-darkening) untuk `Elderbrook/PlanarShadows` saat mode cepat `[R]` diaktifkan.                                                                                                                                              |
| `planar_sprite_shadow.gdshader` & `planar_sprite_shadow_mat.tres` | **Shader Sprite**        | Proyeksi bayangan siluet animasi `AnimatedSprite3D` (2 tris, mengikuti lereng & arah `Sun`) saat mode Planar Shadow `[R]` aktif.                                                                                                                                                         |

---

### D. Data Sumber & Peta (`Terrain/source/`)

| File                          | Status              | Fungsi & Data yang Disimpan                                                                                                      |
| ----------------------------- | ------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `greenhollow_mask.png`        | **Input Wajib**     | Mask garis pantai & batas wilayah putih `2000×1332` (acuan utama pemotongan daratan Greenhollow vs Laut vs Aldmere NE).          |
| `greenhollow_map_ref.jpg`     | **Input Referensi** | Gambar peta berwarna Greenhollow `2000×1333` (acuan visual posisi jalan, sungai, pasir, & bukit).                                |
| `greenhollow_heightmap.exr`   | **Auto-Generated**  | Heightmap utama 32-bit float `1281×1025` (`1 m/px`) seluruh region sebelum dipotong menjadi chunk.                               |
| `greenhollow_splatmap.png`    | **Auto-Generated**  | Splatmap global Lossless RGBA8 `2560×2048` (`0,5 m/px`): `R`=jalan tanah, `G`=pasir, `B`=batu gua/tebing, `A`=gradasi padang NE. |
| `greenhollow_water_depth.png` | **Auto-Generated**  | Peta kedalaman laut Lossless untuk gradasi biru-toska & busa ombak garis pantai.                                                 |
| `greenhollow_land_mask.png`   | **Debug Output**    | Visualisasi klasifikasi darat Greenhollow (hijau), laut (biru), dan area Aldmere yang dipotong (kuning).                         |
| `preview_topdown_stage4.png`  | **Debug Output**    | Render pratinjau tampak atas penuh hasil build terakhir (memudahkan cek bentuk pulau/sungai/jalan tanpa buka 3D).                |

---

### E. Tekstur PBR & LUT (`Terrain/textures/`)

| Kelompok File                          | Resolusi & Format  | Fungsi                                                                                                           |
| -------------------------------------- | ------------------ | ---------------------------------------------------------------------------------------------------------------- |
| `terrain_grass_{albedo,normal,hr}.png` | `1024×1024` BC7 HQ | Set PBR rumput hand-painted zaitun-keemasan (`hr`: R=roughness, G=height, B=AO).                                 |
| `terrain_dirt_{albedo,normal,hr}.png`  | `1024×1024` BC7 HQ | Set PBR jalan tanah krem-pasir hangat (**dipakai bersama 100% oleh `GreenhollowTerrain` & `Elderbrook/Roads`**). |
| `terrain_sand_{albedo,normal,hr}.png`  | `1024×1024` BC7 HQ | Set PBR pasir pantai barat & teluk utara.                                                                        |
| `terrain_rock_{albedo,normal,hr}.png`  | `1024×1024` BC7 HQ | Set PBR batu tebing pantai (>36°) & gundukan gua.                                                                |
| `terrain_noise_lut.png`                | `512×512` Lossless | Noise 4-kanal seamless (anti-tiling terrain, bayangan awan di tanah, riak air, & cirrus/altocumulus langit).     |
| `cloud_shape_lut.png`                  | `512×512` Lossless | Tekstur Perlin-Worley 4-kanal (kubah kembang kol cumulus & lembaran altocumulus).                                |

---

### F. Chunk Geometri & Air (`Terrain/chunks/` — Semua Auto-Generated)

| Pola Nama File                           |             Jumlah | Fungsi                                                                                                                   |
| ---------------------------------------- | -----------------: | ------------------------------------------------------------------------------------------------------------------------ |
| `chunk_X_Z_lod0.res` .. `lod3.res`       | `76` file (`19×4`) | Mesh terrain per chunk `256 m`: `LOD0` (`2 m`), `LOD1` (`4 m` + skirt), `LOD2` (`8 m` + skirt), `LOD3` (`16 m` + skirt). |
| `chunk_X_Z_col.res`                      |          `19` file | Bentuk collision `HeightMapShape3D` per chunk (dengan lubang `NAN` di luar batas mask putih).                            |
| `ocean_in_X_Z.res` + `ocean_horizon.res` |          `18` file | Mesh laut adaptif frustum-culled (`2.912` tris total), terpotong bersih di kuadran Aldmere.                              |
| `river_water.res`                        |           `1` file | Mesh permukaan air 3D sungai utama + cabang retakan air utara (monoton turun ke muara barat).                            |

---

### G. Kota Elderbrook & Overlay Jalan (`Elderbrook City/` & `Elderbrook City/Roads/`)

| File                                            | Status                 | Fungsi & Data yang Disimpan                                                                                                                                         |
| ----------------------------------------------- | ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Elderbrook.tscn`                               | **Scene Kota**         | Menggabungkan `Buildings`, `Walls`, `Roads`, `StatueLowPoly`, `PlanarShadows` (plus `Player` & `DebugOverlay` hanya untuk tes standalone).                          |
| `elderbrook_lod_setup.gd`                       | **Runtime Script**     | Menyetel `visibility_range_end` (`100 / 260 / 420 m`) & `distance_fade` lampu kota 1× saat `_ready()` (0 beban per frame).                                          |
| `elderbrook_shadow_proxy_builder.gd`            | **Tombol Run**         | `EditorScript` untuk membake ulang 1 mesh bayangan gabungan (`elderbrook_shadows.res`) setiap kali bangunan kota selesai/ditambah.                                  |
| `elderbrook_shadows.res`                        | **Auto-Generated**     | Mesh 1-draw-call proxy bayangan planar untuk bangunan & tembok terlihat di Elderbrook.                                                                              |
| `Roads/RoadsBuilder.gd`                         | **Tombol Run**         | `EditorScript` generator jalan kota murni (hanya quad jalan batu & tanah, tanpa rumput, segaris dengan 4 gerbang terrain) → output `Roads.tscn` & `roads_mask.png`. |
| `Roads/Roads.tscn` & `Roads/roads_mask.png`     | **Auto-Generated**     | Mesh overlay jalan (`12` sub-chunk, `1.810` tris, cull di `185 m`) & mask RGBA Lossless (`R`=tanah, `G`=batu, `B`=jejak).                                           |
| `Roads/roads.gdshader` & `Roads/roads_mat.tres` | **Shader & Mat Jalan** | Shader jalan kota (cobble + plaza parallax + jalan tanah yang 100% berbagi tekstur & bayangan awan dengan `GreenhollowTerrain`).                                    |
| `Roads/cobble_*.png` & `Roads/plaza_*.png`      | **Tekstur Batu**       | Tekstur PBR jalan batu & plaza melingkar Elderbrook (di-generate oleh `Roads/roads_generator_textures.gd`).                                                         |

---

## 3. Panduan Revisi Cepat (Cheat-Sheet)

| Kalau Ingin Mengubah...                                             | File yang Diedit                                                                 | Lalu Jalankan                                                            |
| ------------------------------------------------------------------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| **Tinggi bukit, gua, sungai, atau lebar/jalur jalan luar kota**     | `Terrain/greenhollow_terrain_config.gd`                                          | Buka `Terrain/greenhollow_terrain_builder.gd` → `File → Run`             |
| **Warna/vibes pagi, siang, sore, malam, kabut, atau durasi 1 hari** | `Terrain/shadows/day_night_cycle.gd` (atau Inspector node `Greenhollow/Sun`)     | Langsung terlihat live!                                                  |
| **Kecepatan, ketebalan, atau pola awan**                            | `Terrain/shadows/valtheria_sky_mat.tres` / `CLOUD_TYPES` di `day_night_cycle.gd` | Langsung terlihat live!                                                  |
| **Jalur jalan di dalam tembok Elderbrook**                          | `Elderbrook City/Roads/RoadsBuilder.gd`                                          | Buka `RoadsBuilder.gd` → `File → Run`                                    |
| **Bayangan planar setelah bangunan baru selesai ditampilkan**       | —                                                                                | Buka `Elderbrook City/elderbrook_shadow_proxy_builder.gd` → `File → Run` |

### Hotkey Testing di Runtime (`Valtheria.tscn`)

- `[1]` Pagi Berkabut | `[2]` Siang Cerah | `[3]` Sore Golden Hour | `[4]` Malam Bulan
- `[C]` Ganti 5 Jenis Awan Dunia Nyata (`Campuran Natural`, `Cumulus Menjulang`, `Senja Berombak`, `Cirrus Tipis`, `Mendung Merata`)
- `[F]` Toggle Kabut Ekstra | `[R]` Toggle Shadow (`2K-Soft` ↔ `Planar`) | `[P]` Pause/Resume Waktu | `[T]` Speed (`1 mnt` ↔ `12 mnt`) | `[F3]` Debug HUD

---

## 4. File Lama / Tidak Terpakai yang Sudah Dihapus (`19` file & sidecar)

- `Terrain/chunks/chunk_4_0_col.res` (sisa chunk Aldmere sebelum pemotongan mask putih)
- `Terrain/shadows/planar_shadow_sun_sync.gd` (+ `.uid`) — digantikan penuh oleh `day_night_cycle.gd`
- `Terrain/source/preview_topdown_stage2.png` (+ `.import`) — preview lama Stage 2
- `Elderbrook City/Roads/grass_{albedo,normal,height_rough}.png` (+ `.import`) — rumput lama sudah dihapus dari `Roads`
- `Elderbrook City/Roads/dirt_{albedo,normal,height_rough}.png` & `noise_lut.png` (+ `.import`) — kini memakai tekstur bersama di `Terrain/textures/`
