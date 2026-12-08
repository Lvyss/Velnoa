# Stand E-06 (Toko Makanan) - laporan

Dites di Godot 4.4.1 (headless + render Compatibility/OpenGL). Semua file taruh di `res://scenes/Stand Food/`.

## Angka aktual

| Item                      | Hasil                                                     | Budget |
| ------------------------- | --------------------------------------------------------- | ------ |
| Draw call main pass       | 5 (Body, Stools, MenuBoard, Label3D, LanternGlow)         | <=5    |
| Draw call shadow pass     | 1 (hanya Body)                                            | -      |
| Segitiga Body             | 1616                                                      | <=1800 |
| Segitiga stool            | 58 (x4 instance)                                          | <=60   |
| Segitiga MenuBoard / Glow | 18 / 4                                                    | -      |
| Total segitiga            | sekitar 1870 + Label3D                                    | <=2200 |
| Material                  | 2 (1 shared atlas+vertex color, 1 glow additive unshaded) | 2      |
| Winding check builder     | 0 face terbalik                                           | -      |

## Ukuran (meter)

Lebar 4.0, kedalaman 2.8, deck 0.2, counter 1.0 (dalam 0.5), stool 0.65, tiang 2.45, ridge 3.7.
Sekitar 43% lebar GuildHall dan setinggi sepertiganya. Pintu GuildHall 2.4 m, jadi 1 NPC muat di belakang counter (ruang kerja 2.3 m dalam).

## Asumsi

- Depan terbuka menghadap +Z (sama seperti pintu GuildHall). Kamera tinggi dari +Z.
- Counter menutup seluruh sisi depan sesuai spesifikasi, jadi NPC tidak "masuk" lewat pintu: cukup spawn di `NpcSpot` (0, 0.2, -0.15) yang 1.1 m dari counter dan 0.8 m dari rak, supaya billboard tidak menembus.
- Deck hanya visual, collision cuma 4 BoxShape3D (counter, dinding belakang, 2 dinding ujung). Collision layer default; `CounterInteract` layer 0, mask default (1).
- Engine 4.4.1, renderer Compatibility. Tidak ada fitur khusus renderer. Di 4.3 ke bawah semuanya tetap jalan.
- Atlas yang disertakan adalah placeholder yang kulukis lewat kode (14 sel dipakai). Ganti `stand_atlas.png` dengan lukisan pixel-art asli; layout sel ada di `CELLS` di builder. Emisi lentera di `stand_atlas_emission.png` (sel lantern_glass saja).
- Hidden face: sisi bawah deck/tiang/meja/rak, ujung balok, sisi dinding bersama tiang, bagian bawah counter, dan sisi luar dinding belakang (`BAKE_BACK_OUTER=false`) dibuang. Pembuangan sebagian dilakukan manual per objek, bukan deteksi otomatis.
- UV2 lightmap aktif (`GENERATE_UV2`). `LIGHTMAP_TEXEL=0.25`, karena 0.1 membuat xatlas crash di rak.
- Builder berupa EditorScript: buka file, File > Run (Ctrl+Shift+X). Hasil .res sudah kubuatkan, jadi tidak wajib dijalankan lagi kecuali mengubah parameter.
- Scene tidak butuh .res/atlas untuk terbuka (pakai kotak placeholder + tint). Script root `@tool` memuatnya otomatis kalau ada. Transform stool dan glow diisi script root (headless tidak menyimpan buffer MultiMesh).
- `MenuBoard` mendapat script `stand_menu_board.gd` saat load. Pakai `apply_menu([{id,name,price,stock}])`, `update_item(id, price, stock)` atau `bind_source(obj, &"menu_changed")`. Tanpa `_process`.
- Visibility range: satu `@export visibility_distance` (60 m, fade self) di root. `use_real_lights` default false; kalau true menambah 1 OmniLight3D tanpa shadow.
- Tidak diuji: tampilan di game asli (pencahayaan, kamera, tone mapping), dan tidak ada GPU asli di sini, jadi performa 60 FPS belum diukur.
