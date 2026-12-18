"""Gera docs/arquitetura/solidarytech-aws.drawio (draw.io, ícones oficiais AWS).
Uso: python docs/arquitetura/gerar_drawio.py
Abra o .drawio em app.diagrams.net ou na extensão "Draw.io Integration" do VS Code.
"""
from html import escape
from pathlib import Path

PTS = "points=[[0,0,0],[0.25,0,0],[0.5,0,0],[0.75,0,0],[1,0,0],[0,1,0],[0.25,1,0],[0.5,1,0],[0.75,1,0],[1,1,0],[0,0.25,0],[0,0.5,0],[0,0.75,0],[1,0.25,0],[1,0.5,0],[1,0.75,0]];"
COMPUTE, DB, NET, INTEG, STORE, SEC, MGMT = "#ED7100", "#C925D1", "#8C4FFF", "#E7157B", "#7AA116", "#DD344C", "#E7157B"


class Page:
    def __init__(self, name):
        self.name, self.cells, self.n = name, [], 1

    def _id(self):
        self.n += 1
        return f"c{self.n}"

    def _add(self, label, style, x, y, w, h, vertex=True, extra="", src=None, tgt=None, pts=None):
        i = self._id()
        a = f'id="{i}" value="{escape(label, quote=True)}" style="{escape(style, quote=True)}" parent="1"'
        if vertex:
            self.cells.append(f'<mxCell {a} vertex="1"><mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/></mxCell>')
        else:
            geo = '<mxGeometry relative="1" as="geometry"/>' if not pts else \
                '<mxGeometry relative="1" as="geometry"><Array as="points">' + "".join(f'<mxPoint x="{px}" y="{py}"/>' for px, py in pts) + "</Array></mxGeometry>"
            self.cells.append(f'<mxCell {a} edge="1" source="{src}" target="{tgt}">{geo}</mxCell>')
        return i

    def group(self, label, icon, stroke, fill, font, x, y, w, h, dashed=0):
        st = (PTS.replace("],[", "],[") + "outlineConnect=0;gradientColor=none;html=1;whiteSpace=wrap;fontSize=12;fontStyle=0;container=0;"
              f"pointerEvents=0;collapsible=0;recursiveResize=0;shape=mxgraph.aws4.group;grIcon=mxgraph.aws4.{icon};"
              f"strokeColor={stroke};fillColor={fill};verticalAlign=top;align=left;spacingLeft=30;fontColor={font};dashed={dashed};")
        return self._add(label, st, x, y, w, h)

    def res(self, label, icon, color, x, y, s=56):
        st = (PTS + f"sketch=0;outlineConnect=0;fontColor=#232F3E;fillColor={color};strokeColor=#ffffff;dashed=0;"
              "verticalLabelPosition=bottom;verticalAlign=top;align=center;html=1;fontSize=11;fontStyle=0;aspect=fixed;"
              f"shape=mxgraph.aws4.resourceIcon;resIcon=mxgraph.aws4.{icon};")
        return self._add(label, st, x, y, s, s)

    def shape(self, label, shape, color, x, y, s=56):
        st = (f"sketch=0;outlineConnect=0;fontColor=#232F3E;gradientColor=none;fillColor={color};strokeColor=none;dashed=0;"
              "verticalLabelPosition=bottom;verticalAlign=top;align=center;html=1;fontSize=11;fontStyle=0;aspect=fixed;"
              f"pointerEvents=1;shape=mxgraph.aws4.{shape};")
        return self._add(label, st, x, y, s, s)

    def box(self, label, x, y, w, h, fill="#FFFFFF", stroke="#232F3E", font="#232F3E", bold=False, size=11, dashed=0):
        st = (f"rounded=1;whiteSpace=wrap;html=1;arcSize=12;fillColor={fill};strokeColor={stroke};fontColor={font};"
              f"fontSize={size};fontStyle={1 if bold else 0};dashed={dashed};strokeWidth=1.5;")
        return self._add(label, st, x, y, w, h)

    def text(self, label, x, y, w, h, size=11, color="#232F3E", bold=False, align="left"):
        st = f"text;html=1;strokeColor=none;fillColor=none;align={align};verticalAlign=middle;whiteSpace=wrap;fontSize={size};fontColor={color};fontStyle={1 if bold else 0};"
        return self._add(label, st, x, y, w, h)

    def edge(self, src, tgt, label="", color="#232F3E", dashed=0, pts=None, width=1.5):
        st = (f"edgeStyle=orthogonalEdgeStyle;rounded=1;orthogonalLoop=1;jettySize=auto;html=1;strokeColor={color};strokeWidth={width};"
              f"endArrow=block;endFill=1;fontSize=10;fontColor={color};labelBackgroundColor=#FFFFFF;dashed={dashed};")
        return self._add(label, st, 0, 0, 0, 0, vertex=False, src=src, tgt=tgt, pts=pts)

    def xml(self, idx):
        body = "".join(self.cells)
        return (f'<diagram id="p{idx}" name="{escape(self.name)}"><mxGraphModel dx="1400" dy="900" grid="1" gridSize="10" guides="1" '
                'tooltips="1" connect="1" arrows="1" fold="1" page="1" pageScale="1" pageWidth="2200" pageHeight="1300" math="0" shadow="0">'
                f'<root><mxCell id="0"/><mxCell id="1" parent="0"/>{body}</root></mxGraphModel></diagram>')


