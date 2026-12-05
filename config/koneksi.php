<?php

date_default_timezone_set('Asia/Jakarta');

spl_autoload_register(static function (string $kelas): void {
    $berkas = dirname(__DIR__) . '/src/' . $kelas . '.php';
    if (is_file($berkas)) {
        require_once $berkas;
    }
});

if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    ini_set('session.use_strict_mode', '1');
    session_start();
}

$konfigurasiDb = [
    'host' => 'db',
    'user' => 'spk',
    'pass' => 'spk',
    'name' => 'db_warung_es_cekek',
];

try {
    $db = new Db($konfigurasiDb);
} catch (mysqli_sql_exception $ex) {
    http_response_code(500);
    exit('Koneksi basis data gagal: ' . htmlspecialchars($ex->getMessage(), ENT_QUOTES, 'UTF-8'));
}

$conn = $db->koneksi();
$csrf = new Csrf();
$auth = new Auth($db);
$repo = new Repo($db);

// Setiap permintaan POST wajib membawa token sesi.
if ($_SERVER['REQUEST_METHOD'] === 'POST' && !$csrf->sah($_POST['_token'] ?? null)) {
    http_response_code(403);
    exit('Token sesi tidak sah. Muat ulang halaman lalu kirim ulang.');
}

$script_dir = str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/'));
$BASE_URL = preg_replace('#/pages$#', '', $script_dir);
if ($BASE_URL === '/' || $BASE_URL === '.') {
    $BASE_URL = '';
}
$BASE_URL = rtrim($BASE_URL, '/');

define('APP_NAME', 'Saksi Warung');
define('APP_SUB', 'Sistem Penunjang Keputusan Prioritas Belanja Barang');

$css_berkas = dirname(__DIR__) . '/public/assets/css/app.css';
define('CSS_V', is_file($css_berkas) ? (string) filemtime($css_berkas) : '1');

function e($value): string
{
    return htmlspecialchars((string) $value, ENT_QUOTES, 'UTF-8');
}

function csrf_field(): string
{
    global $csrf;
    return $csrf->field();
}

function set_flash(string $type, string $message): void
{
    $_SESSION['flash'] = ['type' => $type, 'message' => $message];
}

function ambil_flash(): ?array
{
    if (!empty($_SESSION['flash'])) {
        $flash = $_SESSION['flash'];
        unset($_SESSION['flash']);
        return $flash;
    }
    return null;
}

function cek_login(): void
{
    global $BASE_URL;
    if (empty($_SESSION['id_user'])) {
        set_flash('warning', 'Silakan masuk terlebih dahulu.');
        header('Location: ' . $BASE_URL . '/login.php');
        exit;
    }
}

function cek_role(array $roles): void
{
    global $BASE_URL;
    cek_login();
    if (!in_array($_SESSION['role'], $roles, true)) {
        set_flash('danger', 'Halaman ini hanya dapat dibuka oleh ' . implode(' atau ', $roles) . '.');
        header('Location: ' . $BASE_URL . '/index.php');
        exit;
    }
}

function redirect_to(string $path): void
{
    global $BASE_URL;
    header('Location: ' . $BASE_URL . $path);
    exit;
}

function ringkasan_bobot(mysqli $conn): array
{
    global $repo;
    return $repo->bobot();
}

function hitung_saw(?mysqli $conn = null): array
{
    global $repo;

    [$nilai, $sub] = $repo->nilaiMatriks();
    $data = Saw::hitung($repo->kriteria(), $repo->alternatif(), $nilai);
    $data['sub'] = $sub;
    foreach ($data['alternatif'] as $alt) {
        if (!isset($data['nilai'][(int) $alt['id_alternatif']])) {
            $data['nilai'][(int) $alt['id_alternatif']] = [];
        }
    }
    return $data;
}

function label_alasan(array $data, int $id_alternatif): array
{
    $hasil = [];
    foreach ($data['kriteria'] as $kri) {
        $idk = (int) $kri['id_kriteria'];
        $label = $data['sub'][$id_alternatif][$idk] ?? '';
        if ($label !== '') {
            $hasil[(string) $kri['kode_kriteria']] = ['nama' => $kri['nama_kriteria'], 'label' => $label];
        }
    }
    return $hasil;
}

function format_angka($value): string
{
    return number_format((float) $value, 4, ',', '.');
}
