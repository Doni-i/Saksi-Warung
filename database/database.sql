-- Basis data: db_warung_es_cekek
-- Nama basis data dibuat oleh variabel MYSQL_DATABASE pada compose.yaml,
-- karena itu berkas ini tidak memakai CREATE DATABASE maupun USE.

SET NAMES utf8mb4;

CREATE TABLE users (
    id_user INT AUTO_INCREMENT PRIMARY KEY,
    nama_lengkap VARCHAR(100) NOT NULL,
    username VARCHAR(50) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    role ENUM('admin', 'pemilik') NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE kriteria (
    id_kriteria INT AUTO_INCREMENT PRIMARY KEY,
    kode_kriteria VARCHAR(10) NOT NULL UNIQUE,
    nama_kriteria VARCHAR(100) NOT NULL,
    atribut ENUM('benefit', 'cost') NOT NULL,
    bobot DECIMAL(5,4) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sub_kriteria (
    id_sub INT AUTO_INCREMENT PRIMARY KEY,
    id_kriteria INT NOT NULL,
    keterangan VARCHAR(100) NOT NULL,
    nilai INT NOT NULL,
    UNIQUE KEY uq_kriteria_nilai (id_kriteria, nilai),
    CONSTRAINT fk_sub_kriteria
        FOREIGN KEY (id_kriteria) REFERENCES kriteria(id_kriteria)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE alternatif (
    id_alternatif INT AUTO_INCREMENT PRIMARY KEY,
    kode_alternatif VARCHAR(10) NOT NULL UNIQUE,
    nama_barang VARCHAR(100) NOT NULL,
    satuan VARCHAR(30) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE penilaian (
    id_penilaian INT AUTO_INCREMENT PRIMARY KEY,
    id_alternatif INT NOT NULL,
    id_kriteria INT NOT NULL,
    id_sub INT NOT NULL,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_alt_kriteria (id_alternatif, id_kriteria),
    CONSTRAINT fk_penilaian_alternatif
        FOREIGN KEY (id_alternatif) REFERENCES alternatif(id_alternatif)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_penilaian_kriteria
        FOREIGN KEY (id_kriteria) REFERENCES kriteria(id_kriteria)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_penilaian_sub
        FOREIGN KEY (id_sub) REFERENCES sub_kriteria(id_sub)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE hasil (
    id_hasil INT AUTO_INCREMENT PRIMARY KEY,
    tanggal_hitung DATETIME NOT NULL,
    dibuat_oleh INT NOT NULL,
    id_alternatif INT NULL,
    kode_alternatif_snap VARCHAR(10) NOT NULL,
    nama_barang_snap VARCHAR(100) NOT NULL,
    satuan_snap VARCHAR(30) NOT NULL,
    nilai_preferensi DECIMAL(8,4) NOT NULL,
    peringkat INT NOT NULL,
    KEY idx_tanggal (tanggal_hitung),
    CONSTRAINT fk_hasil_user
        FOREIGN KEY (dibuat_oleh) REFERENCES users(id_user)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_hasil_alternatif
        FOREIGN KEY (id_alternatif) REFERENCES alternatif(id_alternatif)
        ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Akun: admin / admin123 , pemilik / pemilik123
INSERT INTO users (nama_lengkap, username, password, role) VALUES
('Admin', 'admin', '$2y$12$ydFFrEZfkj584Sl4USrKoOEl7tnoDrUu0ALoKE8LR8pL72DIQPGYa', 'admin'),
('Pemilik', 'pemilik', '$2y$12$4qgx3ewToiIIvNTPzClfJeNEp9glWfCvyNinRuMJjalZ6DfsyL34m', 'pemilik');

INSERT INTO kriteria (id_kriteria, kode_kriteria, nama_kriteria, atribut, bobot) VALUES
(1, 'C1', 'Ketersediaan Stok', 'cost', 0.3500),
(2, 'C2', 'Tingkat Permintaan', 'benefit', 0.3000),
(3, 'C3', 'Harga Beli', 'cost', 0.2000),
(4, 'C4', 'Tingkat Kepentingan Produk', 'benefit', 0.1500);

INSERT INTO sub_kriteria (id_sub, id_kriteria, keterangan, nilai) VALUES
(1, 1, 'Habis (0%)', 1),
(2, 1, 'Tersisa sedikit (<25%)', 2),
(3, 1, 'Masih cukup (25-75%)', 3),
(4, 1, 'Penuh (>75%)', 4),
(5, 2, 'Jarang laku', 1),
(6, 2, 'Laku sedang', 2),
(7, 2, 'Cepat laku', 3),
(8, 2, 'Selalu habis tiap hari', 4),
(9, 3, 'Di bawah Rp10.000', 1),
(10, 3, 'Rp10.000-Rp20.000', 2),
(11, 3, 'Rp20.001-Rp30.000', 3),
(12, 3, 'Di atas Rp30.000', 4),
(13, 4, 'Pelengkap', 1),
(14, 4, 'Pendukung', 2),
(15, 4, 'Bahan Variasi', 3),
(16, 4, 'Bahan Baku Utama', 4);

INSERT INTO alternatif (id_alternatif, kode_alternatif, nama_barang, satuan) VALUES
(1, 'A1', 'Gula Pasir', 'kilogram'),
(2, 'A2', 'Susu Kental Manis', 'kaleng'),
(3, 'A3', 'Sirup', 'botol'),
(4, 'A4', 'Teh Serbuk', 'boks'),
(5, 'A5', 'Minuman Serbuk Sachet', 'renteng'),
(6, 'A6', 'Kopi Sachet', 'renteng'),
(7, 'A7', 'Air Mineral', 'dus'),
(8, 'A8', 'Minuman Kemasan Botol', 'dus'),
(9, 'A9', 'Makanan Ringan', 'bal'),
(10, 'A10', 'Es Batu', 'bal'),
(11, 'A11', 'Susu UHT', 'dus'),
(12, 'A12', 'Bubuk Cokelat', 'kaleng');

-- Matriks penilaian: empat nilai untuk tiap barang, satu nilai per kriteria.
INSERT INTO penilaian (id_alternatif, id_kriteria, id_sub) VALUES
(1, 1, 1), (1, 2, 7), (1, 3, 10), (1, 4, 16),
(2, 1, 3), (2, 2, 6), (2, 3, 10), (2, 4, 15),
(3, 1, 2), (3, 2, 6), (3, 3, 11), (3, 4, 15),
(4, 1, 2), (4, 2, 7), (4, 3, 9), (4, 4, 16),
(5, 1, 1), (5, 2, 8), (5, 3, 11), (5, 4, 15),
(6, 1, 3), (6, 2, 7), (6, 3, 10), (6, 4, 15),
(7, 1, 2), (7, 2, 7), (7, 3, 12), (7, 4, 14),
(8, 1, 1), (8, 2, 8), (8, 3, 12), (8, 4, 14),
(9, 1, 2), (9, 2, 6), (9, 3, 10), (9, 4, 13),
(10, 1, 2), (10, 2, 8), (10, 3, 10), (10, 4, 16),
(11, 1, 4), (11, 2, 5), (11, 3, 12), (11, 4, 15),
(12, 1, 3), (12, 2, 5), (12, 3, 12), (12, 4, 15);
