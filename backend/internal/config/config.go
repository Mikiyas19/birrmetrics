package config

import (
	"log"
	"os"

	"github.com/joho/godotenv"
)

type Config struct {
	Port               string
	DBUrl              string
	JWTAccessSecret    string
	JWTRefreshSecret   string
	JWTAccessTTL       string
	JWTRefreshTTL      string
	CORSAllowedOrigins string
	EmailCodeSecret    string
	MailjetAPIKey      string
	MailjetAPISecret   string
	EmailFrom          string
	EmailFromName      string
	SMTPHost           string
	SMTPPort           string
	SMTPUsername       string
	SMTPPassword       string
	SMTPFrom           string
	SMTPFromName       string
}

func LoadConfig() *Config {
	// Try current directory first, then fall back to two folders up
	if err := godotenv.Load(); err != nil {
		if err2 := godotenv.Load("../../.env"); err2 != nil {
			log.Println("No .env file found, using environment variables")
		}
	}

	smtpUsername := getEnv("SMTP_USERNAME", "")
	port := getEnv("PORT", "")
	if port == "" {
		port = getEnv("APP_PORT", "8080")
	}
	smtpFrom := getEnv("SMTP_FROM", smtpUsername)
	smtpFromName := getEnv("SMTP_FROM_NAME", "BirrMetrics")
	return &Config{
		Port:               port,
		DBUrl:              getEnv("DB_URL", ""),
		JWTAccessSecret:    getEnv("JWT_ACCESS_SECRET", "dev-access-secret"),
		JWTRefreshSecret:   getEnv("JWT_REFRESH_SECRET", "dev-refresh-secret"),
		JWTAccessTTL:       getEnv("JWT_ACCESS_TTL", "15m"),
		JWTRefreshTTL:      getEnv("JWT_REFRESH_TTL", "720h"),
		CORSAllowedOrigins: getEnv("CORS_ALLOWED_ORIGINS", "*"),
		EmailCodeSecret:    getEnv("EMAIL_CODE_SECRET", ""),
		MailjetAPIKey:      getEnv("MAILJET_API_KEY", ""),
		MailjetAPISecret:   getEnv("MAILJET_API_SECRET", ""),
		EmailFrom:          getEnv("EMAIL_FROM", smtpFrom),
		EmailFromName:      getEnv("EMAIL_FROM_NAME", smtpFromName),
		SMTPHost:           getEnv("SMTP_HOST", ""),
		SMTPPort:           getEnv("SMTP_PORT", "587"),
		SMTPUsername:       smtpUsername,
		SMTPPassword:       getEnv("SMTP_PASSWORD", ""),
		SMTPFrom:           smtpFrom,
		SMTPFromName:       smtpFromName,
	}
}

func getEnv(key, fallback string) string {
	if v, ok := os.LookupEnv(key); ok {
		return v
	}
	return fallback
}
