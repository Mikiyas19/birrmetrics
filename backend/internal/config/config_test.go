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

func TestLoadConfigReadsMailjetSettings(t *testing.T) {
	t.Setenv("MAILJET_API_KEY", "test-api-key")
	t.Setenv("MAILJET_API_SECRET", "test-api-secret")
	t.Setenv("EMAIL_FROM", "sender@example.com")
	t.Setenv("EMAIL_FROM_NAME", "BirrMetrics")

	cfg := LoadConfig()
	if cfg.MailjetAPIKey != "test-api-key" {
		t.Fatalf("MailjetAPIKey = %q, want configured key", cfg.MailjetAPIKey)
	}
	if cfg.MailjetAPISecret != "test-api-secret" {
		t.Fatalf("MailjetAPISecret = %q, want configured secret", cfg.MailjetAPISecret)
	}
	if cfg.EmailFrom != "sender@example.com" {
		t.Fatalf("EmailFrom = %q, want sender@example.com", cfg.EmailFrom)
	}
	if cfg.EmailFromName != "BirrMetrics" {
		t.Fatalf("EmailFromName = %q, want BirrMetrics", cfg.EmailFromName)
	}
}
