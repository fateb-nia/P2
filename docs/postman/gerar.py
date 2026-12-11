"""Gera a colecao do Postman da API Biblioteca NIA (docs/postman/).
Cada pasta e um modulo; rodando em ordem (Collection Runner ou Newman), cria uma escola nova,
passa por todos os modulos e termina com o teste de isolamento entre empresas."""
import json, re, uuid

def t(status, extra=""):
    """Teste padrao: codigo HTTP esperado + campo sucesso coerente."""
    lst = status if isinstance(status, list) else [status]
    return (
        f"pm.test('HTTP {'/'.join(map(str, lst))}', () => pm.expect(pm.response.code).to.be.oneOf({json.dumps(lst)}));\n"
        "let j = {}; try { j = pm.response.json(); } catch (e) {}\n"
        + (f"pm.test('sucesso = {str(lst[0] < 400).lower()}', () => pm.expect(j.sucesso).to.eql({str(lst[0] < 400).lower()}));\n" if lst[0] not in (204,) else "")
        + extra
    )

def req(nome, metodo, url, corpo=None, testes="", pre="", auth="token", desc="", formdata=None):
    r = {
        "name": nome,
        "request": {
            "method": metodo,
            "header": [],
            "url": {"raw": "{{baseUrl}}" + url, "host": ["{{baseUrl}}"], "path": [p for p in url.split("?")[0].split("/") if p]},
            "description": desc,
        },
        "event": [],
    }
    if "?" in url:
        q = url.split("?", 1)[1]
        r["request"]["url"]["query"] = [{"key": kv.split("=")[0], "value": kv.split("=", 1)[1] if "=" in kv else ""} for kv in q.split("&")]
    if auth is None:
        r["request"]["auth"] = {"type": "noauth"}
    elif auth != "token":
        r["request"]["auth"] = {"type": "bearer", "bearer": [{"key": "token", "value": "{{" + auth + "}}", "type": "string"}]}
    if corpo is not None:
        r["request"]["header"].append({"key": "Content-Type", "value": "application/json"})
        raw = json.dumps(corpo, ensure_ascii=False, indent=2)
        raw = re.sub(r'"(\{\{\w+Id\}\})"', r'\1', raw)  # ids vao como numero: {"usuario_id": {{alunoId}}}
        r["request"]["body"] = {"mode": "raw", "raw": raw, "options": {"raw": {"language": "json"}}}
    if formdata is not None:
        r["request"]["body"] = {"mode": "formdata", "formdata": formdata}
    if pre:
        r["event"].append({"listen": "prerequest", "script": {"type": "text/javascript", "exec": pre.strip().split("\n")}})
    if testes:
        r["event"].append({"listen": "test", "script": {"type": "text/javascript", "exec": testes.strip().split("\n")}})
    return r

def salva(var, expr):
    return f"if (pm.response.code < 300) pm.collectionVariables.set('{var}', {expr});\n"

pasta = lambda nome, desc, itens: {"name": nome, "description": desc, "item": itens}

