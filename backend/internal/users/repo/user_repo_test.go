package repo

import (
	"errors"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"
)

func TestIsEmailUniqueViolation(t *testing.T) {
	tests := []struct {
		name string
		err  error
		want bool
	}{
		{
			name: "email constraint",
			err: &pgconn.PgError{
				Code:           "23505",
				ConstraintName: "users_email_key",
			},
			want: true,
		},
		{
			name: "case insensitive email index",
			err: &pgconn.PgError{
				Code:           "23505",
				ConstraintName: "idx_users_email_lower",
			},
			want: true,
		},
		{
			name: "other unique constraint",
			err: &pgconn.PgError{
				Code:           "23505",
				ConstraintName: "users_pkey",
			},
		},
		{
			name: "other database error",
			err:  errors.New("database unavailable"),
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := isEmailUniqueViolation(tt.err); got != tt.want {
				t.Fatalf("isEmailUniqueViolation() = %v, want %v", got, tt.want)
			}
		})
	}
}
