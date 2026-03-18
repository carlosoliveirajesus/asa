# ============================================================================
# Script de Deploy Automático para K3s + RabbitMQ (Windows PowerShell)
# ============================================================================
#
# Uso:
#   .\deploy.ps1 -Command build       — Build da imagem Docker
#   .\deploy.ps1 -Command deploy      — Deploy de todos os componentes
#   .\deploy.ps1 -Command status      — Verifica status dos pods
#   .\deploy.ps1 -Command logs postgres  — Mostra logs
#   .\deploy.ps1 -Command clean       — Remove todos os deployments
#   .\deploy.ps1 -Command portforward — Abre port-forward para RabbitMQ
#
# ============================================================================

param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('build', 'deploy', 'status', 'logs', 'clean', 'portforward', 'test', 'help')]
    [string]$Command,
    
    [Parameter(Mandatory=$false)]
    [string]$Pod
)

# Funções de log
function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Message)
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
}

function Write-Error {
    param([string]$Message)
    Write-Host "[ERROR] $Message" -ForegroundColor Red
}

# Função Build
function Invoke-Build {
    Write-Info "🐳 Buildando imagem Docker..."
    docker build -t sistema-estacionamento:v1 .
    if ($LASTEXITCODE -eq 0) {
        Write-Info "✅ Build concluído com sucesso!"
        docker images | Select-String "sistema-estacionamento"
    } else {
        Write-Error "Build falhou!"
        exit 1
    }
}

# Função Deploy
function Invoke-Deploy {
    Write-Info "☸️  Iniciando deploy no K3s..."
    
    Write-Info "1️⃣  Deployando PostgreSQL..."
    kubectl apply -f kubernetes/postgres.yaml
    Start-Sleep -Seconds 5
    
    Write-Info "2️⃣  Deployando RabbitMQ..."
    kubectl apply -f kubernetes/rabbitmq.yaml
    Start-Sleep -Seconds 10
    
    Write-Info "3️⃣  Deployando API (Publisher)..."
    kubectl apply -f kubernetes/publisher.yaml
    Start-Sleep -Seconds 5
    
    Write-Info "4️⃣  Deployando Subscriber (Worker)..."
    kubectl apply -f kubernetes/subscriber.yaml
    Start-Sleep -Seconds 5
    
    Write-Info "✅ Deploy concluído!"
    Write-Info "Aguardando pods ficarem prontos..."
    
    # Aguardar pods
    kubectl wait --for=condition=ready pod -l app=postgres --timeout=60s | Out-Null -ErrorAction SilentlyContinue
    kubectl wait --for=condition=ready pod -l app=rabbitmq --timeout=60s | Out-Null -ErrorAction SilentlyContinue
    kubectl wait --for=condition=ready pod -l app=publisher --timeout=60s | Out-Null -ErrorAction SilentlyContinue
    
    Write-Info "🎉 Todos os serviços estão rodando!"
    Invoke-Status
}

# Função Status
function Invoke-Status {
    Write-Info "📊 Status dos pods..."
    kubectl get pods -o wide
    
    Write-Host ""
    Write-Info "📊 Status dos services..."
    kubectl get svc
    
    Write-Host ""
    Write-Info "Endpoints de acesso:"
    Write-Host "  API (FastAPI): http://localhost:30000"
    Write-Host "  Swagger Docs:  http://localhost:30000/docs"
    Write-Host "  RabbitMQ (port-forward necessário): http://localhost:15672"
}

# Função Logs
function Invoke-Logs {
    param([string]$DeploymentName)
    
    if ([string]::IsNullOrEmpty($DeploymentName)) {
        Write-Error "Especifique um deployment"
        Write-Host "Exemplos: postgres-deployment, rabbitmq-deployment, publisher-deployment, subscriber-deployment"
        exit 1
    }
    
    Write-Info "Logs de $DeploymentName..."
    kubectl logs -f deployment/$DeploymentName
}

# Função Clean
function Invoke-Clean {
    Write-Warn "⚠️  Removendo todos os deployments e services..."
    $confirm = Read-Host "Tem certeza? (s/N)"
    if ($confirm -eq 's' -or $confirm -eq 'S') {
        kubectl delete -f kubernetes/ --ignore-not-found=true
        Write-Info "✅ Cleanup concluído!"
    } else {
        Write-Info "Cancelado."
    }
}

# Função PortForward
function Invoke-PortForward {
    Write-Info "🔌 Abrindo port-forward para RabbitMQ (porta 15672)..."
    Write-Info "Acesse: http://localhost:15672"
    Write-Info "Credenciais: admin / admin"
    kubectl port-forward svc/rabbitmq 15672:15672
}

# Função Test
function Invoke-Test {
    Write-Info "🧪 Testando endpoints..."
    
    Write-Info "Testando API em http://localhost:30000..."
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:30000/docs" -UseBasicParsing -ErrorAction SilentlyContinue
        if ($response.StatusCode -eq 200) {
            Write-Info "✅ API está respondendo"
        }
    } catch {
        Write-Error "❌ API não está respondendo"
    }
    
    Write-Info "Criando um carro de teste..."
    $body = @{
        placa = "TEST1234"
        marca = "Test"
        modelo = "Model"
    } | ConvertTo-Json
    
    try {
        Invoke-WebRequest -Uri "http://localhost:30000/api/cars" -Method Post -ContentType "application/json" -Body $body -UseBasicParsing | Out-Null
        Write-Info "✅ Carro criado com sucesso"
    } catch {
        Write-Error "Falha ao criar carro: $_"
    }
    
    Write-Info "Listando carros..."
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:30000/api/cars" -UseBasicParsing
        Write-Info "✅ Carros listados: $($response.Content)"
    } catch {
        Write-Error "Falha ao listar carros: $_"
    }
}

# Função Help
function Show-Help {
    Write-Host "Uso: .\deploy.ps1 -Command <comando> [-Pod <nome>]"
    Write-Host ""
    Write-Host "Comandos:"
    Write-Host "  build          — Build da imagem Docker"
    Write-Host "  deploy         — Deploy completo (build + deploy)"
    Write-Host "  status         — Status dos pods e services"
    Write-Host "  logs <pod>     — Mostra logs de um deployment"
    Write-Host "                   Ex: .\deploy.ps1 -Command logs -Pod postgres-deployment"
    Write-Host "  clean          — Remove todos os deployments"
    Write-Host "  portforward    — Abre port-forward para RabbitMQ"
    Write-Host "  test           — Testa os endpoints da API"
    Write-Host "  help           — Mostra esta mensagem"
}

# Main
switch ($Command) {
    'build' {
        Invoke-Build
    }
    'deploy' {
        Invoke-Build
        Invoke-Deploy
    }
    'status' {
        Invoke-Status
    }
    'logs' {
        Invoke-Logs -DeploymentName $Pod
    }
    'clean' {
        Invoke-Clean
    }
    'portforward' {
        Invoke-PortForward
    }
    'test' {
        Invoke-Test
    }
    'help' {
        Show-Help
    }
    default {
        Write-Error "Comando desconhecido"
        Show-Help
    }
}
