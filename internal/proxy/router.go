package proxy

import (
	"context"
	"fmt"
	"time"

	"github.com/emiago/sipgo/sip"
)

// routeRequest routes a SIP request to the destination and relays responses
func (p *ProxyServer) routeRequest(req *sip.Request, serverTx sip.ServerTransaction, destination string) error {
	// Clone request for forwarding
	fwdReq := req.Clone()
	fwdReq.SetDestination(destination)

	// Create client transaction
	clientTx, err := p.client.TransactionRequest(context.Background(), fwdReq)
	if err != nil {
		return fmt.Errorf("failed to create client transaction: %w", err)
	}

	// Start goroutine to relay responses
	go p.relayResponses(serverTx, clientTx, req)

	return nil
}

// relayResponses relays responses from client transaction to server transaction
func (p *ProxyServer) relayResponses(serverTx sip.ServerTransaction, clientTx sip.ClientTransaction, originalReq *sip.Request) {
	defer func() {
		if r := recover(); r != nil {
			p.logger.Error().Interface("panic", r).Msg("Panic in response relay")
		}
	}()

	for {
		select {
		case res := <-clientTx.Responses():
			if res == nil {
				return
			}

			p.logger.Debug().
				Int("status", int(res.StatusCode)).
				Str("reason", res.Reason).
				Msg("Relaying response")

			// Clone response for relay
			relayRes := res.Clone()

			// Remove topmost Via header (added by us)
			// Note: Via headers are already managed by sipgo library
			// We just relay the response as-is

			// Forward response to original requester
			if err := serverTx.Respond(relayRes); err != nil {
				p.logger.Error().
					Err(err).
					Int("status", int(res.StatusCode)).
					Msg("Failed to relay response")
			}

			// Handle ACK for successful INVITE
			// Note: ACK is handled separately by handleAck method

			// Transaction complete for final responses
			if res.StatusCode >= 200 {
				return
			}

		case <-clientTx.Done():
			p.logger.Debug().Msg("Client transaction completed")
			return

		case <-serverTx.Done():
			p.logger.Debug().Msg("Server transaction completed")
			// Cancel client transaction if server transaction ends
			clientTx.Cancel()
			return

		case <-time.After(32 * time.Second):
			p.logger.Warn().Msg("Transaction timeout")
			// Send timeout response
			timeoutRes := sip.NewResponseFromRequest(originalReq, 408, "Request Timeout", nil)
			serverTx.Respond(timeoutRes)
			return
		}
	}
}

