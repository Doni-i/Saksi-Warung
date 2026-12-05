<?php

final class Auth
{
    public function __construct(private Db $db)
    {
    }

    public function masuk(string $username, string $password): ?array
    {
        $user = $this->db->one('SELECT id_user, nama_lengkap, username, password, role FROM users WHERE username = ? LIMIT 1', [$username]);
        if (!$user || !password_verify($password, $user['password'])) {
            return null;
        }
        session_regenerate_id(true);
        $_SESSION['id_user'] = (int) $user['id_user'];
        $_SESSION['nama_lengkap'] = $user['nama_lengkap'];
        $_SESSION['username'] = $user['username'];
        $_SESSION['role'] = $user['role'];
        unset($_SESSION['captcha_jawab'], $_SESSION['captcha_waktu']);
        return $user;
    }

    public function keluar(): void
    {
        $_SESSION = [];
        if (ini_get('session.use_cookies')) {
            $p = session_get_cookie_params();
            setcookie(session_name(), '', time() - 42000, $p['path'], $p['domain'], $p['secure'], $p['httponly']);
        }
        session_destroy();
    }

    public function masukSebagai(): ?array
    {
        if (empty($_SESSION['id_user'])) {
            return null;
        }
        return [
            'id_user' => (int) $_SESSION['id_user'],
            'nama_lengkap' => (string) ($_SESSION['nama_lengkap'] ?? ''),
            'username' => (string) ($_SESSION['username'] ?? ''),
            'role' => (string) ($_SESSION['role'] ?? ''),
        ];
    }

    public function buatCaptcha(): array
    {
        $a = random_int(2, 9);
        $b = random_int(2, 9);
        $_SESSION['captcha_jawab'] = $a + $b;
        $_SESSION['captcha_waktu'] = time();
        return [$a, $b];
    }

    public function captchaSah(int $jawab): bool
    {
        $kunci = (int) ($_SESSION['captcha_jawab'] ?? -1);
        $waktu = (int) ($_SESSION['captcha_waktu'] ?? 0);
        return $waktu > 0 && (time() - $waktu) <= 300 && $jawab === $kunci;
    }
}
