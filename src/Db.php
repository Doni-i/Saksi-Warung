<?php

final class Db
{
    private mysqli $koneksi;

    public function __construct(array $konfigurasi)
    {
        mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
        $this->koneksi = new mysqli(
            $konfigurasi['host'],
            $konfigurasi['user'],
            $konfigurasi['pass'],
            $konfigurasi['name']
        );
        $this->koneksi->set_charset('utf8mb4');
    }

    public function koneksi(): mysqli
    {
        return $this->koneksi;
    }

    public function all(string $sql, array $params = []): array
    {
        $stmt = $this->siapkan($sql, $params);
        $hasil = $stmt->get_result();
        $baris = $hasil instanceof mysqli_result ? $hasil->fetch_all(MYSQLI_ASSOC) : [];
        $stmt->close();
        return $baris;
    }

    public function one(string $sql, array $params = []): ?array
    {
        $baris = $this->all($sql, $params);
        return $baris[0] ?? null;
    }

    public function nilai(string $sql, array $params = []): mixed
    {
        $baris = $this->all($sql, $params);
        if (!$baris) {
            return null;
        }
        return array_values($baris[0])[0];
    }

    public function jalan(string $sql, array $params = []): int
    {
        $stmt = $this->siapkan($sql, $params);
        $terdampak = $stmt->affected_rows;
        $sisip = $this->koneksi->insert_id;
        $stmt->close();
        return $terdampak > 0 ? $terdampak : (int) $sisip;
    }

    public function sisipId(string $sql, array $params = []): int
    {
        $stmt = $this->siapkan($sql, $params);
        $stmt->close();
        return (int) $this->koneksi->insert_id;
    }

    public function transaksi(callable $kerja): void
    {
        $this->koneksi->begin_transaction();
        try {
            $kerja($this);
            $this->koneksi->commit();
        } catch (Throwable $galat) {
            $this->koneksi->rollback();
            throw $galat;
        }
    }

    private function siapkan(string $sql, array $params): mysqli_stmt
    {
        $stmt = $this->koneksi->prepare($sql);
        if ($params) {
            $tipe = '';
            foreach ($params as $p) {
                $tipe .= is_int($p) ? 'i' : (is_float($p) ? 'd' : 's');
            }
            $stmt->bind_param($tipe, ...$params);
        }
        $stmt->execute();
        return $stmt;
    }
}
