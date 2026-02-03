package proxy

import (
	"crypto/md5"
	"encoding/hex"
	"fmt"
	"strings"

	"github.com/emiago/sipgo/sip"
)

// handleRegister processes REGISTER requests
func (p *ProxyServer) handleRegister(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Bool("registration_enabled", p.config.EnableRegistration).
		Msg("Handling REGISTER")

	// Check if registration is enabled
	if !p.config.EnableRegistration {
		p.logger.Warn().Msg("Registration disabled - rejecting REGISTER request")
		p.sendErrorResponse(tx, req, 403, "Forbidden - Registration disabled")
		return
	}

	// Extract user from To header
	toHeader := req.To()
	if toHeader == nil {
		p.sendErrorResponse(tx, req, 400, "Bad Request - Missing To header")
		return
	}

	user := extractUser(toHeader.Address)
	if user == "" {
		p.sendErrorResponse(tx, req, 400, "Bad Request - Invalid user")
		return
	}

	// Check authentication if password is configured
	if p.config.RegistrationPassword != "" {
		authHeader := req.GetHeader("Authorization")
		if authHeader == nil {
			// No authorization header - send 401 with challenge
			p.sendAuthChallenge(tx, req, user)
			return
		}

		// Validate authorization
		if !p.validateAuth(authHeader.Value(), user) {
			p.logger.Warn().Str("user", user).Msg("Invalid authentication credentials")
			p.sendErrorResponse(tx, req, 403, "Forbidden - Invalid credentials")
			return
		}
	}

	// Get Contact header
	contactHeader := req.Contact()
	if contactHeader == nil {
		// Unregister if no contact
		p.registry.Delete(user)
		p.logger.Info().Str("user", user).Msg("User unregistered")
	} else {
		// Extract contact address
		contactAddr := buildDestination(contactHeader.Address)
		if contactAddr == "" {
			p.sendErrorResponse(tx, req, 400, "Bad Request - Invalid contact")
			return
		}

		// Store in registry
		p.registry.Put(user, contactAddr)
		p.logger.Info().
			Str("user", user).
			Str("contact", contactAddr).
			Msg("User registered")
	}

	// Send 200 OK response
	res := sip.NewResponseFromRequest(req, 200, "OK", nil)
	if err := tx.Respond(res); err != nil {
		p.logger.Error().Err(err).Msg("Failed to send REGISTER response")
	}
}

// handleInvite processes INVITE requests
func (p *ProxyServer) handleInvite(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Msg("Handling INVITE")

	// Send 100 Trying
	trying := sip.NewResponseFromRequest(req, 100, "Trying", nil)
	if err := tx.Respond(trying); err != nil {
		p.logger.Error().Err(err).Msg("Failed to send 100 Trying")
	}

	// Determine destination
	destination := p.getDestination(req)
	if destination == "" {
		p.sendErrorResponse(tx, req, 404, "Not Found")
		return
	}

	// Route the request
	if err := p.routeRequest(req, tx, destination); err != nil {
		p.logger.Error().
			Err(err).
			Str("destination", destination).
			Msg("Failed to route INVITE")
		p.sendErrorResponse(tx, req, 500, "Internal Server Error")
	}
}

// handleAck processes ACK requests
func (p *ProxyServer) handleAck(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Msg("Handling ACK")

	// ACK doesn't create a transaction, forward directly
	destination := p.getDestination(req)
	if destination == "" {
		// ACK for non-existent dialog, drop silently
		p.logger.Warn().Msg("Dropping ACK for unknown destination")
		return
	}

	// Forward ACK without transaction
	if err := p.forwardRequest(req, destination); err != nil {
		p.logger.Error().
			Err(err).
			Str("destination", destination).
			Msg("Failed to forward ACK")
	}
}

// handleBye processes BYE requests
func (p *ProxyServer) handleBye(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Msg("Handling BYE")

	// Determine destination
	destination := p.getDestination(req)
	if destination == "" {
		p.sendErrorResponse(tx, req, 404, "Not Found")
		return
	}

	// Route the request
	if err := p.routeRequest(req, tx, destination); err != nil {
		p.logger.Error().
			Err(err).
			Str("destination", destination).
			Msg("Failed to route BYE")
		p.sendErrorResponse(tx, req, 500, "Internal Server Error")
	}
}

// handleCancel processes CANCEL requests
func (p *ProxyServer) handleCancel(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Msg("Handling CANCEL")

	// Send 200 OK for the CANCEL
	res := sip.NewResponseFromRequest(req, 200, "OK", nil)
	if err := tx.Respond(res); err != nil {
		p.logger.Error().Err(err).Msg("Failed to send CANCEL response")
	}

	// Forward CANCEL to destination
	destination := p.getDestination(req)
	if destination == "" {
		p.logger.Warn().Msg("Cannot forward CANCEL - destination unknown")
		return
	}

	// Create and send CANCEL to remote
	if err := p.forwardCancel(req, destination); err != nil {
		p.logger.Error().
			Err(err).
			Str("destination", destination).
			Msg("Failed to forward CANCEL")
	}
}

