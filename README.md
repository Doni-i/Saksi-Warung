# Saksi Warung

Saksi Warung adalah aplikasi web untuk menentukan urutan prioritas belanja barang
kulakan warung. Pemilik menilai kondisi barang di rak, aplikasi menimbang empat
pertimbangan dengan metode SAW, lalu menampilkan urutan barang yang perlu dibeli
lebih dahulu. Keluarannya berupa urutan beserta alasannya, bukan jumlah yang harus
dibeli, karena keputusan berhenti di barang mana tetap diambil pemilik.

![Halaman hasil perangkingan](images/tampilan-hasil.png)

## Menjalankan

Yang perlu disiapkan hanya Docker. Docker Engine 24 atau lebih baru di Linux,
atau Docker Desktop di Windows dan macOS, sudah termasuk Docker Compose. Port
8080 dan 8081 harus kosong. Kalau salah satunya sudah dipakai aplikasi lain,
ubah angka kirinya di `compose.yaml`.

Langkahnya:

1. Ambil repositori ini.

   ```
   git clone https://github.com/Doni-i/Saksi-Warung.git
   cd Saksi-Warung
   ```

2. Nyalakan ketiga layanan. Perintah ini membangun image PHP, mengunduh MySQL dan
   phpMyAdmin, lalu menjalankannya. Unduhan pertama bisa beberapa menit.

   ```
   docker compose up -d --build
   ```

3. Periksa statusnya. Layanan basis data harus berstatus `healthy` sebelum
   aplikasi bisa dipakai, biasanya sekitar 20 sampai 40 detik setelah dinyalakan.

   ```
   docker compose ps
   ```

   Kalau masih `starting`, tunggu lalu periksa lagi.

4. Buka http://localhost:8080. Halaman masuk meminta nama pengguna, kata sandi,
   dan jawaban soal hitung.

5. Masuk sebagai `admin` dengan kata sandi `admin123`. Setelah masuk, halaman
   Hasil Perangkingan tampil berisi dua belas barang yang sudah berurutan.

6. Untuk mencetak, tekan Cetak urutan. Lembarnya terbuka di tab baru dan siap
   dicetak ke A4.

phpMyAdmin ada di http://localhost:8081. Isi server `db`, pengguna `spk`, kata
sandi `spk`. Basis datanya bernama `db_warung_es_cekek`.

Perintah lain yang sering dipakai:

```
docker compose stop            # berhenti, data tetap
docker compose start           # nyalakan lagi
docker compose logs -f web     # lihat galat PHP
docker compose down            # berhenti dan hapus kontainer, data tetap
docker compose down -v         # hapus juga volume basis data
```

Setelah `down -v`, jalankan `docker compose up -d --build` lagi supaya
`database/database.sql` dimuat ulang dari awal. Langkah itu juga yang dipakai
setelah mengubah isi berkas SQL, karena skrip awal hanya dijalankan pada volume
yang masih kosong.

Kalau halaman menampilkan galat 500, lihat `docker compose logs -f web`. Kalau
halamannya terbuka tetapi tanpa gaya, muat ulang peramban; berkas CSS sudah
diberi penanda versi dari waktu ubah berkas, jadi cukup satu kali muat ulang.

## Alur kerja

Admin membuka Data Penilaian, memilih skala 1 sampai 4 untuk tiap barang pada tiap
kriteria, lalu menyimpan. Halaman Hasil Perangkingan langsung diperbarui dan
menampilkan urutan terbaru beserta alasan tiap baris dan pertimbangan yang paling
menentukan nilainya. Halaman Perhitungan SAW memuat matriks keputusan, normalisasi,
matriks terbobot, dan nilai preferensi, untuk diperiksa ketika hitungannya
dipertanyakan. Hasil yang sudah disimpan masuk ke Laporan dan bisa dibuka serta
dicetak ulang dengan angka saat disimpan.

Halaman yang tersedia:

- Hasil Perangkingan, urutan barang dan alasannya, dengan tombol cetak.
- Data Penilaian, matriks 12 barang kali 4 kriteria, seluruhnya 48 isian.
- Perhitungan SAW, langkah hitung lengkap tanpa bisa diubah.
- Laporan, daftar arsip per tanggal, bisa dibuka dan dicetak ulang.
- Data Kriteria, Data Sub Kriteria, dan Data Alternatif, hanya untuk admin.
- Dua lembar cetak A4, lembar urutan belanja dan laporan hasil perangkingan.

Bobot kriteria ditetapkan di Data Kriteria: 0,35 untuk ketersediaan stok, 0,30
untuk tingkat permintaan, 0,20 untuk harga beli, dan 0,15 untuk kepentingan produk.
Jumlahnya harus 1,0000. Kalau tidak pas, perhitungan tidak dijalankan dan halaman
urutan menampilkan pesan apa yang belum lengkap. Teks skala 1 sampai 4 untuk tiap
kriteria diatur di Data Sub Kriteria.

## Basis data

Enam tabel: `users`, `kriteria`, `sub_kriteria`, `alternatif`, `penilaian`, dan
`hasil`. Tabel `penilaian` menyimpan satu nilai per barang per kriteria dengan kunci
unik supaya tidak ada nilai ganda. Tabel `hasil` menyimpan salinan nama barang dan
satuan saat arsip dibuat, sehingga laporan lama tidak ikut berubah ketika data
master diubah. Berkas SQL-nya sudah memuat 12 barang kulakan beserta nilai awalnya,
jadi aplikasi bisa langsung dicoba tanpa mengisi dari kosong.

## Struktur

Folder `public/` adalah satu-satunya yang bisa diakses peramban dan berisi halaman
serta aset. Folder `src/` berisi lima kelas: `Db` untuk kueri berparameter, `Csrf`
untuk token formulir, `Auth` untuk sesi dan captcha, `Repo` untuk kueri data, dan
`Saw` untuk perhitungan. Folder `config/` memuat bootstrap yang menyalakan sesi,
memuat kelas, dan menjaga token. Diagram alur sistem ada di `docs/alur-sistem.png`.

## Batasan

Ada tiga hal yang aplikasi ini tidak lakukan. Tingkat permintaan diisi sebagai
perkiraan pemilik dalam skala 1 sampai 4, bukan angka penjualan per hari, karena
warung tidak mencatat penjualan. Bobot ditetapkan langsung, bukan hasil perbandingan
berpasangan seperti pada AHP. Dan aplikasi tidak menghitung jumlah yang harus dibeli,
hanya urutannya. Lisensi belum ditentukan.
