<?php

declare(strict_types=1);

namespace App\Core;

/** Normalizacao de e-mail, CPF e CNPJ. */
final class Documentos
{
    public static function somenteDigitos(?string $valor): string
    {
        return preg_replace('/\D/', '', (string) $valor) ?? '';
    }

    public static function email(?string $valor): string
    {
        return strtolower(trim((string) $valor));
    }

    public static function emailValido(string $email): bool
    {
        return mb_strlen($email) <= 150 && filter_var($email, FILTER_VALIDATE_EMAIL) !== false;
    }

    /** Suposicao: valida so a quantidade de digitos (11), sem digito verificador. */
    public static function cpfValido(string $cpf): bool
    {
        return (bool) preg_match('/^\d{11}$/', $cpf);
    }

    /** Suposicao: valida so a quantidade de digitos (14), sem digito verificador. */
    public static function cnpjValido(string $cnpj): bool
    {
        return (bool) preg_match('/^\d{14}$/', $cnpj);
    }
}
