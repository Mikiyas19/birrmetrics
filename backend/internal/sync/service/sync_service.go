package service

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type SyncBatch struct {
	Expenses []map[string]any `json:"expenses"`
	Debts    []map[string]any `json:"debts"`
	Budget   *BudgetSync      `json:"budget,omitempty"`
}

type BudgetSync struct {
	Period       string `json:"period"`
	AmountSantim int64  `json:"amount_santim"`
}

type SyncIDMapping struct {
	LocalID int64  `json:"local_id"`
	SyncID  string `json:"sync_id"`
}

type SyncBatchResult struct {
	Status   string          `json:"status"`
	Expenses []SyncIDMapping `json:"expenses"`
	Debts    []SyncIDMapping `json:"debts"`
}

type PullResponse struct {
	ServerTime          string           `json:"server_time"`
	Expenses            []map[string]any `json:"expenses"`
	Debts               []map[string]any `json:"debts"`
	MonthlyBudgetSantim int64            `json:"monthly_budget_santim"`
}

type SyncService struct {
	db *pgxpool.Pool
}

func NewSyncService(db *pgxpool.Pool) *SyncService {
	return &SyncService{db: db}
}

func (s *SyncService) ProcessBatch(ctx context.Context, userID int, batch SyncBatch) (*SyncBatchResult, error) {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)

	result := &SyncBatchResult{
		Status:   "ok",
		Expenses: []SyncIDMapping{},
		Debts:    []SyncIDMapping{},
	}

	for _, expense := range batch.Expenses {
		syncID, ok := expense["sync_id"].(string)
		if !ok || syncID == "" {
			return nil, fmt.Errorf("expense sync_id is required")
		}
		localID, ok := integerValue(expense["local_id"])
		if !ok {
			return nil, fmt.Errorf("expense local_id is required")
		}
		categoryName, ok := expense["category_name"].(string)
		if !ok || categoryName == "" {
			return nil, fmt.Errorf("expense category_name is required")
		}
		categoryID, err := upsertCategory(
			ctx, tx, userID, categoryName,
			expense["category_icon"], expense["category_color"],
		)
		if err != nil {
			return nil, fmt.Errorf("resolve expense category: %w", err)
		}

		canonicalID, err := upsertExpense(ctx, tx, userID, expense, syncID, categoryID)
		if err != nil {
			return nil, fmt.Errorf("upsert expense: %w", err)
		}
		result.Expenses = append(result.Expenses, SyncIDMapping{
			LocalID: localID,
			SyncID:  canonicalID,
		})
	}

	for _, debt := range batch.Debts {
		syncID, ok := debt["sync_id"].(string)
		if !ok || syncID == "" {
			return nil, fmt.Errorf("debt sync_id is required")
		}
		localID, ok := integerValue(debt["local_id"])
		if !ok {
			return nil, fmt.Errorf("debt local_id is required")
		}

		isLent := false
		switch value := debt["is_lent"].(type) {
		case bool:
			isLent = value
		case float64:
			isLent = value == 1
		case int:
			isLent = value == 1
		}

		canonicalID, err := upsertDebt(ctx, tx, userID, debt, syncID, isLent)
		if err != nil {
			return nil, fmt.Errorf("upsert debt: %w", err)
		}
		result.Debts = append(result.Debts, SyncIDMapping{
			LocalID: localID,
			SyncID:  canonicalID,
		})
	}

	if batch.Budget != nil {
		if err := validateBudget(batch.Budget); err != nil {
			return nil, err
		}
		if _, err := tx.Exec(ctx, `
			INSERT INTO budgets (user_id, period, amount_santim, updated_at)
			VALUES ($1, $2, $3, NOW())
			ON CONFLICT (user_id, period) DO UPDATE SET
				amount_santim = EXCLUDED.amount_santim,
				updated_at = EXCLUDED.updated_at`,
			userID, batch.Budget.Period, batch.Budget.AmountSantim,
		); err != nil {
			return nil, fmt.Errorf("upsert budget: %w", err)
		}
		if _, err := tx.Exec(ctx, `
			UPDATE users
			SET monthly_budget_santim = $2, updated_at = NOW()
			WHERE id = $1`,
			userID, batch.Budget.AmountSantim,
		); err != nil {
			return nil, fmt.Errorf("update user budget: %w", err)
		}
	}

	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return result, nil
}

