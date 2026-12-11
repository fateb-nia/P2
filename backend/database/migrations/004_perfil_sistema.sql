-- 004: marca o perfil Admin criado junto com a empresa (RF03 item 3) como perfil de sistema.
-- Perfil de sistema nao pode ser editado nem inativado: evita que a empresa fique sem administrador.
USE biblioteca_nia;

ALTER TABLE perfis
    ADD COLUMN sistema TINYINT(1) NOT NULL DEFAULT 0 AFTER permissoes;

UPDATE perfis SET sistema = 1 WHERE nome = 'Admin' AND JSON_CONTAINS(permissoes, '"*"');
