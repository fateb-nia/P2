<?php

declare(strict_types=1);

namespace App\Core;

/** Dado de entrada invalido ou campo obrigatorio vazio (HTTP 400, conforme contrato do app). */
final class ValidacaoException extends HttpException
{
    public function __construct(string $mensagem)
    {
        parent::__construct($mensagem, 400);
    }
}
