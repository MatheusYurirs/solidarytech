package main

import (
	"log"
	"os"
	"strconv"
	"strings"
	"sync/atomic"
)

// Injeção de falha controlada, usada na demonstração de SRE: faz uma fração dos
// POST /donations responder 503, para mostrar o error budget sendo consumido e o
// alerta de burn rate disparando.
//
// Desligada por padrão. Liga pela variável FAULT_ERROR_PERCENT (0 a 100) no
// Deployment do repo GitOps: o commit muda o pod template, o ArgoCD reinicia os
// pods e o rollback é um "git revert". Nada é alterado manualmente no cluster.
//
// É determinística (contador, sem número aleatório): com 50, exatamente uma a
// cada duas doações falha, e as falhas ficam distribuídas de forma uniforme.
type faultInjector struct {
	percent uint64
	counter atomic.Uint64
}

func newFaultInjectorFromEnv() *faultInjector {
	raw := strings.TrimSpace(os.Getenv("FAULT_ERROR_PERCENT"))
	if raw == "" || raw == "0" {
		return &faultInjector{}
	}
	p, err := strconv.ParseUint(raw, 10, 64)
	if err != nil || p > 100 {
		log.Printf("FAULT_ERROR_PERCENT inválido (%q): injeção de falha desligada", raw)
		return &faultInjector{}
	}
	log.Printf("ATENÇÃO: injeção de falha LIGADA: %d%% dos POST /donations vão responder 503", p)
	return &faultInjector{percent: p}
}

// shouldFail decide se a requisição atual deve falhar. Seguro para uso concorrente.
func (f *faultInjector) shouldFail() bool {
	if f == nil || f.percent == 0 {
		return false
	}
	n := f.counter.Add(1)
	return (n*f.percent)/100 != ((n-1)*f.percent)/100
}
