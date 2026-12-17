ALTER TABLE expenses ADD COLUMN IF NOT EXISTS sync_id UUID;
ALTER TABLE debts ADD COLUMN IF NOT EXISTS sync_id UUID;

CREATE UNIQUE INDEX IF NOT EXISTS idx_expenses_user_sync_id
    ON expenses(user_id, sync_id) WHERE sync_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_debts_user_sync_id
    ON debts(user_id, sync_id) WHERE sync_id IS NOT NULL;
