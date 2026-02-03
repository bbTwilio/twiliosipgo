package registry

import (
	"sync"
)

// MemoryRegistry is a thread-safe in-memory implementation of Registry
type MemoryRegistry struct {
	mu    sync.RWMutex
	users map[string]string
}

// NewMemoryRegistry creates a new in-memory registry
func NewMemoryRegistry() *MemoryRegistry {
	return &MemoryRegistry{
		users: make(map[string]string),
	}
}

// Put stores a user and their contact address
func (r *MemoryRegistry) Put(user, address string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.users[user] = address
}

// Get retrieves the contact address for a user
func (r *MemoryRegistry) Get(user string) string {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.users[user]
}

// Delete removes a user from the registry
func (r *MemoryRegistry) Delete(user string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.users, user)
}

// List returns all registered users (for debugging)
func (r *MemoryRegistry) List() map[string]string {
	r.mu.RLock()
	defer r.mu.RUnlock()

	// Create a copy to avoid race conditions
	copy := make(map[string]string, len(r.users))
	for k, v := range r.users {
		copy[k] = v
	}
	return copy
}