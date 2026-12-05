<?php

final class Repo
{
    public function __construct(private Db $db)
    {
    }

    public function kriteria(): array
    {
        return $this->db->all('SELECT * FROM kriteria ORDER BY kode_kriteria ASC');
    }

    public function subKriteria(): array
    {
        return $this->db->all('SELECT * FROM sub_kriteria ORDER BY id_kriteria ASC, nilai ASC');
    }

    public function alternatif(): array
    {
        return $this->db->all('SELECT * FROM alternatif ORDER BY id_alternatif ASC');
    }

    public function nilaiMatriks(): array
    {
        $hasil = [];
        foreach ($this->db->all(
            'SELECT p.id_alternatif, p.id_kriteria, s.nilai, s.keterangan
             FROM penilaian p JOIN sub_kriteria s ON s.id_sub = p.id_sub'
        ) as $r) {
            $hasil[(int) $r['id_alternatif']][(int) $r['id_kriteria']] = (int) $r['nilai'];
            $keterangan[(int) $r['id_alternatif']][(int) $r['id_kriteria']] = $r['keterangan'];
        }
        return [$hasil, $keterangan ?? []];
    }

    public function simpanNilai(int $id_alternatif, int $id_kriteria, int $id_sub): void
    {
        $this->db->jalan(
            'INSERT INTO penilaian (id_alternatif, id_kriteria, id_sub) VALUES (?, ?, ?) AS baru
             ON DUPLICATE KEY UPDATE id_sub = baru.id_sub',
            [$id_alternatif, $id_kriteria, $id_sub]
        );
    }

    public function bobot(): array
    {
        $row = $this->db->one('SELECT COUNT(*) AS jumlah, COALESCE(SUM(bobot), 0) AS total FROM kriteria');
        $jumlah = (int) ($row['jumlah'] ?? 0);
        $total = (float) ($row['total'] ?? 0);
        return ['jumlah' => $jumlah, 'total' => $total, 'valid' => $jumlah > 0 && abs($total - 1.0) < 0.0001];
    }
}
