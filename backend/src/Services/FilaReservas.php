<?php

declare(strict_types=1);

namespace App\Services;

use App\Auth\Contexto;
use DateTimeImmutable;
use PDO;

/**
 * Fila de reservas (RN15, RN16). Usada pelo emprestimo, pela devolucao, pelo pedido e pelas reservas.
 * Nao abre transacao: quem chama ja esta dentro de uma.
 */
final class FilaReservas
{
    public const RETIRADA_DIAS = 3; // RN16: exemplar separado por 3 dias para o primeiro da fila

    public function __construct(private PDO $pdo)
    {
    }

    /**
     * RN16: reserva separada cujo prazo de retirada passou expira; o exemplar vai para o proximo
     * da fila ou volta a ficar Disponivel. Processado sob demanda (sem rotina agendada).
     */
    public function processarExpiradas(Contexto $ctx, ?int $livroId = null): void
    {
        $sql = "SELECT id, exemplar_alocado_id, livro_id FROM reservas
                 WHERE empresa_id = :empresa AND status = 'DISPONIVEL_RETIRADA'
                   AND data_expiracao_retirada < :agora";
        $args = [':empresa' => $ctx->empresaId, ':agora' => self::agora()];
        if ($livroId !== null) {
            $sql .= ' AND livro_id = :livro';
            $args[':livro'] = $livroId;
        }
        $stmt = $this->pdo->prepare($sql . ' ORDER BY id FOR UPDATE');
        $stmt->execute($args);

        foreach ($stmt->fetchAll() as $r) {
            $this->pdo->prepare("UPDATE reservas SET status = 'EXPIRADA', data_encerramento = :data WHERE id = :id AND empresa_id = :empresa")
                ->execute([':data' => self::agora(), ':id' => $r['id'], ':empresa' => $ctx->empresaId]);
            if ($r['exemplar_alocado_id'] !== null) {
                $this->liberarExemplar($ctx, (int) $r['exemplar_alocado_id'], (int) $r['livro_id']);
            }
            // Automatica (prazo de retirada vencido): o usuario registrado e quem disparou a verificacao.
            (new Auditoria($this->pdo))->registrar($ctx, 'reserva.expirar', 'reserva', (int) $r['id'], [
                'automatica' => true, 'exemplar_id' => $r['exemplar_alocado_id'] !== null ? (int) $r['exemplar_alocado_id'] : null,
            ]);
        }
    }

    /**
     * Exemplar que volta ao acervo: se ha fila para o livro, fica Reservado para o primeiro
     * (usuario ativo) por 3 dias; senao, fica Disponivel (RN12, RN16).
     * @return string status final do exemplar no banco
     */
    public function liberarExemplar(Contexto $ctx, int $exemplarId, int $livroId): string
    {
        $stmt = $this->pdo->prepare(
            "SELECT r.id FROM reservas r JOIN usuarios u ON u.id = r.usuario_id AND u.empresa_id = r.empresa_id
              WHERE r.empresa_id = :empresa AND r.livro_id = :livro AND r.status = 'AGUARDANDO' AND u.ativo = 1
              ORDER BY r.data_reserva, r.id LIMIT 1 FOR UPDATE"
        );
        $stmt->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId]);
        $primeiro = $stmt->fetchColumn();

        if ($primeiro !== false) {
            $expira = (new DateTimeImmutable())->modify('+' . self::RETIRADA_DIAS . ' days')->format('Y-m-d H:i:s');
            $this->pdo->prepare(
                "UPDATE reservas SET status = 'DISPONIVEL_RETIRADA', exemplar_alocado_id = :ex, data_expiracao_retirada = :exp
                  WHERE id = :id AND empresa_id = :empresa"
            )->execute([':ex' => $exemplarId, ':exp' => $expira, ':id' => $primeiro, ':empresa' => $ctx->empresaId]);
            $status = 'RESERVADO';
        } else {
            $status = 'DISPONIVEL';
        }
        $this->pdo->prepare('UPDATE exemplares SET status = :status, motivo = NULL WHERE id = :id AND empresa_id = :empresa')
            ->execute([':status' => $status, ':id' => $exemplarId, ':empresa' => $ctx->empresaId]);
        return $status;
    }

    /** Ha alguem esperando (na fila ou com exemplar separado) por este livro? */
    public function temFila(Contexto $ctx, int $livroId): bool
    {
        $stmt = $this->pdo->prepare(
            "SELECT COUNT(*) FROM reservas WHERE empresa_id = :empresa AND livro_id = :livro
                AND status IN ('AGUARDANDO', 'DISPONIVEL_RETIRADA')"
        );
        $stmt->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId]);
        return (int) $stmt->fetchColumn() > 0;
    }

    public static function agora(): string
    {
        return (new DateTimeImmutable())->format('Y-m-d H:i:s');
    }
}
