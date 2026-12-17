package database

import (
	"context"
	"crypto/tls"
	"log"
	"net/url"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func ConnectDB(dbUrl string) *pgxpool.Pool {
	// Parse the connection string (supports both URL and Key-Value formats)
	config, err := pgxpool.ParseConfig(dbUrl)
	if err != nil {
		log.Fatalf("Unable to parse DB URL: %v\n", err)
	}

	if requiresTLS(dbUrl) && config.ConnConfig.TLSConfig == nil {
		serverName := config.ConnConfig.Host
		if parsedURL, parseErr := url.Parse(dbUrl); parseErr == nil && parsedURL.Hostname() != "" {
			serverName = parsedURL.Hostname()
		}
		config.ConnConfig.TLSConfig = &tls.Config{
			MinVersion: tls.VersionTLS12,
			ServerName: serverName,
		}
	}

	// Set connection pool settings
	config.MaxConns = 25
	config.MinConns = 0
	config.MaxConnIdleTime = time.Minute * 4

	// Create the connection pool
	pool, err := pgxpool.NewWithConfig(context.Background(), config)
	if err != nil {
		log.Fatalf("Unable to create connection pool: %v\n", err)
	}

	// Ping the database to verify connection
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	if err := pool.Ping(ctx); err != nil {
		log.Fatalf("Database unreachable: %v\n", err)
	}

	log.Println("✅ Successfully connected to PostgreSQL database!")
	return pool
}

func requiresTLS(dbURL string) bool {
	if parsedURL, err := url.Parse(dbURL); err == nil {
		if sslMode := parsedURL.Query().Get("sslmode"); strings.EqualFold(sslMode, "require") || strings.EqualFold(sslMode, "verify-full") || strings.EqualFold(sslMode, "verify-ca") {
			return true
		}
	}

	return strings.Contains(strings.ToLower(dbURL), "sslmode=require") ||
		strings.Contains(strings.ToLower(dbURL), "sslmode=verify-full") ||
		strings.Contains(strings.ToLower(dbURL), "sslmode=verify-ca")
}
