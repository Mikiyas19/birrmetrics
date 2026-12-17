package repo

import (
	"context"
	"crypto/subtle"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

type User struct {
	ID            int
	Email         string
	PasswordHash  string
	FullName      string
	EmailVerified bool
	CreatedAt     time.Time
}

var (
	ErrEmailAlreadyExists   = errors.New("email already exists")
	ErrEmailCodeRateLimited = errors.New("email code requests are temporarily limited")
	ErrEmailCodeInvalid     = errors.New("invalid email code")
	ErrEmailCodeExpired     = errors.New("email code has expired")
	ErrEmailCodeAttempts    = errors.New("too many incorrect email codes")
)

type UserRepo struct {
	db *pgxpool.Pool
}

func NewUserRepo(db *pgxpool.Pool) *UserRepo {
	return &UserRepo{db: db}
}

func (r *UserRepo) Create(ctx context.Context, email, passwordHash, fullName string) (*User, error) {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)

	var u User
	err = tx.QueryRow(ctx,
		`INSERT INTO users (email, password_hash, full_name, email_verified)
		 VALUES ($1, $2, $3, FALSE)
		 RETURNING id, email, password_hash, COALESCE(full_name, ''), email_verified, created_at`,
		email, passwordHash, fullName,
	).Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.EmailVerified, &u.CreatedAt)
	if err != nil {
		if isEmailUniqueViolation(err) {
			return nil, ErrEmailAlreadyExists
		}
		return nil, err
	}

	// Auto-seed default categories for the new user
	_, err = tx.Exec(ctx, `
		INSERT INTO categories (user_id, name, icon, color, is_system, is_deletable) VALUES
		($1, 'Food', '🍔', '#F2A65A', TRUE, FALSE),
		($1, 'Transport', '🚌', '#3B82F6', TRUE, FALSE),
		($1, 'Education', '📚', '#8B5CF6', TRUE, FALSE),
		($1, 'Fun', '🎬', '#EC4899', TRUE, FALSE),
		($1, 'Health', '💊', '#E04F5F', TRUE, FALSE),
		($1, 'Bills', '🧾', '#F59E0B', TRUE, FALSE),
		($1, 'Other', '🏷️', '#8B97A5', TRUE, FALSE)`,
		u.ID,
	)
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}

	return &u, nil
}

func (r *UserRepo) FindByEmail(ctx context.Context, email string) (*User, error) {
	var u User
	err := r.db.QueryRow(ctx,
		`SELECT id, email, password_hash, COALESCE(full_name, ''), email_verified, created_at
		 FROM users WHERE LOWER(email) = $1`,
		email,
	).Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.EmailVerified, &u.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func isEmailUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23505" {
		return false
	}
	return pgErr.ConstraintName == "users_email_key" ||
		pgErr.ConstraintName == "idx_users_email_lower"
}

func (r *UserRepo) FindByID(ctx context.Context, id int) (*User, error) {
	var u User
	err := r.db.QueryRow(ctx,
		`SELECT id, email, password_hash, COALESCE(full_name, ''), email_verified, created_at
		 FROM users WHERE id = $1`,
		id,
	).Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.EmailVerified, &u.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (r *UserRepo) IssueEmailCode(
	ctx context.Context,
	userID int,
	purpose, codeHash string,
	expiresAt time.Time,
	cooldown time.Duration,
) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	if _, err := tx.Exec(ctx,
		`SELECT pg_advisory_xact_lock($1, hashtext($2))`,
		userID, purpose,
	); err != nil {
		return err
	}

	var recentlyIssued bool
	err = tx.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1
			FROM email_auth_codes
			WHERE user_id = $1
			  AND purpose = $2
			  AND created_at > NOW() - ($3 * INTERVAL '1 second')
		)`,
		userID, purpose, cooldown.Seconds(),
	).Scan(&recentlyIssued)
	if err != nil {
		return err
	}
	if recentlyIssued {
		return ErrEmailCodeRateLimited
	}

	if _, err := tx.Exec(ctx, `
		UPDATE email_auth_codes
		SET consumed_at = NOW()
		WHERE user_id = $1 AND purpose = $2 AND consumed_at IS NULL`,
		userID, purpose,
	); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO email_auth_codes (user_id, purpose, code_hash, expires_at)
		VALUES ($1, $2, $3, $4)`,
		userID, purpose, codeHash, expiresAt,
	); err != nil {
		return err
	}

	return tx.Commit(ctx)
}

func (r *UserRepo) InvalidateEmailCodes(
	ctx context.Context,
	userID int,
	purpose string,
) error {
	_, err := r.db.Exec(ctx, `
		DELETE FROM email_auth_codes
		WHERE user_id = $1 AND purpose = $2 AND consumed_at IS NULL`,
		userID, purpose,
	)
	return err
}

func (r *UserRepo) VerifyEmailWithCode(
	ctx context.Context,
	userID int,
	codeHash string,
) error {
	return r.consumeEmailCode(ctx, userID, "verify_email", codeHash, func(tx pgx.Tx) error {
		commandTag, err := tx.Exec(ctx,
			`UPDATE users SET email_verified = TRUE WHERE id = $1`,
			userID,
		)
		if err != nil {
			return err
		}
		if commandTag.RowsAffected() != 1 {
			return errors.New("user not found")
		}
		return nil
	})
}

