.PHONY: build test run clean docker help

# Variables
BINARY_NAME=sipproxy
BINARY_PATH=./bin/$(BINARY_NAME)
MAIN_PATH=./cmd/proxy/main.go
DOCKER_IMAGE=twiliosipgo:latest

# Build the binary
build:
	@echo "Building $(BINARY_NAME)..."
	@mkdir -p bin
	@go build -o $(BINARY_PATH) $(MAIN_PATH)
	@echo "Build complete: $(BINARY_PATH)"

# Run tests
test:
	@echo "Running tests..."
	@go test -v ./...

# Run the proxy with default settings
run: build
	@echo "Starting SIP proxy..."
	@$(BINARY_PATH) -listen :5060

# Run with debug logging
debug: build
	@echo "Starting SIP proxy with debug logging..."
	@$(BINARY_PATH) -listen :5060 -log-level debug

# Clean build artifacts
clean:
	@echo "Cleaning..."
	@rm -rf bin/
	@go clean
	@echo "Clean complete"

# Install dependencies
deps:
	@echo "Installing dependencies..."
	@go mod download
	@go mod tidy
	@echo "Dependencies installed"

# Format code
fmt:
	@echo "Formatting code..."
	@go fmt ./...
	@echo "Format complete"

# Lint code
lint:
	@echo "Linting code..."
	@golangci-lint run ./...
	@echo "Lint complete"

# Build Docker image
docker:
	@echo "Building Docker image..."
	@docker build -t $(DOCKER_IMAGE) .
	@echo "Docker build complete: $(DOCKER_IMAGE)"

# Run in Docker
docker-run:
	@echo "Running in Docker..."
	@docker run -p 5060:5060/udp -p 5060:5060/tcp -p 8080:8080 $(DOCKER_IMAGE)

# Show help
help:
	@echo "Available targets:"
	@echo "  build       - Build the binary"
	@echo "  test        - Run tests"
	@echo "  run         - Build and run with default settings"
	@echo "  debug       - Run with debug logging"
	@echo "  clean       - Remove build artifacts"
	@echo "  deps        - Install/update dependencies"
	@echo "  fmt         - Format code"
	@echo "  lint        - Lint code (requires golangci-lint)"
	@echo "  docker      - Build Docker image"
	@echo "  docker-run  - Run in Docker container"
	@echo "  help        - Show this help message"

# Default target
all: clean deps fmt build test