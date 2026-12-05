# Saksi Warung

Sistem penunjang keputusan untuk menentukan urutan belanja barang kulakan pada
usaha warung. Dibuat untuk tugas mata kuliah Sistem Penunjang Keputusan, metode
Simple Additive Weighting (SAW), berbasis PHP dan MySQL.

Isi repo ini adalah aplikasi webnya. Naskah laporan ditulis terpisah.

## Latar

Pemilik warung biasanya memutuskan barang mana yang dibeli lebih dulu hanya
dengan melihat rak dan mengingat-ingat. Tidak ada catatan penjualan, tidak ada
kartu stok. Saat uang belanja hari itu terbatas, muncul benturan: barang cepat
laku tapi raknya masih setengah, barang lambat laku tapi raknya kosong, dan
barang mahal memakan porsi uang yang cukup besar.

Aplikasi ini menimbang empat pertimbangan itu dengan bobot tetap, lalu
menghasilkan urutan. Keluarannya urutan prioritas, bukan daftar belanja yang
sudah dipilih, karena keputusan berhenti di barang mana tetap di tangan pemilik.

## Fitur

- Masuk dengan akun dan soal hitung sederhana sebagai pengaman tambahan.
- Dua peran: admin mengisi data dan menjalankan perhitungan, pemilik melihat dan mencetak.
- Data kriteria: kode, nama, atribut cost atau benefit, bobot. Bobot wajib berjumlah 1,0000.
- Data sub kriteria: skala 1 sampai 4 untuk tiap kriteria.
- Data alternatif: dua belas barang kulakan dengan kode, nama, satuan, dan nilai tiap kriteria.
- Data penilaian: matriks dua belas barang kali empat kriteria, diisi dengan pilihan skala.
- Perhitungan SAW: matriks keputusan, normalisasi, matriks terbobot, nilai preferensi, peringkat.
- Hasil perangkingan: urutan, alasan tiap barang, dan pertimbangan yang paling menentukan.
- Simpan hasil ke arsip, buka lagi, dan cetak. Arsip dikenali dari tanggal perhitungan.
- Dua lembar cetak A4: lembar urutan belanja dan laporan hasil perangkingan.
- Mode terang dan gelap.

## Teknologi

- PHP 8.4, tanpa framework, dengan kelas kecil di `src/`
- MySQL 8.4 di dalam kontainer
- Apache, dokumen root di `public/`
- Bootstrap 5 untuk dasar tata letak, ditimpa stylesheet sendiri
- Docker Compose untuk menjalankan web, basis data, dan phpMyAdmin

## Menjalankan

Prasyarat: Docker dan Docker Compose.

```bash
git clone https://github.com/Doni-i/Saksi-Warung.git
cd Saksi-Warung
docker compose up -d --build
```

Alamat:

- Aplikasi: http://localhost:8080
- phpMyAdmin: http://localhost:8081

Basis data awal dimuat otomatis dari `database/database.sql` saat volume pertama
kali dibuat. Untuk mengulang dari awal:

```bash
docker compose down -v
docker compose up -d --build
```

Akun bawaan:

| Pengguna | Kata sandi | Peran |
| --- | --- | --- |
| `admin` | `admin123` | admin |
| `pemilik` | `pemilik123` | pemilik |

## Struktur

```
compose.yaml            tiga layanan: web, db, phpma
Dockerfile              PHP 8.4 Apache, ekstensi mysqli, konfigurasi vhost
config/koneksi.php      bootstrap: sesi, autoload, penjaga token, fungsi bantu
src/                    Db, Csrf, Auth, Repo, Saw
includes/               header dan footer halaman
public/                 dokumen root
  index.php             Hasil Perangkingan
  login.php, logout.php
  pages/                Data Penilaian, Perhitungan SAW, Laporan, Data Kriteria,
                        Data Sub Kriteria, Data Alternatif, dua lembar cetak
  assets/               css, fonts, favicon
database/database.sql   skema dan data awal
docs/                   diagram alur sistem
```

## Basis data

Enam tabel: `users`, `kriteria`, `sub_kriteria`, `alternatif`, `penilaian`,
`hasil`.

`penilaian` menyimpan satu nilai per pasangan barang dan kriteria, dengan kunci
unik supaya tidak ada nilai ganda. `hasil` menyimpan salinan kode dan nama barang
saat perhitungan disimpan, sehingga laporan lama tidak berubah ketika data master
diubah.

## Alur

1. Admin membuka Data Penilaian, mengisi nilai tiap barang, menyimpan.
2. Halaman Hasil Perangkingan langsung menampilkan urutan terbaru.
3. Perhitungan SAW menampilkan langkah hitungnya untuk diperiksa.
4. Simpan hasil untuk mengarsipkan, lalu cetak lembarnya.
5. Pemilik membuka Hasil Perangkingan atau mencetak lembar urutan.

Diagram alurnya ada di `docs/alur-sistem.png`.

## Catatan

- Tingkat permintaan diisi sebagai perkiraan pemilik dalam skala 1 sampai 4, bukan
  angka penjualan per hari, karena warung tidak mencatat penjualan.
- Bobot kriteria ditetapkan, bukan dihitung dari perbandingan berpasangan.
- Aplikasi tidak menghitung jumlah yang harus dibeli, hanya urutannya.
