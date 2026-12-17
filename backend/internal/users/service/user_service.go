package service

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"net/mail"
	"strings"
	"time"

	"github.com/birrmetrics/birrmetrics-api/internal/email"
	"github.com/birrmetrics/birrmetrics-api/internal/users/repo"
	"golang.org/x/crypto/bcrypt"
)

const (
	emailCodeLifetime = 10 * time.Minute
	emailCodeCooldown = time.Minute
)

var (
	ErrEmailAlreadyRegistered  = errors.New("email already registered")
	ErrEmailAlreadyVerified    = errors.New("email is already verified; please sign in")
	ErrEmailNotVerified        = errors.New("verify your email before signing in")
	ErrInvalidEmailAddress     = errors.New("enter a valid email address")
	ErrInvalidEmailCode        = errors.New("invalid email code")
	ErrPasswordTooShort        = errors.New("password must be at least 6 characters")
	ErrEmailServiceUnavailable = errors.New("email verification is not configured")
	ErrEmailDeliveryFailed     = errors.New("could not send the email; try again later")
)

type UserService struct {
	repo       *repo.UserRepo
	mailer     email.Sender
	codeSecret []byte
}

func NewUserService(
	userRepo *repo.UserRepo,
	mailer email.Sender,
	codeSecret string,
) *UserService {
	return &UserService{
		repo:       userRepo,
		mailer:     mailer,
		codeSecret: []byte(codeSecret),
	}
}

func (s *UserService) Register(
	ctx context.Context,
	emailAddress, password, fullName string,
) (*repo.User, error) {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return nil, err
	}
	if password == "" {
		return nil, errors.New("email and password are required")
	}
	if err := s.validatePassword(password); err != nil {
		return nil, err
	}
	if !s.emailConfigured() {
		return nil, ErrEmailServiceUnavailable
	}

	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return nil, err
	}
	if user != nil {
		if user.EmailVerified {
			return nil, ErrEmailAlreadyRegistered
		}
		if err := s.sendCode(ctx, user, "verify_email"); err != nil {
			return nil, err
		}
		return user, nil
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return nil, err
	}
	user, err = s.repo.Create(ctx, emailAddress, string(hash), fullName)
	if err != nil {
		if errors.Is(err, repo.ErrEmailAlreadyExists) {
			return nil, ErrEmailAlreadyRegistered
		}
		return nil, err
	}
	if err := s.sendCode(ctx, user, "verify_email"); err != nil {
		return nil, err
	}
	return user, nil
}

func (s *UserService) Login(
	ctx context.Context,
	emailAddress, password string,
) (*repo.User, error) {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return nil, errors.New("invalid email or password")
	}
	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return nil, err
	}
	if user == nil {
		return nil, errors.New("invalid email or password")
	}

	if err := bcrypt.CompareHashAndPassword(
		[]byte(user.PasswordHash),
		[]byte(password),
	); err != nil {
		return nil, errors.New("invalid email or password")
	}
	if !user.EmailVerified {
		return nil, ErrEmailNotVerified
	}
	return user, nil
}

func (s *UserService) ResendVerification(
	ctx context.Context,
	emailAddress string,
) error {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return err
	}
	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return err
	}
	if user == nil || user.EmailVerified {
		return nil
	}
	return s.sendCode(ctx, user, "verify_email")
}

func (s *UserService) VerifyEmail(
	ctx context.Context,
	emailAddress, code string,
) (*repo.User, error) {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return nil, ErrInvalidEmailCode
	}
	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return nil, err
	}
	if user == nil {
		return nil, ErrInvalidEmailCode
	}
	if user.EmailVerified {
		return nil, ErrEmailAlreadyVerified
	}
	if err := s.repo.VerifyEmailWithCode(
		ctx,
		user.ID,
		s.hashCode("verify_email", user.ID, code),
	); err != nil {
		return nil, err
	}
	return s.repo.FindByID(ctx, user.ID)
}

func (s *UserService) StartPasswordReset(
	ctx context.Context,
	emailAddress string,
) error {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return err
	}
	if !s.emailConfigured() {
		return ErrEmailServiceUnavailable
	}
	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return err
	}
	if user == nil {
		return nil
	}
	if err := s.sendCode(ctx, user, "reset_password"); errors.Is(err, repo.ErrEmailCodeRateLimited) {
		return nil
	} else {
		return err
	}
}

