<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;
use Throwable;

/**
 * RF08 (livro), RF09 (exemplar), RF10 (editar/inativar), RF11 (consulta), RF17 (status do exemplar).
 * Formato combinado com o app (04/12/2026): varios autores e categorias por livro, editora unica,
 * exemplares embutidos no livro. Toda consulta filtra por empresa_id do token (RNF01).
 */
final class LivroService
{
    /** Banco <-> app. */
    public const STATUS = [
        'DISPONIVEL' => 'Disponivel',
        'EMPRESTADO' => 'Emprestado',
        'RESERVADO' => 'Reservado',
        'PERDIDO' => 'Perdido',
        'MANUTENCAO' => 'Manutencao',
        'DANIFICADO' => 'Danificado',
    ];

    /** RF17: estados que podem ser escolhidos a mao (Emprestado e Reservado so pelos fluxos). */
    private const STATUS_MANUAL = ['DISPONIVEL', 'MANUTENCAO', 'PERDIDO', 'DANIFICADO'];
    private const STATUS_COM_MOTIVO = ['PERDIDO', 'DANIFICADO'];
    private const MAX_EXEMPLARES_POR_VEZ = 50; // Suposicao: limite de seguranca para o cadastro em lote.

    public function __construct(private PDO $pdo)
    {
    }

    // ------------------------------------------------------------------ livros

    /**
     * RF11: busca por titulo, autor ou categoria; mostra exemplares disponiveis.
     * Quem nao gerencia o acervo ve so livros e exemplares ativos.
     * @param array{ativo: ?bool, busca: ?string, autor_id: ?int, categoria_id: ?int} $filtros
     * @return list<array<string, mixed>>
     */
    public function listar(Contexto $ctx, array $filtros, ?Paginacao $pag = null): array
    {
        $gestor = $ctx->pode(Permissoes::ACERVO_GERENCIAR);
        $sql = 'SELECT l.*, e.nome AS editora_nome FROM livros l JOIN editoras e ON e.id = l.editora_id
                 WHERE l.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];

