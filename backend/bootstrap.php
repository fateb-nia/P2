<?php

declare(strict_types=1);

// Autoload do Composer (classes App\ em src/ e bibliotecas em vendor/). Usado pela API e pelos scripts de bin/.
$autoload = __DIR__ . '/vendor/autoload.php';
if (!is_file($autoload)) {
    $msg = 'Dependencias nao instaladas. Rode: docker exec biblioteca_api composer install';
    if (PHP_SAPI === 'cli') {
        fwrite(STDERR, $msg . PHP_EOL);
    } else {
        http_response_code(500);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(['erro' => $msg]);
    }
    exit(1);
}
require $autoload;

// Datas de emprestimo, prazo e multa no fuso da biblioteca (padrao: Brasilia).
date_default_timezone_set(getenv('APP_TIMEZONE') ?: 'America/Sao_Paulo');
