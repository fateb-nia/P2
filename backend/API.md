# Contrato da API — v1

Base: `http://localhost:8080/api/v1` (no emulador Android: `http://10.0.2.2:8080/api/v1`)

## Convenções

- Corpo das requisições e respostas em JSON UTF-8 (`Content-Type: application/json`).
- Erro sempre no formato `{"erro": "mensagem"}`. A mensagem pode ser mostrada ao usuário.
- Rotas protegidas exigem o cabeçalho `Authorization: Bearer <token>`.
- Qualquer `401` em rota protegida = sessão inválida/expirada → o app deve voltar para a tela de login.

| Status | Significado |
|---|---|
| 200 | OK |
| 201 | Criado |
| 204 | OK, sem conteúdo |
| 400 | JSON malformado |
| 401 | Não autenticado / credenciais inválidas / sessão expirada |
| 403 | Autenticado, mas bloqueado (inativo, sem acesso, sem permissão) |
| 404 | Rota ou registro não encontrado |
| 405 | Método não permitido na rota |
| 409 | Conflito (duplicado, estado não permite a ação) |
| 422 | Dados inválidos |
| 500 | Erro interno (detalhes só no log do servidor) |

---

## GET /health

Verifica se a API e o banco estão no ar. Pública.

**200**
```json
{"status": "ok", "banco": "conectado", "versao": "v1"}
```

---

## POST /auth/login  (RF02)

Pública.

**Requisição**
```json
{"empresa": "fateb", "login": "admin", "senha": "********"}
```
- `empresa`: código da empresa (o app pode guardar após o primeiro login). Maiúsculas/minúsculas são ignoradas.

**200**
```json
{
  "token": "eyJ0eXAiOiJKV1Qi...",
  "expira_em": "2026-11-18T14:26:31Z",
  "usuario": {"id": 1, "nome": "Rafael Alencar", "perfil": "Admin", "permissoes": ["*"]},
  "empresa": {"codigo": "fateb", "nome": "FATEB"}
}
```
- `expira_em` em UTC (ISO 8601). Validade padrão: 24 horas.
- `permissoes`: lista de permissões do perfil; `"*"` = todas. Use para mostrar/esconder telas e botões (a API valida de novo em cada ação).

**Erros**
| Status | Mensagem | Quando |
|---|---|---|
| 422 | `Informe empresa, usuário e senha.` | Campo vazio |
| 401 | `Empresa, usuário ou senha inválidos.` | Qualquer dado errado (não diz qual) |
| 403 | `Empresa inativa. Procure o administrador do sistema.` | Senha certa, empresa inativa |
| 403 | `Usuário inativo. Procure o administrador da biblioteca.` | Senha certa, usuário inativo |
| 403 | `Usuário sem acesso ao sistema. Procure o administrador da biblioteca.` | Senha certa, usuário só de balcão (RN22) |

---

## GET /auth/me

Protegida. Devolve o usuário do token — use ao abrir o app para validar a sessão salva.

**200**
```json
{"id": 1, "nome": "Rafael Alencar", "perfil": "Admin", "permissoes": ["*"]}
```

**401** `Autenticação necessária.` (sem token) ou `Sessão inválida ou expirada.`

A sessão também cai na hora se o usuário ou a empresa forem inativados (RN01), ou após logout.

---

## POST /auth/logout

Protegida. Sem corpo.

**204** sem conteúdo. Invalida os tokens do usuário em **todos** os aparelhos.

---

## Histórico do contrato

| Data | Mudança |
|---|---|
| 2026-11-17 | health, auth/login, auth/me, auth/logout |
