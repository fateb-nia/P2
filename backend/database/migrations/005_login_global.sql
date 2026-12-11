-- 005: login passa a ser unico no sistema todo (decisao de 17/11/2026, opcao B).
-- O login usa apenas usuario e senha (RF02), sem codigo da empresa.
-- Continua cumprindo o RF04 item 4 (nao repete dentro da empresa), por ser mais restritivo.
-- Pre-requisito: nao pode haver o mesmo login em duas empresas. Conferir antes com:
--   SELECT login, COUNT(*) FROM usuarios WHERE login IS NOT NULL GROUP BY login HAVING COUNT(*) > 1;
USE biblioteca_nia;

ALTER TABLE usuarios
    DROP INDEX uk_login_empresa,
    ADD UNIQUE KEY uk_usuario_login (login);
