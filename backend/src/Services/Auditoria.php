<?php

declare(strict_types=1);

namespace App\Services;

use App\Auth\Contexto;
use PDO;
use Throwable;

/**
 * Auditoria das operacoes (TAP, objetivo 13; escopo decidido em 09/12/2026):
 * circulacao, cadastros e permissoes. Tabela so de inclusao: nada e alterado nem apagado.
 * O registro entra na mesma transacao da operacao sempre que possivel; se a operacao for
 * desfeita, o registro tambem e. Nunca grava senha nem token.
 */
final class Auditoria
{
    /** Acoes registradas, por grupo (documentado em API.md, secao 9). */
    public const ACOES = [
        'empresa.criar', 'empresa.ativar', 'empresa.inativar',
        'usuario.criar', 'usuario.alterar', 'usuario.ativar', 'usuario.inativar',
        'perfil.criar', 'perfil.alterar', 'perfil.ativar', 'perfil.inativar',
        'categoria.criar', 'categoria.alterar', 'categoria.ativar', 'categoria.inativar',
        'editora.criar', 'editora.alterar', 'editora.ativar', 'editora.inativar',
        'autor.criar', 'autor.alterar', 'autor.ativar', 'autor.inativar',
        'livro.criar', 'livro.alterar', 'livro.ativar', 'livro.inativar', 'livro.capa',
        'exemplar.criar', 'exemplar.alterar', 'exemplar.status', 'exemplar.ativar', 'exemplar.inativar',
        'emprestimo.criar', 'emprestimo.solicitar_devolucao', 'emprestimo.devolver', 'emprestimo.pagamento', 'emprestimo.renovar',
        'pedido.criar', 'pedido.aprovar', 'pedido.recusar', 'pedido.cancelar',
        'reserva.criar', 'reserva.cancelar', 'reserva.expirar',
    ];

    public function __construct(private PDO $pdo)
    {
    }

    /** @param array<string, mixed> $detalhes */
    public function registrar(Contexto $ctx, string $acao, string $entidade, ?int $entidadeId, array $detalhes = []): void
    {
        $this->registrarComo($ctx->empresaId, $ctx->usuarioId, $acao, $entidade, $entidadeId, $detalhes);
    }

    /**
     * Para quando ainda nao ha usuario logado (autocadastro da empresa).
     * @param array<string, mixed> $detalhes
     */
    public function registrarComo(int $empresaId, ?int $usuarioId, string $acao, string $entidade, ?int $entidadeId, array $detalhes = []): void
    {
        $this->pdo->prepare(
            'INSERT INTO auditoria (empresa_id, usuario_id, acao, entidade, entidade_id, detalhes, ip, criado_em)
             VALUES (:empresa, :usuario, :acao, :entidade, :entidade_id, :detalhes, :ip, :criado_em)'
        )->execute([
            ':empresa' => $empresaId,
            ':usuario' => $usuarioId,
            ':acao' => $acao,
            ':entidade' => $entidade,
            ':entidade_id' => $entidadeId,
            ':detalhes' => $detalhes === [] ? null : json_encode($detalhes, JSON_UNESCAPED_UNICODE),
            ':ip' => isset($_SERVER['REMOTE_ADDR']) ? substr((string) $_SERVER['REMOTE_ADDR'], 0, 45) : null,
            ':criado_em' => FilaReservas::agora(),
        ]);
    }

    /**
     * Executa a escrita e o registro juntos. Se ja houver transacao aberta, so participa dela.
     * @template T
     * @param callable(): T $operacao
     * @return T
     */
    public function emTransacao(callable $operacao): mixed
    {
        if ($this->pdo->inTransaction()) {
            return $operacao();
        }
        $this->pdo->beginTransaction();
        try {
            $resultado = $operacao();
            $this->pdo->commit();
            return $resultado;
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
    }

    /**
     * Campos que mudaram: {"campo": {"de": ..., "para": ...}}.
     * @param array<string, mixed> $antes
     * @param array<string, mixed> $depois
     * @param list<string> $campos
     * @return array<string, array{de: mixed, para: mixed}>
     */
    public static function mudancas(array $antes, array $depois, array $campos): array
    {
        $m = [];
        foreach ($campos as $c) {
            $a = $antes[$c] ?? null;
            $d = $depois[$c] ?? null;
            if ($a !== $d) {
                $m[$c] = ['de' => $a, 'para' => $d];
            }
        }
        return $m;
    }

    /**
     * Consulta (so quem tem auditoria.ver). Mais recentes primeiro, no maximo 200 por pagina.
     * @param array{de: ?string, ate: ?string, usuario_id: ?int, acao: ?string, entidade: ?string, entidade_id: ?int, pagina: int} $f
     * @return array{dados: list<array<string, mixed>>, pagina: int, por_pagina: int, total: int}
     */
    public function listar(Contexto $ctx, array $f): array
    {
        $where = ' WHERE a.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if ($f['de'] !== null) {
            $where .= ' AND a.criado_em >= :de';
            $args[':de'] = $f['de'] . ' 00:00:00';
        }
        if ($f['ate'] !== null) {
            $where .= ' AND a.criado_em <= :ate';
            $args[':ate'] = $f['ate'] . ' 23:59:59';
        }
        if ($f['usuario_id'] !== null) {
            $where .= ' AND a.usuario_id = :usuario';
            $args[':usuario'] = $f['usuario_id'];
        }
        if ($f['acao'] !== null) {
            // "emprestimo" pega todas as acoes do grupo; "emprestimo.devolver" so essa.
            if (str_contains($f['acao'], '.')) {
                $where .= ' AND a.acao = :acao';
                $args[':acao'] = $f['acao'];
            } else {
                $where .= ' AND a.acao LIKE :acao';
                $args[':acao'] = addcslashes($f['acao'], '%_\\') . '.%';
            }
        }
        if ($f['entidade'] !== null) {
            $where .= ' AND a.entidade = :entidade';
            $args[':entidade'] = $f['entidade'];
        }
        if ($f['entidade_id'] !== null) {
            $where .= ' AND a.entidade_id = :entidade_id';
            $args[':entidade_id'] = $f['entidade_id'];
        }

        $total = $this->pdo->prepare('SELECT COUNT(*) FROM auditoria a' . $where);
        $total->execute($args);

        $porPagina = 200;
        $pagina = max(1, $f['pagina']);
        $stmt = $this->pdo->prepare(
            'SELECT a.*, u.nome AS usuario_nome FROM auditoria a LEFT JOIN usuarios u ON u.id = a.usuario_id'
            . $where . ' ORDER BY a.criado_em DESC, a.id DESC LIMIT ' . $porPagina . ' OFFSET ' . (($pagina - 1) * $porPagina)
        );
        $stmt->execute($args);

        $dados = array_map(static fn (array $a) => [
            'id' => (int) $a['id'],
            'data' => $a['criado_em'],
            'usuario' => $a['usuario_id'] !== null ? ['id' => (int) $a['usuario_id'], 'nome' => $a['usuario_nome']] : null,
            'acao' => $a['acao'],
            'entidade' => $a['entidade'],
            'entidade_id' => $a['entidade_id'] !== null ? (int) $a['entidade_id'] : null,
            'detalhes' => $a['detalhes'] !== null ? json_decode((string) $a['detalhes'], true) : null,
            'ip' => $a['ip'],
        ], $stmt->fetchAll());

        return ['dados' => $dados, 'pagina' => $pagina, 'por_pagina' => $porPagina, 'total' => (int) $total->fetchColumn()];
    }
}
