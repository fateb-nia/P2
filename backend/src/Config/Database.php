<?php

declare(strict_types=1);

namespace App\Config;

use PDO;
use RuntimeException;

final class Database
{
    private static ?PDO $connection = null;

    public static function getConnection(): PDO
    {
        if (self::$connection !== null) {
            return self::$connection;
        }

        $host = self::env('DB_HOST');
        $port = self::env('DB_PORT', '3306');
        $name = self::env('DB_NAME');
        $user = self::env('DB_USER');
        $pass = self::env('DB_PASSWORD');

        $dsn = "mysql:host={$host};port={$port};dbname={$name};charset=utf8mb4";

        self::$connection = new PDO($dsn, $user, $pass, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
        // Mesmo fuso do PHP (bootstrap.php): NOW() e CURRENT_TIMESTAMP do banco batem com as datas
        // calculadas no codigo (prazo, multa, expiracao de reserva). O MySQL do container roda em UTC.
        self::$connection->exec("SET time_zone = '" . (new \DateTimeImmutable())->format('P') . "'");

        return self::$connection;
    }

    private static function env(string $key, ?string $default = null): string
    {
        $value = getenv($key);
        if ($value === false || $value === '') {
            if ($default === null) {
                throw new RuntimeException("Variavel de ambiente ausente: {$key}");
            }
            return $default;
        }
        return $value;
    }
}
