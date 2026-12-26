# Aturan Dasar — Valtheria

## 1. Skala & Satuan

- **1 unit Godot = 1 meter**
- Scale root scene selalu `(1, 1, 1)`
- Origin bangunan di **dasar tengah**, bagian depan (pintu) konsisten satu arah
- Titik `(0, 0, 0)` dunia di **tengah peta** (jarak terjauh ±5 km, masih aman untuk presisi float)

---

## 2. Ukuran Manusia & Benda

| Benda           | Ukuran                     |
| --------------- | -------------------------- |
| Tinggi pemain   | 1,7 m (tinggi mata ~1,6 m) |
| Pintu           | 2,2–2,4 m                  |
| Plafon interior | 3,0–3,5 m                  |
| Jalan/gang      | minimal 4 m                |
| Anak tangga     | 18–20 cm                   |
| Tembok kota     | tinggi 4–5 m, tebal ~1,2 m |
| Rumah warga     | 7 × 9 m                    |
| Guild           | ~18 × 14 m                 |
| Penginapan      | ~24 × 12 m                 |
| Pandai besi     | ~10 × 8 m                  |
| Lapak pasar     | ~4 × 3 m                   |

> **Alasan ukuran sedikit di atas realistis:** kamera TPP butuh ruang 3–4 m di belakang karakter.

---

## 3. Kecepatan

| Gerak                 | Kecepatan |
| --------------------- | --------- |
| Jalan                 | 1,5 m/s   |
| Lari (default)        | 4,5 m/s   |
| Sprint (stamina)      | 7 m/s     |
| Kuda (opsional nanti) | ~8 m/s    |

---

## 4. Skala Dunia (Opsi B)

- **Total Valtheria:** ~10 × 5,6 km (~56 km²), rasio 16:9 seperti peta
- **Greenhollow:** ~2,4 × 1,7 km (sekitar 4 km²)
- **Greenhollow → pusat Aldmere:** ~2 km garis lurus, sekitar 7 menit lari (jalan aslinya lebih panjang ~30%)
- **Lari satu sisi peta ke sisi lain:** ~37 menit
- **Chunk streaming:** 256 m, sekitar 850 chunk untuk seluruh dunia

> **Skala kecepatan:** wilayah lain tidak harus seragam. Pegunungan Garm Spine dan Terra Incognita boleh luas tapi jarang isinya.

---

## 5. Elderbrook (Hipotesis Kerja)

- Tembok **200 × 150 m** (~3 hektar), menyeberang ~45 detik lari
- **Plaza** diameter 30 m, sumur di tengah
- Jalan dari gerbang ke plaza **4–6 m**, jarak gerbang ke plaza 60–100 m
- **4 gerbang:**
  - Utama: 6 m
  - Ladang: 5 m
  - Hutan: 3 m
  - Sungai: 2,5 m
- Bangunan hanya memakai sekitar **12–15% luas**, sisanya jalan, kebun, dan ruang lega
- Sekitar **8% lebar Greenhollow**, jadi terasa "kota kecil di tengah padang luas"

---

## 6. Zona di Sekitar Kota

| Zona                 | Isi                                          |
| -------------------- | -------------------------------------------- |
| Dalam tembok         | Plaza, bangunan, 1–2 pohon tua               |
| Tepat di luar tembok | Lahan bersih (ladang, kebun, padang gembala) |
| Zona tengah          | Pohon jarang, kebun buah, pagar tanaman      |
| Tepi hutan           | Tunggul, tumpukan kayu, pondok penebang      |
| Hutan dalam          | Lebat, jauh dari tembok                      |

---

## 7. Karakter & Tekstur

- **Sprite pixel 2D (billboard):** misal 64 px untuk 1,7 m (~38 px per meter)
- **Tekstur dunia:** sekitar 2–3× lebih rapat dari sprite (~80–110 px per meter), tanpa blok pixel besar di pohon dan rumput

---

## 8. Arsitektur Scene (Dunia Seamless)

### Hierarki

Prop → Bangunan → Lokasi → Region → Dunia

### Prinsip

- Dunia satu scene **"World"** yang selalu hidup; chunk dimuat dan dibuang di background berdasarkan jarak pemain
- Bangunan dan lokasi harus **utuh di dalam satu chunk**; garis potong di tempat kosong (padang, hutan, sungai)
- Terrain dari **satu heightmap besar** lalu dipotong otomatis — jangan dipahat per chunk
- **Interior dan dungeon:** scene terpisah, interior di koordinat jauh
- **Cahaya, shader, dan post-process** diatur di level region/dunia, bukan per bangunan

---

## 9. Strategi Pengerjaan

1. **Kunci aturan di atas** (ukuran manusia, kecepatan)
2. **Greybox Elderbrook di Godot:** kotak abu-abu seukuran tembok, taruh GuildHall dan bangunan jadi, lalu lari keliling di 4,5 m/s
3. **Isi Greenhollow penuh dulu** (~4 km², sekitar 45 titik menarik jika tiap ~300 m ada sesuatu)
4. **Region lain awalnya cuma terrain dan pemandangan jauh**, diisi bertahap
5. **Pasang sistem streaming di dunia kecil dulu**, baru diperluas
