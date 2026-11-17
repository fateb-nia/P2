<?php

declare(strict_types=1);

namespace App\Core;

use RuntimeException;

/** Erro esperado com status HTTP definido. A mensagem e mostrada ao cliente. */
class HttpException extends RuntimeException
{
    public function __construct(string $mensagem, private int $status)
    {
        parent::__construct($mensagem);
    }

    public function status(): int
    {
        return $this->status;
    }
}
