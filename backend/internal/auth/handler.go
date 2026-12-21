package auth

import (
	"encoding/json"
	"errors"
	"net/http"
	"time"

	"github.com/birrmetrics/birrmetrics-api/internal/config"
	"github.com/birrmetrics/birrmetrics-api/internal/shared/response"
	"github.com/birrmetrics/birrmetrics-api/internal/users/repo"
	"github.com/birrmetrics/birrmetrics-api/internal/users/service"
)

type Handler struct {
	cfg     *config.Config
	userSvc *service.UserService
}

func NewHandler(cfg *config.Config, userSvc *service.UserService) *Handler {
	return &Handler{cfg: cfg, userSvc: userSvc}
}

type registerReq struct {
	Email    string `json:"email"`
	Password string `json:"password"`
	FullName string `json:"full_name"`
}

type loginReq struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

type emailCodeReq struct {
	Email string `json:"email"`
	Code  string `json:"code"`
}

type passwordResetReq struct {
	Email       string `json:"email"`
	Code        string `json:"code"`
	NewPassword string `json:"new_password"`
}

type passwordChangeReq struct {
	Code        string `json:"code"`
	NewPassword string `json:"new_password"`
}

type authResp struct {
	AccessToken  string `json:"access_token"`
	RefreshToken string `json:"refresh_token"`
	User         struct {
		ID    int    `json:"id"`
		Email string `json:"email"`
		Name  string `json:"name"`
	} `json:"user"`
}

func (h *Handler) Register(w http.ResponseWriter, r *http.Request) {
	var req registerReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}

	_, err := h.userSvc.Register(r.Context(), req.Email, req.Password, req.FullName)
	if err != nil {
		h.writeAuthError(w, err)
		return
	}

	response.JSON(w, http.StatusAccepted, map[string]string{
		"message": "A verification code has been sent to your email address.",
	})
}

func (h *Handler) VerifyEmail(w http.ResponseWriter, r *http.Request) {
	var req emailCodeReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}

	user, err := h.userSvc.VerifyEmail(r.Context(), req.Email, req.Code)
	if err != nil {
		h.writeAuthError(w, err)
		return
	}
	h.respondWithTokens(w, user.ID, user.Email, user.FullName)
}

func (h *Handler) ResendVerification(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}
	if err := h.userSvc.ResendVerification(r.Context(), req.Email); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "If the account needs verification, a code has been sent.",
	})
}

func (h *Handler) StartPasswordReset(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}
	if err := h.userSvc.StartPasswordReset(r.Context(), req.Email); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "If an account exists for that email, a password reset code has been sent.",
	})
}

func (h *Handler) CompletePasswordReset(w http.ResponseWriter, r *http.Request) {
	var req passwordResetReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}
	if err := h.userSvc.CompletePasswordReset(
		r.Context(),
		req.Email,
		req.Code,
		req.NewPassword,
	); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "Password updated. You can now sign in.",
	})
}

func (h *Handler) StartPasswordChange(w http.ResponseWriter, r *http.Request) {
	userID, ok := UserIDFromContext(r.Context())
	if !ok {
		response.Error(w, http.StatusUnauthorized, "unauthenticated")
		return
	}
	if err := h.userSvc.StartPasswordChange(r.Context(), userID); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "A password change code has been sent to your email address.",
	})
}

func (h *Handler) CompletePasswordChange(w http.ResponseWriter, r *http.Request) {
	userID, ok := UserIDFromContext(r.Context())
	if !ok {
		response.Error(w, http.StatusUnauthorized, "unauthenticated")
		return
	}
	var req passwordChangeReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}
	if err := h.userSvc.CompletePasswordChange(
		r.Context(),
		userID,
		req.Code,
		req.NewPassword,
	); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "Password updated successfully.",
	})
}

func (h *Handler) StartAccountDeletion(w http.ResponseWriter, r *http.Request) {
	userID, ok := UserIDFromContext(r.Context())
	if !ok {
		response.Error(w, http.StatusUnauthorized, "unauthenticated")
		return
	}
	if err := h.userSvc.StartAccountDeletion(r.Context(), userID); err != nil {
		h.writeAuthError(w, err)
		return
	}
	response.JSON(w, http.StatusOK, map[string]string{
		"message": "A confirmation code has been sent to your email address.",
	})
}

func (h *Handler) Login(w http.ResponseWriter, r *http.Request) {
	var req loginReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}

	u, err := h.userSvc.Login(r.Context(), req.Email, req.Password)
	if err != nil {
		if errors.Is(err, service.ErrEmailNotVerified) {
			response.Error(w, http.StatusForbidden, err.Error())
		} else {
			response.Error(w, http.StatusUnauthorized, err.Error())
		}
		return
	}

	h.respondWithTokens(w, u.ID, u.Email, u.FullName)
}

