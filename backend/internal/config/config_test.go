package config

import "testing"

func TestLoadConfigUsesPlatformPortBeforeAppPort(t *testing.T) {
	t.Setenv("PORT", "10000")
	t.Setenv("APP_PORT", "8080")

	if got := LoadConfig().Port; got != "10000" {
		t.Fatalf("Port = %q, want %q", got, "10000")
	}
}

func TestLoadConfigFallsBackToAppPort(t *testing.T) {
	t.Setenv("PORT", "")
	t.Setenv("APP_PORT", "9090")

	if got := LoadConfig().Port; got != "9090" {
		t.Fatalf("Port = %q, want %q", got, "9090")
	}
}
