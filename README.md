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
2. Crie seu arquivo `.env` baseado em um `.env.example` (a ser detalhado nas próximas etapas), sem incluir segredos no versionamento.
3. Suba o ambiente (quando disponível o docker-compose): `docker compose up -d`.

## Execução (n8n)

- Execute o n8n localmente via Docker (preferencial) ou instalação direta.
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