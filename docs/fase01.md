## Sumário executivo (1 linha)

Construir no n8n um agente orquestrador que recebe prompts via Webhook (Chatbot UI / TRAE MCP), classifica intenção, roteia para o modelo adequado (Groq), persiste memória curta local por usuário, registra eventos e oferece checkpoints humanos para ações sensíveis (deploy). Tudo pensado para **3 usuários**, com custo mínimo.

---

## Requisitos (funcionais e não-funcionais)

### Funcionais

1. Receber requisições (prompt + metadados) via **Webhook** (integração Chatbot UI / TRAE MCP).
2. Normalizar/limpar prompt e extrair metadados (opcionalmente).
3. Classificar intenção com **groq/compound-mini** em uma das categorias: `estrategico`, `complexo`, `simples`.
4. Perguntar ao usuário (ou sugerir) qual nível de processamento (simples/moderado/robusto) e permitir confirmação manual opcional.
5. Roteamento automático para:
    - `groq/compound-mini` (respostas rápidas / default)
    - `llama-3.1-8b-instant` (dúvidas técnicas / explanations)
    - `llama-3.3-70b-versatile` (planejamento, geração de projeto, código)
6. Postprocessar respostas (sanitizar, extrair blocos de código, gerar artefatos).
7. Executar QA leve automaticamente; oferecer opção para QA aprofundado (aciona runner/CI).
8. Persistir **memória curta** por usuário localmente (Redis ou n8n memory) e permitir persistência longa fora do ambiente central (cada TRAE/Chatbot UI deve manter seu histórico longo conforme combinado).
9. Registrar logs e token accounting.
10. Checkpoint humano antes de deploys/ações sensíveis.
11. Fallback automático em cascata se modelo principal falhar.

### Não-funcionais

- Segurança: chave API armazenada em n8n Credentials; não expor secrets em logs.
- Privacidade: dados sensíveis removidos antes de enviar a terceiros; opção de “forget / apagar contexto” por usuário.
- Escalabilidade: pensar em limites (Requests/day e tokens/day); alertas de consumo para evitar uso indevido.
- Observabilidade: executar logging por execução (model, tokens, userId, projectId).

---

## Diagrama lógico (fluxo principal)

```
[Webhook (Chatbot UI / TRAE MCP)]
         ↓
[Auth & Rate-Limit Node]  ← (simple counters, warning msg)
         ↓
[Prompt Normalizer / Preprocessor]  ← (opcional code node)
         ↓
[Classifier - HTTP Request (groq/compound-mini)]
         ↓
[IF: classificação contém 'estrategico'?] ──> [HTTP Request → llama-3.3-70b-versatile]
         ↓false
[IF: classificação contém 'complexo'?]   ──> [HTTP Request → llama-3.1-8b-instant]
         ↓false
                                              └─> [HTTP Request → groq/compound-mini]
(Depois de qualquer HTTP Request)
         ↓
[Postprocessor / Sanitizer (Code Node)]
         ↓
[Optional: QA Runner (light) → if requested deep QA → trigger CI / container runner]
         ↓
[Memory Write (Redis local)  + Option: upsert to user long-term storage]
         ↓
[Responder → returns JSON to caller]
         ↓
[Logging / Token Accounting]
```

---

## Lista de nodes em n8n + configuração essencial (ordem e propósito)

> Observação: nomes sugeridos correspondem ao que você vai criar no canvas.

### 1) Webhook — `Webhook (devmaster)`

- **Method:** POST
    
- **Path:** `devmaster`
    
- **Respond:** `Using Respond to Webhook Node`
    
- **Validação:** exige `Content-Type: application/json`; campo mínimo: `prompt` (string).
    
- **Inputs esperados:**
    
    ```json
    {
      "userId": "user_abc",        // opcional: id do usuário
      "projectId": "petshop001",   // opcional: id do projeto/session
      "prompt": "Crie um plano de projeto para ...",
      "options": { "confirmModel": true } // opcional: preferência do usuário
    }
    ```
    

---

### 2) Auth & Rate-Limit — `RateLimiter`

- **Tipo:** Function node (simples) ou use Redis for counters.
    
- **Lógica:** manter contadores `user:{userId}:requests/day` e `user:{userId}:tokens/day`.
    
- **Ação:** se > 90% do limite diário: enviar resposta de aviso; se >= limite: rejeitar com mensagem amigável.
    
