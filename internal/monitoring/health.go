package monitoring

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
	"github.com/rs/zerolog/log"

	"twiliosipgo/internal/registry"
)

// Prometheus metrics
var (
	registeredUsers = prometheus.NewGauge(prometheus.GaugeOpts{
		Name: "sip_proxy_registered_users",
		Help: "Number of registered users",
	})

	sipRequests = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "sip_proxy_requests_total",
		Help: "Total number of SIP requests",
	}, []string{"method", "status"})

	sipRequestDuration = prometheus.NewHistogramVec(prometheus.HistogramOpts{
		Name:    "sip_proxy_request_duration_seconds",
		Help:    "Duration of SIP request processing",
		Buckets: prometheus.DefBuckets,
	}, []string{"method"})
)

func init() {
	// Register metrics
	prometheus.MustRegister(registeredUsers)
	prometheus.MustRegister(sipRequests)
	prometheus.MustRegister(sipRequestDuration)
}

// HealthServer provides health check and metrics endpoints
type HealthServer struct {
	port     int
	registry registry.Registry
	server   *http.Server
}

// NewHealthServer creates a new health server
func NewHealthServer(port int, reg registry.Registry) *HealthServer {
	return &HealthServer{
		port:     port,
		registry: reg,
	}
}

// Start starts the health check HTTP server
func (h *HealthServer) Start() error {
	mux := http.NewServeMux()

	// Health check endpoint
	mux.HandleFunc("/health", h.handleHealth)

	// Status endpoint with more details
	mux.HandleFunc("/status", h.handleStatus)

	// Prometheus metrics endpoint
	mux.Handle("/metrics", promhttp.Handler())

	// Registry debug endpoint
	mux.HandleFunc("/registry", h.handleRegistry)

	h.server = &http.Server{
		Addr:         fmt.Sprintf(":%d", h.port),
		Handler:      mux,
		ReadTimeout:  10 * time.Second,
		WriteTimeout: 10 * time.Second,
		IdleTimeout:  60 * time.Second,
	}

	log.Info().Int("port", h.port).Msg("Health server listening")

	// Start background metric updater
	go h.updateMetrics()

	return h.server.ListenAndServe()
}

// Shutdown gracefully shuts down the health server
func (h *HealthServer) Shutdown() error {
	if h.server == nil {
		return nil
	}

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	return h.server.Shutdown(ctx)
}

// handleHealth handles simple health check requests
func (h *HealthServer) handleHealth(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/plain")
	w.WriteHeader(http.StatusOK)
	fmt.Fprint(w, "Alive")
}

// handleStatus handles detailed status requests
func (h *HealthServer) handleStatus(w http.ResponseWriter, r *http.Request) {
	status := map[string]interface{}{
		"status":           "healthy",
		"registered_users": len(h.registry.List()),
		"timestamp":        time.Now().Unix(),
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(status)
}

// handleRegistry handles registry debug requests
func (h *HealthServer) handleRegistry(w http.ResponseWriter, r *http.Request) {
	users := h.registry.List()

	response := map[string]interface{}{
		"count": len(users),
		"users": users,
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(response)
}

// updateMetrics periodically updates Prometheus metrics
func (h *HealthServer) updateMetrics() {
	ticker := time.NewTicker(10 * time.Second)
	defer ticker.Stop()

	for range ticker.C {
		users := h.registry.List()
		registeredUsers.Set(float64(len(users)))
	}
}

// RecordSIPRequest records a SIP request for metrics
func RecordSIPRequest(method string, statusCode int, duration time.Duration) {
	status := fmt.Sprintf("%dxx", statusCode/100)
	sipRequests.WithLabelValues(method, status).Inc()
	sipRequestDuration.WithLabelValues(method).Observe(duration.Seconds())
}