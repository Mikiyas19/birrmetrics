package service

import "testing"

func TestValidateBudget(t *testing.T) {
	tests := []struct {
		name   string
		budget BudgetSync
		valid  bool
	}{
		{name: "positive current period", budget: BudgetSync{Period: "2026-12", AmountSantim: 120000}, valid: true},
		{name: "zero current period", budget: BudgetSync{Period: "2026-12", AmountSantim: 0}, valid: true},
		{name: "negative amount", budget: BudgetSync{Period: "2026-12", AmountSantim: -1}},
		{name: "invalid period", budget: BudgetSync{Period: "2026-13", AmountSantim: 100}},
		{name: "non-padded period", budget: BudgetSync{Period: "2026-2", AmountSantim: 100}},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			err := validateBudget(&test.budget)
			if (err == nil) != test.valid {
				t.Fatalf("validateBudget() error = %v, valid = %v", err, test.valid)
			}
		})
	}
}
