# Saksi Warung

Saksi Warung adalah aplikasi web untuk menentukan urutan prioritas belanja barang
kulakan warung. Pemilik menilai kondisi barang di rak, aplikasi menimbang empat
pertimbangan dengan metode SAW, lalu menampilkan urutan barang yang perlu dibeli
lebih dahulu. Keluarannya berupa urutan beserta alasannya, bukan jumlah yang harus
dibeli, karena keputusan berhenti di barang mana tetap diambil pemilik.

![Halaman hasil perangkingan](docs/tampilan-hasil.png)

Aplikasi berjalan di dalam Docker. Satu perintah menyalakan tiga layanan sekaligus:
Apache dengan PHP 8.4, MySQL 8.4, dan phpMyAdmin, jadi tidak ada yang perlu dipasang
di mesin selain Docker dan Docker Compose.

```
docker compose up -d --build
```

Setelah ketiga layanan siap, aplikasi ada di http://localhost:8080 dan phpMyAdmin
di http://localhost:8081. Basis data dibuat otomatis dari `database/database.sql`
saat kontainer pertama kali jalan. Kalau perlu mengulang dari kosong, jalankan
`docker compose down -v` lalu `docker compose up -d --build` lagi.

Ada dua akun bawaan. `admin` dengan kata sandi `admin123` untuk mengisi data dan
menjalankan perhitungan, dan `pemilik` dengan kata sandi `pemilik123` untuk melihat
hasil dan mencetak. Halaman masuk meminta jawaban soal hitung sederhana sebagai
pengaman tambahan, dan jawabannya hanya berlaku lima menit.

Alur kerjanya berjalan satu arah. Admin membuka Data Penilaian, memilih skala 1
sampai 4 untuk tiap barang pada tiap kriteria, lalu menyimpan. Halaman Hasil
Perangkingan langsung diperbarui dan menampilkan urutan terbaru beserta alasan tiap
baris dan pertimbangan yang paling menentukan nilainya. Halaman Perhitungan SAW
memuat matriks keputusan, normalisasi, matriks terbobot, dan nilai preferensi, untuk
diperiksa ketika hitungannya dipertanyakan. Hasil yang sudah disimpan masuk ke
Laporan dan bisa dibuka serta dicetak ulang dengan angka saat disimpan.

Halaman yang tersedia:

- Hasil Perangkingan, urutan barang dan alasannya, dengan tombol cetak dan tautan ke hitungan.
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

Basis datanya enam tabel: `users`, `kriteria`, `sub_kriteria`, `alternatif`,
`penilaian`, dan `hasil`. Tabel `penilaian` menyimpan satu nilai per barang per
kriteria dengan kunci unik supaya tidak ada nilai ganda. Tabel `hasil` menyimpan
salinan nama barang dan satuan saat arsip dibuat, sehingga laporan lama tidak ikut
berubah ketika data master diubah. Berkas SQL-nya sudah memuat 12 barang kulakan
beserta nilai awalnya, jadi aplikasi bisa langsung dicoba tanpa mengisi dari kosong.

Kode aplikasinya kecil dan dipisah menurut tugas. Folder `public/` adalah satu-satunya
yang bisa diakses peramban dan berisi halaman serta aset. Folder `src/` berisi lima
kelas: `Db` untuk kueri berparameter, `Csrf` untuk token formulir, `Auth` untuk sesi
dan captcha, `Repo` untuk kueri data, dan `Saw` untuk perhitungan. Folder `config/`
memuat bootstrap yang menyalakan sesi, memuat kelas, dan menjaga token. Diagram alur
sistem ada di `docs/alur-sistem.png`.

Ada tiga hal yang aplikasi ini tidak lakukan. Tingkat permintaan diisi sebagai
perkiraan pemilik dalam skala 1 sampai 4, bukan angka penjualan per hari, karena
warung tidak mencatat penjualan. Bobot ditetapkan langsung, bukan hasil perbandingan
berpasangan seperti pada AHP. Dan aplikasi tidak menghitung jumlah yang harus dibeli,
hanya urutannya. Lisensi belum ditentukan.
