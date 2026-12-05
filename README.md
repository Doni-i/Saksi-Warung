# Saksi Warung

Aplikasi web untuk mengurutkan prioritas belanja barang kulakan warung memakai
metode SAW. Dibuat untuk demo tugas mata kuliah Sistem Penunjang Keputusan.

![Halaman hasil perangkingan](docs/tampilan-hasil.png)

## Jalankan

Butuh Docker dan Docker Compose.

```
docker compose up -d --build
```

Lalu buka http://localhost:8080. phpMyAdmin di http://localhost:8081.

Basis data dibuat otomatis dari `database/database.sql` saat kontainer pertama
kali jalan. Untuk mengulang dari kosong:

```
docker compose down -v
docker compose up -d --build
```

Masuk sebagai `admin` / `admin123` untuk mengisi data, atau `pemilik` /
`pemilik123` untuk melihat hasil dan mencetak.

## Yang bisa dicoba

Empat halaman utama untuk alur kerjanya:

1. Data Penilaian, matriks 12 barang x 4 kriteria, 48 pilihan skala 1-4.
2. Hasil Perangkingan, urutan barang dengan alasan dan nilai tiap barang.
3. Perhitungan SAW, matriks keputusan, normalisasi, terbobot, nilai preferensi.
4. Laporan, arsip hasil yang pernah disimpan, bisa dibuka dan dicetak ulang.

Tiga halaman data master hanya untuk admin: Data Kriteria, Data Sub Kriteria, dan
Data Alternatif. Dua lembar cetak A4 ada di menu Cetak urutan dan tombol Cetak di
halaman laporan.

## Angka yang dipakai

Bobot kriteria 0,35 untuk ketersediaan stok, 0,30 untuk tingkat permintaan, 0,20
untuk harga beli, 0,15 untuk kepentingan produk. Jumlahnya harus 1,0000, kalau
tidak perhitungan tidak dijalankan dan halaman urutan menampilkan pesan.

Skala tiap kriteria 1 sampai 4 dan teksnya ada di Data Sub Kriteria.

## Tabel

Enam tabel: `users`, `kriteria`, `sub_kriteria`, `alternatif`, `penilaian`,
`hasil`. Tabel `penilaian` menyimpan satu nilai per barang per kriteria dengan
kunci unik. Tabel `hasil` menyimpan salinan nama barang saat arsip dibuat supaya
laporan lama tidak berubah ketika data master diubah.

Berkas SQL-nya sudah berisi 12 barang dan nilai awalnya, jadi aplikasi langsung
menampilkan hasil tanpa pengisian dari kosong.

## Di luar lingkup

Tingkat permintaan diisi perkiraan pemilik, bukan angka penjualan per hari, karena
warung tidak mencatat penjualan. Bobot ditetapkan langsung, bukan hasil
perbandingan berpasangan. Yang dihasilkan urutan prioritas, bukan jumlah yang
harus dibeli.
