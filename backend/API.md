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
{"login": "admin", "senha": "********"}
```
- O login é único no sistema todo, então não é preciso informar a empresa. Maiúsculas/minúsculas no login são ignoradas.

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
| 422 | `Informe usuário e senha.` | Campo vazio |
| 401 | `Usuário ou senha inválidos.` | Qualquer dado errado (não diz qual), ou usuário de balcão sem login |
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

## Usuários (RF04)

Todas as rotas exigem `usuarios.gerenciar`. Usuário de outra empresa responde **404**.

Objeto usuário:
```json
{
  "id": 4, "nome": "Carla", "matricula": "F001", "login": "carla",
  "acesso_sistema": true, "ativo": true,
  "perfil": {"id": 4, "nome": "Bibliotecário", "permissoes": ["acervo.gerenciar"]},
  "criado_em": "2026-11-17 19:43:12"
}
```
A senha nunca é devolvida.

Regras:
- `perfil_id` obrigatório; precisa ser um perfil **ativo** da mesma empresa (RN02, RN05).
- `acesso_sistema` (padrão `true`): com acesso, `login` e `senha` são obrigatórios. Sem acesso (usuário de balcão, RN22), não faz login: `login` e `senha` são ignorados e apagados (RF04 item 5).
- `login`: único **no sistema todo**; 3 a 80 caracteres (letras, números, `.`, `-`, `_`, `@` — e-mail serve).
- `senha`: mínimo 8 caracteres.
- `matricula`: opcional; única dentro da empresa quando informada (RF04 item 6, RN19).
- Ninguém atribui perfil com permissões que não tem, nem altera usuário com perfil "acima" do seu → **403**.
- Ninguém troca o próprio perfil, remove o próprio acesso ou se inativa → **409**.

### GET /usuarios
Filtros opcionais: `?ativo=1` / `?ativo=0`, `?busca=texto` (nome, matrícula ou login). **200**: lista ordenada por nome.

### GET /usuarios/{id}
**200** usuário · **404** `Usuário não encontrado.`

### POST /usuarios
```json
{"nome": "Carla", "perfil_id": 4, "matricula": "F001", "acesso_sistema": true, "login": "carla", "senha": "********"}
```
Usuário de balcão:
```json
{"nome": "João", "perfil_id": 5, "matricula": "A123", "acesso_sistema": false}
```
**201** usuário · **422** dados inválidos (todos os erros juntos na mensagem) · **409** `Este login já está em uso. Escolha outro.` ou `Já existe um usuário com esta matrícula nesta empresa.` · **403** perfil acima do seu.

### PUT /usuarios/{id}
Mesmo corpo do POST. **Substitui todos os campos**: envie o usuário completo (campo omitido = apagado, ex.: `matricula`).
- `senha` é opcional na edição: se vier, troca a senha e **encerra as sessões** abertas desse usuário.
- Ao dar acesso a quem não tinha, `senha` passa a ser obrigatória.
- Ao tirar o acesso, as sessões do usuário são encerradas.

**200** usuário · **404** · **409** · **422** · **403**.

### PATCH /usuarios/{id}/status
```json
{"ativo": false}
```
Inativa ou reativa (nunca exclui). Usuário inativo perde a sessão na hora e não faz login (RN01).
**200** usuário · **409** `Você não pode inativar o seu próprio usuário.` ou `O perfil deste usuário está inativo. Troque o perfil antes de reativá-lo.` · **422**.

---

## Histórico do contrato

| Data | Mudança |
|---|---|
| 2026-11-17 | health, auth/login, auth/me, auth/logout |
| 2026-11-17 | permissoes, perfis (RF03) |
| 2026-11-17 | **login sem empresa** (`{login, senha}`); usuarios (RF04) |
