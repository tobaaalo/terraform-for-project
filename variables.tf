variable "aws_region" {
  description = "AWS region"
  default     = "eu-west-2" # London
}

variable "instance_type" {
  description = "EC2 instance type"
  default     = "t3.medium"
}

variable "key_name" {
  description = "Existing AWS Key Pair"
  default     = "latest_keypair"
}

variable "volume_size" {
  description = "Root volume size in GiB"
  default     = 15
}
