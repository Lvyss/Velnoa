# Smithy (Pandai Besi) - laporan

Dites di Godot 4.4.1 (render Compatibility/OpenGL). Taruh semua file di `res://assets/smithy/`, buka `smithy.tscn`.
Aset murni: tanpa collision, tanpa script, tanpa interaksi.

| Item | Hasil |
|---|---|
| Node | Smithy > Body (mesh gabungan, 1 material) + FireGlow (3 quad additive) |
| Draw call | 2 |
| Segitiga | 5891 (Body) + 6 (glow) |
| Material | 2 (atlas + vertex color + emisi, dan glow additive) |
| Face terbalik | 0 |

Ukuran: platform 9.8 x 5.4 m. Bengkel kiri (atap miring, tinggi di belakang), forge + cerobong 4.8 m di tengah, gudang kanan beratap pelana (puncak 4.3 m, depan terbuka).

Isi: paving batu acak berlumut, anvil di tunggul, tong air, meja kerja dengan palu/tang, rak perkakas, lentera gantung, bellows, forge dengan lengkung batu + api + bara + lubang abu, cerobong batu bertonjolan, rak panci, peti, ingot, tong, tumpukan kayu, peti kayu bakar, rak senjata, perisai, 2 manekin baju zirah, helm, pelindung kaki.

Catatan:
- Atlas `smithy_atlas.png` hasil lukisan kode (placeholder), bukan lukisan tangan seperti referensi. Ganti dengan pixel-art asli di sel yang sama (`CELLS` di builder). Emisi (api, bara, kaca lentera) ada di `smithy_atlas_emission.png`.
- UV2 lightmap dimatikan (`GENERATE_UV2=false`): xatlas crash di mesh sebesar ini. Pecah mesh dulu kalau mau bake.
- Sarang laba-laba tidak dibuat (butuh alpha, melanggar aturan tanpa transparansi).
- Builder berupa EditorScript (File > Run). `.res` sudah jadi, tidak wajib dijalankan ulang.
- Tidak diuji di game asli (cahaya, kamera, performa di GPU nyata).
