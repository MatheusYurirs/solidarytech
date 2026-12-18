# 2. Fundação DevOps (Fases 1 a 4)

| Disciplina | O que foi feito |
|---|---|
| Docker e Kubernetes | Dockerfiles multi-stage e não-root; EKS 1.35; Deployments com probes, `requests`/`limits`, HPA e PDB no `donation-service`; Pod Security `restricted` |
| IaC (Terraform) | Módulos `network`, `eks`, `rds`, `dynamodb`, `sqs`, `ecr`; tags obrigatórias validadas no código; sem recurso criado no console |
| CI/CD e DevSecOps | 3 workflows: testes → lint → SAST (gosec/bandit) e SCA (Trivy fs) → build → Trivy na imagem → ECR → atualiza o GitOps; **falham em CRITICAL** |
| GitOps | ArgoCD com app-of-apps (12 Applications), sync automático, prune e selfHeal; validação dos manifestos no CI do repo GitOps |
| Observabilidade e APM | Prometheus, Loki e Grafana (Helm via ArgoCD); OpenTelemetry nos 3 serviços; New Relic com Distributed Tracing e Service Map |