func (s *UserService) CompletePasswordReset(
	ctx context.Context,
	emailAddress, code, newPassword string,
) error {
	emailAddress, err := normalizeEmail(emailAddress)
	if err != nil {
		return ErrInvalidEmailCode
	}
	if err := s.validatePassword(newPassword); err != nil {
		return err
	}
	user, err := s.repo.FindByEmail(ctx, emailAddress)
	if err != nil {
		return err
	}
	if user == nil {
		return ErrInvalidEmailCode
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(newPassword), bcrypt.DefaultCost)
	if err != nil {
		return err
	}
	return s.repo.UpdatePasswordWithCode(
		ctx,
		user.ID,
		"reset_password",
		s.hashCode("reset_password", user.ID, code),
		string(hash),
	)
}

func (s *UserService) StartPasswordChange(
	ctx context.Context,
	userID int,
) error {
	user, err := s.repo.FindByID(ctx, userID)
	if err != nil {
		return err
	}
	if user == nil {
		return errors.New("user not found")
	}
	if !user.EmailVerified {
		return ErrEmailNotVerified
	}
	return s.sendCode(ctx, user, "change_password")
}

func (s *UserService) CompletePasswordChange(
	ctx context.Context,
	userID int,
	code, newPassword string,
) error {
	if err := s.validatePassword(newPassword); err != nil {
		return err
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(newPassword), bcrypt.DefaultCost)
	if err != nil {
		return err
	}
	return s.repo.UpdatePasswordWithCode(
		ctx,
		userID,
		"change_password",
		s.hashCode("change_password", userID, code),
		string(hash),
	)
}

func (s *UserService) StartAccountDeletion(ctx context.Context, userID int) error {
	user, err := s.repo.FindByID(ctx, userID)
	if err != nil {
		return err
	}
	if user == nil {
		return errors.New("user not found")
	}
	if !user.EmailVerified {
		return ErrEmailNotVerified
	}
	return s.sendCode(ctx, user, "delete_account")
}

func (s *UserService) DeleteAccountWithCode(
	ctx context.Context,
	userID int,
	code string,
) (bool, error) {
	return s.repo.DeleteByIDWithCode(
		ctx,
		userID,
		s.hashCode("delete_account", userID, code),
	)
}

func (s *UserService) sendCode(
	ctx context.Context,
	user *repo.User,
	purpose string,
) error {
	if !s.emailConfigured() {
		return ErrEmailServiceUnavailable
	}
	code, err := generateEmailCode()
	if err != nil {
		return err
	}
	if err := s.repo.IssueEmailCode(
		ctx,
		user.ID,
		purpose,
		s.hashCode(purpose, user.ID, code),
		time.Now().Add(emailCodeLifetime),
		emailCodeCooldown,
	); err != nil {
		return err
	}

	subject := "Your BirrMetrics verification code"
	switch purpose {
	case "reset_password":
		subject = "Reset your BirrMetrics password"
	case "change_password":
		subject = "Confirm your BirrMetrics password change"
	case "delete_account":
		subject = "Confirm your BirrMetrics account deletion"
	}
	if err := s.mailer.SendCode(ctx, user.Email, subject, code); err != nil {
		if invalidateErr := s.repo.InvalidateEmailCodes(ctx, user.ID, purpose); invalidateErr != nil {
			return fmt.Errorf(
				"%w: transport error: %v; code cleanup error: %v",
				ErrEmailDeliveryFailed,
				err,
				invalidateErr,
			)
		}
		return fmt.Errorf("%w: %v", ErrEmailDeliveryFailed, err)
	}
	return nil
}

func (s *UserService) emailConfigured() bool {
	return s.mailer != nil && s.mailer.Configured() && len(s.codeSecret) >= 32
}

func (s *UserService) validatePassword(password string) error {
	if len(password) < 6 {
		return ErrPasswordTooShort
	}
	return nil
}

func (s *UserService) hashCode(purpose string, userID int, code string) string {
	mac := hmac.New(sha256.New, s.codeSecret)
	_, _ = fmt.Fprintf(mac, "%s:%d:%s", purpose, userID, code)
	return hex.EncodeToString(mac.Sum(nil))
}

func normalizeEmail(emailAddress string) (string, error) {
	emailAddress = strings.TrimSpace(emailAddress)
	address, err := mail.ParseAddress(emailAddress)
	if err != nil || address.Address != emailAddress || !strings.Contains(address.Address, "@") {
		return "", ErrInvalidEmailAddress
	}
	return strings.ToLower(address.Address), nil
}

func generateEmailCode() (string, error) {
	value, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", value.Int64()), nil
}

func (s *UserService) GetByID(ctx context.Context, id int) (*repo.User, error) {
	return s.repo.FindByID(ctx, id)
}
