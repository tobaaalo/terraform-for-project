terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# --- Security Group allowing SSH, Jenkins, SonarQube ---
resource "aws_security_group" "jenkins_sg" {
  name        = "jenkins_sg"
  description = "Allow SSH, Jenkins, SonarQube inbound traffic"

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Jenkins Web"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SonarQube Web"
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- Data Source for Ubuntu AMI ---
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# --- EC2 Instances Map ---
locals {
  servers = {
    jenkins_master = { name = "Jenkins-Master", port = 8080 }
    jenkins_agent  = { name = "Jenkins-Agent",  port = 8080 }
    sonarqube      = { name = "SonarQube",      port = 9000 }
  }
}

# --- Generic EC2 Creation ---
resource "aws_instance" "servers" {
  for_each               = local.servers
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]

  root_block_device {
    volume_size = var.volume_size
  }

  tags = {
    Name = each.value.name
  }
}

# --- IAM Role for EKS Bootstrap Server ---
resource "aws_iam_role" "eks_bootstrap_role" {
  name = "EKS-Bootstrap-Role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "eks_bootstrap_attach" {
  role       = aws_iam_role.eks_bootstrap_role.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_iam_instance_profile" "eks_bootstrap_profile" {
  name = "EKS-Bootstrap-Profile"
  role = aws_iam_role.eks_bootstrap_role.name
}

# --- EKS Bootstrap Server ---
resource "aws_instance" "eks_bootstrap" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  iam_instance_profile   = aws_iam_instance_profile.eks_bootstrap_profile.name

  root_block_device {
    volume_size = var.volume_size
  }

  tags = {
    Name = "EKS-Bootstrap-Server"
  }
}

# --- Outputs for all servers ---
output "server_ips" {
  description = "Public IPs of all servers"
  value = { for k, v in aws_instance.servers : k => v.public_ip }
}

output "server_private_ips" {
  description = "Private IPs of all servers"
  value = { for k, v in aws_instance.servers : k => v.private_ip }
}

output "eks_bootstrap_ip" {
  description = "Public IP of the EKS Bootstrap Server"
  value       = aws_instance.eks_bootstrap.public_ip
}
