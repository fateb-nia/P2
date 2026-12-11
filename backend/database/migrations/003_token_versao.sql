-- 003: versao do token por usuario (JWT).
-- O token carrega a versao vigente; logout (ou troca de senha, futuramente) incrementa a versao
-- e invalida todos os tokens ja emitidos para o usuario, em todos os aparelhos.
USE biblioteca_nia;

ALTER TABLE usuarios
    ADD COLUMN token_versao INT UNSIGNED NOT NULL DEFAULT 0 AFTER senha_hash;
