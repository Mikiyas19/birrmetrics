package service

import (
	"regexp"
	"strings"
	"testing"

	"github.com/birrmetrics/birrmetrics-api/internal/email"
)

func TestGenerateEmailCodeIsSixDigits(t *testing.T) {
	code, err := generateEmailCode()
	if err != nil {
		t.Fatal(err)
	}
	if !regexp.MustCompile(`^\d{6}$`).MatchString(code) {
		t.Fatalf("generated code %q is not six digits", code)
	}
}

func TestHashCodeIsScopedToPurposeAndUser(t *testing.T) {
	service := &UserService{codeSecret: []byte("test-secret")}
	hash := service.hashCode("verify_email", 7, "012345")

	if hash == service.hashCode("reset_password", 7, "012345") {
		t.Fatal("same code and user must hash differently for different purposes")
	}
	if hash == service.hashCode("verify_email", 8, "012345") {
		t.Fatal("same code and purpose must hash differently for different users")
	}
	if hash == (&UserService{codeSecret: []byte("other-secret")}).hashCode(
		"verify_email",
		7,
		"012345",
	) {
		t.Fatal("code hashes must depend on the server secret")
	}
}

func TestNormalizeEmail(t *testing.T) {
	email, err := normalizeEmail("  User@Example.com ")
	if err != nil {
		t.Fatal(err)
	}
	if email != "user@example.com" {
		t.Fatalf("got %q, want normalized email", email)
	}
	if _, err := normalizeEmail("not-an-email"); err == nil {
		t.Fatal("expected invalid email to be rejected")
	}
}

func TestEmailConfigurationRequiresDedicatedSecret(t *testing.T) {
	mailer := email.NewSMTPMailer(
		"smtp.example.com",
		"587",
		"sender@example.com",
		"password",
		"sender@example.com",
		"BirrMetrics",
	)
	if (&UserService{
		mailer:     mailer,
		codeSecret: []byte(strings.Repeat("x", 31)),
	}).emailConfigured() {
		t.Fatal("email should be disabled when the code secret is shorter than 32 bytes")
	}
	if !(&UserService{
		mailer:     mailer,
		codeSecret: []byte(strings.Repeat("x", 32)),
	}).emailConfigured() {
		t.Fatal("email should be enabled with a configured sender and 32-byte secret")
	}
}