itens = [
pasta("00 Status", "Sem login.", [
    req("Raiz", "GET", "/", auth=None, testes="pm.test('HTTP 200', () => pm.response.to.have.status(200));"),
    req("Health (banco conectado)", "GET", "/api/v1/health", auth=None,
        testes="pm.test('HTTP 200', () => pm.response.to.have.status(200));\npm.test('banco conectado', () => pm.expect(pm.response.json().banco).to.eql('conectado'));"),
]),
pasta("01 Acesso (RF01, RF02)", "Autocadastro de uma escola nova a cada execucao ({{sufixo}}) e login do admin. O token fica em {{token}}.", [
    req("Autocadastro de empresa + admin", "POST", "/api/v1/empresas", auth=None,
        pre="pm.collectionVariables.set('sufixo', String(Date.now()).slice(-9));",
        corpo={"empresa": {"nome": "Escola Postman {{sufixo}}"}, "admin": {"nome": "Admin Postman", "email": "admin{{sufixo}}@postman.teste", "senha": "Senha123"}},
        testes=t(201) + salva("empresaId", "pm.response.json().empresa_id")),
    req("Login do admin (e-mail)", "POST", "/api/v1/login", auth=None,
        corpo={"identificador": "admin{{sufixo}}@postman.teste", "senha": "Senha123"},
        testes=t(200, "pm.test('perfil Admin com *', () => pm.expect(pm.response.json().usuario.permissoes).to.include('*'));\n") + salva("token", "pm.response.json().token")),
    req("Login com senha errada (401)", "POST", "/api/v1/login", auth=None,
        corpo={"identificador": "admin{{sufixo}}@postman.teste", "senha": "errada"}, testes=t(401)),
    req("Quem sou eu", "GET", "/api/v1/auth/me", testes=t(200)),
    req("Rota protegida sem token (401)", "GET", "/api/v1/livros", auth=None, testes=t(401)),
]),
pasta("02 Perfis (RF03)", "Exige perfis.gerenciar.", [
    req("Catalogo de permissoes", "GET", "/api/v1/permissoes", testes=t(200)),
    req("Listar perfis", "GET", "/api/v1/perfis?ativo=1", testes=t(200, "pm.test('4 perfis padrao', () => pm.expect(pm.response.json().dados.length).to.be.at.least(4));\n")),
    req("Criar perfil", "POST", "/api/v1/perfis", corpo={"nome": "Monitor {{sufixo}}", "permissoes": ["acervo.gerenciar"]},
        testes=t(201) + salva("perfilId", "pm.response.json().perfil.id")),
    req("Editar perfil", "PUT", "/api/v1/perfis/{{perfilId}}", corpo={"nome": "Monitor {{sufixo}}", "permissoes": ["acervo.gerenciar", "historico.empresa"]}, testes=t(200)),
    req("Inativar perfil", "PATCH", "/api/v1/perfis/{{perfilId}}/status", corpo={"ativo": False}, testes=t(200)),
    req("Permissao inexistente (400)", "POST", "/api/v1/perfis", corpo={"nome": "Hacker", "permissoes": ["plataforma.admin"]}, testes=t(400)),
]),
pasta("03 Usuarios (RF04)", "Aluno com acesso ao app e usuario de balcao (RN22).", [
    req("Criar aluno", "POST", "/api/v1/usuarios",
        corpo={"nome": "Aluno Postman", "email": "aluno{{sufixo}}@postman.teste", "ra": "RA{{sufixo}}", "perfil": "Usuario", "acesso_sistema": True, "senha": "Senha123"},
        testes=t(201) + salva("alunoId", "pm.response.json().usuario.id")),
    req("Criar usuario de balcao", "POST", "/api/v1/usuarios",
        corpo={"nome": "Leitor Balcao", "ra": "B{{sufixo}}", "perfil": "Usuario", "acesso_sistema": False},
        testes=t(201) + salva("balcaoId", "pm.response.json().usuario.id")),
    req("Listar usuarios", "GET", "/api/v1/usuarios?busca=Postman", testes=t(200)),
    req("Ver aluno", "GET", "/api/v1/usuarios/{{alunoId}}", testes=t(200)),
    req("Editar aluno", "PUT", "/api/v1/usuarios/{{alunoId}}",
        corpo={"nome": "Aluno Postman Silva", "email": "aluno{{sufixo}}@postman.teste", "ra": "RA{{sufixo}}", "perfil": "Usuario", "acesso_sistema": True},
        testes=t(200)),
    req("RA repetido (409)", "POST", "/api/v1/usuarios",
        corpo={"nome": "Outro", "ra": "RA{{sufixo}}", "perfil": "Usuario", "acesso_sistema": False}, testes=t(409)),
    req("Login do aluno pelo RA", "POST", "/api/v1/login", auth=None,
        corpo={"identificador": "RA{{sufixo}}", "senha": "Senha123"}, testes=t(200) + salva("tokenAluno", "pm.response.json().token")),
]),
pasta("04 Categorias, editoras e autores (RF05-RF07)", "Mesmas rotas para os tres tipos.", [
    req("Criar categoria", "POST", "/api/v1/categorias", corpo={"nome": "Tecnologia {{sufixo}}"}, testes=t(201) + salva("categoriaId", "pm.response.json().categoria.id")),
    req("Criar editora", "POST", "/api/v1/editoras", corpo={"nome": "Editora {{sufixo}}"}, testes=t(201) + salva("editoraId", "pm.response.json().editora.id")),
    req("Criar autor", "POST", "/api/v1/autores", corpo={"nome": "Autor {{sufixo}}", "nacionalidade": "Brasil"}, testes=t(201) + salva("autorId", "pm.response.json().autor.id")),
    req("Listar categorias ativas", "GET", "/api/v1/categorias?ativo=1", testes=t(200)),
    req("Editar autor", "PUT", "/api/v1/autores/{{autorId}}", corpo={"nome": "Autor {{sufixo}}", "nacionalidade": "Portugal"}, testes=t(200)),
    req("Nome repetido (409)", "POST", "/api/v1/categorias", corpo={"nome": "tecnologia {{sufixo}}"}, testes=t(409)),
]),
pasta("05 Livros e exemplares (RF08-RF11, RF17)", "Livro A com 2 exemplares (circulacao) e livro B com 1 exemplar (reservas).", [
    req("Criar livro A com 2 exemplares", "POST", "/api/v1/livros",
        corpo={"titulo": "Livro A {{sufixo}}", "autores": ["{{autorId}}"], "categorias": ["{{categoriaId}}"], "editora_id": "{{editoraId}}",
               "ano": "2024", "localizacao": "Corredor 1", "tombo_inicial": "A{{sufixo}}", "quantidade_exemplares": 2},
        testes=t(201, "const l = pm.response.json().livro;\npm.test('2 exemplares', () => pm.expect(l.exemplares.length).to.eql(2));\n")
               + salva("livroId", "pm.response.json().livro.id")
               + salva("exemplar1Id", "pm.response.json().livro.exemplares[0].id")
               + salva("exemplar2Id", "pm.response.json().livro.exemplares[1].id")
               + salva("tombo1", "pm.response.json().livro.exemplares[0].tombo")),
    req("Criar livro B com 1 exemplar", "POST", "/api/v1/livros",
        corpo={"titulo": "Livro B {{sufixo}}", "autores": ["{{autorId}}"], "categorias": ["{{categoriaId}}"], "editora_id": "{{editoraId}}",
               "tombo_inicial": "B{{sufixo}}", "quantidade_exemplares": 1},
        testes=t(201) + salva("livroBId", "pm.response.json().livro.id") + salva("exemplarBId", "pm.response.json().livro.exemplares[0].id")),
    req("Consultar catalogo (RF11)", "GET", "/api/v1/livros?busca=Livro A", testes=t(200)),
    req("Catalogo paginado", "GET", "/api/v1/livros?pagina=1&por_pagina=1",
        testes=t(200, "const j2 = pm.response.json();\npm.test('1 por pagina', () => pm.expect(j2.dados.length).to.eql(1));\npm.test('total 2 livros', () => pm.expect(j2.paginacao.total).to.eql(2));\n")),
    req("Pagina invalida (400)", "GET", "/api/v1/livros?pagina=0", testes=t(400)),
    req("Ver livro A", "GET", "/api/v1/livros/{{livroId}}", testes=t(200)),
    req("Editar livro A", "PUT", "/api/v1/livros/{{livroId}}",
        corpo={"titulo": "Livro A {{sufixo}} (2a ed.)", "autores": ["{{autorId}}"], "categorias": ["{{categoriaId}}"], "editora_id": "{{editoraId}}", "ano": "2025"},
        testes=t(200)),
    req("Adicionar exemplar ao livro A", "POST", "/api/v1/livros/{{livroId}}/exemplares", corpo={"tombo": "A{{sufixo}}-3"},
        testes=t(201) + salva("exemplar3Id", "pm.response.json().exemplar.id")),
    req("Exemplar em manutencao (RF17)", "PATCH", "/api/v1/exemplares/{{exemplar3Id}}/status", corpo={"status": "Manutencao"}, testes=t(200)),
    req("Perdido sem motivo (400)", "PATCH", "/api/v1/exemplares/{{exemplar3Id}}/status", corpo={"status": "Perdido"}, testes=t(400)),
    req("Inativar exemplar", "PATCH", "/api/v1/exemplares/{{exemplar3Id}}/ativo", corpo={"ativo": False}, testes=t(200)),
]),
pasta("06 Emprestimos (RF12, RF13, RF18)", "Balcao empresta ao aluno, renova; o aluno solicita a devolucao e o balcao confirma.", [
    req("Emprestar exemplar 1 ao aluno", "POST", "/api/v1/emprestimos", corpo={"exemplar_id": "{{exemplar1Id}}", "usuario_id": "{{alunoId}}"},
        testes=t(201, "pm.test('status Aberto', () => pm.expect(pm.response.json().emprestimo.status).to.eql('Aberto'));\n") + salva("emprestimoId", "pm.response.json().emprestimo.id")),
    req("Mesmo exemplar de novo (409)", "POST", "/api/v1/emprestimos", corpo={"exemplar_id": "{{exemplar1Id}}", "usuario_id": "{{balcaoId}}"}, testes=t(409)),
    req("Listar emprestimos abertos", "GET", "/api/v1/emprestimos?situacao=abertos", testes=t(200)),
    req("Renovar", "POST", "/api/v1/emprestimos/{{emprestimoId}}/renovar",
        testes=t(200, "pm.test('1 renovacao restante', () => pm.expect(pm.response.json().emprestimo.renovacoes_restantes).to.eql(1));\n")),
    req("Aluno ve so os proprios", "GET", "/api/v1/emprestimos", auth="tokenAluno",
        testes=t(200, "pm.test('so do aluno', () => pm.response.json().dados.forEach(e => pm.expect(e.usuario.id).to.eql(Number(pm.collectionVariables.get('alunoId'))))) ;\n")),
    req("Aluno solicita devolucao", "POST", "/api/v1/emprestimos/{{emprestimoId}}/solicitar-devolucao", auth="tokenAluno",
        testes=t(200, "pm.test('Aguardando Confirmacao', () => pm.expect(pm.response.json().emprestimo.status).to.eql('Aguardando Confirmação'));\n")),
    req("Balcao confirma devolucao", "POST", "/api/v1/emprestimos/{{emprestimoId}}/confirmar-devolucao", corpo={"situacao": "Devolvido"},
        testes=t(200, "pm.test('Devolvido', () => pm.expect(pm.response.json().emprestimo.status).to.eql('Devolvido'));\n")),
]),
pasta("07 Pedidos pelo app", "O aluno pede, o balcao recusa um e aprova outro (vira emprestimo).", [
    req("Aluno pede livro A", "POST", "/api/v1/pedidos", auth="tokenAluno", corpo={"livro_id": "{{livroId}}", "observacao": "Para o TCC"},
        testes=t(201) + salva("pedidoId", "pm.response.json().pedido.id")),
    req("Pedido repetido (409)", "POST", "/api/v1/pedidos", auth="tokenAluno", corpo={"livro_id": "{{livroId}}"}, testes=t(409)),
    req("Balcao recusa", "POST", "/api/v1/pedidos/{{pedidoId}}/recusar", corpo={"motivo": "Teste de recusa"}, testes=t(200)),
    req("Aluno pede de novo", "POST", "/api/v1/pedidos", auth="tokenAluno", corpo={"livro_id": "{{livroId}}"},
        testes=t(201) + salva("pedido2Id", "pm.response.json().pedido.id")),
    req("Aluno nao aprova (403)", "POST", "/api/v1/pedidos/{{pedido2Id}}/aprovar", auth="tokenAluno", corpo={}, testes=t(403)),
    req("Balcao aprova (vira emprestimo)", "POST", "/api/v1/pedidos/{{pedido2Id}}/aprovar", corpo={},
        testes=t(200, "pm.test('Aprovado', () => pm.expect(pm.response.json().pedido.status).to.eql('Aprovado'));\n") + salva("emprestimo2Id", "pm.response.json().emprestimo.id")),
    req("Listar pedidos", "GET", "/api/v1/pedidos", testes=t(200)),
]),
pasta("08 Reservas (RF14-RF16)", "Livro B emprestado ao balcao; o aluno reserva; a devolucao separa o exemplar para ele; ele cancela e o exemplar volta.", [
    req("Emprestar livro B ao usuario de balcao", "POST", "/api/v1/emprestimos", corpo={"exemplar_id": "{{exemplarBId}}", "usuario_id": "{{balcaoId}}"},
        testes=t(201) + salva("emprestimoBId", "pm.response.json().emprestimo.id")),
    req("Reservar com exemplar disponivel (409)", "POST", "/api/v1/reservas", auth="tokenAluno", corpo={"livro_id": "{{livroId}}"}, testes=t(409)),
    req("Aluno reserva livro B", "POST", "/api/v1/reservas", auth="tokenAluno", corpo={"livro_id": "{{livroBId}}"},
        testes=t(201, "pm.test('1o da fila', () => pm.expect(pm.response.json().reserva.posicao_fila).to.eql(1));\n") + salva("reservaId", "pm.response.json().reserva.id")),
    req("Devolver livro B (separa para o aluno)", "POST", "/api/v1/emprestimos/{{emprestimoBId}}/confirmar-devolucao", corpo={"situacao": "Devolvido"}, testes=t(200)),
    req("Reserva disponivel para retirada", "GET", "/api/v1/reservas/{{reservaId}}", auth="tokenAluno",
        testes=t(200, "pm.test('Disponivel para Retirada', () => pm.expect(pm.response.json().reserva.status).to.eql('Disponível para Retirada'));\n")),
    req("Aluno cancela a reserva", "POST", "/api/v1/reservas/{{reservaId}}/cancelar", auth="tokenAluno",
        testes=t(200, "pm.test('Cancelada', () => pm.expect(pm.response.json().reserva.status).to.eql('Cancelada'));\n")),
    req("Historico do aluno (RF16)", "GET", "/api/v1/emprestimos", auth="tokenAluno", testes=t(200)),
]),
pasta("09 Auditoria", "So quem tem auditoria.ver (Admin).", [
    req("Auditoria de emprestimos", "GET", "/api/v1/auditoria?acao=emprestimo",
        testes=t(200, "pm.test('registrou emprestimos', () => pm.expect(pm.response.json().total).to.be.above(0));\n")),
    req("Aluno sem permissao (403)", "GET", "/api/v1/auditoria", auth="tokenAluno", testes=t(403)),
]),
pasta("10 Isolamento entre empresas (RNF01)", "Cria a escola B e prova que ela nao le nem altera nada da escola A.", [
    req("Autocadastro da escola B", "POST", "/api/v1/empresas", auth=None,
        corpo={"empresa": {"nome": "Escola B {{sufixo}}"}, "admin": {"nome": "Admin B", "email": "adminb{{sufixo}}@postman.teste", "senha": "Senha123"}}, testes=t(201)),
    req("Login do admin B", "POST", "/api/v1/login", auth=None, corpo={"identificador": "adminb{{sufixo}}@postman.teste", "senha": "Senha123"},
        testes=t(200) + salva("tokenB", "pm.response.json().token")),
    req("B tenta ler livro de A (404)", "GET", "/api/v1/livros/{{livroId}}", auth="tokenB", testes=t(404)),
    req("B tenta ler usuario de A (404)", "GET", "/api/v1/usuarios/{{alunoId}}", auth="tokenB", testes=t(404)),
    req("B tenta emprestar exemplar de A (404)", "POST", "/api/v1/emprestimos", auth="tokenB", corpo={"exemplar_id": "{{exemplar2Id}}", "usuario_id": "{{alunoId}}"}, testes=t(404)),
    req("B tenta cancelar reserva de A (404)", "POST", "/api/v1/reservas/{{reservaId}}/cancelar", auth="tokenB", testes=t(404)),
    req("Lista de B nao tem livros de A", "GET", "/api/v1/livros", auth="tokenB",
        testes=t(200, "pm.test('lista vazia', () => pm.expect(pm.response.json().dados.length).to.eql(0));\n")),
]),
pasta("11 Painel da plataforma", "Precisa das variaveis emailPlataforma e senhaPlataforma (dono criado pelo terminal). Sem elas, a pasta e pulada.", [
    req("Login do dono da plataforma", "POST", "/api/v1/login", auth=None,
        pre="if (!pm.variables.get('senhaPlataforma')) { pm.execution.skipRequest(); }",
        corpo={"identificador": "{{emailPlataforma}}", "senha": "{{senhaPlataforma}}"},
        testes=t(200, "pm.test('plataforma = true', () => pm.expect(pm.response.json().usuario.plataforma).to.eql(true));\n") + salva("tokenPlataforma", "pm.response.json().token")),
    req("Listar empresas", "GET", "/api/v1/plataforma/empresas?busca={{sufixo}}", auth="tokenPlataforma",
        pre="if (!pm.variables.get('tokenPlataforma')) { pm.execution.skipRequest(); }", testes=t(200)),
    req("Inativar a escola A desta execucao", "PATCH", "/api/v1/plataforma/empresas/{{empresaId}}/status", auth="tokenPlataforma",
        pre="if (!pm.variables.get('tokenPlataforma')) { pm.execution.skipRequest(); }",
        desc="Inativa a escola A criada nesta execucao e reativa no passo seguinte.", corpo={"ativo": False}, testes=t(200)),
    req("Admin da escola inativa perde o acesso (401)", "GET", "/api/v1/auth/me",
        pre="if (!pm.variables.get('tokenPlataforma')) { pm.execution.skipRequest(); }", testes=t([401, 403])),
    req("Reativar a escola", "PATCH", "/api/v1/plataforma/empresas/{{empresaId}}/status", auth="tokenPlataforma",
        pre="if (!pm.variables.get('tokenPlataforma')) { pm.execution.skipRequest(); }", corpo={"ativo": True}, testes=t(200)),
    req("Admin de escola no painel (403)", "GET", "/api/v1/plataforma/empresas", testes=t([403, 401])),
]),
pasta("12 Extras (manual)", "Fora do roteiro automatico. Capa: escolha o arquivo em Body > form-data > capa.", [
    req("Enviar capa (escolha o arquivo)", "POST", "/api/v1/livros/{{livroId}}/capa",
        desc="Escolha o arquivo em Body > form-data > capa (JPG, PNG ou WEBP ate 2 MB) e envie.",
        formdata=[{"key": "capa", "type": "file", "src": []}]),
    req("Baixar capa", "GET", "/api/v1/livros/{{livroId}}/capa"),
    req("Remover capa", "DELETE", "/api/v1/livros/{{livroId}}/capa"),
    req("Logout", "POST", "/api/v1/auth/logout", testes="pm.test('HTTP 204', () => pm.response.to.have.status(204));"),
]),
]

