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

## Permissões e perfis (RF03)

Perfil = grupo de permissões. Cada usuário tem **um** perfil. O app usa `permissoes` (do login ou de `/auth/me`) para mostrar ou esconder telas; a API valida de novo em toda ação.

Catálogo de permissões:

| Código | Libera |
|---|---|
| `*` | tudo (perfil Admin) |
| `perfis.gerenciar` | criar, editar e inativar perfis |
| `usuarios.gerenciar` | cadastrar, editar e inativar usuários |
| `acervo.gerenciar` | categorias, editoras, autores, livros, exemplares |
| `emprestimos.operar` | emprestar, devolver e renovar no balcão |
| `reservas.gerenciar` | cancelar reservas de qualquer usuário |
| `historico.empresa` | ver o histórico de toda a empresa |

Sem permissão própria (qualquer usuário logado): consultar catálogo, reservar, cancelar as próprias reservas, ver o próprio histórico.

Regras:
- Ninguém concede permissões que o próprio perfil não tem, nem altera um perfil "acima" do seu → **403**.
- O perfil Admin criado com a empresa (`"sistema": true`) não pode ser editado nem inativado → **409**.
- Perfil com usuários ativos não pode ser inativado (RN04) → **409**, com a quantidade na mensagem.
- Perfil de outra empresa responde **404**, como se não existisse.

Objeto perfil:
```json
{"id": 4, "nome": "Bibliotecário", "permissoes": ["acervo.gerenciar", "emprestimos.operar"], "sistema": false, "ativo": true, "usuarios_ativos": 1}
```

### GET /permissoes
Exige `perfis.gerenciar`. Lista para montar os checkboxes da tela de perfil.
```json
[{"codigo": "perfis.gerenciar", "descricao": "Criar, editar e inativar perfis"}, ...]
```

### GET /perfis
Exige `perfis.gerenciar` **ou** `usuarios.gerenciar`. Filtro opcional `?ativo=1` (só ativos — use ao escolher o perfil de um usuário novo) ou `?ativo=0`. **200**: lista de perfis, ordenada por nome.

### GET /perfis/{id}
Mesma permissão. **200** perfil · **404** `Perfil não encontrado.`

### POST /perfis
Exige `perfis.gerenciar`.
```json
{"nome": "Bibliotecário", "permissoes": ["acervo.gerenciar", "emprestimos.operar"]}
```
- `permissoes` pode ser lista vazia (ex.: perfil Leitor).

**201** perfil criado · **422** nome vazio/maior que 80, permissão desconhecida, `permissoes` não é lista · **409** `Já existe um perfil com o nome '...'.` · **403** permissão que você não tem.

### PUT /perfis/{id}
Exige `perfis.gerenciar`. Mesmo corpo do POST (substitui nome e permissões). **200** perfil · **404** · **409** · **422** · **403**.

### PATCH /perfis/{id}/status
Exige `perfis.gerenciar`. Inativa ou reativa (nunca exclui).
```json
{"ativo": false}
```
**200** perfil · **409** `Este perfil não pode ser inativado: N usuário(s) ativo(s) usam este perfil. ...` · **422** `ativo` não é true/false.

---

## Histórico do contrato

| Data | Mudança |
|---|---|
| 2026-11-17 | health, auth/login, auth/me, auth/logout |
| 2026-11-17 | permissoes, perfis (RF03) |
