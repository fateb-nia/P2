<?php

declare(strict_types=1);

namespace App\Core;

/**
 * Formato combinado com o app (contrato de 04/12/2026):
 *   sucesso: {"sucesso": true, ...dados}
 *   erro:    {"sucesso": false, "mensagem": "..."}
 */
final class Response
{
    public static function json(array $data, int $status = 200): never
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function ok(array $dados = [], int $status = 200): never
    {
        self::json(['sucesso' => true] + $dados, $status);
    }

    public static function erro(string $mensagem, int $status): never
    {
        self::json(['sucesso' => false, 'mensagem' => $mensagem], $status);
    }

    public static function semConteudo(): never
    {
        http_response_code(204);
        exit;
    }
}