func validateBudget(budget *BudgetSync) error {
	if budget.AmountSantim < 0 {
		return fmt.Errorf("budget amount cannot be negative")
	}
	period, err := time.Parse("2006-01", budget.Period)
	if err != nil || period.Format("2006-01") != budget.Period {
		return fmt.Errorf("budget period must use YYYY-MM format")
	}
	return nil
}

func upsertExpense(
	ctx context.Context,
	tx pgx.Tx,
	userID int,
	expense map[string]any,
	syncID string,
	categoryID int,
) (string, error) {
	if legacyID, ok := integerValue(expense["legacy_id"]); ok {
		var canonicalID string
		err := tx.QueryRow(ctx, `
			SELECT COALESCE(sync_id::text, '')
			FROM expenses
			WHERE user_id = $1 AND id = $2
			FOR UPDATE`,
			userID, legacyID,
		).Scan(&canonicalID)
		if err == nil {
			if canonicalID == "" {
				canonicalID = syncID
				if _, err := tx.Exec(ctx, `
					UPDATE expenses SET sync_id = $1::uuid
					WHERE user_id = $2 AND id = $3 AND sync_id IS NULL`,
					canonicalID, userID, legacyID,
				); err != nil {
					return "", err
				}
			}
			_, err := tx.Exec(ctx, `
				UPDATE expenses SET category_id = $3, amount_santim = $4,
					expense_date = $5::date, description = $6, notes = $7,
					client_updated_at = $8::timestamptz, created_at = $9::timestamptz,
					deleted_at = $10::timestamptz
				WHERE user_id = $1 AND id = $2
					AND client_updated_at < $8::timestamptz`,
				userID, legacyID, categoryID, expense["amount_santim"],
				expense["expense_date"], expense["description"], expense["notes"],
				expense["client_updated_at"], expense["created_at"],
				expense["deleted_at"],
			)
			return canonicalID, err
		}
		if err != pgx.ErrNoRows {
			return "", err
		}
	}

	_, err := tx.Exec(ctx, `
		INSERT INTO expenses
			(user_id, sync_id, category_id, amount_santim, expense_date,
			 description, notes, client_updated_at, created_at, deleted_at)
		VALUES ($2, $1::uuid, $3, $4, $5::date, $6, $7,
			$8::timestamptz, $9::timestamptz, $10::timestamptz)
		ON CONFLICT (user_id, sync_id) WHERE sync_id IS NOT NULL DO UPDATE SET
			category_id = EXCLUDED.category_id,
			amount_santim = EXCLUDED.amount_santim,
			expense_date = EXCLUDED.expense_date,
			description = EXCLUDED.description,
			notes = EXCLUDED.notes,
			client_updated_at = EXCLUDED.client_updated_at,
			deleted_at = EXCLUDED.deleted_at
		WHERE expenses.client_updated_at < EXCLUDED.client_updated_at`,
		syncID, userID, categoryID, expense["amount_santim"],
		expense["expense_date"], expense["description"], expense["notes"],
		expense["client_updated_at"], expense["created_at"], expense["deleted_at"],
	)
	return syncID, err
}

