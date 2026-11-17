<?php

declare(strict_types=1);

namespace App\Core;

final class Response
{
    public static function json(array $data, int $status = 200): never
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function erro(string $mensagem, int $status): never
    {
        self::json(['erro' => $mensagem], $status);
    }

    public static function semConteudo(): never
    {
        http_response_code(204);
        exit;
    }
}
