Possíveis causas do unhealthy no n8n (ordenadas por probabilidade)

Chave de criptografia (N8N_ENCRYPTION_KEY) não bate com a chave gravada no volume (/home/node/.n8n/config) — altamente provável (logs já mostraram essa mensagem). Quando as chaves divergem, n8n falha ao carregar/decifrar credenciais e aborta inicialização. 
n8n Community
+1

Arquivo de configuração persistido corrompido / permissões incorretas no volume (./data/n8n) — se o diretório montado sobrescreve arquivos essenciais da imagem (ex.: falta config ou permissões são root-only), n8n pode não conseguir ler arquivos e falhar no start. Há relatos que montar volumes incorretos pode causar erro “command start not found” ou outros abortos. 
GitHub

Versão do n8n ou mudança de imagem que remove/renomeia comandos (ex.: start não existe) — atualizar a imagem sem migrar dados pode levar a incompatibilidades entre código e dados existentes (workflows, credenciais). Alguns issue threads mostram Error: Command "start" not found após atualizações ou montagem de volume. 
n8n Community
+1

Configuração de env não aplicada ao container em execução — alterou N8N_ENCRYPTION_KEY no .env mas o container em execução ainda tem o valor antigo (é necessário rebuild/redeploy); variáveis não injetadas corretamente causam mismatch. 
Railway Help Station

Banco de dados travado / SQLite corrompido — se o arquivo sqlite estiver corrompido ou com permissões inválidas, n8n pode abortar a inicialização. (Relacionado a volumes e permissões) 
GitHub

Problema com mounts/arquivos ausentes na imagem por conta de volume bind (sobrescrita dos arquivos internos) — montar ./data/n8n que não contém a estrutura esperada pode esconder partes necessárias da instalação. Há issues reportando erros por causa disso. 
GitHub

Variáveis de ambiente em _file (secrets) com permissões incorretas — ao usar N8N_ENCRYPTION_KEY_FILE ou Docker secrets, se o container não tem permissão para ler o arquivo, ele interpreta como chave faltante. 
GitHub

Problemas de memória/recursos ou dependências faltantes — menos comum aqui, mas OOM ou falta de recursos pode fazer o processo travar antes do readiness. Verificar logs do kernel/docker também ajuda.

Para cada causa: checagens práticas + comandos (PowerShell / Docker)

Vou usar comandos compatíveis com PowerShell (Windows) — adapte para bash se estiver em Linux.

1) Mismatch da encryption key — (mais provável)

Verificar:

# Mostrar a chave que o container está vendo (acessar arquivo config)
docker exec -it devmaster_n8n -- cat /home/node/.n8n/config
# ou, se precisar rodar como user node:
docker exec -it -u node devmaster_n8n -- cat /home/node/.n8n/config


Procure por encryptionKey no JSON retornado.

Comparar com o .env local:

# Mostrar a variável que seu compose está injetando
Get-Content .\.env | Select-String "N8N_ENCRYPTION_KEY"


Soluções:

Se você não precisa preservar dados: pare e remova o volume do n8n para forçar re-criação com a chave atual:

docker compose down
docker volume rm <nome_do_volume_n8n>  # ex: devmaster-agent_n8n_data
docker compose up -d --build


(FAÇA BACKUP se tiver dados importantes antes.)

Se precisa preservar dados: extraia a chave que está no config e coloque essa mesma chave em .env (ou vice-versa). Exemplo: copie encryptionKey do arquivo config e atualize N8N_ENCRYPTION_KEY= no seu .env, depois docker compose up -d --force-recreate.

Referências/relatos: mismatch é causa recorrente quando se atualiza ou recria containers sem alinhar a chave persistida. 
n8n Community
+1

2) Permissões ou arquivo de config corrompido no volume

Verificar permissões e existência:

# Listar arquivos no volume montado (do host)
ls .\data\n8n -Recurse

# Ou checar dentro do container
docker exec -it devmaster_n8n -- ls -la /home/node/.n8n


Soluções:

Ajuste permissões (host) para o UID do container (em muitos casos node UID=1000):

# No host (Linux):
sudo chown -R 1000:1000 ./data/n8n


Em Windows, garanta que o mount funcione corretamente; se for WSL2 prefira mover volumes para disco Linux (evita problemas de filesystem).

Se arquivos estiverem corrompidos, restaure backup ou remova volume após backup.

Por que isso ocorre: bind-mounts no Windows podem produzir filesystem com atributos que impedem leitura no container (especialmente com imagens distroless). Há relatos de montagem que quebra startup. 
GitHub

3) Versão do n8n / comando “start” ausente / incompatibilidade

