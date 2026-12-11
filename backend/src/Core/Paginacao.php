<?php

declare(strict_types=1);

namespace App\Core;

use PDO;

/**
 * Paginacao opcional das listas (decisao de 11/12/2026): so quando o app manda ?pagina= ou ?por_pagina=.
 * Sem esses parametros, a lista vem como antes (nenhuma tela quebra).
 * Limita no banco (LIMIT/OFFSET) e conta o total da mesma consulta.
 */
final class Paginacao
{
    public const POR_PAGINA_PADRAO = 50;
    public const POR_PAGINA_MAX = 200;

    public int $total = 0;

    public function __construct(public readonly int $pagina, public readonly int $porPagina)
    {
    }

    /** null = o app nao pediu paginacao. */
    public static function daQuery(): ?self
    {
        if (!isset($_GET['pagina']) && !isset($_GET['por_pagina'])) {
            return null;
        }
        $pagina = self::inteiro('pagina', 1);
        $porPagina = self::inteiro('por_pagina', self::POR_PAGINA_PADRAO);
        if ($pagina < 1 || $porPagina < 1 || $porPagina > self::POR_PAGINA_MAX) {
            throw new ValidacaoException('Use pagina a partir de 1 e por_pagina de 1 a ' . self::POR_PAGINA_MAX . '.');
        }
        return new self($pagina, $porPagina);
    }

    /**
     * Executa a consulta (ja com ORDER BY). Paginada: conta o total e traz so a pagina.
     * Sem paginacao: traz tudo, ou ate $limiteSemPaginacao (limite de seguranca que algumas listas ja tinham).
     * @param array<string, mixed> $args
     * @return list<array<string, mixed>>
     */
    public static function linhas(PDO $pdo, string $sql, array $args, ?self $pag, ?int $limiteSemPaginacao = null): array
    {
        if ($pag === null) {
            $stmt = $pdo->prepare($sql . ($limiteSemPaginacao !== null ? ' LIMIT ' . $limiteSemPaginacao : ''));
            $stmt->execute($args);
            return $stmt->fetchAll();
        }
        $c = $pdo->prepare('SELECT COUNT(*) FROM (' . $sql . ') AS consulta');
        $c->execute($args);
        $pag->total = (int) $c->fetchColumn();
        // Inteiros ja validados: seguro concatenar (PDO nao aceita LIMIT como parametro com emulacao desligada).
        $stmt = $pdo->prepare($sql . ' LIMIT ' . $pag->porPagina . ' OFFSET ' . (($pag->pagina - 1) * $pag->porPagina));
        $stmt->execute($args);
        return $stmt->fetchAll();
    }

    /** @return array{pagina: int, por_pagina: int, total: int, total_paginas: int} */
    public function resposta(): array
    {
        return [
            'pagina' => $this->pagina,
            'por_pagina' => $this->porPagina,
            'total' => $this->total,
            'total_paginas' => (int) ceil($this->total / $this->porPagina),
        ];
    }

    /** Acrescenta "paginacao" a resposta so quando foi pedida. */
    public static function anexar(array $resposta, ?self $pag): array
    {
        return $pag === null ? $resposta : $resposta + ['paginacao' => $pag->resposta()];
    }

    private static function inteiro(string $chave, int $padrao): int
    {
        if (!isset($_GET[$chave]) || $_GET[$chave] === '') {
            return $padrao;
        }
        $v = (string) $_GET[$chave];
        if (!ctype_digit($v)) {
            throw new ValidacaoException("{$chave} deve ser um número inteiro.");
        }
        return (int) $v;
    }
}
