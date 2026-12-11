<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;

/**
 * RF05 (categorias), RF06 (editoras), RF07 (autores) e RF10 (editar/inativar).
 * Mesmas regras para os tres: nome obrigatorio e sem repeticao na empresa; inativo nao aparece
 * para novos livros (RN05) mas continua nos registros antigos; nunca exclui (RNF08).
 * Toda consulta filtra por empresa_id do token (RNF01).
 */
final class AuxiliarService
{
    /** tipo => [tabela, tamanho maximo do nome, nome no singular, artigo, colunas extras] */
    private const TIPOS = [
        'categorias' => ['tabela' => 'categorias', 'max' => 100, 'singular' => 'categoria', 'genero' => 'a', 'extras' => []],
        'editoras' => ['tabela' => 'editoras', 'max' => 120, 'singular' => 'editora', 'genero' => 'a', 'extras' => []],
        'autores' => ['tabela' => 'autores', 'max' => 150, 'singular' => 'autor', 'genero' => 'o', 'extras' => ['nacionalidade' => 80]],
    ];

    private array $cfg;

    public function __construct(private PDO $pdo, string $tipo)
    {
        if (!isset(self::TIPOS[$tipo])) {
            throw new HttpException('Endpoint não encontrado.', 404);
        }
        $this->cfg = self::TIPOS[$tipo];
    }

    /** @return list<string> */
    public static function tipos(): array
    {
        return array_keys(self::TIPOS);
    }

    public function singular(): string
    {
        return $this->cfg['singular'];
    }

    /** @return list<array<string, mixed>> */
    public function listar(Contexto $ctx, ?bool $ativo, ?string $busca, ?Paginacao $pag = null): array
    {
        $sql = 'SELECT * FROM ' . $this->cfg['tabela'] . ' WHERE empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if ($ativo !== null) {
            $sql .= ' AND ativo = :ativo';
            $args[':ativo'] = $ativo ? 1 : 0;
        }
        $busca = $busca !== null ? trim($busca) : '';
        if ($busca !== '') {
            $sql .= ' AND nome LIKE :busca';
            $args[':busca'] = '%' . addcslashes($busca, '%_\\') . '%';
        }
        $sql .= ' ORDER BY nome, id';

        return array_map(fn (array $l) => $this->formatar($l), Paginacao::linhas($this->pdo, $sql, $args, $pag));
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        $stmt = $this->pdo->prepare('SELECT * FROM ' . $this->cfg['tabela'] . ' WHERE id = :id AND empresa_id = :empresa');
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $linha = $stmt->fetch();
        if (!$linha) {
            $s = $this->cfg['singular'];
            throw new HttpException(ucfirst($s) . ' não encontrad' . $this->cfg['genero'] . '.', 404);
        }
        return $this->formatar($linha);
    }

    /** @return array<string, mixed> */
    public function criar(Contexto $ctx, array $dados): array
    {
        $d = $this->validar($dados);
        $colunas = array_merge(['empresa_id', 'nome', 'ativo'], array_keys($this->cfg['extras']));
        $valores = [':empresa_id' => $ctx->empresaId, ':nome' => $d['nome'], ':ativo' => 1];
        foreach ($this->cfg['extras'] as $campo => $_) {
            $valores[':' . $campo] = $d[$campo];
        }
        $sql = 'INSERT INTO ' . $this->cfg['tabela'] . ' (' . implode(', ', $colunas) . ')
                VALUES (' . implode(', ', array_map(fn ($c) => ':' . $c, $colunas)) . ')';
        $aud = new Auditoria($this->pdo);
        $id = $aud->emTransacao(function () use ($ctx, $aud, $sql, $valores, $d): int {
            try {
                $this->pdo->prepare($sql)->execute($valores);
            } catch (PDOException $e) {
                throw $this->traduzirDuplicado($e, $d['nome']);
            }
            $id = (int) $this->pdo->lastInsertId();
            $aud->registrar($ctx, $this->cfg['singular'] . '.criar', $this->cfg['singular'], $id, $d);
            return $id;
        });
        return $this->buscar($ctx, $id);
    }

    /** @return array<string, mixed> */
    public function atualizar(Contexto $ctx, int $id, array $dados): array
    {
        $atual = $this->buscar($ctx, $id);
        $d = $this->validar($dados);
        $sets = ['nome = :nome'];
        $valores = [':nome' => $d['nome'], ':id' => $id, ':empresa' => $ctx->empresaId];
        foreach ($this->cfg['extras'] as $campo => $_) {
            $sets[] = $campo . ' = :' . $campo;
            $valores[':' . $campo] = $d[$campo];
        }
        $sql = 'UPDATE ' . $this->cfg['tabela'] . ' SET ' . implode(', ', $sets) . ' WHERE id = :id AND empresa_id = :empresa';
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $sql, $valores, $d, $atual): void {
            try {
                $this->pdo->prepare($sql)->execute($valores);
            } catch (PDOException $e) {
                throw $this->traduzirDuplicado($e, $d['nome']);
            }
            $aud->registrar($ctx, $this->cfg['singular'] . '.alterar', $this->cfg['singular'], $id,
                Auditoria::mudancas($atual, $d, array_keys($d)));
        });
        return $this->buscar($ctx, $id);
    }

    /** RF10: inativa ou reativa. Livros antigos continuam ligados ao registro inativo. */
    public function alterarStatus(Contexto $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe "ativo" como true ou false.');
        }
        $this->buscar($ctx, $id);
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $ativo): void {
            $stmt = $this->pdo->prepare('UPDATE ' . $this->cfg['tabela'] . ' SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa');
            $stmt->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);
            $s = $this->cfg['singular'];
            $aud->registrar($ctx, $s . ($ativo ? '.ativar' : '.inativar'), $s, $id);
        });
        return $this->buscar($ctx, $id);
    }

    /** @return array<string, mixed> */
    private function validar(array $dados): array
    {
        $nome = trim(preg_replace('/\s+/u', ' ', (string) ($dados['nome'] ?? '')) ?? '');
        $erros = [];
        if ($nome === '' || mb_strlen($nome) > $this->cfg['max']) {
            $erros[] = 'nome é obrigatório e deve ter até ' . $this->cfg['max'] . ' caracteres';
        }
        $d = ['nome' => $nome];
        foreach ($this->cfg['extras'] as $campo => $max) {
            $valor = trim((string) ($dados[$campo] ?? ''));
            if (mb_strlen($valor) > $max) {
                $erros[] = "{$campo} com até {$max} caracteres";
            }
            $d[$campo] = $valor !== '' ? $valor : null;
        }
        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }
        return $d;
    }

    private function traduzirDuplicado(PDOException $e, string $nome): \Throwable
    {
        if (($e->errorInfo[1] ?? null) === 1062) {
            return new ConflitoException("Já existe um registro com o nome \"{$nome}\".");
        }
        return $e;
    }

    /** @return array<string, mixed> */
    private function formatar(array $l): array
    {
        $item = ['id' => (int) $l['id'], 'nome' => $l['nome']];
        foreach ($this->cfg['extras'] as $campo => $_) {
            $item[$campo] = $l[$campo];
        }
        $item['ativo'] = (int) $l['ativo'] === 1;
        return $item;
    }
}