- **Mensagem de aviso sugerida:**
    
    > “Atenção: você está próximo do limite de uso diário do agente. Deseja confirmar continuar? (confirme com 'sim' para prosseguir)”
    

---

### 3) Prompt Normalizer / Preprocessor — `PromptNormalizer` (Code node)

- **Papel:** limpar espaços, normalizar encoding, extrair flags (p.ex. `wantsCode`, `wantsPlan`), extrair linguagem (JS/Python), detectar pedidos de QA.
    
- **Por que separar?**
    
    - Evita gasto de tokens para a LLM com tarefas triviais (limpeza/parse).
        
    - Permite regras determinísticas (regex) robustas antes do classificador.
        
- **Snippet recomendado (JS, Run once for each item):**
    

```javascript
const raw = ($json["prompt"] || "").trim();
const wantsCode = /crie|gerar|implementa|scaffold|código|codigo|repository/i.test(raw);
const wantsPlan = /planeja|planejamento|arquitetura|stack|requisitos|roadmap/i.test(raw);
const wantsQA = /testes|qa|vulnerab|bug|seguran/i.test(raw);
return { json: { prompt: raw, wantsCode, wantsPlan, wantsQA, userId: $json.userId || 'anon', projectId: $json.projectId || null } };
```

---

### 4) Classifier — `Classifier (groq/compound-mini)` (HTTP Request node)

- **Method:** POST
    
- **URL:** `https://api.groq.com/openai/v1/chat/completions`
    
- **Headers:** Authorization (via n8n credential Groq), `Content-Type: application/json`
    
- **Body (JSON / Using JSON):**
    

```json
{
  "model": "groq/compound-mini",
  "messages": [
    { "role": "system", "content": "Você é um classificador. Classifique a intenção do texto do usuário em apenas uma palavra: 'estrategico', 'complexo' ou 'simples'. Responda apenas com essa palavra." },
    { "role": "user", "content": "{{$json['prompt']}}" }
  ],
  "temperature": 0
}
```

- **Output esperado:** `choices[0].message.content` contendo a palavra.
    
- **Alternativa (UX):** após classificação, envie ao usuário a sugestão: _"Classifiquei sua requisição como 'estrategico' — deseja usar modo robusto (melhor qualidade) ou prefere modo econômico?"_ (opcional — grava preferência no `options.confirmModel`).
    

---

### 5) Router / IF nodes

- **IF 1 — É estratégico?**
    
    - **value1:** `{{$json["choices"][0]["message"]["content"].toLowerCase()}}`
        
    - **operador:** `contains`
        
    - **value2:** `estrategic` OR `estrategico` (dependendo linguagem). Use `.toLowerCase()` for robustness.
        
- **IF 2 — É complexo?**
    
    - mesma lógica com `complexo`.
        

> Se true em IF1 → raio para `HTTP Request → llama-3.3-70b-versatile`  
> Else if IF2 true → `HTTP Request → llama-3.1-8b-instant`  
> Else → `HTTP Request → groq/compound-mini` (resposta simples)

---

### 6) Model HTTP Request nodes (3 nós finais) — exemplos de body

#### A) `Model - Estrategico (llama-3.3-70b-versatile)`

- **Body JSON:**
    

```json
{
  "model": "llama-3.3-70b-versatile",
  "messages": [
    {"role":"system","content":"Você é o DevMaster — engenheiro sênior que: planeja projetos, gera documentação e produz código limpo e comentado. Sempre peça confirmação antes do deploy. Se for gerar código, entregue arquivos, estrutura de pastas e instruções de deploy."},
    {"role":"user","content":"{{$json['prompt']}}"}
  ],
  "temperature": 0.2,
  "max_tokens": 4000
}
```

#### B) `Model - Complexo (llama-3.1-8b-instant)`

- **Body JSON:** (mesma estrutura, `model` alterado, `temperature` 0.3, `max_tokens` 2000)
    

#### C) `Model - Simples (groq/compound-mini)`

- **Body JSON:** (resposta curta, `temperature` 0.1, `max_tokens` 600)
    

**Importante:** para pedidos muito grandes (gerar app inteiro), o agente deve **splitar em subtarefas** (scaffolding, endpoints, frontend pages) — orquestrar múltiplas chamadas com checkpoint entre cada uma (ver seção sobre chunking abaixo).

---

### 7) Postprocessor / Sanitizer — `Postprocessor` (Code node)

