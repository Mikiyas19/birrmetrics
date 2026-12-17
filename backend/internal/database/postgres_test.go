package database

import "testing"

func TestRequiresTLS(t *testing.T) {
	tests := []struct {
		name  string
		dbURL string
		want  bool
	}{
		{
			name:  "Neon URL",
			dbURL: "postgresql://user:password@example.neon.tech/birrmetrics?sslmode=require&channel_binding=require",
			want:  true,
		},
		{
			name:  "key-value URL",
			dbURL: "host=localhost port=5432 dbname=birrmetrics sslmode=disable",
			want:  false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := requiresTLS(tt.dbURL); got != tt.want {
				t.Fatalf("requiresTLS() = %v, want %v", got, tt.want)
			}
		})
	}
}
