<?php

final class Saw
{
    public static function hitung(array $kriteria, array $alternatif, array $nilai): array
    {
        $lengkap = true;
        foreach ($alternatif as $alt) {
            foreach ($kriteria as $kri) {
                if (!isset($nilai[(int) $alt['id_alternatif']][(int) $kri['id_kriteria']])) {
                    $lengkap = false;
                }
            }
        }

        $min = [];
        $max = [];
        foreach ($kriteria as $kri) {
            $idk = (int) $kri['id_kriteria'];
            $kolom = [];
            foreach ($alternatif as $alt) {
                $v = $nilai[(int) $alt['id_alternatif']][$idk] ?? 0;
                if ($v > 0) {
                    $kolom[] = $v;
                }
            }
            $min[$idk] = $kolom ? min($kolom) : 0;
            $max[$idk] = $kolom ? max($kolom) : 0;
        }

        $normal = [];
        $terbobot = [];
        $preferensi = [];
        foreach ($alternatif as $alt) {
            $ida = (int) $alt['id_alternatif'];
            $total = 0.0;
            foreach ($kriteria as $kri) {
                $idk = (int) $kri['id_kriteria'];
                $x = $nilai[$ida][$idk] ?? 0;
                if ($x <= 0) {
                    $r = 0.0;
                } elseif ($kri['atribut'] === 'cost') {
                    $r = $min[$idk] > 0 ? $min[$idk] / $x : 0.0;
                } else {
                    $r = $max[$idk] > 0 ? $x / $max[$idk] : 0.0;
                }
                $r = round($r, 4);
                $w = round((float) $kri['bobot'] * $r, 4);
                $normal[$ida][$idk] = $r;
                $terbobot[$ida][$idk] = $w;
                $total += $w;
            }
            $preferensi[$ida] = round($total, 4);
        }

        $kunci = null;
        $bobotTertinggi = -1.0;
        foreach ($kriteria as $kri) {
            if ((float) $kri['bobot'] > $bobotTertinggi) {
                $bobotTertinggi = (float) $kri['bobot'];
                $kunci = (int) $kri['id_kriteria'];
            }
        }

        $urut = $alternatif;
        usort($urut, static function ($a, $b) use ($preferensi, $normal, $kunci) {
            $ida = (int) $a['id_alternatif'];
            $idb = (int) $b['id_alternatif'];
            if ($preferensi[$ida] !== $preferensi[$idb]) {
                return $preferensi[$idb] <=> $preferensi[$ida];
            }
            $ra = $normal[$ida][$kunci] ?? 0.0;
            $rb = $normal[$idb][$kunci] ?? 0.0;
            if ($ra !== $rb) {
                return $rb <=> $ra;
            }
            return strcmp((string) $a['kode_alternatif'], (string) $b['kode_alternatif']);
        });

        $peringkat = [];
        $nomor = 1;
        foreach ($urut as $alt) {
            $peringkat[(int) $alt['id_alternatif']] = $nomor++;
        }

        return compact('kriteria', 'alternatif', 'nilai', 'min', 'max', 'normal', 'terbobot', 'preferensi', 'urut', 'peringkat', 'lengkap');
    }
}