- **Papel detalhado:**
    
    - Extrair blocos de código (`...`) e transformá-los em artefatos (arquivo .js, .py).
        
    - Remover/mascarar possíveis secrets (ex.: tokens/keys detectados por regex).
        
    - Validar se a resposta contém instruções perigosas (ex.: `rm -rf /`, execução de comandos não permitidos) — se sim, bloquear.
        
    - Gerar metadados: `files[]`, `summary`, `estimatedTokens`, `model_used`.
        
- **Snippet (pseudo/JS):**
    

```javascript
const raw = $json["choices"]?.[0]?.message?.content || $json["text"] || "";
// extrai codeblocks
const codeBlocks = [];
const regex = /```(?:\w+)?\n([\s\S]*?)```/g;
let m;
while ((m = regex.exec(raw)) !== null) {
  codeBlocks.push(m[1]);
}
// remove secrets
const sanitized = raw.replace(/(api_key|secret|password)\s*[:=]\s*['"][^'"]+['"]/ig, "$1: \"[REDACTED]\"");
return { json: { postprocessed_text: sanitized, codeBlocks, model: $json.model || $json["model"] } };
```

- **Output:** `{ postprocessed_text, codeBlocks[], model }`
    

---

### 8) QA Runner (Light) — `QA Runner`

- **Light QA (automático):** aplicar checklists estáticos (linting rules via regex, security header checks in generated config, search for `eval()` uses etc).
    
- **Deep QA (opcional sob demanda):** aciona um job externo (GitHub Actions, Docker runner) que roda:
    
    - Linters (ESLint, Stylelint)
        
    - Unit tests (se houver)
        
    - SAST/Dependency scan (OWASP tools, e.g., trivy for containers)
        
    - Vulnerability scanners
        
- **Como acionar deep QA:** o Postprocessor, ao detectar `wantsQA=true` ou se usuário solicitar explicitamente, cria um commit temporário num repositório (GitHub) e cria um PR/Action run. **Antes do merge/deploy**: Checkpoint humano obrigatório.
    

---

### 9) Memory Write — `Redis Local` (Memory short-term)

- **Estrutura por usuário:**
    
    - Key: `session:{userId}:recent` → list de últimos N messages (JSON)
        
    - Key: `project:{projectId}:context` → JSON com decisões, stack, progress pointers
        
- **TTL:** mensagens curtas TTL 7–30 dias (ajustável), projeto contexts podem ser persistidos manualmente.
    
- **Uso:** reduzir chamadas à RAG, manter contexto entre prompts.
    
- **Implementação:** n8n Redis node (ou HTTP Request para microservice).
    

---

### 10) Knowledge DB upsert (opcional/futuro)

- **Quando:** após milestone (PRD gerado, arquitetura final).
    
- **Onde:** Weaviate/Qdrant (embeddings) + Supabase (original docs).
    
- **Processo:** gerar embedding (Groq embeddings endpoint ou outro), upsert no vector DB com metadata (projectId, userId, type).
    

---

### 11) Responder — `Responder (Respond to Webhook Node)`

- **Respond With:** `JSON`
    
- **Response Body (expression):**
    

```json
{{ { 
    "reply": $json["postprocessed_text"] ?? ($json["choices"]?.[0]?.message?.content ?? "Desculpe, sem resposta."), 
    "model": $json["model"] ?? $json["model_used"] ?? "unknown", 
    "projectId": $json["projectId"] ?? null,
    "note": $json["note"] ?? null
} }}
```

- **Comportamento:** este node deve receber sempre o resultado final (após postprocessing/QA) independentemente do caminho tomado.
    

---

### 12) Logging / Token Accounting — `Logger` (Function or DB write)

- **Registros por execução:** `requestId`, `userId`, `projectId`, `model`, `tokens_used` (se disponível no response.usage), `status`, `errors`.
    
- **Onde:** Redis (counters), arquivo local (rotacionado) ou Supabase table.
    
- **Uso:** gerar alertas (via e-mail/Slack) quando tokens/dia > 80% do limite.
    

---

## Fluxos críticos, divisão de tarefas e chunking

- **Quando prompt grande** (ex.: “gerar app inteiro”):
    
    - **Step 1:** classificar → entender escopo.
        
    - **Step 2:** decompor automaticamente em subtarefas (scaffold backend, endpoints auth, CRUD produtos, frontend pages homepage, product page, checkout, deploy).
        
    - **Step 3:** executar subtarefa 1; validar; salvar; executar subtarefa 2; ...
        
    - **Checkpoint humano:** antes de deploy final ou merge para `main`, solicitar aprovação.
        
