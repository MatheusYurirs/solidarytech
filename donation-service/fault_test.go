package main

import "testing"

func TestFaultDisabledByDefault(t *testing.T) {
	t.Setenv("FAULT_ERROR_PERCENT", "")
	f := newFaultInjectorFromEnv()
	for i := 0; i < 1000; i++ {
		if f.shouldFail() {
			t.Fatal("injeção desligada não pode falhar")
		}
	}
}

func TestFaultInvalidValueKeepsDisabled(t *testing.T) {
	for _, v := range []string{"abc", "-5", "101", "50%"} {
		t.Setenv("FAULT_ERROR_PERCENT", v)
		if newFaultInjectorFromEnv().percent != 0 {
			t.Fatalf("valor inválido %q deveria manter a injeção desligada", v)
		}
	}
}

func TestFaultPercentIsExact(t *testing.T) {
	for _, p := range []string{"1", "10", "50", "100"} {
		t.Setenv("FAULT_ERROR_PERCENT", p)
		f := newFaultInjectorFromEnv()
		fails := 0
		for i := 0; i < 1000; i++ {
			if f.shouldFail() {
				fails++
			}
		}
		want := map[string]int{"1": 10, "10": 100, "50": 500, "100": 1000}[p]
		if fails != want {
			t.Fatalf("FAULT_ERROR_PERCENT=%s: esperava %d falhas em 1000, veio %d", p, want, fails)
		}
	}
}

func TestFaultNilIsSafe(t *testing.T) {
	var f *faultInjector
	if f.shouldFail() {
		t.Fatal("injetor nil não pode falhar")
	}
}
