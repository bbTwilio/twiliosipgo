package proxy

import (
	"context"
	"fmt"
	"net"
	"time"

	"github.com/emiago/sipgo"
	"github.com/emiago/sipgo/sip"
	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"

	"twiliosipgo/internal/config"
	"twiliosipgo/internal/registry"
)

// ProxyServer represents the SIP proxy server
type ProxyServer struct {
	config   *config.Config
	registry registry.Registry
	ua       *sipgo.UserAgent
	server   *sipgo.Server
	client   *sipgo.Client
	logger   zerolog.Logger
}

// NewProxyServer creates a new proxy server instance
func NewProxyServer(cfg *config.Config, reg registry.Registry) *ProxyServer {
	return &ProxyServer{
		config:   cfg,
		registry: reg,
		logger:   log.With().Str("component", "proxy").Logger(),
	}
}

// Initialize sets up the sipgo components
func (p *ProxyServer) Initialize() error {
	// Parse listen address
	host, port, err := net.SplitHostPort(p.config.ListenAddress)
	if err != nil {
		return fmt.Errorf("invalid listen address: %w", err)
	}

	// Create user agent
	ua, err := sipgo.NewUA(
		sipgo.WithUserAgentHostname(host),
	)
	if err != nil {
		return fmt.Errorf("failed to create user agent: %w", err)
	}
	p.ua = ua

	// Create server
	srv, err := sipgo.NewServer(ua)
	if err != nil {
		return fmt.Errorf("failed to create server: %w", err)
	}
	p.server = srv

	// Create client
	cli, err := sipgo.NewClient(ua)
	if err != nil {
		return fmt.Errorf("failed to create client: %w", err)
	}
	p.client = cli

	// Set up protocol listeners based on transport
	var protocol string
	switch p.config.Transport {
	case "tcp":
		protocol = "tcp"
	case "tls":
		protocol = "tls"
	case "ws":
		protocol = "ws"
	default:
		protocol = "udp"
	}

	// Start listening in background
	listenAddr := fmt.Sprintf("%s:%s", host, port)
	go func() {
		if err := p.server.ListenAndServe(context.Background(), protocol, listenAddr); err != nil {
			p.logger.Error().
				Err(err).
				Str("protocol", protocol).
				Str("address", listenAddr).
				Msg("ListenAndServe failed")
		}
	}()

	// Give it a moment to start
	time.Sleep(100 * time.Millisecond)

	p.logger.Info().
		Str("protocol", protocol).
		Str("address", listenAddr).
		Msg("SIP proxy server listening")

	return nil
}

// Start begins processing SIP messages
func (p *ProxyServer) Start(ctx context.Context) error {
	// Register handlers for different SIP methods
	p.server.OnRegister(p.handleRegister)
	p.server.OnInvite(p.handleInvite)
	p.server.OnAck(p.handleAck)
	p.server.OnBye(p.handleBye)
	p.server.OnCancel(p.handleCancel)
	p.server.OnOptions(p.handleOptions)

	p.logger.Info().Msg("SIP proxy server started")

	// Wait for context cancellation
	<-ctx.Done()
	return ctx.Err()
}

// Shutdown gracefully shuts down the proxy server
func (p *ProxyServer) Shutdown() error {
	p.logger.Info().Msg("Shutting down SIP proxy server")

	if p.server != nil {
		p.server.Close()
	}

	if p.client != nil {
		p.client.Close()
	}

	if p.ua != nil {
		p.ua.Close()
	}

	p.logger.Info().Msg("SIP proxy server shutdown complete")
	return nil
}

// extractUser extracts the user part from a SIP URI
func extractUser(uri sip.Uri) string {
	return uri.User
}

// buildDestination creates a destination address from URI
func buildDestination(uri sip.Uri) string {
	port := uri.Port
	if port == 0 {
		port = 5060
	}

	return fmt.Sprintf("%s:%d", uri.Host, port)
}