- **Atomic commits:** para cada subtarefa, gerar um commit com mensagem padrão: `devmaster/{projectId}/{feature}`; opcionalmente abrir PR.
    

---

## Segurança, Privacidade e Governança

### Segurança

- **Credenciais:** armazenadas em n8n Credentials (encrypted). Nunca hardcode.
    
- **Secrets in outputs:** Postprocessor deve detectar e redigir secrets antes de qualquer log ou armazenamento em DB.
    
- **Deploys sensíveis:** **sempre** com checkpoint humano (MFA preferível) antes de execução.
    
- **Network:** limitar acessos no Docker host (firewall local), habilitar HTTPS no endpoint público.
    
- **Principle of least privilege:** tokens do GitHub / cloud com permissões mínimas (repo:contents, actions:read if needed), evitar tokens com full-admin.
    

### Privacidade

- **Purge / Forget:** comando para apagar totalmente o contexto do usuário/projeto (apaga Redis keys + optional DB entries).
    
- **Retention policy:** curto prazo default 7–30 dias; long-term optional e controlado por usuário.
    
- **Consent:** ao iniciar um projeto, registrar consentimento para persistir dados; opção para workspace-level policies.
    

### Governança / Auditoria

- **Audit log:** cada ação crítica (deploy, commit, merge) gera um registro com `who` (userId), `when`, `what`.
    
- **Human-in-the-loop:** checkbox for auto actions; keep log for compliance.
    
- **Token accounting:** daily usage report emailed weekly.
    

---

## Estratégia de memória (sua ideia integrada)

Você sugeriu: _“memória local para reduzir custo; memórias longas deixar neles (cada TRAE/Chatbot UI)”._ Concordo e proponho:

- **Memória curta (central no n8n, local)**: Redis local (docker) com keys por user — rápido e gratuito localmente. Mantém as últimas 20 mensagens + project pointers. Ideal para 3 usuários, baixo custo.
    
- **Memória longa (local ao usuário / TRAE)**: deixar ao critério de cada TRAE instância (cada sócio) armazenar documentos long-term (PRDs, decisões). Opcionalmente, indexar no vector DB (Weaviate) sob demanda.
    
- **RAG híbrido:** quando precisar de histórico profundo, o agente pede explicitamente permissão para “buscar/usar contexto long-term” na instância do usuário (TRAE), ou o fluxo faz upsert no Weaviate (se configurado).
    

---

## Checkpoints e UX (confirmação manual de modelo)

- Após o classifier sugerir `estrategico/complexo/simples`, o agente pode:
    
    - **Sugestão automática sem confirmação** (mais fluido).
        
    - **Ou pedir confirmação** quando `options.confirmModel == true` (ou quando tokens estimados > X).
        
- Exemplo de mensagem sugerida pelo agente:
    
    > “Classifiquei sua solicitação como _planejamento_ (modo robusto). Isso consome tokens superiores. Deseja prosseguir em modo robusto (sim) ou econômico (nao)?”
    

---

## Testes de validação (baixo custo, como você pediu)

- **Sanity tests (baixo custo):** 3 requisições com `groq/compound-mini` (simples).
    
- **Flow tests:** 1 requisição classificadora + one short run on 8b for a descriptive answer.
    
- **Monthly high-cost test:** 1 full PRD + small scaffold using 70B (reserve para 1x dia).
    
- **Health checks:** periodically run classifier on canned prompts to verify routes.
    

---

## Observability & Debugging (práticas)

- Habilitar **Executions** no n8n e salvar outputs intermediários (classifier raw response, model response, postprocessor output) por X horas.
    
- Expor dashboard simples (Grafana) com:
    
    - requests/min by user
        
    - tokens/day by model
        
    - errors count
        
- Add `DebugDump` node (writes to Redis or file) para exibir raw payloads durante testes.
    

---

## Entregáveis desta Fase 1 (o que teremos quando Fase 1 estiver pronta)

1. Workflow n8n importável com nodes: Webhook, RateLimiter, PromptNormalizer, Classifier, Router (IFs), 3 Model HTTP Requests, Postprocessor, QA Runner (stub), Redis write, Responder, Logger.
    
2. Snippets de system prompts (DevMaster) prontos.
    
