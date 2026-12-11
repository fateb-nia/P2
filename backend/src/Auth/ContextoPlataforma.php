<?php

declare(strict_types=1);

namespace App\Auth;

/**
 * Administrador da plataforma (dono do software) autenticado na requisicao.
 * Nao pertence a nenhuma empresa: so usa as rotas /api/v1/plataforma/*.
 */
final class ContextoPlataforma
{
    public function __construct(
        public readonly int $adminId,
        public readonly string $nome,
        public readonly string $email
    ) {
    }
}
