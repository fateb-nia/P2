-- 006: adapta o banco ao contrato combinado com o app (04/12/2026).
-- - Autocadastro de empresa: codigo deixa de ser obrigatorio; CNPJ (so digitos) unico quando informado.
-- - Usuario: matricula vira "ra"; entram email (unico no sistema todo) e cpf; sai a coluna login.
--   Login passa a ser por e-mail, RA ou CPF.
-- - Perfis padrao Gestor, Operador e Usuario para empresas ja existentes (Admin ja existe).
-- ATENCAO: usuario que tinha login sem "@" fica sem e-mail e nao entra ate receber um
-- (UPDATE usuarios SET email = '...' WHERE id = ...).
USE biblioteca_nia;

ALTER TABLE empresas MODIFY codigo VARCHAR(30) NULL;

UPDATE empresas SET cnpj = NULLIF(REGEXP_REPLACE(cnpj, '[^0-9]', ''), '');
ALTER TABLE empresas
    MODIFY cnpj VARCHAR(14) NULL,
    ADD UNIQUE KEY uk_empresa_cnpj (cnpj);

ALTER TABLE usuarios RENAME COLUMN matricula TO ra;
ALTER TABLE usuarios RENAME INDEX uk_matricula_empresa TO uk_ra_empresa;

ALTER TABLE usuarios
    ADD COLUMN email VARCHAR(150) NULL AFTER nome,
    ADD COLUMN cpf CHAR(11) NULL AFTER ra,
    ADD UNIQUE KEY uk_usuario_email (email),
    ADD INDEX idx_usuario_cpf (cpf);

UPDATE usuarios SET email = LOWER(login) WHERE login LIKE '%@%';

ALTER TABLE usuarios
    DROP INDEX uk_usuario_login,
    DROP COLUMN login;

INSERT INTO perfis (empresa_id, nome, permissoes, sistema, ativo)
SELECT e.id, p.nome, p.permissoes, 0, 1
  FROM empresas e
 CROSS JOIN (
        SELECT 'Gestor' AS nome,
               '["acervo.gerenciar","emprestimos.operar","historico.empresa","perfis.gerenciar","reservas.gerenciar","usuarios.gerenciar"]' AS permissoes
        UNION ALL
        SELECT 'Operador',
               '["acervo.gerenciar","emprestimos.operar","historico.empresa","reservas.gerenciar","usuarios.gerenciar"]'
        UNION ALL
        SELECT 'Usuario', '[]'
       ) p
 WHERE NOT EXISTS (SELECT 1 FROM perfis x WHERE x.empresa_id = e.id AND x.nome = p.nome);