3. Script de setup (docker-compose) para n8n + Redis local + (opcional) Weaviate minimal.
    
4. Guia de teste (Insomnia collection com 6 requisições leves).
    
5. Documento de segurança e governança (políticas de chave, retention, checkpoint).
    
6. Playbook de operação (como monitorar, esgotamento de tokens, como resetar/migrar memória).
    

---

## Passo a passo recomendado para implementar (alto nível)

1. Provisionar Docker compose com n8n + Redis.
    
2. Importar workflow básico (Webhook → PromptNormalizer → Classifier → Router → Model nodes → Postprocessor → Redis → Responder).
    
3. Testar com 3 usuários (Insomnia).
    
4. Adicionar logger e token accounting.
    
5. Implementar QA Runner (stub local) e validação de deploy com checkpoint humano.
    
6. Se ok, integrar Chatbot UI & TRAE MCP.
    

---

## Artefatos que posso gerar agora (se quiser)

- Workflow n8n JSON pronto para importar (com todos os nodes acima e exemplos de body).
    
- Docker-compose com n8n + Redis (dev).
    
- Insomnia collection com 6 requisições de teste.
    
- System prompts polidos para: classifier, DevMaster system prompt (70B), code generation prompt (8B), QA prompt.
    

Diga qual desses quer que eu gere agora (workflow JSON / docker-compose / insomnia / system prompts / combo).

---

# CHECKLIST COMPLETO

## Etapa 1 — Estrutura Inicial do Projeto

- [x] Criar repositório “DevMaster-Agent” no GitHub
    
- [x]  Configurar branch principal (`main` ou `develop`)
    
- [x]  Criar pastas padrão (`/n8n`, `/workflows`, `/prompts`, `/docs`, `/qa`)
    
- [x]  Criar README inicial com visão geral do projeto
    
- [x]  Configurar `.gitignore`

- [x]  Adicionar arquivo de licença (MIT)
    

---

## Etapa 2 — Infraestrutura Local

- [X]  Instalar Docker e Docker Compose
    
- [X] Criar container para n8n
    
- [X] Criar container para Redis (memória curta)
    
- [X] Criar container para Qdrant (memória longa)
    
- [X]  Criar container para PostgreSQL ou SQLite (logging e tokens)
    
- [X]  Configurar volume compartilhado `/data`

- [X] Testar comunicação entre containers

- [X] Validar healthchecks
    

---

## Infraestrutura Local Consolidada

Com a conclusão da Etapa 2, a infraestrutura local para o DevMaster-Agent está estabelecida, incluindo:

- **Redis**: Para cache e memória de curta duração.
- **Qdrant**: Para memória vetorial e de longa duração, com autenticação via `QDRANT_API_KEY`.
- **n8n**: Para orquestração de workflows, utilizando SQLite para persistência e volumes locais.

Todos os serviços estão configurados para operar na rede `devmaster_net` e possuem `healthchecks` para garantir sua disponibilidade. Os dados são persistidos sob o diretório `./data/`.

---

## Etapa 3 — Conexões Externas

- [ ]  Configurar integração com Chatbot UI (via Webhook)
    
- [ ]  Configurar integração com TRAE (via MCP)
    
- [ ]  Criar credenciais da Groq API
    
- [ ]  Criar credenciais do GitHub (token de acesso mínimo)
    
- [ ]  Armazenar credenciais no n8n (encrypted credentials)
    
- [ ]  Testar conexão HTTP com Groq API
    
- [ ]  Testar conexão GitHub via node do n8n
    

---

## Etapa 4 — Workflow Principal (Base)

- [ ]  Criar Workflow “DevMaster Core Agent” no n8n
    
- [ ]  Adicionar node **Webhook (Entrada)**
    
- [ ]  Adicionar node **Function (PromptNormalizer)**
    
- [ ]  Adicionar node **HTTP Request (Classifier – groq/compound-mini)**
    
- [ ]  Adicionar node **IF (Router – contains)**
    
- [ ]  Adicionar nodes **HTTP Request x3**
    
    - [ ]  groq/compound-mini (leve)
        
    - [ ]  llama-3.1-8b-instant (moderado)
        
    - [ ]  llama-3.3-70b-versatile (robusto)
        
- [ ]  Adicionar node **Function (Postprocessor / Sanitizer)**
    
- [ ]  Adicionar node **Function (Logger / Token Accounting)**
    
