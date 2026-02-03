FROM golang:1.21-alpine AS builder

# Install build dependencies
RUN apk add --no-cache git

# Set working directory
WORKDIR /app

# Copy go mod files
COPY go.mod go.sum ./

# Download dependencies
RUN go mod download

# Copy source code
COPY . .

# Build the binary
RUN CGO_ENABLED=0 GOOS=linux go build -a -installsuffix cgo -o sipproxy cmd/proxy/main.go

# Final stage
FROM alpine:latest

# Install runtime dependencies
RUN apk --no-cache add ca-certificates

# Create non-root user
RUN addgroup -g 1000 -S sipproxy && \
    adduser -u 1000 -S sipproxy -G sipproxy

# Set working directory
WORKDIR /app

# Copy binary from builder
COPY --from=builder /app/sipproxy .

# Change ownership
RUN chown -R sipproxy:sipproxy /app

# Switch to non-root user
USER sipproxy

# Expose ports
# SIP UDP
EXPOSE 5060/udp
# SIP TCP
EXPOSE 5060/tcp
# Health check HTTP
EXPOSE 8080/tcp

# Set default command
ENTRYPOINT ["./sipproxy"]
CMD ["-listen", "0.0.0.0:5060"]