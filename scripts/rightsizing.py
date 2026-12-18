#!/usr/bin/env python3
"""Rightsizing (FinOps, Etapa 6): compara o consumo REAL de CPU/memória (Prometheus) com os
requests/limits declarados e sugere novos valores para os manifestos do repo GitOps.

Uso (com o cluster de pé e depois de um teste de carga, ex.: scripts/load-test.sh):
    kubectl -n observability port-forward svc/prometheus-server 9090:80 &
    python scripts/rightsizing.py                       # janela padrão: 1h
    python scripts/rightsizing.py --window 6h --out docs/evidencias/finops-rightsizing.md

Regras (documentadas em docs/finops/README.md):
    CPU request    = p95 do uso x 1,2   (mínimo 25m)       -> paga pelo uso típico, com folga
    CPU limit      = máx(pico x 1,5, request x 2, 200m)    -> absorve picos e o boot sem estrangular
    Memória request= pico do working set x 1,2 (mín 32Mi)  -> memória não é comprimível
    Memória limit  = request x 1,5 (mínimo 64Mi)           -> protege o nó de vazamento (OOMKill)
    Pisos: abaixo deles o HPA (70% do request) escalaria com ruído e o boot ficaria lento.
Só usa a biblioteca padrão do Python.
"""
import argparse
import datetime
import json
import math
import sys
import urllib.parse
import urllib.request

SEL = 'namespace="{ns}", container!="", container!="POD"'


def query(prom, promql):
    url = f"{prom}/api/v1/query?" + urllib.parse.urlencode({"query": promql})
    # URL vem do argumento --prom (Prometheus via port-forward), não de entrada externa.
    with urllib.request.urlopen(url, timeout=30) as r:  # nosec B310
        data = json.load(r)
    return {s["metric"].get("container", "?"): float(s["value"][1]) for s in data["data"]["result"]}


def up(value, step):
    return max(step, math.ceil(value / step) * step)


def cpu_m(cores):
    return f"{round(cores * 1000)}m" if cores is not None else "-"


def mem_mi(b):
    return f"{round(b / 2**20)}Mi" if b is not None else "-"


def main():
    # Windows: o console cp1252 não imprime "→"; força UTF-8 na saída.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--prom", default="http://localhost:9090")
    p.add_argument("--namespace", default="solidarytech")
    p.add_argument("--window", default="1h", help="janela de análise (ex.: 30m, 1h, 6h)")
    p.add_argument("--out", help="grava a tabela em Markdown neste arquivo (evidência)")
    a = p.parse_args()
    sel = SEL.format(ns=a.namespace)
    w = a.window

    q = {
        "cpu_p95": f"max by (container) (quantile_over_time(0.95, sum by (pod, container) "
                   f"(rate(container_cpu_usage_seconds_total{{{sel}}}[5m]))[{w}:1m]))",
        "cpu_max": f"max by (container) (max_over_time(sum by (pod, container) "
                   f"(rate(container_cpu_usage_seconds_total{{{sel}}}[5m]))[{w}:1m]))",
        "mem_max": f"max by (container) (max_over_time(container_memory_working_set_bytes{{{sel}}}[{w}]))",
        "cpu_req": f'max by (container) (kube_pod_container_resource_requests{{namespace="{a.namespace}", resource="cpu"}})',
        "cpu_lim": f'max by (container) (kube_pod_container_resource_limits{{namespace="{a.namespace}", resource="cpu"}})',
        "mem_req": f'max by (container) (kube_pod_container_resource_requests{{namespace="{a.namespace}", resource="memory"}})',
        "mem_lim": f'max by (container) (kube_pod_container_resource_limits{{namespace="{a.namespace}", resource="memory"}})',
    }
    try:
        r = {k: query(a.prom, v) for k, v in q.items()}
    except OSError as e:
        sys.exit(f"Prometheus inacessível em {a.prom} ({e}). Rode o port-forward (ver docstring).")

    containers = sorted(set(r["cpu_p95"]) | set(r["mem_max"]))
    if not containers:
        sys.exit("Sem dados de uso. O cluster está de pé? Rodou um teste de carga na janela?")

    head = ("| Container | CPU p95 / pico | CPU req→novo | CPU lim→novo | Mem pico | Mem req→novo | Mem lim→novo | Avaliação |\n"
            "|---|---|---|---|---|---|---|---|")
    rows, saving_cpu, saving_mem = [], 0.0, 0.0
    for c in containers:
        p95, peak, mem = r["cpu_p95"].get(c, 0), r["cpu_max"].get(c, 0), r["mem_max"].get(c, 0)
        n_cpu_req = max(up(p95 * 1.2, 0.005), 0.025)
        n_cpu_lim = max(up(max(peak * 1.5, n_cpu_req * 2), 0.010), 0.200)
        n_mem_req = up(max(mem * 1.2, 32 * 2**20), 16 * 2**20)
        n_mem_lim = max(up(n_mem_req * 1.5, 16 * 2**20), 64 * 2**20)
        cur = {k: r[k].get(c) for k in ("cpu_req", "cpu_lim", "mem_req", "mem_lim")}
        notes = []
        if cur["cpu_req"] and cur["cpu_req"] > 2 * n_cpu_req:
            notes.append("CPU superdimensionada")
        if cur["mem_req"] and cur["mem_req"] > 2 * n_mem_req:
            notes.append("memória superdimensionada")
        if cur["mem_lim"] and mem > 0.8 * cur["mem_lim"]:
            notes.append("⚠ memória perto do limit (risco de OOMKill)")
        if cur["cpu_lim"] and peak > 0.8 * cur["cpu_lim"]:
            notes.append("⚠ CPU perto do limit (throttling)")
        saving_cpu += (cur["cpu_req"] or 0) - n_cpu_req
        saving_mem += (cur["mem_req"] or 0) - n_mem_req
        rows.append(f"| {c} | {cpu_m(p95)} / {cpu_m(peak)} | {cpu_m(cur['cpu_req'])}→**{cpu_m(n_cpu_req)}** | "
                    f"{cpu_m(cur['cpu_lim'])}→**{cpu_m(n_cpu_lim)}** | {mem_mi(mem)} | "
                    f"{mem_mi(cur['mem_req'])}→**{mem_mi(n_mem_req)}** | {mem_mi(cur['mem_lim'])}→**{mem_mi(n_mem_lim)}** | "
                    f"{'; '.join(notes) or 'ok'} |")

    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    md = "\n".join([
        f"# Rightsizing: namespace `{a.namespace}`, janela {w} ({now})", "",
        "Valores por pod (réplica). Fonte: Prometheus (cAdvisor + kube-state-metrics).", "",
        head, *rows, "",
        f"Diferença de requests por réplica (atual − sugerido): CPU {cpu_m(saving_cpu)}, memória {mem_mi(saving_mem)}.",
        "Positivo = sobra liberada no nó; negativo = estava subdimensionado.", "",
        "Aplicar: editar `resources` em `solidarytech-gitops/apps/<serviço>/deployment.yaml` e commitar (o ArgoCD aplica).",
        "Atenção: o HPA do donation-service escala por % do CPU request; reduzir o request faz escalar mais cedo.",
    ])
    print(md)
    if a.out:
        with open(a.out, "w", encoding="utf-8") as f:
            f.write(md + "\n")
        print(f"\n✓ Gravado em {a.out}")


if __name__ == "__main__":
    main()