func (h *Handler) Refresh(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.RefreshToken == "" {
		response.Error(w, http.StatusBadRequest, "invalid refresh request")
		return
	}

	claims, err := ParseToken(req.RefreshToken, h.cfg.JWTRefreshSecret)
	if err != nil {
		response.Error(w, http.StatusUnauthorized, "invalid refresh token")
		return
	}

	accessTTL, err := time.ParseDuration(h.cfg.JWTAccessTTL)
	if err != nil || accessTTL <= 0 {
		response.Error(w, http.StatusInternalServerError, "invalid access token configuration")
		return
	}

	accessToken, err := GenerateToken(
		claims.UserID,
		claims.Email,
		h.cfg.JWTAccessSecret,
		accessTTL,
	)
	if err != nil {
		response.Error(w, http.StatusInternalServerError, "failed to create access token")
		return
	}

	response.JSON(w, http.StatusOK, map[string]string{"access_token": accessToken})
}

func (h *Handler) writeAuthError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, service.ErrEmailAlreadyRegistered):
		response.Error(w, http.StatusConflict, err.Error())
	case errors.Is(err, service.ErrEmailAlreadyVerified):
		response.Error(w, http.StatusConflict, err.Error())
	case errors.Is(err, service.ErrEmailNotVerified):
		response.Error(w, http.StatusForbidden, err.Error())
	case errors.Is(err, service.ErrInvalidEmailAddress),
		errors.Is(err, service.ErrPasswordTooShort),
		errors.Is(err, repo.ErrEmailCodeInvalid),
		errors.Is(err, repo.ErrEmailCodeExpired):
		response.Error(w, http.StatusBadRequest, err.Error())
	case errors.Is(err, repo.ErrEmailCodeAttempts),
		errors.Is(err, repo.ErrEmailCodeRateLimited):
		response.Error(w, http.StatusTooManyRequests, err.Error())
	case errors.Is(err, service.ErrEmailServiceUnavailable):
		response.Error(w, http.StatusServiceUnavailable, err.Error())
	case errors.Is(err, service.ErrEmailDeliveryFailed):
		response.Error(w, http.StatusBadGateway, service.ErrEmailDeliveryFailed.Error())
	default:
		response.Error(w, http.StatusInternalServerError, "authentication request failed")
	}
}

func (h *Handler) Me(w http.ResponseWriter, r *http.Request) {
	uid, ok := UserIDFromContext(r.Context())
	if !ok {
		response.Error(w, http.StatusUnauthorized, "unauthenticated")
		return
	}
	u, err := h.userSvc.GetByID(r.Context(), uid)
	if err != nil || u == nil {
		response.Error(w, http.StatusNotFound, "user not found")
		return
	}
	response.JSON(w, http.StatusOK, map[string]any{
		"id":    u.ID,
		"email": u.Email,
		"name":  u.FullName,
	})
}

func (h *Handler) DeleteMe(w http.ResponseWriter, r *http.Request) {
	uid, ok := UserIDFromContext(r.Context())
	if !ok {
		response.Error(w, http.StatusUnauthorized, "unauthenticated")
		return
	}

	var req emailCodeReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.Error(w, http.StatusBadRequest, "invalid request body")
		return
	}
	deleted, err := h.userSvc.DeleteAccountWithCode(r.Context(), uid, req.Code)
	if err != nil {
		h.writeAuthError(w, err)
		return
	}
	if !deleted {
		response.Error(w, http.StatusNotFound, "user not found")
		return
	}

	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) respondWithTokens(w http.ResponseWriter, uid int, email, fullName string) {
	accessTTL, _ := time.ParseDuration(h.cfg.JWTAccessTTL)
	refreshTTL, _ := time.ParseDuration(h.cfg.JWTRefreshTTL)

	accessToken, err := GenerateToken(uid, email, h.cfg.JWTAccessSecret, accessTTL)
	if err != nil {
		response.Error(w, http.StatusInternalServerError, "failed to create access token")
		return
	}

	refreshToken, err := GenerateToken(uid, email, h.cfg.JWTRefreshSecret, refreshTTL)
	if err != nil {
		response.Error(w, http.StatusInternalServerError, "failed to create refresh token")
		return
	}

	resp := authResp{AccessToken: accessToken, RefreshToken: refreshToken}
	resp.User.ID = uid
	resp.User.Email = email
	resp.User.Name = fullName
	response.JSON(w, http.StatusOK, resp)
}
