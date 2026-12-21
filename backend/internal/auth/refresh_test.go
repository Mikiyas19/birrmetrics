package auth

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/birrmetrics/birrmetrics-api/internal/config"
)

func TestRefreshIssuesAccessToken(t *testing.T) {
	cfg := &config.Config{
		JWTAccessSecret:  "access-secret",
		JWTRefreshSecret: "refresh-secret",
		JWTAccessTTL:     "15m",
	}
	refreshToken, err := GenerateToken(42, "user@example.com", cfg.JWTRefreshSecret, time.Hour)
	if err != nil {
		t.Fatal(err)
	}

	body := `{"refresh_token":"` + refreshToken + `"}`
	request := httptest.NewRequest(http.MethodPost, "/auth/refresh", strings.NewReader(body))
	recorder := httptest.NewRecorder()
	(&Handler{cfg: cfg}).Refresh(recorder, request)

	if recorder.Code != http.StatusOK {
		t.Fatalf("expected status %d, got %d: %s", http.StatusOK, recorder.Code, recorder.Body)
	}

	var response struct {
		AccessToken string `json:"access_token"`
	}
	if err := json.Unmarshal(recorder.Body.Bytes(), &response); err != nil {
		t.Fatal(err)
	}
	claims, err := ParseToken(response.AccessToken, cfg.JWTAccessSecret)
	if err != nil {
		t.Fatalf("expected valid access token: %v", err)
	}
	if claims.UserID != 42 || claims.Email != "user@example.com" {
		t.Fatalf("unexpected access token claims: %+v", claims)
	}
}

func TestRefreshRejectsInvalidToken(t *testing.T) {
	cfg := &config.Config{
		JWTAccessSecret:  "access-secret",
		JWTRefreshSecret: "refresh-secret",
		JWTAccessTTL:     "15m",
	}
	accessToken, err := GenerateToken(42, "user@example.com", cfg.JWTAccessSecret, time.Hour)
	if err != nil {
		t.Fatal(err)
	}

	body := `{"refresh_token":"` + accessToken + `"}`
	request := httptest.NewRequest(http.MethodPost, "/auth/refresh", strings.NewReader(body))
	recorder := httptest.NewRecorder()
	(&Handler{cfg: cfg}).Refresh(recorder, request)

	if recorder.Code != http.StatusUnauthorized {
		t.Fatalf("expected status %d, got %d: %s", http.StatusUnauthorized, recorder.Code, recorder.Body)
	}
}