func upsertDebt(
	ctx context.Context,
	tx pgx.Tx,
	userID int,
	debt map[string]any,
	syncID string,
	isLent bool,
) (string, error) {
	if legacyID, ok := integerValue(debt["legacy_id"]); ok {
		var canonicalID string
		err := tx.QueryRow(ctx, `
			SELECT COALESCE(sync_id::text, '')
			FROM debts
			WHERE user_id = $1 AND id = $2
			FOR UPDATE`,
			userID, legacyID,
		).Scan(&canonicalID)
		if err == nil {
			if canonicalID == "" {
				canonicalID = syncID
				if _, err := tx.Exec(ctx, `
					UPDATE debts SET sync_id = $1::uuid
					WHERE user_id = $2 AND id = $3 AND sync_id IS NULL`,
					canonicalID, userID, legacyID,
				); err != nil {
					return "", err
				}
			}
			_, err := tx.Exec(ctx, `
				UPDATE debts SET counterparty = $3, counterparty_phone = $4,
					amount_santim = $5, remaining_santim = $6, is_lent = $7,
					due_date = $8::date, status = $9, notes = $10,
					client_updated_at = $11::timestamptz, created_at = $12::timestamptz,
					deleted_at = $13::timestamptz
				WHERE user_id = $1 AND id = $2
					AND client_updated_at < $11::timestamptz`,
				userID, legacyID, debt["counterparty"], debt["counterparty_phone"],
				debt["amount_santim"], debt["remaining_santim"], isLent,
				debt["due_date"], debt["status"], debt["notes"],
				debt["client_updated_at"], debt["created_at"], debt["deleted_at"],
			)
			return canonicalID, err
		}
		if err != pgx.ErrNoRows {
			return "", err
		}
	}

	_, err := tx.Exec(ctx, `
		INSERT INTO debts
			(user_id, sync_id, counterparty, counterparty_phone, amount_santim,
			 remaining_santim, is_lent, due_date, status, notes,
			 client_updated_at, created_at, deleted_at)
		VALUES ($2, $1::uuid, $3, $4, $5, $6, $7, $8::date, $9, $10,
			$11::timestamptz, $12::timestamptz, $13::timestamptz)
		ON CONFLICT (user_id, sync_id) WHERE sync_id IS NOT NULL DO UPDATE SET
			counterparty = EXCLUDED.counterparty,
			counterparty_phone = EXCLUDED.counterparty_phone,
			amount_santim = EXCLUDED.amount_santim,
			remaining_santim = EXCLUDED.remaining_santim,
			is_lent = EXCLUDED.is_lent,
			due_date = EXCLUDED.due_date,
			status = EXCLUDED.status,
			notes = EXCLUDED.notes,
			client_updated_at = EXCLUDED.client_updated_at,
			deleted_at = EXCLUDED.deleted_at
		WHERE debts.client_updated_at < EXCLUDED.client_updated_at`,
		syncID, userID, debt["counterparty"], debt["counterparty_phone"],
		debt["amount_santim"], debt["remaining_santim"], isLent,
		debt["due_date"], debt["status"], debt["notes"],
		debt["client_updated_at"], debt["created_at"], debt["deleted_at"],
	)
	return syncID, err
}

func upsertCategory(
	ctx context.Context,
	tx pgx.Tx,
	userID int,
	name string,
	icon any,
	color any,
) (int, error) {
	var id int
	err := tx.QueryRow(ctx, `
		INSERT INTO categories (user_id, name, icon, color, is_system, is_deletable)
		VALUES ($1, $2, $3, $4, FALSE, TRUE)
		ON CONFLICT (user_id, name) DO UPDATE SET
			icon = COALESCE(EXCLUDED.icon, categories.icon),
			color = COALESCE(EXCLUDED.color, categories.color)
		RETURNING id`,
		userID, name, icon, color,
	).Scan(&id)
	return id, err
}

func integerValue(value any) (int64, bool) {
	switch number := value.(type) {
	case float64:
		if number == float64(int64(number)) {
			return int64(number), true
		}
	case int:
		return int64(number), true
	case int64:
		return number, true
	}
	return 0, false
}