func (r *UserRepo) UpdatePasswordWithCode(
	ctx context.Context,
	userID int,
	purpose, codeHash, passwordHash string,
) error {
	return r.consumeEmailCode(ctx, userID, purpose, codeHash, func(tx pgx.Tx) error {
		commandTag, err := tx.Exec(ctx, `
			UPDATE users
			SET password_hash = $2,
			    email_verified = CASE WHEN $3 = 'reset_password' THEN TRUE ELSE email_verified END,
			    updated_at = NOW()
			WHERE id = $1`,
			userID, passwordHash, purpose,
		)
		if err != nil {
			return err
		}
		if commandTag.RowsAffected() != 1 {
			return errors.New("user not found")
		}
		_, err = tx.Exec(ctx, `DELETE FROM refresh_tokens WHERE user_id = $1`, userID)
		return err
	})
}

func (r *UserRepo) consumeEmailCode(
	ctx context.Context,
	userID int,
	purpose, codeHash string,
	onConsume func(pgx.Tx) error,
) error {
	tx, err := r.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	var codeID int64
	var storedHash string
	var expiresAt time.Time
	var attempts int
	err = tx.QueryRow(ctx, `
		SELECT id, code_hash, expires_at, attempts
		FROM email_auth_codes
		WHERE user_id = $1 AND purpose = $2 AND consumed_at IS NULL
		ORDER BY created_at DESC
		LIMIT 1
		FOR UPDATE`,
		userID, purpose,
	).Scan(&codeID, &storedHash, &expiresAt, &attempts)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrEmailCodeInvalid
	}
	if err != nil {
		return err
	}

	var codeErr error
	if !expiresAt.After(time.Now()) {
		_, err = tx.Exec(ctx,
			`UPDATE email_auth_codes SET consumed_at = NOW() WHERE id = $1`,
			codeID,
		)
		codeErr = ErrEmailCodeExpired
	} else if attempts >= 5 {
		codeErr = ErrEmailCodeAttempts
	} else if subtle.ConstantTimeCompare([]byte(storedHash), []byte(codeHash)) != 1 {
		attempts++
		_, err = tx.Exec(ctx, `
			UPDATE email_auth_codes
			SET attempts = $2,
			    consumed_at = CASE WHEN $2 >= 5 THEN NOW() ELSE consumed_at END
			WHERE id = $1`,
			codeID, attempts,
		)
		if attempts >= 5 {
			codeErr = ErrEmailCodeAttempts
		} else {
			codeErr = ErrEmailCodeInvalid
		}
	} else {
		_, err = tx.Exec(ctx,
			`UPDATE email_auth_codes SET consumed_at = NOW() WHERE id = $1`,
			codeID,
		)
		if err == nil {
			err = onConsume(tx)
		}
	}
	if err != nil {
		return err
	}
	if err := tx.Commit(ctx); err != nil {
		return err
	}
	return codeErr
}

func (r *UserRepo) DeleteByIDWithCode(
	ctx context.Context,
	id int,
	codeHash string,
) (bool, error) {
	var deleted bool
	err := r.consumeEmailCode(ctx, id, "delete_account", codeHash, func(tx pgx.Tx) error {
		var err error
		deleted, err = r.deleteByIDTx(ctx, tx, id)
		return err
	})
	return deleted, err
}

func (r *UserRepo) deleteByIDTx(ctx context.Context, tx pgx.Tx, id int) (bool, error) {
	// Expenses reference categories without ON DELETE CASCADE, so remove them
	// before deleting this user's categories.
	if _, err := tx.Exec(ctx, `DELETE FROM reminders WHERE user_id = $1`, id); err != nil {
		return false, err
	}
	if _, err := tx.Exec(ctx, `DELETE FROM expenses WHERE user_id = $1`, id); err != nil {
		return false, err
	}
	if _, err := tx.Exec(ctx, `DELETE FROM debts WHERE user_id = $1`, id); err != nil {
		return false, err
	}

	rows, err := tx.Query(ctx, `
		SELECT DISTINCT e.user_id, c.id, c.name, c.icon, c.color
		FROM expenses e
		JOIN categories c ON c.id = e.category_id
		WHERE c.user_id = $1 AND e.user_id <> $1`,
		id,
	)
	if err != nil {
		return false, err
	}
	type sharedCategory struct {
		userID int
		id     int
		name   string
		icon   *string
		color  *string
	}
	var sharedCategories []sharedCategory
	for rows.Next() {
		var category sharedCategory
		if err := rows.Scan(
			&category.userID, &category.id, &category.name,
			&category.icon, &category.color,
		); err != nil {
			rows.Close()
			return false, err
		}
		sharedCategories = append(sharedCategories, category)
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return false, err
	}
	rows.Close()

	for _, category := range sharedCategories {
		var replacementID int
		err := tx.QueryRow(ctx, `
			INSERT INTO categories (user_id, name, icon, color, is_system, is_deletable)
			VALUES ($1, $2, $3, $4, FALSE, TRUE)
			ON CONFLICT (user_id, name) DO UPDATE SET
				icon = COALESCE(EXCLUDED.icon, categories.icon),
				color = COALESCE(EXCLUDED.color, categories.color)
			RETURNING id`,
			category.userID, category.name, category.icon, category.color,
		).Scan(&replacementID)
		if err != nil {
			return false, err
		}
		if _, err := tx.Exec(ctx, `
			UPDATE expenses SET category_id = $1
			WHERE user_id = $2 AND category_id = $3`,
			replacementID, category.userID, category.id,
		); err != nil {
			return false, err
		}
	}

	if _, err := tx.Exec(ctx, `DELETE FROM categories WHERE user_id = $1`, id); err != nil {
		return false, err
	}

	tag, err := tx.Exec(ctx, `DELETE FROM users WHERE id = $1`, id)
	if err != nil {
		return false, err
	}
	return tag.RowsAffected() > 0, nil
}