        if (!$gestor) {
            $sql .= ' AND l.ativo = 1';
        } elseif ($filtros['ativo'] !== null) {
            $sql .= ' AND l.ativo = :ativo';
            $args[':ativo'] = $filtros['ativo'] ? 1 : 0;
        }
        $busca = trim((string) ($filtros['busca'] ?? ''));
        if ($busca !== '') {
            $like = '%' . addcslashes($busca, '%_\\') . '%';
            $sql .= ' AND (l.titulo LIKE :b1 OR l.isbn LIKE :b2
                      OR EXISTS (SELECT 1 FROM livro_autores la JOIN autores a ON a.id = la.autor_id
                                  WHERE la.livro_id = l.id AND a.nome LIKE :b3)
                      OR EXISTS (SELECT 1 FROM livro_categorias lc JOIN categorias c ON c.id = lc.categoria_id
                                  WHERE lc.livro_id = l.id AND c.nome LIKE :b4))';
            $args += [':b1' => $like, ':b2' => $like, ':b3' => $like, ':b4' => $like];
        }
        if ($filtros['autor_id'] !== null) {
            $sql .= ' AND EXISTS (SELECT 1 FROM livro_autores la WHERE la.livro_id = l.id AND la.autor_id = :autor)';
            $args[':autor'] = $filtros['autor_id'];
        }
        if ($filtros['categoria_id'] !== null) {
            $sql .= ' AND EXISTS (SELECT 1 FROM livro_categorias lc WHERE lc.livro_id = l.id AND lc.categoria_id = :categoria)';
            $args[':categoria'] = $filtros['categoria_id'];
        }
        $sql .= ' ORDER BY l.titulo, l.id';

        return $this->montar($ctx, Paginacao::linhas($this->pdo, $sql, $args, $pag, 500), $gestor);
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        $linha = $this->linhaLivro($ctx, $id);
        $gestor = $ctx->pode(Permissoes::ACERVO_GERENCIAR);
        if (!$gestor && (int) $linha['ativo'] !== 1) {
            throw new HttpException('Livro não encontrado.', 404);
        }
        return $this->montar($ctx, [$linha], $gestor)[0];
    }

    /**
     * RF08. Opcionalmente ja cria exemplares (tombo_inicial + quantidade_exemplares), como o app faz:
     * 1 exemplar usa o tombo informado; varios viram TOMBO-1, TOMBO-2... Cada exemplar e um registro
     * proprio (o livro nao guarda quantidade, RF08 item 2).
     * @return array<string, mixed>
     */
    public function criar(Contexto $ctx, array $dados): array
    {
        $d = $this->validarLivro($ctx, $dados, null);

        $tomboInicial = strtoupper(trim((string) ($dados['tombo_inicial'] ?? '')));
        $quantidade = $dados['quantidade_exemplares'] ?? ($tomboInicial !== '' ? 1 : 0);
        if (!is_int($quantidade) || $quantidade < 0 || $quantidade > self::MAX_EXEMPLARES_POR_VEZ) {
            throw new ValidacaoException('Quantidade de exemplares deve ser de 0 a ' . self::MAX_EXEMPLARES_POR_VEZ . '.');
        }
        if ($quantidade > 0 && $tomboInicial === '') {
            throw new ValidacaoException('Informe o tombo inicial para criar os exemplares.');
        }
        $tombos = [];
        for ($i = 1; $i <= $quantidade; $i++) {
            $tombos[] = $quantidade === 1 ? $tomboInicial : "{$tomboInicial}-{$i}";
        }
        foreach ($tombos as $t) {
            $this->validarTombo($t);
        }

        $this->pdo->beginTransaction();
        try {
            $stmt = $this->pdo->prepare(
                'INSERT INTO livros (empresa_id, editora_id, titulo, isbn, ano_publicacao, nacionalidade, localizacao, sinopse, ativo)
                 VALUES (:empresa, :editora, :titulo, :isbn, :ano, :nacionalidade, :localizacao, :sinopse, 1)'
            );
            $stmt->execute([':empresa' => $ctx->empresaId] + $this->paramsLivro($d));
            $livroId = (int) $this->pdo->lastInsertId();
            $this->gravarVinculos($ctx, $livroId, $d['autor_ids'], $d['categoria_ids']);
            foreach ($tombos as $t) {
                $this->inserirExemplar($ctx, $livroId, $t, null);
            }
            (new Auditoria($this->pdo))->registrar($ctx, 'livro.criar', 'livro', $livroId, [
                'titulo' => $d['titulo'], 'isbn' => $d['isbn'], 'tombos' => $tombos,
            ]);
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $this->traduzirDuplicado($e, $d['isbn']);
        }

        return $this->buscar($ctx, $livroId);
    }

    /**
     * RF10: substitui os dados do livro (autores e categorias inclusive). Exemplares nao mudam aqui.
     * @return array<string, mixed>
     */
    public function atualizar(Contexto $ctx, int $id, array $dados): array
    {
        $this->linhaLivro($ctx, $id);
        $d = $this->validarLivro($ctx, $dados, $id);
        $antes = $this->buscar($ctx, $id);

        $this->pdo->beginTransaction();
        try {
            $stmt = $this->pdo->prepare(
                'UPDATE livros SET editora_id = :editora, titulo = :titulo, isbn = :isbn, ano_publicacao = :ano,
                        nacionalidade = :nacionalidade, localizacao = :localizacao, sinopse = :sinopse
                  WHERE id = :id AND empresa_id = :empresa'
            );
            $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId] + $this->paramsLivro($d));
            $this->pdo->prepare('DELETE FROM livro_autores WHERE livro_id = :id AND empresa_id = :empresa')
                ->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
            $this->pdo->prepare('DELETE FROM livro_categorias WHERE livro_id = :id AND empresa_id = :empresa')
                ->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
            $this->gravarVinculos($ctx, $id, $d['autor_ids'], $d['categoria_ids']);
            (new Auditoria($this->pdo))->registrar($ctx, 'livro.alterar', 'livro', $id, Auditoria::mudancas(
                $antes,
                $this->buscar($ctx, $id),
                ['titulo', 'isbn', 'ano', 'editora_id', 'autor_ids', 'categoria_ids', 'nacionalidade', 'localizacao', 'sinopse']
            ));
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $this->traduzirDuplicado($e, $d['isbn']);
        }

        return $this->buscar($ctx, $id);
    }

    /**
     * RF10 / RN07: livro com emprestimo em aberto nao inativa.
     * @return array<string, mixed>
     */
    public function alterarStatus(Contexto $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe "ativo" como true ou false.');
        }
        $this->linhaLivro($ctx, $id);
        if (!$ativo) {
            $abertos = $this->emprestimosAbertos($ctx, 'e.livro_id = :alvo', $id);
            if ($abertos > 0) {
                throw new ConflitoException(
                    "Este livro tem {$abertos} empréstimo(s) em aberto e não pode ser inativado. Registre a devolução antes."
                );
            }
        }
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $ativo): void {
            $this->pdo->prepare('UPDATE livros SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa')
                ->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);
            $aud->registrar($ctx, $ativo ? 'livro.ativar' : 'livro.inativar', 'livro', $id);
        });
        return $this->buscar($ctx, $id);
    }

    // -------------------------------------------------------------- exemplares

    /**
     * RF09: exemplar nasce Disponivel e vinculado ao livro.
     * @return array<string, mixed>
     */
    public function adicionarExemplar(Contexto $ctx, int $livroId, array $dados): array
    {
        $livro = $this->linhaLivro($ctx, $livroId);
        if ((int) $livro['ativo'] !== 1) {
            throw new ConflitoException('Livro inativo não recebe novos exemplares.');
        }
        $tombo = strtoupper(trim((string) ($dados['tombo'] ?? '')));
        $barras = $this->normalizarBarras($dados['codigo_barras'] ?? null);
        $this->validarTombo($tombo);

        $aud = new Auditoria($this->pdo);
        try {
            $exemplarId = $aud->emTransacao(function () use ($ctx, $aud, $livroId, $tombo, $barras): int {
                $exemplarId = $this->inserirExemplar($ctx, $livroId, $tombo, $barras);
                $aud->registrar($ctx, 'exemplar.criar', 'exemplar', $exemplarId, [
                    'livro_id' => $livroId, 'tombo' => $tombo, 'codigo_barras' => $barras,
                ]);
                return $exemplarId;
            });
        } catch (Throwable $e) {
            throw $this->traduzirDuplicado($e, null);
        }
        return $this->buscarExemplar($ctx, $exemplarId);
    }

    /**
     * RF10: edita tombo e codigo de barras.
     * @return array<string, mixed>
     */
    public function atualizarExemplar(Contexto $ctx, int $id, array $dados): array
    {
        $antes = $this->linhaExemplar($ctx, $id);
        $tombo = strtoupper(trim((string) ($dados['tombo'] ?? '')));
        $barras = $this->normalizarBarras($dados['codigo_barras'] ?? null);
        $this->validarTombo($tombo);
        $aud = new Auditoria($this->pdo);
        try {
            $aud->emTransacao(function () use ($ctx, $aud, $id, $tombo, $barras, $antes): void {
                $this->pdo->prepare('UPDATE exemplares SET tombo = :tombo, codigo_barras = :barras WHERE id = :id AND empresa_id = :empresa')
                    ->execute([':tombo' => $tombo, ':barras' => $barras, ':id' => $id, ':empresa' => $ctx->empresaId]);
                $aud->registrar($ctx, 'exemplar.alterar', 'exemplar', $id, Auditoria::mudancas(
                    $antes,
                    ['tombo' => $tombo, 'codigo_barras' => $barras],
                    ['tombo', 'codigo_barras']
                ));
            });
        } catch (Throwable $e) {
            throw $this->traduzirDuplicado($e, null);
        }
        return $this->buscarExemplar($ctx, $id);
    }

    /**
     * RF17: muda o status a mao. Motivo obrigatorio para Perdido e Danificado.
     * @return array<string, mixed>
     */
    public function alterarStatusExemplar(Contexto $ctx, int $id, mixed $status, mixed $motivo): array
    {
        $alvo = false;
        if (is_string($status)) {
            foreach (self::STATUS as $banco => $app) {
                if (self::normalizarStatus($app) === self::normalizarStatus($status)) {
                    $alvo = $banco;
                }
            }
        }
        if ($alvo === false || !in_array($alvo, self::STATUS_MANUAL, true)) {
            throw new ValidacaoException('Status deve ser Disponivel, Manutencao, Perdido ou Danificado.');
        }
        $motivo = trim((string) ($motivo ?? ''));
        if (in_array($alvo, self::STATUS_COM_MOTIVO, true) && $motivo === '') {
            throw new ValidacaoException('É obrigatório informar o motivo para marcar como ' . self::STATUS[$alvo] . '.');
        }
        if (mb_strlen($motivo) > 255) {
            throw new ValidacaoException('Motivo com até 255 caracteres.');
        }

        $atual = $this->linhaExemplar($ctx, $id);
        $this->exigirSemFluxo(
            $ctx,
            $atual,
            'Não é possível alterar manualmente um exemplar ' . strtolower(self::STATUS[$atual['status']] ?? '') . ' ou com empréstimo em aberto.'
        );

        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $alvo, $motivo, $atual): void {
            $this->pdo->prepare('UPDATE exemplares SET status = :status, motivo = :motivo WHERE id = :id AND empresa_id = :empresa')
                ->execute([
                    ':status' => $alvo,
                    ':motivo' => in_array($alvo, self::STATUS_COM_MOTIVO, true) ? $motivo : null,
                    ':id' => $id,
                    ':empresa' => $ctx->empresaId,
                ]);
            $aud->registrar($ctx, 'exemplar.status', 'exemplar', $id, [
                'de' => self::STATUS[$atual['status']] ?? $atual['status'],
                'para' => self::STATUS[$alvo],
                'motivo' => $motivo !== '' ? $motivo : null,
            ]);
        });
        return $this->buscarExemplar($ctx, $id);
    }

    /**
     * RF10: inativa ou reativa o exemplar (nunca exclui).
     * @return array<string, mixed>
     */
    public function alterarAtivoExemplar(Contexto $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe "ativo" como true ou false.');
        }
        $atual = $this->linhaExemplar($ctx, $id);
        if (!$ativo) {
            $this->exigirSemFluxo($ctx, $atual, 'Exemplar emprestado, reservado ou com empréstimo em aberto não pode ser inativado.');
        }
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $ativo): void {
            $this->pdo->prepare('UPDATE exemplares SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa')
                ->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);
            $aud->registrar($ctx, $ativo ? 'exemplar.ativar' : 'exemplar.inativar', 'exemplar', $id);
        });
        return $this->buscarExemplar($ctx, $id);
    }

    /** @return array<string, mixed> */
    public function buscarExemplar(Contexto $ctx, int $id): array
    {
        return self::formatarExemplar($this->linhaExemplar($ctx, $id));
    }

    // ------------------------------------------------------------------- capa

    /** Nome do arquivo de capa atual do livro (ou null). Gera 404 para livro de outra empresa. */
    public function capaArquivo(Contexto $ctx, int $livroId): ?string
    {
        return $this->linhaLivro($ctx, $livroId)['capa_arquivo'];
    }

    public function definirCapa(Contexto $ctx, int $livroId, ?string $arquivo): void
    {
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $livroId, $arquivo): void {
            $this->pdo->prepare('UPDATE livros SET capa_arquivo = :arquivo WHERE id = :id AND empresa_id = :empresa')
                ->execute([':arquivo' => $arquivo, ':id' => $livroId, ':empresa' => $ctx->empresaId]);
            $aud->registrar($ctx, 'livro.capa', 'livro', $livroId, ['capa' => $arquivo !== null ? 'enviada' : 'removida']);
        });
    }

    // ---------------------------------------------------------------- internos

    /** @return array<string, mixed> */
    private function linhaLivro(Contexto $ctx, int $id): array
    {
        $stmt = $this->pdo->prepare('SELECT l.*, e.nome AS editora_nome FROM livros l JOIN editoras e ON e.id = l.editora_id
                                      WHERE l.id = :id AND l.empresa_id = :empresa');
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $linha = $stmt->fetch();
        if (!$linha) {
            throw new HttpException('Livro não encontrado.', 404);
        }
        return $linha;
    }

    /** @return array<string, mixed> */
    private function linhaExemplar(Contexto $ctx, int $id): array
    {
        $stmt = $this->pdo->prepare('SELECT * FROM exemplares WHERE id = :id AND empresa_id = :empresa');
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $linha = $stmt->fetch();
        if (!$linha) {
            throw new HttpException('Exemplar não encontrado.', 404);
        }
        return $linha;
    }

    /** RF17 itens 2 e 3 / RN20: emprestado, reservado ou com emprestimo em aberto so muda pelos fluxos. */
    private function exigirSemFluxo(Contexto $ctx, array $exemplar, string $mensagem): void
    {
        if (in_array($exemplar['status'], ['EMPRESTADO', 'RESERVADO'], true)
            || $this->emprestimosAbertos($ctx, 'e.id = :alvo', (int) $exemplar['id']) > 0) {
            throw new ConflitoException($mensagem);
        }
    }

    private function emprestimosAbertos(Contexto $ctx, string $condicao, int $alvo): int
    {
        $stmt = $this->pdo->prepare(
            "SELECT COUNT(*) FROM emprestimos m JOIN exemplares e ON e.id = m.exemplar_id
              WHERE m.empresa_id = :empresa AND m.data_real_devolucao IS NULL
                AND m.status IN ('ABERTO', 'ATRASADO') AND {$condicao}"
        );
        $stmt->execute([':empresa' => $ctx->empresaId, ':alvo' => $alvo]);
        return (int) $stmt->fetchColumn();
    }

    /**
     * RF08 + RN06: titulo, editora, ao menos um autor e uma categoria, todos ativos e da mesma empresa.
     * Na edicao, autores/categorias/editora ja ligados ao livro podem continuar mesmo que inativados (RF10 item 2).
     * @return array<string, mixed>
     */
    private function validarLivro(Contexto $ctx, array $dados, ?int $livroId): array
    {
        $titulo = trim(preg_replace('/\s+/u', ' ', (string) ($dados['titulo'] ?? '')) ?? '');
        $isbn = strtoupper(preg_replace('/[^0-9Xx]/', '', (string) ($dados['isbn'] ?? '')) ?? '');
        $ano = trim((string) ($dados['ano'] ?? ''));
        $limites = ['nacionalidade' => 80, 'localizacao' => 150, 'sinopse' => 5000];
        $textos = [];
        foreach ($limites as $campo => $max) {
            $textos[$campo] = trim((string) ($dados[$campo] ?? ''));
        }

        $erros = [];
        if ($titulo === '' || mb_strlen($titulo) > 200) {
            $erros[] = 'título é obrigatório e deve ter até 200 caracteres';
        }
        if ($isbn !== '' && !in_array(strlen($isbn), [10, 13], true)) {
            $erros[] = 'ISBN deve ter 10 ou 13 dígitos';
        }
        if ($ano !== '' && (!preg_match('/^\d{1,4}$/', $ano) || (int) $ano > (int) date('Y') + 1)) {
            $erros[] = 'ano inválido';
        }
        foreach ($limites as $campo => $max) {
            if (mb_strlen($textos[$campo]) > $max) {
                $erros[] = "{$campo} com até {$max} caracteres";
            }
        }

        $atuais = $livroId !== null
            ? $this->vinculosAtuais($ctx, $livroId)
            : ['autores' => [], 'categorias' => [], 'editora' => null];
        $autorIds = $this->resolverLista($ctx, 'autores', $dados['autores'] ?? null, $atuais['autores'], 'autor', $erros);
        $categoriaIds = $this->resolverLista($ctx, 'categorias', $dados['categorias'] ?? null, $atuais['categorias'], 'categoria', $erros);
        $editoraEntrada = $dados['editora_id'] ?? ($dados['editora'] ?? null);
        $editoraIds = $this->resolverLista(
            $ctx,
            'editoras',
            $editoraEntrada === null ? null : [$editoraEntrada],
            $atuais['editora'] !== null ? [$atuais['editora']] : [],
            'editora',
            $erros
        );

        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }

        return [
            'titulo' => $titulo,
            'isbn' => $isbn !== '' ? $isbn : null,
            'ano' => $ano !== '' ? (int) $ano : null,
            'nacionalidade' => $textos['nacionalidade'] !== '' ? $textos['nacionalidade'] : null,
            'localizacao' => $textos['localizacao'] !== '' ? $textos['localizacao'] : null,
            'sinopse' => $textos['sinopse'] !== '' ? $textos['sinopse'] : null,
            'editora_id' => $editoraIds[0],
            'autor_ids' => $autorIds,
            'categoria_ids' => $categoriaIds,
        ];
    }

    /**
     * Aceita ids (numeros) ou nomes (texto, como o app envia). Remove repetidos e mantem a ordem.
     * $tabela vem sempre de uma constante deste arquivo (nunca da requisicao).
     * @param list<int> $permitidosInativos ids ja ligados ao livro
     * @param list<string> $erros
     * @return list<int>
     */
    private function resolverLista(Contexto $ctx, string $tabela, mixed $entrada, array $permitidosInativos, string $rotulo, array &$erros): array
    {
        if (!is_array($entrada) || !array_is_list($entrada) || $entrada === []) {
            $erros[] = $rotulo === 'editora' ? 'editora é obrigatória' : "informe ao menos um(a) {$rotulo}";
            return [0];
        }
        $ids = [];
        foreach ($entrada as $item) {
            if (is_int($item)) {
                $stmt = $this->pdo->prepare("SELECT id, ativo FROM {$tabela} WHERE id = :v AND empresa_id = :empresa");
            } elseif (is_string($item) && trim($item) !== '') {
                $item = trim($item);
                $stmt = $this->pdo->prepare("SELECT id, ativo FROM {$tabela} WHERE nome = :v AND empresa_id = :empresa");
            } else {
                $erros[] = "{$rotulo} inválido(a)";
                continue;
            }
            $stmt->execute([':v' => $item, ':empresa' => $ctx->empresaId]);
            $linha = $stmt->fetch();
            if (!$linha) {
                $erros[] = "{$rotulo} \"{$item}\" não encontrado(a)";
                continue;
            }
            $id = (int) $linha['id'];
            if ((int) $linha['ativo'] !== 1 && !in_array($id, $permitidosInativos, true)) {
                $erros[] = "{$rotulo} \"{$item}\" está inativo(a)"; // RN05/RN06
                continue;
            }
            if (!in_array($id, $ids, true)) {
                $ids[] = $id;
            }
        }
        return $ids !== [] ? $ids : [0];
    }

    /** @return array{autores: list<int>, categorias: list<int>, editora: int} */
    private function vinculosAtuais(Contexto $ctx, int $livroId): array
    {
        $a = $this->pdo->prepare('SELECT autor_id FROM livro_autores WHERE livro_id = :id AND empresa_id = :empresa');
        $a->execute([':id' => $livroId, ':empresa' => $ctx->empresaId]);
        $c = $this->pdo->prepare('SELECT categoria_id FROM livro_categorias WHERE livro_id = :id AND empresa_id = :empresa');
        $c->execute([':id' => $livroId, ':empresa' => $ctx->empresaId]);
        $e = $this->pdo->prepare('SELECT editora_id FROM livros WHERE id = :id AND empresa_id = :empresa');
        $e->execute([':id' => $livroId, ':empresa' => $ctx->empresaId]);
        return [
            'autores' => array_map('intval', $a->fetchAll(PDO::FETCH_COLUMN)),
            'categorias' => array_map('intval', $c->fetchAll(PDO::FETCH_COLUMN)),
            'editora' => (int) $e->fetchColumn(),
        ];
    }

    /** @param list<int> $autorIds @param list<int> $categoriaIds */
    private function gravarVinculos(Contexto $ctx, int $livroId, array $autorIds, array $categoriaIds): void
    {
        $sa = $this->pdo->prepare('INSERT INTO livro_autores (empresa_id, livro_id, autor_id, ordem) VALUES (:e, :l, :a, :o)');
        foreach ($autorIds as $ordem => $id) {
            $sa->execute([':e' => $ctx->empresaId, ':l' => $livroId, ':a' => $id, ':o' => $ordem]);
        }
        $sc = $this->pdo->prepare('INSERT INTO livro_categorias (empresa_id, livro_id, categoria_id, ordem) VALUES (:e, :l, :c, :o)');
        foreach ($categoriaIds as $ordem => $id) {
            $sc->execute([':e' => $ctx->empresaId, ':l' => $livroId, ':c' => $id, ':o' => $ordem]);
        }
    }

    private function inserirExemplar(Contexto $ctx, int $livroId, string $tombo, ?string $barras): int
    {
        $this->pdo->prepare(
            "INSERT INTO exemplares (empresa_id, livro_id, codigo_barras, tombo, status, ativo)
             VALUES (:empresa, :livro, :barras, :tombo, 'DISPONIVEL', 1)"
        )->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId, ':barras' => $barras, ':tombo' => $tombo]);
        return (int) $this->pdo->lastInsertId();
    }

    private function validarTombo(string $tombo): void
    {
        if ($tombo === '' || mb_strlen($tombo) > 50) {
            throw new ValidacaoException('Tombo é obrigatório e deve ter até 50 caracteres.');
        }
    }

    private function normalizarBarras(mixed $valor): ?string
    {
        $barras = trim((string) ($valor ?? ''));
        if (mb_strlen($barras) > 50) {
            throw new ValidacaoException('Código de barras com até 50 caracteres.');
        }
        return $barras !== '' ? $barras : null;
    }

    /** "Manutenção", "manutencao" e "MANUTENCAO" viram a mesma coisa. */
    private static function normalizarStatus(string $s): string
    {
        return strtr(mb_strtolower(trim($s)), ['ç' => 'c', 'ã' => 'a', 'í' => 'i', 'á' => 'a', 'é' => 'e']);
    }

    /** @return array<string, mixed> */
    private function paramsLivro(array $d): array
    {
        return [
            ':editora' => $d['editora_id'],
            ':titulo' => $d['titulo'],
            ':isbn' => $d['isbn'],
            ':ano' => $d['ano'],
            ':nacionalidade' => $d['nacionalidade'],
            ':localizacao' => $d['localizacao'],
            ':sinopse' => $d['sinopse'],
        ];
    }

    private function traduzirDuplicado(Throwable $e, ?string $isbn): Throwable
    {
        if ($e instanceof PDOException && ($e->errorInfo[1] ?? null) === 1062) {
            $msg = $e->getMessage();
            if (str_contains($msg, 'uk_isbn_empresa')) {
                return new ConflitoException("Já existe um livro cadastrado com o ISBN \"{$isbn}\" nesta instituição.");
            }
            if (str_contains($msg, 'uk_tombo_empresa')) {
                $tombo = preg_match("/Duplicate entry '\\d+-(.+?)' for key/", $msg, $m) ? $m[1] : '';
                return new ConflitoException("O código de tombo \"{$tombo}\" já está em uso no acervo.");
            }
            if (str_contains($msg, 'uk_barras_empresa')) {
                return new ConflitoException('Este código de barras já está em uso no acervo.');
            }
        }
        return $e;
    }

    /**
     * Junta autores, categorias e exemplares de varios livros com poucas consultas (RNF07).
     * @param list<array<string, mixed>> $linhas
     * @return list<array<string, mixed>>
     */
    private function montar(Contexto $ctx, array $linhas, bool $gestor): array
    {
        if ($linhas === []) {
            return [];
        }
        $in = implode(',', array_map(fn ($l) => (int) $l['id'], $linhas)); // inteiros: seguro no IN

        $autores = $this->agrupar(
            "SELECT la.livro_id, a.id, a.nome FROM livro_autores la JOIN autores a ON a.id = la.autor_id
              WHERE la.empresa_id = :empresa AND la.livro_id IN ({$in}) ORDER BY la.ordem",
            $ctx
        );
        $categorias = $this->agrupar(
            "SELECT lc.livro_id, c.id, c.nome FROM livro_categorias lc JOIN categorias c ON c.id = lc.categoria_id
              WHERE lc.empresa_id = :empresa AND lc.livro_id IN ({$in}) ORDER BY lc.ordem",
            $ctx
        );
        $exemplares = $this->agrupar(
            "SELECT livro_id, id, tombo, codigo_barras, status, motivo, ativo FROM exemplares
              WHERE empresa_id = :empresa AND livro_id IN ({$in})" . ($gestor ? '' : ' AND ativo = 1') . ' ORDER BY tombo',
            $ctx
        );

        $saida = [];
        foreach ($linhas as $l) {
            $id = (int) $l['id'];
            $exs = array_map([self::class, 'formatarExemplar'], $exemplares[$id] ?? []);
            $ativos = array_filter($exs, fn ($e) => $e['ativo']);
            $saida[] = [
                'id' => $id,
                'titulo' => $l['titulo'],
                'autores' => array_column($autores[$id] ?? [], 'nome'),
                'autor_ids' => array_map('intval', array_column($autores[$id] ?? [], 'id')),
                'categorias' => array_column($categorias[$id] ?? [], 'nome'),
                'categoria_ids' => array_map('intval', array_column($categorias[$id] ?? [], 'id')),
                'editora' => $l['editora_nome'],
                'editora_id' => (int) $l['editora_id'],
                'isbn' => $l['isbn'],
                'ano' => $l['ano_publicacao'] !== null ? (string) $l['ano_publicacao'] : null,
                'nacionalidade' => $l['nacionalidade'],
                'localizacao' => $l['localizacao'],
                'sinopse' => $l['sinopse'],
                'capa_url' => $l['capa_arquivo'] !== null ? "/api/v1/livros/{$id}/capa" : null,
                'ativo' => (int) $l['ativo'] === 1,
                'exemplares_total' => count($ativos),
                'exemplares_disponiveis' => count(array_filter($ativos, fn ($e) => $e['status'] === 'Disponivel')),
                'exemplares' => array_values($exs),
            ];
        }
        return $saida;
    }

    /** @return array<int, list<array<string, mixed>>> */
    private function agrupar(string $sql, Contexto $ctx): array
    {
        $stmt = $this->pdo->prepare($sql);
        $stmt->execute([':empresa' => $ctx->empresaId]);
        $grupos = [];
        foreach ($stmt->fetchAll() as $linha) {
            $grupos[(int) $linha['livro_id']][] = $linha;
        }
        return $grupos;
    }

    /** @return array<string, mixed> */
    private static function formatarExemplar(array $e): array
    {
        return [
            'id' => (int) $e['id'],
            'livro_id' => (int) $e['livro_id'],
            'tombo' => $e['tombo'],
            'codigo_barras' => $e['codigo_barras'],
            'status' => self::STATUS[$e['status']] ?? $e['status'],
            'motivo' => $e['motivo'],
            'ativo' => (int) $e['ativo'] === 1,
        ];
    }
}