- [ ]  Adicionar node **Respond to Webhook (Saída)**
    
- [ ]  Testar fluxo com input simples
    

---

## Etapa 5 — Segurança e Governança

- [ ]  Habilitar política de “least privilege” nas credenciais
    
- [ ]  Criar rotina de limpeza automática de logs (TTL Redis)
    
- [ ]  Implementar sanitização de outputs (remoção de secrets, comandos shell)
    
- [ ]  Adicionar checkpoint humano antes de deploys
    
- [ ]  Adicionar endpoint de “purge memory” para usuários
    
- [ ]  Documentar política de privacidade interna
    

---

## Etapa 6 — Logging e Observabilidade

- [ ]  Criar tabela de logs de execução
    
- [ ]  Registrar: userId, projectId, model, tokens, timestamp, status
    
- [ ]  Adicionar armazenamento local (Redis/SQLite)
    
- [ ]  Adicionar visualização básica (Dashboard ou query local)
    
- [ ]  Garantir que nenhum alerta é enviado (somente log local)
    

---

## Etapa 7 — QA Runner (Validação Automática)

- [ ]  Criar node de QA (testes básicos)
    
- [ ]  Criar node de QA Profundo (integração com GitHub Actions)
    
- [ ]  Adicionar verificação de vulnerabilidades simples
    
- [ ]  Adicionar rotina de lint/test local (opcional via container)
    
- [ ]  Adicionar checkpoint humano se falha crítica for detectada
    

---

## Etapa 8 — Git & Versionamento Automático

- [ ]  Adicionar node GitHub (ou HTTP Request para GitHub API)
    
- [ ]  Configurar criação de branches automáticas (`devmaster/{project}/{feature}`)
    
- [ ]  Configurar commits automáticos (Conventional Commits)
    
- [ ]  Configurar PR automático para branch `develop`
    
- [ ]  Configurar gatilho CI/CD (GitHub Actions)
    
- [ ]  Adicionar checkpoint humano antes de merge/deploy
    

---

## Etapa 9 — Memória e Base de Conhecimento

- [ ]  Configurar Redis como memória de curto prazo
    
- [ ]  Criar estrutura de chaves (`session:{userId}`, `context:{projectId}`)
    
- [ ]  Configurar TTL e persistência local
    
- [ ]  (Opcional) Integrar Weaviate/Qdrant para conhecimento longo
    
- [ ]  Adicionar rotina de gravação em lote no vector DB
    
- [ ]  Configurar consultas contextuais antes de respostas
    

---

## Etapa 10 — Prompts do Agente

- [ ]  Criar System Prompt “DevMaster” (core principal)
    
- [ ]  Criar Prompt “Classifier” (para escolha de modelo)
    
- [ ]  Criar Prompt “QA Runner” (para testes e validações)
    
- [ ]  Criar Prompt “Memory Updater” (resumo de contexto)
    
- [ ]  Criar Prompt “Commit Message Generator”
    
- [ ]  Versionar todos os prompts no GitHub (`/prompts`)
    

---

## Etapa 11 — Testes e Validação

- [ ]  Testar fluxo de entrada no Chatbot UI
    
- [ ]  Testar requisição via TRAE
    
- [ ]  Testar rotas com prompts simples
    
- [ ]  Testar fallback automático entre modelos
    
- [ ]  Testar commits e PRs automáticos
    
- [ ]  Testar checkpoint humano antes de deploy
    
- [ ]  Testar memória entre conversas
    
- [ ]  Testar limpeza de memória e logs
    

---

## Etapa 12 — Documentação

- [ ]  Criar README técnico (explicando o fluxo)
    
- [ ]  Criar diagrama do workflow no `/docs`
    
- [ ]  Criar tabela de modelos Groq e limites
    
- [ ]  Documentar variáveis de ambiente (env.example)
    
- [ ]  Documentar stack (infra + dependências)
    
- [ ]  Criar changelog inicial (`CHANGELOG.md`)
    

---

## Etapa 13 — Finalização da Fase 1

- [ ]  Verificar desempenho (latência média)
    
- [ ]  Validar limites diários da Groq
    
- [ ]  Confirmar armazenamento seguro das credenciais
    
- [x] Confirmar persistência das memórias curtas/longas
    
- [ ]  Executar checklist de segurança e privacidade
    
- [ ]  Fechar milestone “Fase 1 – Arquitetura e Estrutura Base” no GitHub
    

---