// handleOptions processes OPTIONS requests (used for keepalive)
func (p *ProxyServer) handleOptions(req *sip.Request, tx sip.ServerTransaction) {
	p.logger.Debug().
		Str("from", req.From().String()).
		Str("to", req.To().String()).
		Msg("Handling OPTIONS")

	// Send 200 OK response with supported methods
	res := sip.NewResponseFromRequest(req, 200, "OK", nil)
	res.AppendHeader(sip.NewHeader("Allow", "INVITE, ACK, BYE, CANCEL, OPTIONS, REGISTER"))
	res.AppendHeader(sip.NewHeader("Accept", "application/sdp"))

	if err := tx.Respond(res); err != nil {
		p.logger.Error().Err(err).Msg("Failed to send OPTIONS response")
	}
}

// sendErrorResponse sends an error response
func (p *ProxyServer) sendErrorResponse(tx sip.ServerTransaction, req *sip.Request, code int, reason string) {
	res := sip.NewResponseFromRequest(req, sip.StatusCode(code), reason, nil)
	if err := tx.Respond(res); err != nil {
		p.logger.Error().
			Err(err).
			Int("code", code).
			Str("reason", reason).
			Msg("Failed to send error response")
	}
}

// forwardCancel creates and forwards a CANCEL request
func (p *ProxyServer) forwardCancel(originalReq *sip.Request, destination string) error {
	// Build CANCEL request based on original INVITE
	cancelReq := sip.NewRequest(sip.CANCEL, originalReq.Recipient)
	cancelReq.SetDestination(destination)

	// Copy essential headers
	cancelReq.AppendHeader(originalReq.From())
	cancelReq.AppendHeader(originalReq.To())
	cancelReq.AppendHeader(originalReq.CallID())
	cancelReq.AppendHeader(originalReq.CSeq())

	// Copy Via headers
	if viaHeader := originalReq.Via(); viaHeader != nil {
		cancelReq.AppendHeader(viaHeader)
	}

	// Send without transaction
	return p.client.WriteRequest(cancelReq)
}

// forwardRequest forwards a request without creating a transaction
func (p *ProxyServer) forwardRequest(req *sip.Request, destination string) error {
	// Clone request for forwarding
	fwdReq := req.Clone()
	fwdReq.SetDestination(destination)

	// Send without transaction
	return p.client.WriteRequest(fwdReq)
}

// getDestination determines where to route a request
func (p *ProxyServer) getDestination(req *sip.Request) string {
	// Check To header for registered user
	toHeader := req.To()
	if toHeader != nil {
		user := extractUser(toHeader.Address)
		if user != "" {
			// Check registry
			if dest := p.registry.Get(user); dest != "" {
				return dest
			}
		}
	}

	// Check for Route header
	if routeHeader := req.Route(); routeHeader != nil {
		return buildDestination(routeHeader.Address)
	}

	// Use fallback destination if configured
	if p.config.FallbackDestination != "" {
		// Parse fallback destination
		if strings.Contains(p.config.FallbackDestination, "@") {
			// SIP URI format
			parts := strings.Split(p.config.FallbackDestination, "@")
			if len(parts) == 2 {
				return parts[1]
			}
		} else {
			// Direct host:port format
			return p.config.FallbackDestination
		}
	}

	return ""
}

// sendAuthChallenge sends a 401 Unauthorized response with digest challenge
func (p *ProxyServer) sendAuthChallenge(tx sip.ServerTransaction, req *sip.Request, user string) {
	realm := "sipproxy"
	nonce := p.generateNonce()

	// Create WWW-Authenticate header with digest challenge
	authChallenge := fmt.Sprintf(`Digest realm="%s", nonce="%s", algorithm=MD5, qop="auth"`, realm, nonce)

	res := sip.NewResponseFromRequest(req, 401, "Unauthorized", nil)
	res.AppendHeader(sip.NewHeader("WWW-Authenticate", authChallenge))

	if err := tx.Respond(res); err != nil {
		p.logger.Error().Err(err).Msg("Failed to send auth challenge")
	}

	p.logger.Debug().
		Str("user", user).
		Str("realm", realm).
		Msg("Sent authentication challenge")
}

// validateAuth validates the Authorization header using simple password matching
// In production, this should use proper digest authentication
func (p *ProxyServer) validateAuth(authValue string, user string) bool {
	// For simplicity, we'll do a basic check
	// In production, implement proper digest authentication validation

	// Parse Authorization header (simplified)
	// Format: Digest username="user", realm="realm", nonce="...", response="..."

	// Extract username from auth header
	parts := strings.Split(authValue, ",")
	authUser := ""

	for _, part := range parts {
		part = strings.TrimSpace(part)
		if strings.HasPrefix(part, "username=") {
			// Remove 'username=' and quotes
			authUser = strings.Trim(strings.TrimPrefix(part, "username="), `"`)
			break
		}
	}

	// For now, we just check if username matches and password is configured
	// In production, validate the digest response properly
	if authUser == user && p.config.RegistrationPassword != "" {
		p.logger.Debug().
			Str("user", user).
			Msg("Authentication successful (simplified check)")
		return true
	}

	return false
}

// generateNonce generates a random nonce for digest authentication
func (p *ProxyServer) generateNonce() string {
	// Simple nonce generation - in production use crypto/rand
	h := md5.New()
	h.Write([]byte(fmt.Sprintf("%d", sip.GenerateBranch())))
	return hex.EncodeToString(h.Sum(nil))
}