Verificar logs completos do container:

docker logs devmaster_n8n --tail 200


Procure por Error: Command "start" not found ou mensagens de plugin.

Solução:

Se ocorreu após update, faça rollback para versão anterior que funcionava (fixe tag no compose), ou recrie container sem sobrescrever dados; em alguns casos é necessário exportar dados antes de upgrade:

# export workflows / credentials (se possível)
docker exec devmaster_n8n n8n export:workflows --output /data/backups/workflows.json


Referências: issues e threads mostram esse sintoma quando a estrutura de arquivos foi sobrescrita por um bind-mount ou versão incompativel. 
n8n Community
+1

4) Env var não aplicada / container rodando com var antiga

Verificar variável dentro do container:

docker exec devmaster_n8n -- printenv N8N_ENCRYPTION_KEY


Se está vazia ou diferente do .env, precisa recriar o container (variáveis são injetadas no start).

Solução:

Subir com docker compose up -d --build ou recriar específico:

docker compose up -d --force-recreate --build n8n


Nota: mudar N8N_ENCRYPTION_KEY em um container em execução NÃO altera o arquivo de config persistido; é necessário re-criar/forçar re-init. 
Railway Help Station

5) SQLite / DB travado ou corrompido

Verificar tamanho e integridade do arquivo sqlite:

# listar arquivo DB
docker exec devmaster_n8n -- ls -lh /data/db/database.sqlite

# dentro do container (se sqlite3 presente), tentar PRAGMA integrity_check
docker exec -it devmaster_n8n -- sqlite3 /data/db/database.sqlite "PRAGMA integrity_check;"


Se corrompido, restaure backup ou mude para Postgres (recomendado para produção).

6) Bind mount sobrepondo arquivos internos (arquivos da imagem faltando)

Sintoma: Error: Command "start" not found e logs vazios.

Verificar:
Se você montou ./data/n8n em /home/node/.n8n mas a estrutura requerida não existe no host, você pode ocultar arquivos que estavam na imagem. Cheque se a pasta do host contém config, settings etc.

Solução:

Pare container, mova o conteúdo do host para backup, deixe o container criar a estrutura, então extraia o config para host se precisar:

docker compose down
move .\data\n8n .\data\n8n_backup
docker compose up -d

7) N8N_ENCRYPTION_KEY_FILE / Docker secret not readable

Verificar se você está usando _FILE variant (leitura de secret):

Get-Content .\.env | Select-String "_FILE|ENCRYPTION_KEY"


Se usando _FILE, confirme permissões do arquivo dentro do container e se path correto.

Solução: ajustar permissão ou usar Docker secrets montados em /run/secrets/.... Há issues relatando problemas se o arquivo for criado com permissões 0644 (n8n espera 0600). 
GitHub

Procedimento recomendado, passo-a-passo (seguindo ordem de segurança)

Backup (sempre)

Pare os containers:

docker compose down


Faça backup do volume/dirs:

# copie a pasta n8n
Copy-Item -Recurse .\data\n8n .\data\n8n_backup
Copy-Item -Recurse .\data\db .\data\db_backup


Inspecionar o arquivo config do n8n (veja encryptionKey):

docker compose up -d --build
docker exec -it devmaster_n8n -- cat /home/node/.n8n/config


Se chave divergir e você não precisa do estado antigo: remova o volume n8n e levantar de novo:

docker compose down
docker volume rm devmaster-agent_n8n_data   # cuidado! backup antes
docker compose up -d --build


Se precisa preservar dados: alinhe a chave do .env com a do arquivo config (ou extrai a chave e armazena no .env) e então docker compose up -d --force-recreate.

Verificar permissions (se estiver em Windows/WSL, prefira armazenar volumes em WSL2 Linux FS):

# (no host Linux) ajustar owner
sudo chown -R 1000:1000 ./data/n8n ./data/db


Se logs continuarem vagos, ative debug temporariamente:

No .env set NODE_ENV=development ou DEBUG=* (apenas para troubleshoot), reconstruir e checar docker logs -f devmaster_n8n.

Resumo rápido e priorizado (o que fazer agora)

Verifique encryptionKey no /home/node/.n8n/config dentro do container. (passo crítico) 
n8n Community
+1

Compare e garanta que N8N_ENCRYPTION_KEY no .env é exatamente a mesma; se não quiser preservar dados, delete o volume e recrie. 
n8n Community

Se usa Docker secrets (_FILE), verifique permissões do arquivo. 
GitHub

Confirme que o host bind-mount ./data/n8n não está vazando/ocultando arquivos da imagem (se estiver, remova/backup e deixe o container recriar). 
GitHub