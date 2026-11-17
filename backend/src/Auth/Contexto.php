<?php

declare(strict_types=1);

namespace App\Auth;

use App\Core\HttpException;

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

    /** Interrompe com 403 se o perfil nao tiver nenhuma das permissoes informadas. */
    public function exigir(string ...$permissoes): void
    {
        foreach ($permissoes as $permissao) {
            if ($this->pode($permissao)) {
                return;
            }
        }
        throw new HttpException('Você não tem permissão para esta ação.', 403);
    }

    /**
     * Regra anti-escalada (aprovada em 17/11/2026): so pode conceder um conjunto de
     * permissoes quem possui todas elas.
     * @param list<string> $permissoes
     */
    public function possuiTodas(array $permissoes): bool
    {
        foreach ($permissoes as $permissao) {
            if (!$this->pode($permissao)) {
                return false;
            }
        }
        return true;
    }
}
