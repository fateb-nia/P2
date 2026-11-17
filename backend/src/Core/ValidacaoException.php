<?php

declare(strict_types=1);

namespace App\Core;

/** Dado de entrada invalido (HTTP 422). */
final class ValidacaoException extends HttpException
{
    public function __construct(string $mensagem)
    {
        parent::__construct($mensagem, 422);
    }
}