def pagina_arquitetura():
    p = Page("1. Arquitetura AWS")
    p.text("SolidaryTech — Arquitetura da solução (AWS Academy · Terraform + GitOps)", 20, 4, 1200, 30, size=18, bold=True)
    # Externos (esquerda)
    users = p.shape("Doadores, ONGs<br>e voluntários", "users", "#232F3E", 40, 520, 64)
    gh = p.box("<b>GitHub</b><br>solidarytech (código, infra)<br>solidarytech-gitops (manifestos)", 20, 45, 220, 70, fill="#24292F", stroke="#24292F", font="#FFFFFF")
    gha = p.box("<b>GitHub Actions</b><br>test · lint · SAST/SCA<br>build · Trivy (falha em CRITICAL)", 20, 170, 220, 70, fill="#2D6A4F", stroke="#2D6A4F", font="#FFFFFF")
    nr = p.box("<b>New Relic</b> (APM)<br>Traces · Service Map<br>AIOps (anomalias) · e-mail", 20, 750, 220, 70, fill="#1CE783", stroke="#1D252C", font="#1D252C")
    tf = p.box("<b>Terraform</b> (módulos)<br>tags: Project, Environment,<br>CostCenter · provisiona tudo<br>(sem clique no console)", 20, 930, 220, 70, fill="#7B42BC", stroke="#7B42BC", font="#FFFFFF")

    p.group("AWS Cloud (conta AWS Academy · LabRole)", "group_aws_cloud_alt", "#232F3E", "none", "#232F3E", 270, 40, 1900, 1160)
    p.group("Região primária: us-east-1 (Production)", "group_region", "#00A4A6", "none", "#147EBA", 290, 90, 1450, 1090, dashed=1)
    vpc = p.group("VPC solidarytech 10.0.0.0/16", "group_vpc2", "#8C4FFF", "none", "#8C4FFF", 310, 140, 1010, 1020)
    p.group("Subnets públicas (2 AZ)", "group_security_group", "#7AA116", "#F2F6E8", "#248814", 330, 180, 190, 960)
    p.group("Subnets privadas (2 AZ)", "group_security_group", "#00A4A6", "#E6F6F7", "#147EBA", 550, 180, 750, 960)

    p.shape("Internet Gateway", "internet_gateway", NET, 395, 215)
    nlb = p.shape("Network Load Balancer<br>(ingress-nginx)", "network_load_balancer", NET, 395, 395)
    p.shape("NAT Gateway", "nat_gateway", NET, 395, 640)
    p.shape("VPC Endpoint S3<br>(gratuito)", "endpoints", NET, 395, 860)

    p.group("EKS 1.35 · nós t3.medium (3, escala até 5)", "group_auto_scaling_group", "#ED7100", "#FFF8F0", "#ED7100", 570, 220, 430, 900)
    p.res("Amazon EKS", "eks", COMPUTE, 585, 250, 48)
    p.text("<b>ns solidarytech</b>", 770, 245, 200, 18)
    ing = p.box("ingress-nginx<br>/ngos · /donations · /volunteers", 585, 398, 150, 44, fill="#FFFFFF", stroke="#ED7100", size=10)
    ngo = p.box("ngo-service · Flask :8081", 770, 278, 210, 44, fill="#FFFFFF", stroke="#ED7100")
    don = p.box("<b>donation-service</b> (hot path)<br>Go :8082 · HPA 2–6 · PDB", 770, 398, 210, 44, fill="#FDECEC", stroke="#DD344C")
    vol = p.box("volunteer-service · Flask :8083", 770, 538, 210, 44, fill="#FFFFFF", stroke="#ED7100")
    p.text("Pods: requests/limits, não-root,<br>probes /health · imagens do ECR", 585, 462, 170, 40, size=10, color="#545B64")
    p.text("<b>ns argocd</b>", 585, 610, 200, 18)
    p.box("ArgoCD (app-of-apps, selfHeal)<br>observa o repo GitOps (develop)", 585, 634, 250, 44, fill="#FFFFFF", stroke="#EF7B4D", size=10)
    p.text("<b>ns observability</b>", 585, 712, 200, 18)
    otel = p.box("OTel Collector", 585, 770, 130, 30, fill="#FFFFFF", stroke="#6C8EBF")
    prom = p.box("Prometheus<br>+ regras de SLO", 740, 736, 130, 40, fill="#FFFFFF", stroke="#E6522C", size=10)
    loki = p.box("Loki (logs)", 585, 826, 130, 30, fill="#FFFFFF", stroke="#6C8EBF")
    graf = p.box("Grafana: Overview,<br>SLO e Error Budget", 740, 810, 130, 44, fill="#FFFFFF", stroke="#F46800", size=10)
    p.text("Rightsizing por métricas do Prometheus", 585, 900, 360, 20, size=10, color="#545B64")

    rds1 = p.res("RDS PostgreSQL 16<br>ngo-db", "rds", DB, 1060, 272, 56)
    rds2 = p.res("RDS PostgreSQL 16<br><b>donation-db</b><br>backup 7 dias", "rds", DB, 1060, 392, 56)
    p.text("SG: só o SG do cluster<br>acessa a porta 5432", 1130, 280, 170, 40, size=10, color="#545B64")

    # Serviços gerenciados (coluna direita da região)
    ecr = p.res("ECR (3 repos)<br>scan on push", "ecr", COMPUTE, 1400, 190)
    sqs = p.res("SQS donations<br>+ DLQ", "sqs", INTEG, 1400, 334)
    ddb = p.res("DynamoDB<br>SolidaryTechVolunteers (PITR)", "dynamodb", DB, 1400, 530)
    p.res("S3 tfstate<br>(versionado)", "s3", STORE, 1400, 700)
    p.res("KMS (chave do RDS)", "key_management_service", SEC, 1400, 840)
    p.res("CloudWatch<br>(ReplicaLag)", "cloudwatch_2", MGMT, 1400, 980)

    # Standby
    p.group("Região standby: us-west-2 (DR · Warm Standby)", "group_region", "#00A4A6", "none", "#147EBA", 1780, 90, 370, 1090, dashed=1)
    p.group("VPC 10.1.0.0/16", "group_vpc2", "#8C4FFF", "none", "#8C4FFF", 1800, 140, 330, 520)
    ecr2 = p.res("ECR (réplica)", "ecr", COMPUTE, 1830, 190)
    p.res("EKS (1 nó → escala<br>no failover)", "eks", COMPUTE, 1990, 190)
    rds3 = p.res("<b>donation-db</b><br>réplica cross-region<br>(promovida no failover)", "rds", DB, 1830, 467)
    p.res("ngo-db (vazio)", "rds", DB, 1990, 467)
    p.text("<b>Failover em 1 comando</b> — scripts/dr-failover.sh<br>1. terraform: promove a réplica<br>2. escala os nós<br>3. ArgoCD com imagens us-west-2<br>4. smoke test + RTO medido", 1810, 700, 330, 90, size=11)
    p.text("RPO ≤ 5 min · RTO ≤ 60 min<br>(dados de doações)", 1810, 810, 330, 40, size=12, color="#DD344C", bold=True)
    p.res("DynamoDB (vazio)", "dynamodb", DB, 1830, 900)
    p.res("SQS (vazio)", "sqs", INTEG, 1990, 900)
    p.res("S3 tfstate<br>(state do standby)", "s3", STORE, 1830, 1040)

    E = p.edge
    E(users, nlb, "1. HTTP", "#232F3E", pts=[(250, 552), (250, 423)])
    E(nlb, ing, "2.")
    E(ing, ngo, "", "#ED7100", pts=[(752, 420), (752, 300)]); E(ing, don, "", "#ED7100"); E(ing, vol, "", "#ED7100", pts=[(752, 420), (752, 560)])
    E(ngo, rds1, "SQL", "#C925D1"); E(don, rds2, "SQL", "#C925D1")
    E(don, sqs, "evento de doação", "#E7157B", pts=[(1010, 420), (1010, 362)])
    E(vol, ddb, "SDK", "#C925D1")
    E(vol, otel, "OTLP dos 3 serviços", "#6C8EBF", dashed=1, pts=[(1010, 560), (1010, 700), (650, 700)])
    E(otel, prom, "spanmetrics", "#6C8EBF"); E(otel, loki, "logs", "#6C8EBF"); E(graf, prom, "PromQL", "#F46800")
    E(otel, nr, "traces (OTLP)", "#1CA85E", dashed=1, pts=[(540, 785), (255, 785)])
    E(gha, gh, "atualiza a tag", "#2D6A4F", dashed=1)
    E(gha, ecr, "push da imagem (tag = SHA)", "#2D6A4F", pts=[(262, 205), (262, 68), (1428, 68)])
    E(rds2, rds3, "réplica assíncrona", "#DD344C", pts=[(1300, 420), (1300, 495), (1790, 495)], width=2.5)
    E(ecr, ecr2, "replicação do ECR", "#ED7100", dashed=1)
    E(tf, vpc, "", "#7B42BC", dashed=1, pts=[(284, 965), (284, 650)])
    return p


