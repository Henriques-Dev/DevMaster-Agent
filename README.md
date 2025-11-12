# DevMaster-Agent

Agente de IA construído sobre n8n para orquestração de fluxos, integração com serviços e automação de tarefas do projeto DevMaster.

## Visão Geral

Este repositório contém a estrutura base para desenvolver um agente AI no n8n, com workflows versionados, prompts organizados e documentação de suporte. O objetivo é oferecer uma solução robusta, segura e escalável, com código e artefatos fáceis de evoluir.

## Estrutura do Repositório

- `n8n/` — artefatos auxiliares e dados locais do n8n (não versionados em produção; usar volumes em dev).
- `workflows/` — workflows do n8n (JSON) versionados.
- `prompts/` — prompts do agente (system/user/assistant) e variantes.
- `docs/` — documentação do projeto.
- `qa/` — materiais de qualidade (testes, checklists, cenários).

## Requisitos

- Git e conta no GitHub.
- Docker e Docker Compose (para ambiente local recomendado).
- n8n (via Docker ou instalação local).

## Instalação e Configuração

1. Clone o repositório:
   - `git clone https://github.com/Henriques-Dev/DevMaster-Agent.git`
2. Inicie a infraestrutura local (Redis, Qdrant, n8n) utilizando os comandos:
   - `docker compose build --no-cache`
   - `docker compose up -d`
   Este processo construirá as imagens necessárias, iniciará os containers Docker e validará a saúde dos serviços.

## Verificação de Saúde dos Serviços

Após a inicialização, você pode verificar o status de saúde de cada serviço com os seguintes comandos:

- Qdrant: `docker inspect --format='{{json .State.Health.Status}}' devmaster_qdrant`
- n8n: `docker inspect --format='{{json .State.Health.Status}}' devmaster_n8n`

Ambos devem retornar "healthy" se tudo estiver correto.

## Execução (n8n)

- A interface do n8n estará disponível em `http://localhost:5678` após a inicialização bem-sucedida da infraestrutura.
- Importe os workflows do diretório `workflows/`.
- Configure credenciais de serviços via `.env` (nunca comite segredos).



## Fluxo de Branches

- Branch principal: `main`.
- Crie branches para features, correções e melhorias: `feature/<nome>`, `fix/<nome>`, `chore/<nome>`.
- Utilize Pull Requests com revisão antes de merge.

## Convenções de Commit

- Recomenda-se usar Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, etc.).

## Licença

Este projeto está licenciado sob os termos da licença MIT. Veja o arquivo `LICENSE` para detalhes.