<?php

declare(strict_types=1);

namespace App\Auth;

/**
 * Catalogo de permissoes (RN03). Aprovado em 17/11/2026.
 * Sem permissao propria (qualquer usuario logado): consultar catalogo, reservar,
 * cancelar as proprias reservas e ver o proprio historico.
 */
final class Permissoes
{
    public const TODAS = '*';

    public const PERFIS_GERENCIAR = 'perfis.gerenciar';
    public const USUARIOS_GERENCIAR = 'usuarios.gerenciar';
    public const ACERVO_GERENCIAR = 'acervo.gerenciar';
    public const EMPRESTIMOS_OPERAR = 'emprestimos.operar';
    public const RESERVAS_GERENCIAR = 'reservas.gerenciar';
    public const HISTORICO_EMPRESA = 'historico.empresa';

    /** @return array<string, string> codigo => descricao */
    public static function catalogo(): array
    {
        return [
            self::PERFIS_GERENCIAR => 'Criar, editar e inativar perfis',
            self::USUARIOS_GERENCIAR => 'Cadastrar, editar e inativar usuários',
            self::ACERVO_GERENCIAR => 'Gerenciar categorias, editoras, autores, livros e exemplares',
            self::EMPRESTIMOS_OPERAR => 'Emprestar, devolver e renovar no balcão',
            self::RESERVAS_GERENCIAR => 'Cancelar reservas de qualquer usuário',
            self::HISTORICO_EMPRESA => 'Ver o histórico de toda a empresa',
        ];
    }

    public static function existe(string $codigo): bool
    {
        return $codigo === self::TODAS || array_key_exists($codigo, self::catalogo());
    }
}
