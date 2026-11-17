<?php

declare(strict_types=1);

namespace App\Core;

use RuntimeException;

/** Dado de entrada invalido (vira HTTP 422 na API). */
final class ValidacaoException extends RuntimeException
{
}
