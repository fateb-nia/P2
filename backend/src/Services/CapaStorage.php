<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\HttpException;
use App\Core\ValidacaoException;
use finfo;
use RuntimeException;

/**
 * Capas dos livros guardadas em pasta do servidor, fora da pasta publica.
 * Padrao: backend/storage/capas/<empresa_id>/livro-<id>-<aleatorio>.<ext> (CAPAS_DIR no .env muda a pasta).
 * O arquivo so e entregue pela API, com login e da mesma empresa (RNF01).
 */
final class CapaStorage
{
    public const TAMANHO_MAX = 2 * 1024 * 1024; // Suposicao: 2 MB por capa.
    private const DIMENSAO_MAX = 5000;
    private const TIPOS = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];
    private const CONTENT_TYPE = ['jpg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp'];

    private string $raiz;

    public function __construct()
    {
        $this->raiz = rtrim((string) (getenv('CAPAS_DIR') ?: dirname(__DIR__, 2) . '/storage/capas'), '/');
    }

    /**
     * Valida o arquivo enviado no campo "capa" (multipart/form-data) e grava na pasta da empresa.
     * @param array<string, mixed>|null $arquivo item de $_FILES
     * @return string caminho relativo guardado no banco
     */
    public function salvar(int $empresaId, int $livroId, ?array $arquivo): string
    {
        if ($arquivo === null || !isset($arquivo['error']) || is_array($arquivo['error'])) {
            throw new ValidacaoException('Envie a imagem no campo "capa" (multipart/form-data).');
        }
        switch ($arquivo['error']) {
            case UPLOAD_ERR_OK:
                break;
            case UPLOAD_ERR_INI_SIZE:
            case UPLOAD_ERR_FORM_SIZE:
                throw new ValidacaoException('A imagem deve ter no máximo 2 MB.');
            case UPLOAD_ERR_NO_FILE:
                throw new ValidacaoException('Envie a imagem no campo "capa" (multipart/form-data).');
            default:
                throw new RuntimeException('Falha no upload da capa, código ' . $arquivo['error']);
        }
        if ((int) $arquivo['size'] <= 0 || (int) $arquivo['size'] > self::TAMANHO_MAX) {
            throw new ValidacaoException('A imagem deve ter no máximo 2 MB.');
        }
        if (!is_uploaded_file((string) $arquivo['tmp_name'])) {
            throw new ValidacaoException('Arquivo de capa inválido.');
        }

        // O tipo vem do conteudo do arquivo, nunca do nome ou do que o app declarou.
        $mime = (new finfo(FILEINFO_MIME_TYPE))->file((string) $arquivo['tmp_name']);
        $info = @getimagesize((string) $arquivo['tmp_name']);
        if (!isset(self::TIPOS[$mime]) || $info === false) {
            throw new ValidacaoException('A capa deve ser uma imagem JPG, PNG ou WEBP.');
        }
        if ($info[0] > self::DIMENSAO_MAX || $info[1] > self::DIMENSAO_MAX) {
            throw new ValidacaoException('A imagem deve ter no máximo ' . self::DIMENSAO_MAX . ' pixels de largura e de altura.');
        }

        $pasta = $this->raiz . '/' . $empresaId;
        if (!is_dir($pasta) && !mkdir($pasta, 0775, true) && !is_dir($pasta)) {
            throw new RuntimeException('Não foi possível criar a pasta de capas: ' . $pasta);
        }
        $relativo = $empresaId . '/livro-' . $livroId . '-' . bin2hex(random_bytes(6)) . '.' . self::TIPOS[$mime];
        if (!move_uploaded_file((string) $arquivo['tmp_name'], $this->raiz . '/' . $relativo)) {
            throw new RuntimeException('Não foi possível gravar a capa em ' . $pasta);
        }
        return $relativo;
    }

    public function remover(?string $relativo): void
    {
        if ($relativo === null) {
            return;
        }
        $caminho = $this->caminho($relativo);
        if (is_file($caminho)) {
            @unlink($caminho);
        }
    }

    /** Envia a imagem como resposta e encerra. */
    public function enviar(string $relativo): never
    {
        $caminho = $this->caminho($relativo);
        if (!is_file($caminho)) {
            throw new HttpException('Capa não encontrada.', 404);
        }
        $ext = pathinfo($caminho, PATHINFO_EXTENSION);
        http_response_code(200);
        header('Content-Type: ' . (self::CONTENT_TYPE[$ext] ?? 'application/octet-stream'));
        header('Content-Length: ' . filesize($caminho));
        header('Cache-Control: private, max-age=86400');
        header('X-Content-Type-Options: nosniff');
        readfile($caminho);
        exit;
    }

    /** O caminho relativo e sempre gerado por salvar(); a checagem impede sair da pasta de capas. */
    private function caminho(string $relativo): string
    {
        if (!preg_match('#^\d+/livro-\d+-[0-9a-f]{12}\.(jpg|png|webp)$#', $relativo)) {
            throw new HttpException('Capa não encontrada.', 404);
        }
        return $this->raiz . '/' . $relativo;
    }
}
