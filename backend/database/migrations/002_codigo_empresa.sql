-- 002: codigo unico da empresa, usado no login (RF02) para identificar o tenant.
-- O login do usuario e unico apenas dentro da empresa (RF04 item 4), por isso
-- o app envia {empresa, login, senha}.
-- Pre-requisito: tabela empresas vazia (se houver linhas, preencher codigo antes do UNIQUE).
USE biblioteca_nia;

ALTER TABLE empresas
    ADD COLUMN codigo VARCHAR(30) NOT NULL AFTER id,
    ADD UNIQUE KEY uk_empresa_codigo (codigo);
