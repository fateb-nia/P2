<?php

declare(strict_types=1);

namespace App\Auth;

/**
 * Usuario autenticado na requisicao atual.
 * empresaId vem SEMPRE daqui (do token validado), nunca do corpo/URL da requisicao (RNF01).
 */
final class Contexto
{
    /** @param list<string> $permissoes */
    public function __construct(
        public readonly int $usuarioId,
        public readonly int $empresaId,
        public readonly string $nome,
        public readonly string $perfil,
        public readonly array $permissoes
    ) {
    }

    /** RN03: acao liberada so se o perfil tiver a permissao ('*' = todas). */
    public function pode(string $permissao): bool
    {
        return in_array('*', $this->permissoes, true) || in_array($permissao, $this->permissoes, true);
    }
}
