# ⚙️ VISÃO GERAL DO DEVMASTER — AGENTE AUTÔNOMO DE DESENVOLVIMENTO

## 🧩 OBJETIVO DO AGENTE

Este agente deve ser capaz de:

1. **Entender um pedido de projeto** (“Crie um e-commerce para petshop”);
    
2. **Planejar o projeto** completo com stack, arquitetura e requisitos;
    
3. **Gerar documentação técnica e funcional (PRD, BRD, SRS, README)**;
    
4. **Desenvolver o frontend e backend completos**, com rotas, componentes, APIs e integrações;
    
5. **Executar QA automatizado e manual assistido**, detectando falhas e vulnerabilidades;
    
6. **Gerar relatórios e planos de correção**, e **corrigir automaticamente**;
    
7. **Executar o deploy final**, via integração (GitHub, Vercel, Railway, Render, etc.).
    

Tudo isso com **persistência, aprendizado e autonomia crescente** sendo 100% gratuito.

---

# 🧠 ARQUITETURA DE INTELIGÊNCIA (CAMADAS)

|Camada|Descrição|Tecnologia recomendada|
|---|---|---|
|**1. Agente Cognitivo (n8n)**|Orquestra toda a lógica, define quando usar cada modelo, executa ferramentas e gerencia contexto|n8n|
|**2. Modelos LLM (Groq)**|Processamento linguístico, raciocínio e geração de código|`llama-3.3-70b-versatile` (principal) + `llama-3.1-8b-instant` (suporte) + `compound-mini` (fallback rápido)|
|**3. Memória Contextual Persistente**|Guarda raciocínio, contexto de sessão e progresso de projetos|Redis (recomendado) ou PostgreSQL (para histórico longo)|
|**4. Base de Conhecimento Técnica**|Armazena boas práticas, padrões de código, snippets, guidelines, documentações e exemplos|Supabase (estrutura), Weaviate (busca vetorial), e SQLite local como backup|
|**5. Ferramentas de Execução**|Implementa as ações reais (gerar código, criar repositórios, fazer commits, deploys)|n8n Tools + TRAE MCP connectors|

---

# 🔋 ESTRATÉGIA DE USO DE MODELOS (INTELIGÊNCIA)

### 🧠 1. **Lógica de Seleção Automática**

O classificador no n8n vai escolher o modelo conforme o tipo de tarefa:

|Tipo de tarefa|Modelo|Propósito|
|---|---|---|
|Planejamento, arquitetura e QA profundo|`llama-3.3-70b-versatile`|Raciocínio de nível GPT-4o mini|
|Desenvolvimento de features (código)|`llama-3.1-8b-instant`|Velocidade e custo baixo|
|Respostas rápidas, logs e status|`groq/compound-mini`|Ultra leve e gratuito|

Essa seleção pode ser feita automaticamente com um nó “Classifier” no n8n que lê o prompt e decide.

---

# 🧠 MEMÓRIA — O CÉREBRO DO AGENTE

### 🔹 Melhor opção: **Redis persistente + Context Manager**

**Por quê:**

- Suporta memória de curto e longo prazo;
    
- Permite salvar raciocínio, decisões e progresso de projetos em tempo real;
    
- Escalável e gratuito localmente (via Docker ou Redis Cloud Free Tier).
    

**Estrutura:**

```bash
memory/
 ├── sessions/
 │    ├── user_123.json  ← histórico da conversa atual
 │    ├── project_petshop.json  ← contexto do projeto atual
 ├── state/
 │    ├── tasks.json  ← tarefas em andamento
 │    └── variables.json  ← dados de sessão (stack, paths, etc)
```

**Como conectar ao n8n:**  
Usando o **Memory Node** (armazenando JSON) ou via **HTTP Request → Redis REST API**.

---

# 📚 BASE DE CONHECIMENTO — O “CÉREBRO TÉCNICO”

O agente precisa de uma **base de dados técnica embutida**, com boas práticas, padrões de código e estruturas de projeto.

### 🔹 Arquitetura recomendada:

|Componente|Função|Ferramenta|
|---|---|---|
|**Vector DB (Weaviate ou Qdrant local)**|Armazena embeddings dos textos técnicos e docs|Weaviate (docker, gratuito)|
|**Document Store (Supabase)**|Armazena o texto original e metadata|Supabase free tier|
|**Indexador (n8n Workflow)**|Cria embeddings e salva novos documentos|n8n + Groq Embeddings endpoint|

### 🔹 Tipos de documentos:

- Boas práticas de programação (SOLID, Clean Code)
    
- Documentação de frameworks (Next.js, Express, etc.)
    
- Snippets e exemplos de projetos reais
    
- Guias de deploy (Vercel, Docker, GitHub Actions)
    
- Templates de documentação (PRD, BRD, README, etc.)
    

---

# 🧠 COMO O AGENTE USA ESSAS CAMADAS

Quando você der um comando como:

> “Crie um e-commerce para petshop”

O fluxo será:

1. **Webhook (Chatbot UI/Trae)** envia o comando → n8n.
    
2. **Classificador** no n8n identifica o tipo de tarefa → “projeto completo”.
    
3. **Seleciona modelo principal (`llama-3.3-70b`)**.
    
4. **Consulta a memória**: existe um projeto ativo chamado `petshop`?
    
    - Se sim: continua.
        
    - Se não: cria um novo contexto.
        
5. **Consulta base de conhecimento**: boas práticas e templates de e-commerce.
    
6. **Executa subtarefas:**
    
    - Planejamento (stack, arquitetura);
        
    - Geração de docs (PRD, BRD);
        
    - Desenvolvimento (frontend/backend);
        
    - QA e auditoria;
        
    - Correção;
        
    - Deploy (via TRAE MCP → GitHub/Vercel).
        
7. **Salva progresso e resultados no Redis + DB de conhecimento.**
    

---

# ⚙️ MEMÓRIA + CONHECIMENTO — CONFIGURAÇÃO SUGERIDA

|Recurso|Tipo|Implementação|
|---|---|---|
|**Memória de curto prazo**|Conversas recentes|n8n Memory Node|
|**Memória de longo prazo**|Contextos persistentes e tarefas|Redis (Docker local)|
|**Base de conhecimento**|Embeddings e textos técnicos|Weaviate + Supabase|
|**Controle de sessão**|Último projeto ativo / histórico|Redis JSON store|
|**Cache de contexto**|Última resposta e variáveis|n8n Variables & Context|

---

# 🔧 CONCLUSÃO E PRÓXIMOS PASSOS

Você está prestes a montar um **Dev AI com comportamento de engenheiro sênior real**.

Os próximos passos práticos seriam:

1. **Fase 1 — Núcleo Cognitivo no n8n:**
    
    - Classificador → Seleção de modelo → Context Memory → Output.
        
    - Incluir Redis e Groq API.
        
    - Fluxo de teste com perguntas simples e persistência.
        
2. **Fase 2 — Integração Chatbot UI + TRAE (via MCP):**
    
    - Conectar o endpoint do agente (Webhook n8n) ao TRAE.
        
    - Configurar Chatbot UI como front.
        
3. **Fase 3 — Base de Conhecimento (Weaviate + Supabase):**
    
    - Indexar os documentos técnicos.
        
    - Implementar busca vetorial e resposta contextual.
        
4. **Fase 4 — Ferramentas Dev (GitHub, Deploy, QA):**
    
    - Conectar repositórios GitHub.
        
    - Adicionar módulos de QA e execução automática.
        
