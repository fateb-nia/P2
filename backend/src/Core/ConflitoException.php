<?php

declare(strict_types=1);

namespace App\Core;

/** Regra de unicidade ou de estado violada (HTTP 409). */
final class ConflitoException extends HttpException
{
    public function __construct(string $mensagem)
    {
        parent::__construct($mensagem, 409);
    }
}
