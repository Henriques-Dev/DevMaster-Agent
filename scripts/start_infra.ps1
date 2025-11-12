# Verifica se o arquivo .env existe, caso contrário, copia do .env.example
$envFile = ".env"
$envExampleFile = ".env.example"

if (-not (Test-Path $envFile)) {
    Write-Host "Arquivo .env não encontrado. Copiando de .env.example..."
    Copy-Item $envExampleFile $envFile
    Write-Host "Arquivo .env criado. Por favor, edite-o com suas configurações."
}

Write-Host "Iniciando a infraestrutura Docker..."
docker compose up -d

Write-Host "Aguardando os serviços ficarem saudáveis..."

# Função para verificar o status de um serviço
function Check-ServiceHealth {
    param (
        [string]$ServiceName
    )

    $maxRetries = 10
    $retryCount = 0
    $composeProjectName = (Get-Content .env | Select-String -Pattern "COMPOSE_PROJECT_NAME=").ToString().Split("=")[1].Trim()

    while ($retryCount -lt $maxRetries) {
        $containerName = "${composeProjectName}_${ServiceName}_1"
        $healthStatus = (docker inspect --format='{{json .State.Health.Status}}' $containerName 2>$null)

        if ($healthStatus -eq '"healthy"') {
            Write-Host "Serviço $ServiceName está saudável."
            return $true
        } elseif ($healthStatus -eq '"unhealthy"') {
            Write-Host "Serviço $ServiceName está com problemas de saúde. Verifique os logs."
            return $false
        }
        Write-Host "Aguardando $ServiceName ficar saudável... (Tentativa $($retryCount+1)/$maxRetries)"
        Start-Sleep -Seconds 5
        $retryCount++
    }
    Write-Host "Serviço $ServiceName não ficou saudável após várias tentativas."
    return $false
}

# Verifica a saúde de cada serviço
$redisHealth = Check-ServiceHealth "redis"
$qdrantHealth = Check-ServiceHealth "qdrant"
$n8nHealth = Check-ServiceHealth "n8n"

if ($redisHealth -and $qdrantHealth -and $n8nHealth) {
    Write-Host "Todos os serviços estão saudáveis!"
} else {
    Write-Host "Alguns serviços não estão saudáveis. Verifique os logs do Docker."
    exit 1
}