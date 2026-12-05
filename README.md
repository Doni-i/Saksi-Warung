# Saksi Warung

Aplikasi web untuk mengurutkan prioritas belanja barang kulakan warung, memakai
metode SAW. Ini aplikasi untuk demo tugas mata kuliah SPK, bukan sistem yang
dipakai warung sungguhan.

## Jalankan

Butuh Docker.

```
docker compose up -d --build
```

Buka http://localhost:8080. phpMyAdmin ada di http://localhost:8081.

Kalau basis data perlu dibuat ulang dari nol:

```
docker compose down -v
docker compose up -d --build
```

Akun: `admin` / `admin123` untuk mengisi data, `pemilik` / `pemilik123` untuk
melihat hasil dan mencetak.

## Isinya

- Hasil Perangkingan: urutan barang beserta alasan dan nilai tiap barang.
- Data Penilaian: matriks 12 barang x 4 kriteria, diisi pilihan skala 1-4.
- Perhitungan SAW: matriks keputusan, normalisasi, terbobot, nilai preferensi.
- Laporan: arsip hasil yang pernah disimpan, bisa dibuka dan dicetak ulang.
- Data Kriteria, Data Sub Kriteria, Data Alternatif: data master, hanya untuk admin.
- Dua lembar cetak A4: lembar urutan belanja dan laporan hasil.

Bobot kriteria 0,35 / 0,30 / 0,20 / 0,15 dan harus berjumlah 1,0000. Kalau
jumlahnya tidak pas, perhitungan tidak dijalankan.

## Tabel

Enam tabel: `users`, `kriteria`, `sub_kriteria`, `alternatif`, `penilaian`,
`hasil`. Skema dan data awalnya ada di `database/database.sql`, dimuat otomatis
saat kontainer pertama kali jalan.

Isi `database.sql` sudah termasuk 12 barang kulakan dengan nilai awalnya, jadi
aplikasi bisa langsung dicoba tanpa mengisi dari kosong.

## Struktur

```
public/        yang bisa diakses peramban
src/           kelas: Db, Csrf, Auth, Repo, Saw
config/        bootstrap: sesi, autoload, token form
includes/      header dan footer
database/      database.sql
docs/          diagram alur
```

## Catatan

- Tingkat permintaan diisi perkiraan pemilik, bukan angka penjualan, karena
  warung tidak mencatat penjualan.
- Bobot ditetapkan langsung, bukan hasil perbandingan berpasangan.
- Yang dihasilkan urutan, bukan jumlah yang harus dibeli.
- Cetak A4 sudah diatur supaya satu halaman per lembar.
