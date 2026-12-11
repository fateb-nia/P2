<?php

declare(strict_types=1);

namespace App\Auth;

use App\Core\HttpException;
use Firebase\JWT\JWT;
use Firebase\JWT\Key;
use RuntimeException;
use Throwable;

/** Emite e valida o JWT (HS256). Segredo e validade vem do .env. */
final class TokenService
{
    private const ALGORITMO = 'HS256';

    private string $segredo;
    private int $validadeSegundos;

    public function __construct()
    {
        $segredo = (string) getenv('JWT_SECRET');
        if (strlen($segredo) < 32) {
            throw new RuntimeException('JWT_SECRET ausente ou com menos de 32 caracteres no .env');
        }
        $this->segredo = $segredo;
        $horas = (int) (getenv('JWT_VALIDADE_HORAS') ?: 24);
        $this->validadeSegundos = max(1, $horas) * 3600;
    }

    /** @return array{token: string, expira_em: string} */
    public function emitir(int $usuarioId, int $empresaId, int $versao, bool $plataforma = false): array
    {
        $agora = time();
        $expira = $agora + $this->validadeSegundos;
        $dados = [
            'sub' => $usuarioId,
            'emp' => $empresaId,
            'ver' => $versao,
            'iat' => $agora,
            'exp' => $expira,
        ];
        if ($plataforma) {
            $dados['plat'] = 1; // administrador da plataforma: sub e o id em administradores_plataforma
        }
        $token = JWT::encode($dados, $this->segredo, self::ALGORITMO);

        return ['token' => $token, 'expira_em' => gmdate('Y-m-d\TH:i:s\Z', $expira)];
    }

    /** @return array{sub: int, emp: int, ver: int, plat: bool} */
    public function validar(string $token): array
    {
        JWT::$leeway = 30;
        try {
            $dados = JWT::decode($token, new Key($this->segredo, self::ALGORITMO));
        } catch (Throwable) {
            throw new HttpException('Sessão inválida ou expirada.', 401);
        }
        if (!isset($dados->sub, $dados->emp, $dados->ver)) {
            throw new HttpException('Sessão inválida ou expirada.', 401);
        }
        return [
            'sub' => (int) $dados->sub,
            'emp' => (int) $dados->emp,
            'ver' => (int) $dados->ver,
            'plat' => !empty($dados->plat),
        ];
    }
}