variaveis = ["baseUrl", "sufixo", "empresaId", "token", "tokenAluno", "tokenB", "tokenPlataforma", "emailPlataforma", "senhaPlataforma",
             "perfilId", "alunoId", "balcaoId", "categoriaId", "editoraId", "autorId", "livroId", "livroBId",
             "exemplar1Id", "exemplar2Id", "exemplar3Id", "exemplarBId", "tombo1", "emprestimoId", "emprestimo2Id",
             "emprestimoBId", "pedidoId", "pedido2Id", "reservaId"]
colecao = {
    "info": {
        "_postman_id": str(uuid.uuid5(uuid.NAMESPACE_URL, "biblioteca-nia-api")),
        "name": "Biblioteca NIA - API v1",
        "description": "Todas as rotas da API (backend/API.md). Rodando as pastas 00 a 11 em ordem (Collection Runner ou Newman), "
                       "o roteiro cria uma escola nova, passa por todos os modulos e prova o isolamento entre empresas. "
                       "baseUrl padrao: http://localhost:8080. Para a pasta 11, preencha emailPlataforma e senhaPlataforma nas variaveis da colecao (nao salve a senha no Git).",
        "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json",
    },
    "auth": {"type": "bearer", "bearer": [{"key": "token", "value": "{{token}}", "type": "string"}]},
    "variable": [{"key": v, "value": "http://localhost:8080" if v == "baseUrl" else ""} for v in variaveis],
    "item": itens,
}
import os
destino = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Biblioteca-NIA.postman_collection.json")
json.dump(colecao, open(destino, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
n = sum(len(p["item"]) for p in itens)
print("requisicoes:", n)
