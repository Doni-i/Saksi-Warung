<?php
require_once __DIR__ . '/../config/koneksi.php';

$auth->keluar();
session_start();
set_flash('success', 'Anda telah keluar.');
redirect_to('/login.php');
