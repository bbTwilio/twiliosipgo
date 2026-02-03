package config

import (
	"flag"
	"fmt"
	"os"
	"strings"
)

// Config holds the proxy server configuration
type Config struct {
	// ListenAddress is the address to listen on for incoming SIP messages
	ListenAddress string

	// FallbackDestination is the default destination when user is not in registry
	FallbackDestination string

	// Transport specifies the transport protocol (udp, tcp, tls, ws)
	Transport string

	// HealthPort is the port for health check HTTP server
	HealthPort int

	// LogLevel controls logging verbosity
	LogLevel string

	// EnableRegistration enables/disables SIP REGISTER method handling
	EnableRegistration bool

	// RegistrationPassword is the optional password for registration authentication
	RegistrationPassword string
}

// Parse parses configuration from command-line flags and environment variables
func Parse() (*Config, error) {
	cfg := &Config{}

	// Define command-line flags
	flag.StringVar(&cfg.ListenAddress, "listen", "127.0.0.1:5060", "SIP listen address")
	flag.StringVar(&cfg.FallbackDestination, "dst", "", "Fallback destination for unregistered users")
	flag.StringVar(&cfg.Transport, "transport", "udp", "Transport protocol (udp, tcp, tls, ws)")
	flag.IntVar(&cfg.HealthPort, "health-port", 8080, "Port for health check HTTP server")
	flag.StringVar(&cfg.LogLevel, "log-level", "info", "Log level (debug, info, warn, error)")
	flag.BoolVar(&cfg.EnableRegistration, "enable-registration", false, "Enable SIP REGISTER method handling (disabled by default)")
	flag.StringVar(&cfg.RegistrationPassword, "registration-password", "", "Optional password for registration authentication")

	flag.Parse()

	// Override with environment variables if set
	if env := os.Getenv("SIP_LISTEN_ADDRESS"); env != "" {
		cfg.ListenAddress = env
	}

	if env := os.Getenv("SIP_FALLBACK_DESTINATION"); env != "" {
		cfg.FallbackDestination = env
	}

	if env := os.Getenv("SIP_TRANSPORT"); env != "" {
		cfg.Transport = env
	}

	if env := os.Getenv("SIP_LOG_LEVEL"); env != "" {
		cfg.LogLevel = env
	}

	if env := os.Getenv("SIP_ENABLE_REGISTRATION"); env != "" {
		cfg.EnableRegistration = strings.ToLower(env) == "true" || env == "1"
	}

	if env := os.Getenv("SIP_REGISTRATION_PASSWORD"); env != "" {
		cfg.RegistrationPassword = env
	}

	// Validate configuration
	if err := cfg.Validate(); err != nil {
		return nil, err
	}

	return cfg, nil
}

// Validate checks if the configuration is valid
func (c *Config) Validate() error {
	// Validate transport
	validTransports := []string{"udp", "tcp", "tls", "ws"}
	valid := false
	for _, t := range validTransports {
		if strings.ToLower(c.Transport) == t {
			valid = true
			break
		}
	}
	if !valid {
		return fmt.Errorf("invalid transport %s, must be one of: udp, tcp, tls, ws", c.Transport)
	}

	// Validate log level
	validLevels := []string{"debug", "info", "warn", "error"}
	valid = false
	for _, l := range validLevels {
		if strings.ToLower(c.LogLevel) == l {
			valid = true
			break
		}
	}
	if !valid {
		return fmt.Errorf("invalid log level %s, must be one of: debug, info, warn, error", c.LogLevel)
	}

	// Validate health port
	if c.HealthPort < 1 || c.HealthPort > 65535 {
		return fmt.Errorf("invalid health port %d, must be between 1 and 65535", c.HealthPort)
	}

	return nil
}

// String returns a string representation of the configuration
func (c *Config) String() string {
	// Mask password if set
	maskedPassword := ""
	if c.RegistrationPassword != "" {
		maskedPassword = "***"
	}
	return fmt.Sprintf("Config{ListenAddress: %s, FallbackDestination: %s, Transport: %s, HealthPort: %d, LogLevel: %s, EnableRegistration: %v, RegistrationPassword: %s}",
		c.ListenAddress, c.FallbackDestination, c.Transport, c.HealthPort, c.LogLevel, c.EnableRegistration, maskedPassword)
}