func (s *SyncService) GetChangesSince(ctx context.Context, userID int, since time.Time) (*PullResponse, error) {
	var monthlyBudgetSantim int64
	if err := s.db.QueryRow(ctx, `
		SELECT monthly_budget_santim
		FROM users
		WHERE id = $1`, userID,
	).Scan(&monthlyBudgetSantim); err != nil {
		return nil, err
	}

	if _, err := s.db.Exec(ctx, `
		UPDATE expenses SET sync_id = gen_random_uuid()
		WHERE user_id = $1 AND sync_id IS NULL`, userID); err != nil {
		return nil, err
	}
	if _, err := s.db.Exec(ctx, `
		UPDATE debts SET sync_id = gen_random_uuid()
		WHERE user_id = $1 AND sync_id IS NULL`, userID); err != nil {
		return nil, err
	}

	expRows, err := s.db.Query(ctx, `
		SELECT e.id, e.sync_id::text, e.category_id, c.name, c.icon, c.color,
			e.amount_santim, e.expense_date, e.description, e.notes,
			e.client_updated_at, e.created_at, e.deleted_at
		FROM expenses e
		JOIN categories c ON c.id = e.category_id
		WHERE e.user_id = $1
			AND (e.created_at > $2 OR e.client_updated_at > $2)`,
		userID, since)
	if err != nil {
		return nil, err
	}
	defer expRows.Close()

	var expenses []map[string]any
	for expRows.Next() {
		var id, catID int
		var syncID, categoryName string
		var categoryIcon, categoryColor *string
		var amount int64
		var date, clientUpdated, createdAt time.Time
		var desc, notes *string
		var deletedAt *time.Time
		if err := expRows.Scan(
			&id, &syncID, &catID, &categoryName, &categoryIcon, &categoryColor,
			&amount, &date, &desc, &notes, &clientUpdated, &createdAt, &deletedAt,
		); err != nil {
			return nil, err
		}
		expenses = append(expenses, map[string]any{
			"id": id, "sync_id": syncID, "category_id": catID,
			"category_name": categoryName, "category_icon": categoryIcon,
			"category_color": categoryColor, "amount_santim": amount,
			"expense_date": date, "description": desc, "notes": notes,
			"client_updated_at": clientUpdated, "created_at": createdAt,
			"deleted_at": deletedAt,
		})
	}
	if err := expRows.Err(); err != nil {
		return nil, err
	}

	debtRows, err := s.db.Query(ctx, `
		SELECT id, sync_id::text, counterparty, counterparty_phone, amount_santim,
			remaining_santim, is_lent, due_date, status, notes,
			client_updated_at, created_at, deleted_at
		FROM debts
		WHERE user_id = $1
			AND (created_at > $2 OR client_updated_at > $2)`,
		userID, since)
	if err != nil {
		return nil, err
	}
	defer debtRows.Close()

	var debts []map[string]any
	for debtRows.Next() {
		var id int
		var syncID string
		var amount, remaining int64
		var isLent bool
		var counterparty, status string
		var counterpartyPhone, notes *string
		var dueDate *time.Time
		var clientUpdated, createdAt time.Time
		var deletedAt *time.Time
		if err := debtRows.Scan(
			&id, &syncID, &counterparty, &counterpartyPhone, &amount, &remaining,
			&isLent, &dueDate, &status, &notes, &clientUpdated, &createdAt, &deletedAt,
		); err != nil {
			return nil, err
		}
		debts = append(debts, map[string]any{
			"id": id, "sync_id": syncID, "counterparty": counterparty,
			"counterparty_phone": counterpartyPhone, "amount_santim": amount,
			"remaining_santim": remaining, "is_lent": isLent,
			"due_date": dueDate, "status": status, "notes": notes,
			"client_updated_at": clientUpdated, "created_at": createdAt,
			"deleted_at": deletedAt,
		})
	}
	if err := debtRows.Err(); err != nil {
		return nil, err
	}

	return &PullResponse{
		ServerTime:          time.Now().UTC().Format(time.RFC3339),
		Expenses:            expenses,
		Debts:               debts,
		MonthlyBudgetSantim: monthlyBudgetSantim,
	}, nil
}
