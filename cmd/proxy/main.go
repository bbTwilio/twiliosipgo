package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"

	"twiliosipgo/internal/config"
	"twiliosipgo/internal/monitoring"
	"twiliosipgo/internal/proxy"
	"twiliosipgo/internal/registry"
)

func main() {
	// Parse configuration
	cfg, err := config.Parse()
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error parsing configuration: %v\n", err)
		os.Exit(1)
	}

	// Set up logging
	setupLogging(cfg.LogLevel)

	log.Info().
		Str("version", "1.0.0").
		Str("config", cfg.String()).
		Msg("Starting SIP proxy")

	// Create registry
	reg := registry.NewMemoryRegistry()

	// Create proxy server
	proxyServer := proxy.NewProxyServer(cfg, reg)

	// Initialize proxy server
	if err := proxyServer.Initialize(); err != nil {
		log.Fatal().Err(err).Msg("Failed to initialize proxy server")
	}

	// Start health monitoring
	healthServer := monitoring.NewHealthServer(cfg.HealthPort, reg)
	go func() {
		if err := healthServer.Start(); err != nil {
			log.Error().Err(err).Msg("Health server failed")
		}
	}()

	// Create context for graceful shutdown
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	// Set up signal handling
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)

	// Start proxy server in background
	errChan := make(chan error, 1)
	go func() {
		errChan <- proxyServer.Start(ctx)
	}()

	// Wait for shutdown signal or error
	select {
	case sig := <-sigChan:
		log.Info().Str("signal", sig.String()).Msg("Received shutdown signal")
		cancel()

	case err := <-errChan:
		if err != nil && err != context.Canceled {
			log.Error().Err(err).Msg("Proxy server error")
		}
	}

	// Shutdown servers
	log.Info().Msg("Shutting down...")

	if err := proxyServer.Shutdown(); err != nil {
		log.Error().Err(err).Msg("Error during proxy shutdown")
	}

	if err := healthServer.Shutdown(); err != nil {
		log.Error().Err(err).Msg("Error during health server shutdown")
	}

	log.Info().Msg("Shutdown complete")
}

// setupLogging configures zerolog based on log level
func setupLogging(level string) {
	// Configure console output
	log.Logger = log.Output(zerolog.ConsoleWriter{Out: os.Stderr})

	// Set log level
	switch level {
	case "debug":
		zerolog.SetGlobalLevel(zerolog.DebugLevel)
	case "info":
		zerolog.SetGlobalLevel(zerolog.InfoLevel)
	case "warn":
		zerolog.SetGlobalLevel(zerolog.WarnLevel)
	case "error":
		zerolog.SetGlobalLevel(zerolog.ErrorLevel)
	default:
		zerolog.SetGlobalLevel(zerolog.InfoLevel)
	}
}