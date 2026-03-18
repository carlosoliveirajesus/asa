#!/bin/bash

# ============================================================================
# Script de Deploy Automático para K3s + RabbitMQ
# ============================================================================
# 
# Uso:
#   ./deploy.sh build       — Build da imagem Docker
#   ./deploy.sh deploy      — Deploy de todos os componentes (postgres, rabbitmq, api, subscriber)
#   ./deploy.sh status      — Verifica status dos pods
#   ./deploy.sh logs <pod>  — Mostra logs (ex: logs postgres-deployment)
#   ./deploy.sh clean       — Remove todos os deployments
#   ./deploy.sh portforward — Abre port-forward para RabbitMQ (porta 15672)
#
# ============================================================================

set -e  # Exit on error

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Funções auxiliares
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Comando build
build() {
    log_info "🐳 Buildando imagem Docker..."
    docker build -t sistema-estacionamento:v1 .
    log_info "✅ Build concluído com sucesso!"
    docker images | grep sistema-estacionamento
}

# Comando deploy
deploy() {
    log_info "☸️  Iniciando deploy no K3s..."
    
    log_info "1️⃣  Deployando PostgreSQL..."
    kubectl apply -f kubernetes/postgres.yaml
    sleep 5
    
    log_info "2️⃣  Deployando RabbitMQ..."
    kubectl apply -f kubernetes/rabbitmq.yaml
    sleep 10
    
    log_info "3️⃣  Deployando API (Publisher)..."
    kubectl apply -f kubernetes/publisher.yaml
    sleep 5
    
    log_info "4️⃣  Deployando Subscriber (Worker)..."
    kubectl apply -f kubernetes/subscriber.yaml
    sleep 5
    
    log_info "✅ Deploy concluído!"
    log_info "Aguardando pods ficarem prontos..."
    kubectl wait --for=condition=ready pod -l app=postgres --timeout=60s || log_warn "PostgreSQL não ficou pronto a tempo"
    kubectl wait --for=condition=ready pod -l app=rabbitmq --timeout=60s || log_warn "RabbitMQ não ficou pronto a tempo"
    kubectl wait --for=condition=ready pod -l app=publisher --timeout=60s || log_warn "API não ficou pronta a tempo"
    
    log_info "🎉 Todos os serviços estão rodando!"
    status
}

# Comando status
status() {
    log_info "📊 Status dos pods..."
    kubectl get pods -o wide
    
    echo ""
    log_info "📊 Status dos services..."
    kubectl get svc
    
    echo ""
    log_info "Endpoints de acesso:"
    echo "  API (FastAPI): http://localhost:30000"
    echo "  Swagger Docs:  http://localhost:30000/docs"
    echo "  RabbitMQ (port-forward necessário): http://localhost:15672"
}

# Comando logs
logs() {
    if [ -z "$1" ]; then
        log_error "Especifique um pod ou deployment"
        echo "Exemplos: $0 logs postgres-deployment"
        echo "          $0 logs rabbitmq-deployment"
        echo "          $0 logs publisher-deployment"
        echo "          $0 logs subscriber-deployment"
        exit 1
    fi
    
    log_info "Logs de $1..."
    kubectl logs -f deployment/$1
}

# Comando clean
clean() {
    log_warn "⚠️  Removendo todos os deployments e services..."
    read -p "Tem certeza? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        kubectl delete -f kubernetes/ --ignore-not-found=true
        log_info "✅ Cleanup concluído!"
    else
        log_info "Cancelado."
    fi
}

# Comando portforward
portforward() {
    log_info "🔌 Abrindo port-forward para RabbitMQ (porta 15672)..."
    log_info "Acesse: http://localhost:15672"
    log_info "Credenciais: admin / admin"
    kubectl port-forward svc/rabbitmq 15672:15672
}

# Comando test
test_endpoints() {
    log_info "🧪 Testando endpoints..."
    
    # Testar API
    log_info "Testando API em http://localhost:30000..."
    if curl -s http://localhost:30000/docs > /dev/null; then
        log_info "✅ API está respondendo"
    else
        log_error "❌ API não está respondendo"
    fi
    
    # Teste de criação de carro
    log_info "Criando um carro de teste..."
    curl -X POST http://localhost:30000/api/cars \
      -H "Content-Type: application/json" \
      -d '{
        "placa": "TEST1234",
        "marca": "Test",
        "modelo": "Model"
      }' || log_error "Falha ao criar carro"
    
    log_info "Listando carros..."
    curl http://localhost:30000/api/cars || log_error "Falha ao listar carros"
}

# Main
main() {
    local cmd="${1:-help}"
    
    case "$cmd" in
        build)
            build
            ;;
        deploy)
            build
            deploy
            ;;
        status)
            status
            ;;
        logs)
            logs "$2"
            ;;
        clean)
            clean
            ;;
        portforward)
            portforward
            ;;
        test)
            test_endpoints
            ;;
        help)
            echo "Uso: $0 <comando> [opções]"
            echo ""
            echo "Comandos:"
            echo "  build          — Build da imagem Docker"
            echo "  deploy         — Deploy completo (build + deploy)"
            echo "  status         — Status dos pods e services"
            echo "  logs <pod>     — Mostra logs de um deployment"
            echo "  clean          — Remove todos os deployments"
            echo "  portforward    — Abre port-forward para RabbitMQ"
            echo "  test           — Testa os endpoints da API"
            echo "  help           — Mostra esta mensagem"
            ;;
        *)
            log_error "Comando desconhecido: $cmd"
            echo "Use '$0 help' para ver os comandos disponíveis"
            exit 1
            ;;
    esac
}

main "$@"
