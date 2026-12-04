<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\ConflitoException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;
use Throwable;

/**
 * RF01 - Cadastrar Empresa.
 * Cria, numa unica transacao: a empresa (ativa), o perfil Admin (unico perfil inicial, RF03)
 * e o primeiro usuario admin com senha em hash (RN02, RNF02).
 */
final class EmpresaService
{
    private const SENHA_MIN = 8; // Suposicao: o documento nao define tamanho minimo de senha.

    public function __construct(private PDO $pdo)
    {
    }

    /**
     * @return array{empresa_id: int, codigo: string, perfil_id: int, usuario_id: int}
     */
    public function criar(
        string $nome,
        string $codigo,
        ?string $cnpj,
        string $adminNome,
        string $adminLogin,
        string $adminSenha
    ): array {
        $nome = trim($nome);
        $codigo = strtolower(trim($codigo));
        $cnpj = $cnpj !== null && trim($cnpj) !== '' ? trim($cnpj) : null;
        $adminNome = trim($adminNome);
        $adminLogin = trim($adminLogin);

        $erros = [];
        if ($nome === '') {
            $erros[] = 'nome da empresa e obrigatorio';
        }
        if (!preg_match('/^[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$/', $codigo)) {
            $erros[] = 'codigo deve ter 3 a 30 caracteres: letras minusculas, numeros e hifen (sem hifen nas pontas)';
        }
        if ($adminNome === '') {
            $erros[] = 'nome do admin e obrigatorio';
        }
        if ($adminLogin === '') {
            $erros[] = 'login do admin e obrigatorio';
        }
        if (mb_strlen($adminSenha) < self::SENHA_MIN) {
            $erros[] = 'senha do admin deve ter pelo menos ' . self::SENHA_MIN . ' caracteres';
        }
        if ($erros !== []) {
            throw new ValidacaoException(implode('; ', $erros));
        }

        $this->pdo->beginTransaction();
        try {
            $stmt = $this->pdo->prepare(
                'INSERT INTO empresas (codigo, nome, cnpj, ativo) VALUES (:codigo, :nome, :cnpj, 1)'
            );
            $stmt->execute([':codigo' => $codigo, ':nome' => $nome, ':cnpj' => $cnpj]);
            $empresaId = (int) $this->pdo->lastInsertId();

            $stmt = $this->pdo->prepare(
                'INSERT INTO perfis (empresa_id, nome, permissoes, sistema, ativo) VALUES (:empresa_id, :nome, :permissoes, 1, 1)'
            );
            $stmt->execute([
                ':empresa_id' => $empresaId,
                ':nome' => 'Admin',
                ':permissoes' => json_encode(['*']),
            ]);
            $perfilId = (int) $this->pdo->lastInsertId();

            $stmt = $this->pdo->prepare(
                'INSERT INTO usuarios (empresa_id, perfil_id, nome, login, senha_hash, acesso_sistema, ativo)
                 VALUES (:empresa_id, :perfil_id, :nome, :login, :senha_hash, 1, 1)'
            );
            $stmt->execute([
                ':empresa_id' => $empresaId,
                ':perfil_id' => $perfilId,
                ':nome' => $adminNome,
                ':login' => $adminLogin,
                ':senha_hash' => password_hash($adminSenha, PASSWORD_DEFAULT),
            ]);
            $usuarioId = (int) $this->pdo->lastInsertId();

            $this->pdo->commit();
        } catch (PDOException $e) {
            $this->pdo->rollBack();
            if (($e->errorInfo[1] ?? null) === 1062 && str_contains($e->getMessage(), 'uk_empresa_codigo')) {
                throw new ConflitoException("Ja existe empresa com o codigo '{$codigo}'.");
            }
            if (($e->errorInfo[1] ?? null) === 1062 && str_contains($e->getMessage(), 'uk_usuario_login')) {
                throw new ConflitoException("O login '{$adminLogin}' ja esta em uso. Escolha outro para o admin.");
            }
            throw $e;
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }

        return ['empresa_id' => $empresaId, 'codigo' => $codigo, 'perfil_id' => $perfilId, 'usuario_id' => $usuarioId];
    }
}
