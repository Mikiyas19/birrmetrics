package email

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

func TestMailjetMailerSendsVerificationEmail(t *testing.T) {
	mailer := NewMailjetMailer(
		"test-api-key",
		"test-api-secret",
		"BirrMetrics <sender@example.com>",
		"BirrMetrics",
	)
	mailer.client = &http.Client{Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
		if req.Method != http.MethodPost {
			t.Errorf("method = %q, want POST", req.Method)
		}
		if req.URL.String() != mailjetSendURL {
			t.Errorf("URL = %q, want %q", req.URL, mailjetSendURL)
		}
		username, password, ok := req.BasicAuth()
		if !ok || username != "test-api-key" || password != "test-api-secret" {
			t.Errorf("BasicAuth() = (%q, %q, %v), want configured credentials", username, password, ok)
		}

		var payload struct {
			Messages []struct {
				From struct {
					Email string `json:"Email"`
					Name  string `json:"Name"`
				} `json:"From"`
				To []struct {
					Email string `json:"Email"`
				} `json:"To"`
				Subject  string `json:"Subject"`
				TextPart string `json:"TextPart"`
			} `json:"Messages"`
		}
		if err := json.NewDecoder(req.Body).Decode(&payload); err != nil {
			t.Fatalf("decode request payload: %v", err)
		}
		if len(payload.Messages) != 1 {
			t.Fatalf("message count = %d, want 1", len(payload.Messages))
		}
		message := payload.Messages[0]
		if message.From.Email != "sender@example.com" || message.From.Name != "BirrMetrics" {
			t.Errorf("sender = %+v, want configured sender", message.From)
		}
		if len(message.To) != 1 || message.To[0].Email != "user@example.com" {
			t.Errorf("recipients = %+v, want user@example.com", message.To)
		}
		if message.Subject != "Verify your email" {
			t.Errorf("subject = %q, want Verify your email", message.Subject)
		}
		if !strings.Contains(message.TextPart, "123456") {
			t.Errorf("message does not contain verification code")
		}

		return &http.Response{
			StatusCode: http.StatusOK,
			Body:       io.NopCloser(strings.NewReader(`{"Messages":[{"Status":"success"}]}`)),
			Header:     make(http.Header),
		}, nil
	})}

	if err := mailer.SendCode(
		context.Background(),
		"user@example.com",
		"Verify your email",
		"123456",
	); err != nil {
		t.Fatalf("SendCode() error = %v", err)
	}
}

func TestMailjetMailerReturnsProviderError(t *testing.T) {
	mailer := NewMailjetMailer("test-api-key", "test-api-secret", "sender@example.com", "")
	mailer.client = &http.Client{Transport: roundTripFunc(func(*http.Request) (*http.Response, error) {
		return &http.Response{
			StatusCode: http.StatusUnauthorized,
			Body:       io.NopCloser(strings.NewReader(`{"ErrorMessage":"Invalid API key"}`)),
			Header:     make(http.Header),
		}, nil
	})}

	err := mailer.SendCode(
		context.Background(),
		"user@example.com",
		"Verify your email",
		"123456",
	)
	if err == nil || !strings.Contains(err.Error(), "HTTP 401") {
		t.Fatalf("SendCode() error = %v, want HTTP 401 provider error", err)
	}
}

func TestMailjetMailerRejectsUnsuccessfulMessageResponse(t *testing.T) {
	mailer := NewMailjetMailer("test-api-key", "test-api-secret", "sender@example.com", "")
	mailer.client = &http.Client{Transport: roundTripFunc(func(*http.Request) (*http.Response, error) {
		return &http.Response{
			StatusCode: http.StatusOK,
			Body:       io.NopCloser(strings.NewReader(`{"Messages":[{"Status":"error"}]}`)),
			Header:     make(http.Header),
		}, nil
	})}

	err := mailer.SendCode(
		context.Background(),
		"user@example.com",
		"Verify your email",
		"123456",
	)
	if err == nil || !strings.Contains(err.Error(), "did not accept the email") {
		t.Fatalf("SendCode() error = %v, want unsuccessful message error", err)
	}
}
