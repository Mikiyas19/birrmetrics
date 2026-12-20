package email

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/mail"
	"strings"
	"time"
)

const mailjetSendURL = "https://api.mailjet.com/v3.1/send"

type MailjetMailer struct {
	apiKey    string
	apiSecret string
	from      string
	fromName  string
	client    *http.Client
}

type mailjetAddress struct {
	Email string `json:"Email"`
	Name  string `json:"Name,omitempty"`
}

type mailjetMessage struct {
	From     mailjetAddress   `json:"From"`
	To       []mailjetAddress `json:"To"`
	Subject  string           `json:"Subject"`
	TextPart string           `json:"TextPart"`
}

type mailjetSendRequest struct {
	Messages []mailjetMessage `json:"Messages"`
}

type mailjetSendResponse struct {
	Messages []struct {
		Status string `json:"Status"`
	} `json:"Messages"`
}

func NewMailjetMailer(apiKey, apiSecret, from, fromName string) *MailjetMailer {
	return &MailjetMailer{
		apiKey:    apiKey,
		apiSecret: apiSecret,
		from:      from,
		fromName:  fromName,
		client:    &http.Client{Timeout: 10 * time.Second},
	}
}

func (m *MailjetMailer) Configured() bool {
	return strings.TrimSpace(m.apiKey) != "" &&
		strings.TrimSpace(m.apiSecret) != "" &&
		strings.TrimSpace(m.from) != ""
}

func (m *MailjetMailer) SendCode(
	ctx context.Context,
	to, subject, code string,
) error {
	if !m.Configured() {
		return errors.New("Mailjet email API is not configured")
	}

	fromAddress, err := mail.ParseAddress(m.from)
	if err != nil {
		return fmt.Errorf("invalid email sender address: %w", err)
	}
	toAddress, err := mail.ParseAddress(to)
	if err != nil || toAddress.Address != to {
		return errors.New("invalid recipient email address")
	}

	payload := mailjetSendRequest{
		Messages: []mailjetMessage{{
			From: mailjetAddress{
				Email: fromAddress.Address,
				Name:  m.fromName,
			},
			To:      []mailjetAddress{{Email: toAddress.Address}},
			Subject: subject,
			TextPart: fmt.Sprintf(
				"Your BirrMetrics verification code is: %s\n\n"+
					"This code expires in 10 minutes. If you did not request it, "+
					"you can ignore this email.",
				code,
			),
		}},
	}

	body, err := json.Marshal(payload)
	if err != nil {
		return fmt.Errorf("encode Mailjet email request: %w", err)
	}
	req, err := http.NewRequestWithContext(
		ctx,
		http.MethodPost,
		mailjetSendURL,
		bytes.NewReader(body),
	)
	if err != nil {
		return fmt.Errorf("create Mailjet email request: %w", err)
	}
	req.SetBasicAuth(m.apiKey, m.apiSecret)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")

	resp, err := m.client.Do(req)
	if err != nil {
		return fmt.Errorf("send email through Mailjet API: %w", err)
	}
	defer resp.Body.Close()

	responseBody, err := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	if err != nil {
		return fmt.Errorf("read Mailjet API response: %w", err)
	}
	if resp.StatusCode < http.StatusOK || resp.StatusCode >= http.StatusMultipleChoices {
		return fmt.Errorf(
			"Mailjet API returned HTTP %d: %s",
			resp.StatusCode,
			strings.TrimSpace(string(responseBody)),
		)
	}

	var result mailjetSendResponse
	if err := json.Unmarshal(responseBody, &result); err != nil {
		return fmt.Errorf("decode Mailjet API response: %w", err)
	}
	if len(result.Messages) == 0 || result.Messages[0].Status != "success" {
		return fmt.Errorf(
			"Mailjet API did not accept the email: %s",
			strings.TrimSpace(string(responseBody)),
		)
	}

	return nil
}
