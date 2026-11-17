<?php

declare(strict_types=1);

namespace App\Core;

use RuntimeException;

/** Regra de unicidade ou de estado violada (vira HTTP 409 na API). */
final class ConflitoException extends RuntimeException
{
}
