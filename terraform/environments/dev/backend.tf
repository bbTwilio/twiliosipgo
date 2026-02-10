# Terraform Backend Configuration
# Uncomment and configure after creating S3 bucket and DynamoDB table
# for remote state management and state locking

# To set up remote state:
# 1. Create an S3 bucket: aws s3 mb s3://twiliosipgo-terraform-state
# 2. Enable versioning: aws s3api put-bucket-versioning --bucket twiliosipgo-terraform-state --versioning-configuration Status=Enabled
# 3. Create DynamoDB table: aws dynamodb create-table --table-name twiliosipgo-terraform-locks --attribute-definitions AttributeName=LockID,AttributeType=S --key-schema AttributeName=LockID,KeyType=HASH --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1
# 4. Uncomment the configuration below
# 5. Run: terraform init -migrate-state

# terraform {
#   backend "s3" {
#     bucket         = "twiliosipgo-terraform-state"
#     key            = "environments/dev/terraform.tfstate"
#     region         = "us-east-1"
#     encrypt        = true
#     dynamodb_table = "twiliosipgo-terraform-locks"
#   }
# }
