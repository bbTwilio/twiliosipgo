package registry

// Registry defines the interface for user registration storage
type Registry interface {
	// Put stores a user and their contact address
	Put(user, address string)

	// Get retrieves the contact address for a user
	// Returns empty string if user not found
	Get(user string) string

	// Delete removes a user from the registry
	Delete(user string)

	// List returns all registered users (for debugging)
	List() map[string]string
}