def pagina_fluxos():
    p = Page("2. Fluxos (CI/CD, GitOps, DR)")
    p.text("SolidaryTech — Fluxos de entrega, observabilidade e DR", 20, 8, 1200, 30, size=18, bold=True)
    # Linha 1: CI/CD + GitOps
    p.text("A. CI/CD DevSecOps e GitOps", 20, 50, 400, 24, size=14, bold=True, color="#2D6A4F")
    steps = ["git push<br>(develop)", "Testes + lint<br>pytest · go test<br>flake8 · go vet", "SAST/SCA<br>bandit · gosec<br>Trivy fs", "Build Docker<br>multi-stage<br>não-root",
             "Trivy na imagem<br><b>falha em CRITICAL</b>", "Push no ECR<br>tag = SHA", "yq atualiza a tag<br>no repo GitOps", "ArgoCD sincroniza<br>(selfHeal, prune)", "Pods no EKS<br>requests/limits"]
    ids, x = [], 20
    for i, s in enumerate(steps):
        fill = "#FDECEC" if "CRITICAL" in s else "#F0F7F3"
        ids.append(p.box(s, x, 90, 150, 70, fill=fill, stroke="#2D6A4F" if "CRITICAL" not in s else "#DD344C"))
        x += 200
    for a, b in zip(ids, ids[1:]):
        p.edge(a, b, "", "#2D6A4F")
    # Linha 2: Observabilidade
    p.text("B. Observabilidade, SLO e AIOps", 20, 210, 500, 24, size=14, bold=True, color="#147EBA")
    sv = p.box("ngo · donation · volunteer<br>(OpenTelemetry SDK)", 20, 260, 200, 70, fill="#FFF8F0", stroke="#ED7100")
    oc = p.box("OTel Collector<br>(gateway)", 290, 260, 150, 70, fill="#EAF1FB", stroke="#6C8EBF")
    pr = p.box("Prometheus<br>RED por spanmetrics<br>regras de SLO", 520, 220, 170, 70, fill="#FFFFFF", stroke="#E6522C")
    lk = p.box("Loki<br>logs", 520, 310, 170, 50, fill="#FFFFFF", stroke="#6C8EBF")
    nr = p.box("New Relic<br>traces · Service Map", 520, 380, 170, 50, fill="#E8FBF1", stroke="#1CA85E")
    gr = p.box("Grafana<br>Overview + <b>SLO / Error Budget</b>", 780, 220, 210, 70, fill="#FFF3E8", stroke="#F46800")
    al = p.box("Alertas multi-burn-rate<br>(SEV2: fast · SEV3: slow)", 780, 310, 210, 50, fill="#FDECEC", stroke="#DD344C")
    ai = p.box("<b>AIOps</b> — 3 condições Anomaly<br>erro · latência p95 · volume", 780, 380, 210, 50, fill="#E8FBF1", stroke="#1CA85E")
    inc = p.box("<b>Incidente</b><br>e-mail do workflow<br>→ ciclo ITSM", 1060, 300, 190, 70, fill="#FFFFFF", stroke="#232F3E")
    p.edge(sv, oc, "OTLP", "#147EBA")
    p.edge(oc, pr, "", "#147EBA", pts=[(480, 295), (480, 255)])
    p.edge(oc, lk, "", "#147EBA", pts=[(480, 295), (480, 335)])
    p.edge(oc, nr, "", "#147EBA", pts=[(480, 295), (480, 405)])
    p.edge(pr, gr, "", "#147EBA")
    p.edge(pr, al, "regras", "#147EBA", pts=[(735, 255), (735, 335)])
    p.edge(nr, ai, "baseline", "#147EBA")
    p.edge(al, inc, "", "#DD344C"); p.edge(ai, inc, "", "#1CA85E")
    # Linha 3: ciclo do incidente
    p.text("C. Ciclo de vida do incidente (docs/itsm)", 20, 470, 500, 24, size=14, bold=True, color="#DD344C")
    inc_steps = ["Detecção<br>AIOps / alerta", "Triagem<br>doador afetado?", "Severidade<br>SEV1/2/3", "Declaração<br>líder + comunicação", "Diagnóstico<br>SLO · traces · logs",
                 "Mitigação<br>git revert · escala · failover", "Validação<br>SLI normal", "Comunicação<br>encerramento", "Post-mortem<br>sem culpados · ações"]
    ids, x = [], 20
    for s in inc_steps:
        ids.append(p.box(s, x, 510, 150, 70, fill="#FFF5F5", stroke="#DD344C")); x += 200
    for a, b in zip(ids, ids[1:]):
        p.edge(a, b, "", "#DD344C")
    # Linha 4: DR
    p.text("D. Disaster Recovery — Warm Standby (opção B)", 20, 630, 600, 24, size=14, bold=True, color="#7B42BC")
    dr = ["Região primária cai<br>(declara o PCN)", "dr-failover.sh<br>1/4 terraform apply<br>promote_donation_db=true", "Réplica vira banco<br>independente<br>(RPO ≤ 5 min)", "2/4 escala os nós<br>do standby",
          "3/4 k8s-bootstrap standby<br>root-standby.yaml<br>imagens do ECR us-west-2", "4/4 smoke test<br>POST /donations<br>no NLB do standby", "RTO medido<br>(meta ≤ 60 min)"]
    ids, x = [], 20
    for s in dr:
        ids.append(p.box(s, x, 670, 175, 80, fill="#F4EEFA", stroke="#7B42BC")); x += 230
    for a, b in zip(ids, ids[1:]):
        p.edge(a, b, "", "#7B42BC")
    # Linha 5: FinOps
    p.text("E. FinOps", 20, 790, 400, 24, size=14, bold=True, color="#C77700")
    fo = ["Terraform: default_tags<br>+ validação (Project, Environment,<br>CostCenter) — falha sem elas", "check-tags.sh<br>evidência por região", "load-test.sh +<br>rightsizing.py<br>(p95/pico do Prometheus)",
          "Ajusta requests/limits<br>no GitOps (commit)", "Forecast ≈ US$ 440/mês<br>+ 6 recomendações<br>(S3 endpoint já feito)"]
    ids, x = [], 20
    for s in fo:
        ids.append(p.box(s, x, 830, 200, 80, fill="#FFF8E6", stroke="#C77700")); x += 260
    for a, b in zip(ids, ids[1:]):
        p.edge(a, b, "", "#C77700")
    return p


def main():
    pages = [pagina_arquitetura(), pagina_fluxos()]
    xml = '<mxfile host="app.diagrams.net" agent="gerar_drawio.py" version="24.0.0">' + "".join(pg.xml(i) for i, pg in enumerate(pages, 1)) + "</mxfile>"
    out = Path(__file__).parent / "solidarytech-aws.drawio"
    out.write_text(xml, encoding="utf-8")
    print("OK:", out, len(xml), "bytes")


if __name__ == "__main__":
    main()
