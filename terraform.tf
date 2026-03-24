# ------------------------------------------------------------------------------
# Provider Configuration
# ------------------------------------------------------------------------------
terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = local.aws_region
}

# ------------------------------------------------------------------------------
# Local Variables (All configuration in one place)
# ------------------------------------------------------------------------------
locals {
  # AWS Configuration
  aws_region = "eu-central-1"

  # Project Configuration
  project_name = "micrometer-cwl-demo"
  environment  = "dev"

  # Network Configuration
  vpc_cidr = "10.0.0.0/16"

  # Aurora Configuration
  aurora_database_name   = "test"
  aurora_master_username = "root"
  aurora_master_password = "password"

  # ECS Configuration
  app_port   = 8080
  ecs_cpu    = 256
  ecs_memory = 512
}

# ------------------------------------------------------------------------------
# Data Sources
# ------------------------------------------------------------------------------
data "aws_availability_zones" "available" {
  state = "available"
}

# ------------------------------------------------------------------------------
# VPC
# ------------------------------------------------------------------------------
resource "aws_vpc" "main" {
  cidr_block           = local.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name        = "${local.project_name}-${local.environment}-vpc"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Internet Gateway
# ------------------------------------------------------------------------------
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "${local.project_name}-${local.environment}-igw"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Subnets for ECS (Public)
# ------------------------------------------------------------------------------
resource "aws_subnet" "ecs_public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name        = "${local.project_name}-${local.environment}-ecs-public-${count.index + 1}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Subnets for ALB (Public)
# ------------------------------------------------------------------------------
resource "aws_subnet" "alb_public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 8, count.index + 20)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${local.project_name}-${local.environment}-alb-public-${count.index + 1}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Subnets for Aurora (Private)
# ------------------------------------------------------------------------------
resource "aws_subnet" "aurora_private" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(local.vpc_cidr, 8, count.index + 10)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name        = "${local.project_name}-${local.environment}-aurora-private-${count.index + 1}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Route Table for Public Subnets
# ------------------------------------------------------------------------------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}-public-rt"
    Environment = local.environment
  }
}

