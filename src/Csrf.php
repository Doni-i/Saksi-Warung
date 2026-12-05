<?php

final class Csrf
{
    private const NAMA = '_token';

    public function __construct()
    {
        if (empty($_SESSION[self::NAMA])) {
            $this->putar();
        }
    }

    public function putar(): void
    {
        $_SESSION[self::NAMA] = bin2hex(random_bytes(32));
    }

    public function token(): string
    {
        return (string) $_SESSION[self::NAMA];
    }

    public function field(): string
    {
        return '<input type="hidden" name="' . self::NAMA . '" value="' . htmlspecialchars($this->token(), ENT_QUOTES, 'UTF-8') . '">';
    }

    public function sah(?string $token): bool
    {
        $sesi = (string) ($_SESSION[self::NAMA] ?? '');
        return $sesi !== '' && is_string($token) && hash_equals($sesi, $token);
    }
}