resource "aws_route_table_association" "ecs_public" {
  count          = length(aws_subnet.ecs_public)
  subnet_id      = aws_subnet.ecs_public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "alb_public" {
  count          = length(aws_subnet.alb_public)
  subnet_id      = aws_subnet.alb_public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ------------------------------------------------------------------------------
# DB Subnet Group
# ------------------------------------------------------------------------------
resource "aws_db_subnet_group" "aurora" {
  name       = "${local.project_name}-${local.environment}-aurora-subnet-group"
  subnet_ids = aws_subnet.aurora_private[*].id

  tags = {
    Name        = "${local.project_name}-${local.environment}-aurora-subnet-group"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Security Group for ALB
# ------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "${local.project_name}-${local.environment}-alb-sg"
  description = "Security group for Application Load Balancer"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP from internet"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}-alb-sg"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Security Group for ECS Tasks
# ------------------------------------------------------------------------------
resource "aws_security_group" "ecs" {
  name        = "${local.project_name}-${local.environment}-ecs-sg"
  description = "Security group for ECS tasks"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = local.app_port
    to_port         = local.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
    description     = "App port from ALB"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}-ecs-sg"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Security Group for Aurora
# ------------------------------------------------------------------------------
resource "aws_security_group" "aurora" {
  name        = "${local.project_name}-${local.environment}-aurora-sg"
  description = "Security group for Aurora cluster"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs.id]
    description     = "MySQL access from ECS"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}-aurora-sg"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Aurora Cluster Parameter Group
# ------------------------------------------------------------------------------
resource "aws_rds_cluster_parameter_group" "aurora" {
  name   = "${local.project_name}-${local.environment}-aurora-cluster-pg"
  family = "aurora-mysql8.0"
}

# ------------------------------------------------------------------------------
# Aurora DB Parameter Group
# ------------------------------------------------------------------------------
resource "aws_db_parameter_group" "aurora" {
  name   = "${local.project_name}-${local.environment}-aurora-instance-pg"
  family = "aurora-mysql8.0"

  tags = {
    Name        = "${local.project_name}-${local.environment}-aurora-instance-pg"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Aurora Cluster
# ------------------------------------------------------------------------------
resource "aws_rds_cluster" "aurora" {
  cluster_identifier              = "${local.project_name}-${local.environment}"
  engine                          = "aurora-mysql"
  engine_version                  = "8.0.mysql_aurora.3.04.3"
  database_name                   = local.aurora_database_name
  master_username                 = local.aurora_master_username
  master_password                 = local.aurora_master_password
  db_subnet_group_name            = aws_db_subnet_group.aurora.name
  vpc_security_group_ids          = [aws_security_group.aurora.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora.name

  storage_encrypted    = true
  apply_immediately    = true
  deletion_protection  = false
  skip_final_snapshot  = true

  lifecycle {
    ignore_changes = [master_password]
  }
}

# ------------------------------------------------------------------------------
# Aurora Cluster Instance (Single Writer)
# ------------------------------------------------------------------------------
resource "aws_rds_cluster_instance" "aurora_writer" {
  identifier                   = "${local.project_name}-${local.environment}-instance-1"
  cluster_identifier           = aws_rds_cluster.aurora.id
  instance_class               = "db.t3.medium"
  engine                       = aws_rds_cluster.aurora.engine
  db_parameter_group_name      = aws_db_parameter_group.aurora.name
  auto_minor_version_upgrade   = false
  performance_insights_enabled = false
  apply_immediately            = true
}

# ------------------------------------------------------------------------------
# ECR Repository
# ------------------------------------------------------------------------------
resource "aws_ecr_repository" "app" {
  name                 = local.project_name
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name        = local.project_name
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# CloudWatch Log Group for ECS
# ------------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${local.project_name}-${local.environment}"
  retention_in_days = 7

  tags = {
    Name        = "${local.project_name}-${local.environment}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# IAM Role for ECS Task Execution (pull image, write logs)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "ecs_task_execution" {
  name = "${local.project_name}-${local.environment}-ecs-task-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })

  tags = {
    Name        = "${local.project_name}-${local.environment}-ecs-task-execution"
    Environment = local.environment
  }
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ------------------------------------------------------------------------------
# IAM Role for ECS Task (CloudWatch metrics)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "ecs_task" {
  name = "${local.project_name}-${local.environment}-ecs-task"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })

  tags = {
    Name        = "${local.project_name}-${local.environment}-ecs-task"
    Environment = local.environment
  }
}

resource "aws_iam_role_policy" "ecs_task_cloudwatch" {
  name = "cloudwatch-metrics"
  role = aws_iam_role.ecs_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["cloudwatch:PutMetricData"]
      Resource = "*"
    }]
  })
}

# ------------------------------------------------------------------------------
# ECS Cluster
# ------------------------------------------------------------------------------
resource "aws_ecs_cluster" "main" {
  name = "${local.project_name}-${local.environment}"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# ECS Task Definition
# ------------------------------------------------------------------------------
resource "aws_ecs_task_definition" "app" {
  family                   = "${local.project_name}-${local.environment}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = local.ecs_cpu
  memory                   = local.ecs_memory
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([{
    name      = local.project_name
    image     = "${aws_ecr_repository.app.repository_url}:latest"
    essential = true

    portMappings = [{
      containerPort = local.app_port
      protocol      = "tcp"
    }]

    environment = [
      { name = "DB_HOST",              value = aws_rds_cluster.aurora.endpoint },
      { name = "DB_NAME",              value = local.aurora_database_name },
      { name = "DB_USER",              value = local.aurora_master_username },
      { name = "DB_PASSWORD",          value = local.aurora_master_password },
      { name = "SPRING_PROFILES_ACTIVE",  value = "dev" },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
        "awslogs-region"        = local.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }

    healthCheck = {
      command     = ["CMD-SHELL", "curl -f http://localhost:${local.app_port}/actuator/health || exit 1"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 60
    }
  }])

  tags = {
    Name        = "${local.project_name}-${local.environment}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Application Load Balancer
# ------------------------------------------------------------------------------
resource "aws_lb" "main" {
  name               = "${local.project_name}-${local.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.alb_public[*].id

  tags = {
    Name        = "${local.project_name}-${local.environment}-alb"
    Environment = local.environment
  }
}

resource "aws_lb_target_group" "app" {
  name        = "${local.project_name}-${local.environment}-tg"
  port        = local.app_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    path                = "/actuator/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 60
    timeout             = 5
  }

  tags = {
    Name        = "${local.project_name}-${local.environment}-tg"
    Environment = local.environment
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ------------------------------------------------------------------------------
# ECS Service
# ------------------------------------------------------------------------------
resource "aws_ecs_service" "app" {
  name            = "${local.project_name}-${local.environment}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.ecs_public[*].id
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = local.project_name
    container_port   = local.app_port
  }

  depends_on = [
    aws_lb_listener.http,
    aws_rds_cluster_instance.aurora_writer,
  ]

  tags = {
    Name        = "${local.project_name}-${local.environment}"
    Environment = local.environment
  }
}

# ------------------------------------------------------------------------------
# Outputs
# ------------------------------------------------------------------------------
output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "alb_subnet_ids" {
  description = "ALB subnet IDs"
  value       = aws_subnet.alb_public[*].id
}

output "ecs_subnet_ids" {
  description = "ECS subnet IDs"
  value       = aws_subnet.ecs_public[*].id
}

output "aurora_subnet_ids" {
  description = "Aurora subnet IDs"
  value       = aws_subnet.aurora_private[*].id
}

output "ecs_security_group_id" {
  description = "ECS security group ID"
  value       = aws_security_group.ecs.id
}

output "aurora_security_group_id" {
  description = "Aurora security group ID"
  value       = aws_security_group.aurora.id
}

output "aurora_cluster_id" {
  description = "Aurora cluster ID"
  value       = aws_rds_cluster.aurora.id
}

output "aurora_cluster_port" {
  description = "Aurora cluster port"
  value       = aws_rds_cluster.aurora.port
}

output "aurora_database_name" {
  description = "Aurora database name"
  value       = aws_rds_cluster.aurora.database_name
}

output "ecr_repository_url" {
  description = "ECR repository URL"
  value       = aws_ecr_repository.app.repository_url
}

output "ecs_cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.main.name
}

output "alb_dns_name" {
  description = "Application Load Balancer DNS name"
  value       = aws_lb.main.dns_name
}

output "app_url" {
  description = "Application URL"
  value       = "http://${aws_lb.main.dns_name}"
}

output "connection_info" {
  description = "Connection information"
  value = {
    app_url                = "http://${aws_lb.main.dns_name}"
    database_name          = aws_rds_cluster.aurora.database_name
    database_port          = aws_rds_cluster.aurora.port
    ecr_repository_url     = aws_ecr_repository.app.repository_url
  }
}
